import 'dart:convert';

import 'package:http/http.dart' as http;

import 'domain.dart';

/// Jev（TypeSafe AI の判断専用モデル）で、発言を 1 つずつ判定する。
/// Jev は文章を書かない。「はい / いいえ」の確からしさと、選択肢ごとの確からしさだけを返す。
/// 話者、採点項目、聞けた項目、次の一言を、1 回の問い合わせでまとめて聞く。
/// 資料: https://docs.typesafe.ai/api/system-one.md

class JevException implements Exception {
  const JevException(this.message);
  final String message;

  @override
  String toString() => 'Jev: $message';
}

/// 売り手が次に言う一言の候補と、Jev が付けた確からしさ。
class NextOption {
  const NextOption(this.key, this.line, this.probability);

  /// 項目の質問なら `ask_<項目の id>`、採点項目の返す一言なら `advise_<採点項目の id>`、
  /// 用意しておいた一言なら `say_<候補の id>`、締めるなら [doneKey]。
  final String key;
  final String line;

  /// 0 から 1。
  final double probability;

  int get percent => (probability * 100).round();
}

/// 1 つの発言についての判定。
class Verdict {
  const Verdict({
    required this.fromCustomer,
    this.sure = true,
    this.signals = const [],
    this.fields = const [],
    this.next = const [],
  });

  /// 客の発言か。売り手の発言なら、採点項目も項目も付かない。
  final bool fromCustomer;

  /// 話者を、Jev がはっきり答えたか。
  final bool sure;

  /// この発言に当てはまった採点項目の id。
  final List<String> signals;

  /// この発言で客が答えた項目の id。
  final List<String> fields;

  /// 次の一言の候補。確からしい順。
  final List<NextOption> next;
}

/// 「はい」とみなす確からしさ。
const jevThreshold = 0.6;

/// 話者の答えをそのまま信じる確からしさ。これより低ければ、文字起こしの話者の番号から決める。
const _speakerConfidence = 0.7;

/// 判定のときに一緒に渡す、直前の会話の数。
const _historyLines = 8;

/// 聞くことがなくなったときの一言。
const doneKey = 'done';
const doneLine = '完了を押す';

/// 項目を聞く一言。質問が書いてなければ、項目の名前で促す。
String askLine(FieldDef field) =>
    field.question.isEmpty ? '${field.label}を聞く' : field.question;

/// 次の一言の候補。まだ聞けていない項目の質問、採点項目の返す一言、
/// 用意しておいた一言、締めの一言。
Map<String, String> nextLines(DealType deal, Iterable<FieldDef> openFields) => {
  for (final field in openFields) 'ask_${field.id}': askLine(field),
  for (final signal in deal.signals)
    if (signal.advice.isNotEmpty) 'advise_${signal.id}': signal.advice,
  for (final line in deal.lines)
    if (line.line.isNotEmpty) 'say_${line.id}': line.line,
  doneKey: doneLine,
};

/// [answered] の項目を聞く候補を外し、残りで割合を付け直す。
List<NextOption> openOptions(
  List<NextOption> options,
  Iterable<String> answered,
) {
  final asked = {for (final id in answered) 'ask_$id'};
  final kept = [
    for (final option in options)
      if (!asked.contains(option.key)) option,
  ];
  final total = kept.fold(0.0, (sum, option) => sum + option.probability);
  if (total <= 0) return const [];
  return [
    for (final option in kept)
      NextOption(option.key, option.line, option.probability / total),
  ];
}

/// Jev に渡す 1 回分の中身。[history] は「客: …」「売り手: …」の形の、これまでの会話。
/// [openFields] は、まだ聞けていない項目。聞けた項目は聞き直さない。
Map<String, Object?> buildJevRequest({
  required String model,
  required DealType deal,
  required List<String> history,
  required String utterance,
  required Iterable<FieldDef> openFields,
}) {
  final open = openFields.toList();
  return {
    'model': model,
    'state': {
      '商談': '${deal.name}。${deal.description}',
      'これまでの会話':
          history.length <= _historyLines
              ? history
              : history.sublist(history.length - _historyLines),
      '新しい発言': utterance,
    },
    'questions': {
      'speaker': {
        'type': 'choice',
        'instructions': '「新しい発言」を話したのは、売り手と客のどちらか。',
        'criteria': {
          'customer': '客。商品を勧められる側。自分の事情、感想、質問、買うかどうかを話す',
          'seller': '売り手。商品を勧める、説明する、客に質問する側',
        },
      },
      for (final signal in deal.signals)
        'signal_${signal.id}': {
          'type': 'noul',
          'instructions':
              '「新しい発言」は客の発言で、次に当てはまる。'
              '${signal.label}: ${signal.description}',
        },
      for (final field in open)
        'field_${field.id}': {
          'type': 'noul',
          'instructions':
              '「新しい発言」で、客が次のことを自分の言葉で答えた。'
              '${field.label}: ${field.description}',
        },
      'next': {
        'type': 'choice',
        'instructions': '客の「新しい発言」を受けて、売り手が次に口にすると、いちばん効果がある一言を選ぶ。',
        'criteria': {
          for (final (index, field) in open.indexed)
            'ask_${field.id}':
                '${askLine(field)}（まだ聞けていない「${field.label}」を聞く質問。'
                '質問の中では ${index + 1} 番目に聞く）',
          for (final signal in deal.signals)
            if (signal.advice.isNotEmpty)
              'advise_${signal.id}':
                  '${signal.advice}（客がいま次のようなことを言ったときにだけ選ぶ。'
                  '${signal.label}: ${signal.description}）',
          for (final line in deal.lines)
            if (line.line.isNotEmpty)
              'say_${line.id}':
                  line.when.isEmpty ? line.line : '${line.line}（${line.when}）',
          doneKey:
              '商談を締める（客が買うと決めた、はっきり断った、'
              'または商談と関係のない雑談に入ったときにだけ選ぶ）',
        },
      },
    },
  };
}

/// Jev の返事を読む。売り手の発言なら、何も付けない。
/// [likelyCustomer] は、文字起こしの話者の番号から見た見込み。話者の答えがあいまいなときに使う。
Verdict parseJevAnswers(
  Map<String, dynamic> answers,
  DealType deal, {
  bool? likelyCustomer,
  double threshold = jevThreshold,
}) {
  bool yes(String key) {
    final answer = answers[key];
    return answer is Map && ((answer['noul'] as num?) ?? 0) >= threshold;
  }

  final speaker = answers['speaker'] as Map?;
  final sure = ((speaker?['confidence'] as num?) ?? 0) >= _speakerConfidence;
  final guessed = speaker?['choice'] == 'customer';
  final fromCustomer = sure ? guessed : (likelyCustomer ?? guessed);
  if (!fromCustomer) return Verdict(fromCustomer: false, sure: sure);

  // 候補の文は、聞けた項目も含む型の全部から引く。
  final lines = nextLines(deal, deal.fields);
  final probabilities = (answers['next'] as Map?)?['probabilities'] as Map?;
  return Verdict(
    fromCustomer: true,
    sure: sure,
    signals: [
      for (final signal in deal.signals)
        if (yes('signal_${signal.id}')) signal.id,
    ],
    fields: [
      for (final field in deal.fields)
        if (yes('field_${field.id}')) field.id,
    ],
    next: [
      for (final MapEntry(:key, :value) in (probabilities ?? const {}).entries)
        if (lines.containsKey(key) && value is num)
          NextOption(key as String, lines[key]!, value.toDouble()),
    ]..sort((a, b) => b.probability.compareTo(a.probability)),
  );
}

class JevJudge {
  JevJudge({
    required this.apiKey,
    this.model = 'jev-1.16.0',
    http.Client? client,
  }) : _client = client ?? http.Client();

  final String apiKey;
  final String model;
  final http.Client _client;

  /// [utterance] を判定する。
  Future<Verdict> judge({
    required DealType deal,
    required List<String> history,
    required String utterance,
    required Iterable<FieldDef> openFields,
    bool? likelyCustomer,
  }) async => parseJevAnswers(
    await answers(
      deal: deal,
      history: history,
      utterance: utterance,
      openFields: openFields,
    ),
    deal,
    likelyCustomer: likelyCustomer,
  );

  /// Jev の返事の answers。問いの名前 → 答え。確からしさをそのまま見たいときに使う。
  Future<Map<String, dynamic>> answers({
    required DealType deal,
    required List<String> history,
    required String utterance,
    required Iterable<FieldDef> openFields,
  }) async {
    final response = await _client.post(
      Uri.parse('https://api.typesafe.ai/v1/systemone'),
      headers: {
        'content-type': 'application/json',
        'authorization': 'Bearer $apiKey',
      },
      body: utf8.encode(
        jsonEncode(
          buildJevRequest(
            model: model,
            deal: deal,
            history: history,
            utterance: utterance,
            openFields: openFields,
          ),
        ),
      ),
    );
    final body = utf8.decode(response.bodyBytes);
    if (response.statusCode != 200) {
      throw JevException('${response.statusCode} $body');
    }
    return (jsonDecode(body) as Map<String, dynamic>)['answers']
        as Map<String, dynamic>;
  }

  void close() => _client.close();
}
