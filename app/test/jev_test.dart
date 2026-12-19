import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sabera_hud/default_deals.dart';
import 'package:sabera_hud/domain.dart';
import 'package:sabera_hud/jev.dart';

/// 項目 2 つ、採点項目 2 つの小さな型。
DealType _deal() => DealType(
  id: 'small',
  name: '小さな商談',
  description: '店頭で売る。',
  fields: [
    FieldDef(
      id: 'budget',
      label: '予算',
      description: '出せる金額',
      question: '「ご予算は」',
    ),
    FieldDef(id: 'timing', label: '時期'),
  ],
  signals: [
    SignalDef(id: 'question', label: '質問が出た', description: '客が質問する'),
    SignalDef(id: 'worry', label: '迷った', points: -10, advice: '分割払いを伝える'),
  ],
);

/// Jev の返事。客の発言で、質問が出て、予算が聞けた。
Map<String, dynamic> _answers({
  String speaker = 'customer',
  double confidence = 0.95,
}) => {
  'speaker': {'type': 'choice', 'choice': speaker, 'confidence': confidence},
  'signal_question': {'type': 'noul', 'noul': 0.91},
  'signal_worry': {'type': 'noul', 'noul': 0.59},
  'field_budget': {'type': 'noul', 'noul': 0.6},
  'field_timing': {'type': 'noul', 'noul': 0.02},
  'next': {
    'type': 'choice',
    'choice': 'ask_timing',
    'probabilities': {
      'ask_budget': 0.1,
      'ask_timing': 0.7,
      'advise_worry': 0.15,
      'done': 0.05,
    },
  },
};

void main() {
  group('Jev に渡す中身', () {
    test('話者、採点項目、まだ聞けていない項目、次の一言を、1 回で聞く', () {
      final deal = _deal();
      final request = buildJevRequest(
        model: 'jev-test',
        deal: deal,
        history: const ['売り手: いらっしゃいませ'],
        utterance: '10 万円くらいです',
        openFields: [deal.fields[1]],
      );
      final questions = request['questions'] as Map;

      expect(request['model'], 'jev-test');
      expect(request['state'], {
        '商談': '小さな商談。店頭で売る。',
        'これまでの会話': ['売り手: いらっしゃいませ'],
        '新しい発言': '10 万円くらいです',
      });
      expect(questions.keys, [
        'speaker',
        'signal_question',
        'signal_worry',
        'field_timing',
        'next',
      ]);
      expect(questions['signal_question']['instructions'], contains('客が質問する'));
      // 次の一言の候補は、聞けていない項目の質問、案内のある採点項目、締めの一言。
      expect((questions['next']['criteria'] as Map).keys, [
        'ask_timing',
        'advise_worry',
        'done',
      ]);
      expect(
        questions['next']['criteria']['advise_worry'],
        contains('分割払いを伝える'),
      );
    });

    test('用意しておいた一言も、どんなときに言うかを添えて、候補に入る', () {
      final deal =
          _deal()
            ..lines = [
              LineDef(id: 'concern', line: '「気になる点はありますか」', when: '客が迷っているとき'),
              LineDef(id: 'plain', line: '「いかがですか」'),
              LineDef(id: 'empty', line: ''),
            ];
      final request = buildJevRequest(
        model: 'jev-test',
        deal: deal,
        history: const [],
        utterance: 'うーん',
        openFields: const [],
      );
      final criteria = (request['questions'] as Map)['next']['criteria'] as Map;

      expect(criteria.keys, [
        'advise_worry',
        'say_concern',
        'say_plain',
        'done',
      ]);
      expect(criteria['say_concern'], '「気になる点はありますか」（客が迷っているとき）');
      expect(criteria['say_plain'], '「いかがですか」');

      final verdict = parseJevAnswers({
        'speaker': {'choice': 'customer', 'confidence': 0.9},
        'next': {
          'probabilities': {'say_concern': 0.8, 'done': 0.2},
        },
      }, deal);
      expect(verdict.next.first.line, '「気になる点はありますか」');
    });

    test('用意しておいた一言は、型と一緒に保存され、前に保存した型では空になる', () {
      final deal =
          _deal()..lines = [LineDef(id: 'a', line: '「いかがですか」', when: 'いつでも')];
      final loaded = DealType.fromJson(deal.toJson());

      expect(loaded.lines.single.line, '「いかがですか」');
      expect(loaded.lines.single.when, 'いつでも');
      expect(DealType.fromJson(deal.toJson()..remove('lines')).lines, isEmpty);
    });

    test('会話は、直前の 8 つだけ渡す', () {
      final request = buildJevRequest(
        model: 'jev-test',
        deal: _deal(),
        history: [for (var i = 0; i < 12; i++) '客: $i'],
        utterance: 'はい',
        openFields: const [],
      );

      expect((request['state'] as Map)['これまでの会話'], [
        for (var i = 4; i < 12; i++) '客: $i',
      ]);
    });

    test('最初から入っている型は、選択肢の数の上限に収まる', () {
      for (final deal in defaultDeals()) {
        final request = buildJevRequest(
          model: 'jev-test',
          deal: deal,
          history: const [],
          utterance: 'はい',
          openFields: deal.fields,
        );
        final next = (request['questions'] as Map)['next'] as Map;
        expect((next['criteria'] as Map).length, inInclusiveRange(2, 255));
      }
    });
  });

  group('Jev の返事', () {
    test('確からしさが届いた採点項目と項目だけ取り、候補は高い順に並べる', () {
      final verdict = parseJevAnswers(_answers(), _deal());

      expect(verdict.fromCustomer, isTrue);
      expect(verdict.sure, isTrue);
      expect(verdict.signals, ['question']);
      expect(verdict.fields, ['budget']);
      expect(verdict.next.map((option) => option.key), [
        'ask_timing',
        'advise_worry',
        'ask_budget',
        'done',
      ]);
      expect(verdict.next.first.line, '時期を聞く');
      expect(verdict.next.first.percent, 70);
    });

    test('売り手の発言には、何も付けない', () {
      final verdict = parseJevAnswers(_answers(speaker: 'seller'), _deal());

      expect(verdict.fromCustomer, isFalse);
      expect(verdict.signals, isEmpty);
      expect(verdict.fields, isEmpty);
      expect(verdict.next, isEmpty);
    });

    test('話者があいまいなときは、話者の番号からの見込みを使う', () {
      final unsure = _answers(speaker: 'seller', confidence: 0.55);

      expect(parseJevAnswers(unsure, _deal()).fromCustomer, isFalse);
      final verdict = parseJevAnswers(unsure, _deal(), likelyCustomer: true);
      expect(verdict.fromCustomer, isTrue);
      expect(verdict.sure, isFalse);
    });
  });

  test('聞けた項目の質問を外すと、残りの候補で割合を付け直す', () {
    final options = openOptions(
      const [
        NextOption('ask_budget', '「ご予算は」', 0.5),
        NextOption('advise_worry', '分割払いを伝える', 0.3),
        NextOption('done', '完了を押す', 0.2),
      ],
      const ['budget'],
    );

    expect(options.map((option) => option.key), ['advise_worry', 'done']);
    expect(options.map((option) => option.percent), [60, 40]);
  });

  group('JevJudge', () {
    JevJudge judgeReplying(
      String body, {
      int status = 200,
      void Function(http.Request request)? onRequest,
    }) => JevJudge(
      apiKey: 'test-key',
      client: MockClient((request) async {
        onRequest?.call(request);
        return http.Response.bytes(utf8.encode(body), status);
      }),
    );

    Future<Verdict> run(JevJudge judge) => judge.judge(
      deal: _deal(),
      history: const [],
      utterance: '10 万円くらいです',
      openFields: _deal().fields,
    );

    test('キーを付けて、1 回で頼む', () async {
      late http.Request sent;
      final verdict = await run(
        judgeReplying(
          jsonEncode({'model': 'jev-1.16.0', 'answers': _answers()}),
          onRequest: (request) => sent = request,
        ),
      );
      final body = jsonDecode(sent.body) as Map<String, dynamic>;

      expect(sent.url.toString(), 'https://api.typesafe.ai/v1/systemone');
      expect(sent.headers['authorization'], 'Bearer test-key');
      expect(body['model'], 'jev-1.16.0');
      expect(body['state']['新しい発言'], '10 万円くらいです');
      expect(verdict.fields, ['budget']);
    });

    test('200 以外は例外にする', () {
      expect(
        run(judgeReplying('{"detail":"no"}', status: 401)),
        throwsA(isA<JevException>()),
      );
    });
  });
}
