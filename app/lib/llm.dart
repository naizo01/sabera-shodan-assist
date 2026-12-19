import 'dart:convert';

import 'package:http/http.dart' as http;

import 'domain.dart';
import 'session.dart';

/// 商談の終わりに 1 回だけ呼ぶ、まとめ役の LLM（Claude）。
/// 商談の間の判定は Jev がする（jev.dart）。文章を書くのは、ここだけ。

/// 分からない名前や項目を、LLM とやり取りするときの値。
const unknown = '未確認';

class LlmException implements Exception {
  const LlmException(this.message);
  final String message;

  @override
  String toString() => 'LLM: $message';
}

/// 返事の型。項目は、商談の型に合わせて毎回作る。
/// キーには、使う人が付けた名前をそのまま使う。番号や記号のキーだと取り違えが多かった。
Map<String, Object> summarySchema(DealType deal) => {
  'type': 'object',
  'properties': {
    'customer_name': {'type': 'string'},
    'fields': {
      'type': 'object',
      'properties': {
        for (final field in deal.fields) field.label: {'type': 'string'},
      },
      'required': [for (final field in deal.fields) field.label],
      'additionalProperties': false,
    },
    'summary': {'type': 'string'},
  },
  'required': ['customer_name', 'fields', 'summary'],
  'additionalProperties': false,
};

/// 商談の型から、LLM への指示を作る。項目の説明は、使う人が書いた文をそのまま並べる。
String buildSystemPrompt(DealType deal) => '''
あなたは、商談を横で聞いていた記録係です。自動で文字起こしされた会話を読み、売り手があとで見返すためのまとめを、決まった型の JSON で返します。

# 商談
${deal.name}
${deal.description}

# 入力
- <conversation>: 商談の会話の全部。行の頭の「客」「売り手」は自動で付けたもので、間違っていることがあります。文字起こしにも、誤字や聞き間違いがあります。内容から読み取ってください。
- <heard>: 商談の間に「聞けた」と判定された項目と、そのときの客の発言。

# customer_name
客が名乗った名前。名字だけでも構いません。「様」「さん」は付けません。売り手の名前は入れません。分からなければ「$unknown」にします。

# fields
<heard> にある項目だけ、客の答えを 12 字以内の短い言葉にします。<heard> にない項目は「$unknown」にします。
${[for (final field in deal.fields) '- ${field.label}: ${field.description}'].join('\n')}

# summary
商談の要約です。客の事情、関心を持ったこと、気にしていたこと、最後にどうなったかを、売り手がひと目で思い出せるように、2 文、80 字以内で書きます。会話にないことは書きません。客が何も話していなければ空の文字列にします。
''';

/// LLM に渡す文面。[conversation] は「客: …」「売り手: …」の形の会話。
String buildUserText(List<String> conversation, Session session) {
  final heard = [
    for (final field in session.deal.fields)
      if (session.answers[field.id]?.quote case final quote?
          when quote.isNotEmpty)
        '${field.label}: $quote',
  ];
  return '''
<conversation>
${conversation.join('\n')}
</conversation>
<heard>
${heard.join('\n')}
</heard>''';
}

/// LLM が返した JSON を読む。「未確認」は、分からなかったものとして空にする。
Summary parseSummary(String text) {
  final json = jsonDecode(text) as Map<String, dynamic>;
  String known(Object? value) =>
      value is String && value != unknown ? value.trim() : '';
  return Summary(
    customerName: known(json['customer_name']),
    fields: {
      for (final MapEntry(:key, :value)
          in (json['fields'] as Map<String, dynamic>? ?? const {}).entries)
        key: known(value),
    },
    text: known(json['summary']),
  );
}

class LlmSummarizer {
  LlmSummarizer({
    required this.apiKey,
    this.model = 'claude-haiku-5-5',
    http.Client? client,
  }) : _client = client ?? http.Client();

  final String apiKey;
  final String model;
  final http.Client _client;

  /// 商談をまとめる。[conversation] は「客: …」「売り手: …」の形の会話。
  Future<Summary> summarize({
    required List<String> conversation,
    required Session session,
  }) async {
    final response = await _client.post(
      Uri.parse('https://api.anthropic.com/v1/messages'),
      headers: {
        'content-type': 'application/json',
        'x-api-key': apiKey,
        'anthropic-version': '2026-10-21',
      },
      body: utf8.encode(
        jsonEncode({
          'model': model,
          'max_tokens': 1024,
          // 結果の画面を開いてすぐ出したいので、考える時間を取らせない。
          'thinking': {'type': 'disabled'},
          'output_config': {
            'effort': 'low',
            'format': {
              'type': 'json_schema',
              'schema': summarySchema(session.deal),
            },
          },
          'system': buildSystemPrompt(session.deal),
          'messages': [
            {'role': 'user', 'content': buildUserText(conversation, session)},
          ],
        }),
      ),
    );
    final body = utf8.decode(response.bodyBytes);
    if (response.statusCode != 200) {
      throw LlmException('${response.statusCode} $body');
    }
    final message = jsonDecode(body) as Map<String, dynamic>;
    // refusal や max_tokens で止まったら、返事は最後まで届いていない。
    if (message['stop_reason'] != 'end_turn') {
      throw LlmException('stop_reason: ${message['stop_reason']}');
    }
    final text =
        [
          for (final block in message['content'] as List)
            if (block['type'] == 'text') block['text'] as String,
        ].join();
    return parseSummary(text);
  }

  void close() => _client.close();
}
