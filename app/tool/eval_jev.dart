// 見本の台本を、アプリと同じ流れで本物の Jev と Claude に通す。
// 1 行ずつ Jev に判定させて、話者、採点項目、聞けた項目、採点を期待と比べ、
// 客の発言ごとに Jev が選んだ次の一言と確からしさを出す。
// 台本の終わりに、Claude に 1 回だけまとめを書かせて出す。返事が届くまでの時間も出す。
//
// 使い方: dart run tool/eval_jev.dart [商談の型の id]
// キーは環境変数 JEV_API_KEY と ANTHROPIC_API_KEY か、アプリと同じ keys.json から読む。

import 'dart:convert';
import 'dart:io';

import 'package:sabera_hud/default_deals.dart';
import 'package:sabera_hud/jev.dart';
import 'package:sabera_hud/llm.dart';
import 'package:sabera_hud/scripts.dart';
import 'package:sabera_hud/session.dart';

Future<void> main(List<String> args) async {
  final jevKey = _key('JEV_API_KEY');
  final anthropicKey = _key('ANTHROPIC_API_KEY');
  if (jevKey.isEmpty) {
    stderr.writeln('JEV_API_KEY を環境変数か keys.json に入れてください。');
    exit(64);
  }
  final judge = JevJudge(apiKey: jevKey);
  final summarizer = LlmSummarizer(apiKey: anthropicKey);
  stdout.writeln('判定: ${judge.model}  まとめ: ${summarizer.model}');

  var misses = 0;
  final times = <int>[];
  for (final deal in defaultDeals()) {
    if (args.isNotEmpty && deal.id != args.first) continue;
    for (final MapEntry(key: name, value: script)
        in (scripts[deal.id] ?? const {}).entries) {
      stdout.writeln('\n== ${deal.name} / $name');
      final session = Session(deal);
      final history = <String>[];
      // アプリと同じく、はっきり分かった話者を、話者の番号ごとに数えておく。
      final votes = <String, int>{};

      for (final line in script) {
        final watch = Stopwatch()..start();
        final answers = await judge.answers(
          deal: deal,
          history: history,
          utterance: line.text,
          openFields: session.remaining,
        );
        final ms = watch.elapsedMilliseconds;
        times.add(ms);
        final vote = votes[line.speaker] ?? 0;
        final verdict = parseJevAnswers(
          answers,
          deal,
          likelyCustomer: vote == 0 ? null : vote > 0,
        );
        if (verdict.sure) {
          votes[line.speaker] = vote + (verdict.fromCustomer ? 1 : -1);
        }
        history.add('${verdict.fromCustomer ? '客' : '売り手'}: ${line.text}');
        final filled = [
          for (final field in session.apply(verdict, line.text)) field.id,
        ];

        final isCustomer = line.speaker == customer;
        final expectedFields = line.fields.keys.toList();
        final problems = <String>[
          if (verdict.fromCustomer != isCustomer)
            '話者 ${verdict.fromCustomer ? '客' : '売り手'}'
                '（${_confidence(answers['speaker'])}）',
          if (!_same(verdict.signals, line.signals))
            '採点項目 ${_names(verdict.signals)}（期待 ${_names(line.signals)}）'
                ' ${_scores(answers, 'signal_', {...verdict.signals, ...line.signals})}',
          if (!_same(filled, expectedFields))
            '項目 ${_names(filled)}（期待 ${_names(expectedFields)}）'
                ' ${_scores(answers, 'field_', {...filled, ...expectedFields})}',
          if (line.temperature != null &&
              session.temperature != line.temperature)
            '採点 ${session.temperature}（期待 ${line.temperature}）',
        ];
        misses += problems.length;

        stdout.writeln(
          '${problems.isEmpty ? 'OK' : 'NG'}  $ms ms  '
          '${isCustomer ? '客' : '売り手'}: ${line.text}',
        );
        for (final problem in problems) {
          stdout.writeln('      $problem');
        }
        if (verdict.fromCustomer) {
          stdout.writeln(
            '      次 ${[for (final option in session.nextOptions.take(3)) '${option.percent}% ${option.line}'].join(' / ')}',
          );
        }
      }

      if (anthropicKey.isEmpty) continue;
      final watch = Stopwatch()..start();
      session.applySummary(
        await summarizer.summarize(conversation: history, session: session),
      );
      stdout.writeln('   まとめ ${watch.elapsedMilliseconds} ms');
      stdout.writeln('   名前「${session.customerName}」 要約「${session.summary}」');
      stdout.writeln(
        '   項目 ${[for (final field in deal.fields) '${field.label}=${session.answers[field.id]?.value ?? '—'}'].join('、')}',
      );
    }
  }
  judge.close();
  summarizer.close();

  times.sort();
  if (times.isNotEmpty) {
    stdout.writeln(
      '\nJev の返事が届くまで: 中央 ${times[times.length ~/ 2]} ms、最長 ${times.last} ms'
      '（${times.length} 回）',
    );
  }
  stdout.writeln(misses == 0 ? 'すべて期待どおり' : '外れ $misses 件');
  exit(misses == 0 ? 0 : 1);
}

String _key(String name) {
  final fromEnvironment = Platform.environment[name];
  if (fromEnvironment != null) return fromEnvironment;
  final file = File('keys.json');
  if (!file.existsSync()) return '';
  final keys = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
  return keys[name] as String? ?? '';
}

bool _same(List<String> got, List<String> expected) =>
    got.length == expected.length && got.toSet().containsAll(expected);

String _names(List<String> ids) => ids.isEmpty ? 'なし' : ids.join(', ');

/// 外れた問いの、確からしさ。
String _scores(
  Map<String, dynamic> answers,
  String prefix,
  Set<String> ids,
) => [
  for (final id in ids)
    '$id=${((answers['$prefix$id'] as Map?)?['noul'] as num?)?.toStringAsFixed(2) ?? '—'}',
].join(' ');

String _confidence(Object? speaker) {
  final confidence = (speaker as Map?)?['confidence'] as num?;
  return confidence == null ? '—' : confidence.toStringAsFixed(2);
}
