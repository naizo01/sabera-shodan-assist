import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sabera_hud/default_deals.dart';
import 'package:sabera_hud/domain.dart';
import 'package:sabera_hud/jev.dart';
import 'package:sabera_hud/llm.dart';
import 'package:sabera_hud/session.dart';

const _reply =
    '{"customer_name":"未確認",'
    '"fields":{"用途":"未確認","視力":"眼鏡","時期":"未確認","購入意向":"未確認"},'
    '"summary":"普段は眼鏡。度付きレンズに関心がある。"}';

const _conversation = ['売り手: 普段、眼鏡やコンタクトはお使いですか。', '客: 普段は眼鏡です。'];

/// Claude の返事を、[text] を本文にして作る。
String _message(String text, {String stopReason = 'end_turn'}) => jsonEncode({
  'type': 'message',
  'stop_reason': stopReason,
  'content': [
    {'type': 'text', 'text': text},
  ],
});

LlmSummarizer _summarizerReplying(
  String body, {
  int status = 200,
  void Function(http.Request request)? onRequest,
}) {
  final client = MockClient((request) async {
    onRequest?.call(request);
    return http.Response.bytes(utf8.encode(body), status);
  });
  return LlmSummarizer(apiKey: 'test-key', client: client);
}

/// 視力だけ聞けて、用途は手で消した商談。
Session _session() =>
    Session(saberaDeal())
      ..apply(const Verdict(fromCustomer: true, fields: ['vision']), '普段は眼鏡です。')
      ..dismissFirst();

Future<Summary> _run(LlmSummarizer summarizer) =>
    summarizer.summarize(conversation: _conversation, session: _session());

void main() {
  test('返事の型には、名前、商談の型の項目、要約が並ぶ', () {
    final schema = summarySchema(saberaDeal());
    final properties = schema['properties'] as Map;

    expect(properties.keys, ['customer_name', 'fields', 'summary']);
    expect((properties['fields']['properties'] as Map).keys, [
      '用途',
      '視力',
      '時期',
      '購入意向',
    ]);
    expect(properties['fields']['required'], ['用途', '視力', '時期', '購入意向']);
  });

  test('指示には、使う人が書いた説明がそのまま入る', () {
    final deal = saberaDeal();
    final prompt = buildSystemPrompt(deal);

    expect(prompt, contains(deal.name));
    expect(prompt, contains(deal.description));
    for (final field in deal.fields) {
      expect(prompt, contains('- ${field.label}: ${field.description}'));
    }
  });

  test('渡す文面には、会話の全部と、聞けた項目の発言が入る。手で消した項目は入れない', () {
    final text = buildUserText(_conversation, _session());

    expect(
      text,
      contains(
        '<conversation>\n売り手: 普段、眼鏡やコンタクトはお使いですか。\n客: 普段は眼鏡です。\n</conversation>',
      ),
    );
    expect(text, contains('<heard>\n視力: 普段は眼鏡です。\n</heard>'));
  });

  test('返事の「未確認」は、分からなかったものとして空にする', () {
    final summary = parseSummary(_reply);

    expect(summary.customerName, '');
    expect(summary.fields, {'用途': '', '視力': '眼鏡', '時期': '', '購入意向': ''});
    expect(summary.text, '普段は眼鏡。度付きレンズに関心がある。');
  });

  group('LlmSummarizer', () {
    test('型つきの返事を、キーを付けて頼む', () async {
      late http.Request sent;
      final summary = await _run(
        _summarizerReplying(
          _message(_reply),
          onRequest: (request) => sent = request,
        ),
      );
      final body = jsonDecode(sent.body) as Map<String, dynamic>;

      expect(sent.url.toString(), 'https://api.anthropic.com/v1/messages');
      expect(sent.headers['x-api-key'], 'test-key');
      expect(body['model'], 'claude-haiku-5-5');
      expect(body['output_config']['format']['type'], 'json_schema');
      expect(body['system'], contains('スマート眼鏡 SABERA の販売'));
      expect(body['messages'][0]['content'], contains('客: 普段は眼鏡です。'));
      expect(summary.fields['視力'], '眼鏡');
    });

    test('200 以外は例外にする', () {
      expect(
        _run(_summarizerReplying('{"type":"error"}', status: 401)),
        throwsA(isA<LlmException>()),
      );
    });

    test('途中で止まった返事は例外にする', () {
      expect(
        _run(
          _summarizerReplying(_message('{"fields":', stopReason: 'max_tokens')),
        ),
        throwsA(isA<LlmException>()),
      );
    });
  });
}
