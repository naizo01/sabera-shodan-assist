import 'package:flutter_test/flutter_test.dart';
import 'package:sabera_hud/default_deals.dart';
import 'package:sabera_hud/domain.dart';
import 'package:sabera_hud/jev.dart';
import 'package:sabera_hud/scripts.dart';
import 'package:sabera_hud/session.dart';

/// 台本を、Jev が期待どおりの項目と採点項目を返したものとして流す。
/// [until] を渡すと、その文字を含む行まで流して止める。
Session play(DealType deal, List<ScriptLine> script, {String? until}) {
  final session = Session(deal);
  for (final line in script) {
    session.apply(
      Verdict(
        fromCustomer: line.speaker == customer,
        signals: line.signals,
        fields: line.fields.keys.toList(),
      ),
      line.text,
    );
    if (line.temperature != null) {
      expect(session.temperature, line.temperature, reason: line.text);
    }
    if (until != null && line.text.contains(until)) break;
  }
  return session;
}

/// 客の発言として、採点項目と項目の id を返す判定。
Verdict said({
  List<String> signals = const [],
  List<String> fields = const [],
  List<NextOption> next = const [],
}) => Verdict(fromCustomer: true, signals: signals, fields: fields, next: next);

/// 項目 2 つ、採点項目 3 つの小さな型。
DealType smallDeal() => DealType(
  id: 'small',
  name: '小さな商談',
  opening: '「いらっしゃいませ」',
  fields: [
    FieldDef(id: 'budget', label: '予算', question: '「ご予算は」'),
    FieldDef(id: 'timing', label: '時期'),
  ],
  signals: [
    SignalDef(id: 'question', label: '質問が出た', points: 10, maxCount: 3),
    SignalDef(
      id: 'worry',
      label: '迷った',
      points: -10,
      maxCount: 0,
      advice: '分割払いを伝える',
    ),
    SignalDef(
      id: 'tip',
      label: '急いでいる',
      points: 0,
      maxCount: 1,
      advice: '在庫があると伝える',
    ),
  ],
);

void main() {
  group('台本どおりに採点が動く', () {
    test('3 分版は送り出しかけた時点で 35、最後は 90', () {
      final midway = play(saberaDeal(), threeMinutes, until: 'パンフレット');
      expect(midway.temperature, 35);
      expect(midway.remaining.map((field) => field.id), [
        'vision',
        'timing',
        'intent',
      ]);

      final end = play(saberaDeal(), threeMinutes);
      expect(end.temperature, 90);
      expect(end.remaining, isEmpty);
      expect(end.nextLine, '完了を押す');
    });

    test('1 分版は値段を聞かれた時点で 55、迷いで 45 に下がり、最後は 70', () {
      expect(play(saberaDeal(), oneMinute, until: '92,400').temperature, 55);
      expect(play(saberaDeal(), oneMinute, until: '無料').temperature, 45);

      final end = play(saberaDeal(), oneMinute);
      expect(end.temperature, 70);
      expect(end.remaining, isEmpty);
    });

    test('冷めた客は項目が 1 つ埋まり、採点は 0 で終わる', () {
      final end = play(saberaDeal(), coldCustomer);
      expect(end.temperature, 0);
      expect(end.answers.keys, ['vision']);
    });

    test('コンタクトレンズの型でも、同じ仕組みで 80 まで上がる', () {
      final end = play(contactDeal(), contactFirstTime);
      expect(end.temperature, 80);
      expect(end.remaining, isEmpty);
    });
  });

  group('採点', () {
    test('上限のある採点項目は、上限の回数まで数える', () {
      final session = Session(smallDeal());
      for (var i = 0; i < 5; i++) {
        session.apply(said(signals: ['question']), '');
      }
      expect(session.temperature, 30);
      expect(session.history, hasLength(3));
    });

    test('100 を超えず、0 を下回らない', () {
      final session = Session(smallDeal());
      for (var i = 0; i < 3; i++) {
        session.apply(said(signals: ['worry']), '');
      }
      expect(session.temperature, 0);
    });

    test('直近に点が動いた採点項目を、根拠として持つ', () {
      final session = Session(smallDeal())
        ..apply(said(signals: ['question']), '');
      expect(session.evidence, '+10 質問が出た');

      session.apply(said(signals: ['worry']), '');
      expect(session.evidence, '−10 迷った');
    });

    test('0 点の採点項目は、採点も根拠も動かさず、記録にだけ残る', () {
      final session = Session(smallDeal())
        ..apply(said(signals: ['tip']), '急ぎです');

      expect(session.temperature, 0);
      expect(session.evidence, '');
      expect(session.history.single.quote, '急ぎです');
    });

    test('型にない id は数えない', () {
      final session = Session(smallDeal())
        ..apply(said(signals: ['unknown']), '');
      expect(session.temperature, 0);
    });

    test('売り手の発言では、採点も項目も動かない', () {
      final session = Session(smallDeal())..apply(
        const Verdict(
          fromCustomer: false,
          signals: ['question'],
          fields: ['budget'],
        ),
        'ご予算はいかがですか',
      );

      expect(session.temperature, 0);
      expect(session.remaining, hasLength(2));
      expect(session.started, isTrue);
    });
  });

  group('項目', () {
    test('聞けた項目には客の発言が入り、あとの発言では書き換わらない', () {
      final session = Session(smallDeal());
      expect(session.apply(said(), 'そうですね'), isEmpty);
      expect(session.remaining, hasLength(2));

      final filled = session.apply(said(fields: ['budget']), '10 万円です');
      expect(filled.single.id, 'budget');
      expect(session.answers['budget']!.value, '10 万円です');
      expect(session.answers['budget']!.quote, '10 万円です');

      expect(session.apply(said(fields: ['budget']), '20 万円かな'), isEmpty);
      expect(session.answers['budget']!.value, '10 万円です');
    });

    test('手で消した項目は残りから外れ、あとの判定でも変わらない', () {
      final session = Session(smallDeal())..dismissFirst();
      expect(session.remaining.single.id, 'timing');
      expect(session.answers['budget']!.value, dismissed);

      session.apply(said(fields: ['budget']), '10 万円です');
      expect(session.answers['budget']!.value, dismissed);
    });
  });

  group('次の一言', () {
    test('最初の判定までは、最初の一言を出す', () {
      final session = Session(smallDeal());
      expect(session.nextLine, '「いらっしゃいませ」');

      session.apply(const Verdict(fromCustomer: false), 'いらっしゃいませ');
      expect(session.nextLine, '「ご予算は」');
    });

    test('質問のない項目は、項目の名前で促す', () {
      final session = Session(smallDeal())
        ..apply(said(fields: ['budget']), '10 万円です');
      expect(session.nextLine, '時期を聞く');
    });

    test('Jev が選んだ候補の先頭を出し、売り手の発言では変えない', () {
      final session = Session(smallDeal())..apply(
        said(
          next: const [
            NextOption('advise_worry', '分割払いを伝える', 0.7),
            NextOption('ask_budget', '「ご予算は」', 0.3),
          ],
        ),
        '高いですね',
      );
      expect(session.nextLine, '分割払いを伝える');
      expect(session.nextOptions.map((option) => option.percent), [70, 30]);

      session.apply(const Verdict(fromCustomer: false), '分割もできます');
      expect(session.nextLine, '分割払いを伝える');
    });

    test('聞けた項目の質問は候補から外し、残りで割合を付け直す', () {
      final session = Session(smallDeal())..apply(
        said(
          next: const [
            NextOption('ask_budget', '「ご予算は」', 0.6),
            NextOption('ask_timing', '時期を聞く', 0.3),
            NextOption(doneKey, doneLine, 0.1),
          ],
        ),
        'いいですね',
      );
      expect(session.nextLine, '「ご予算は」');

      session.dismissFirst();
      expect(session.nextLine, '時期を聞く');
      expect(session.nextOptions.map((option) => option.key), [
        'ask_timing',
        doneKey,
      ]);
      expect(session.nextOptions.map((option) => option.percent), [75, 25]);
    });

    test('項目がすべて聞けたら「完了を押す」', () {
      final session = Session(smallDeal())
        ..apply(said(fields: ['budget', 'timing']), '10 万円で、来月です');
      expect(session.nextLine, '完了を押す');
    });
  });

  test('終わりのまとめで、名前と要約が入り、聞けた項目だけ短い値に替わる', () {
    final session =
        Session(smallDeal())
          ..apply(said(fields: ['budget']), '10 万円くらいで考えています')
          ..applySummary(
            const Summary(
              customerName: '佐藤',
              fields: {'予算': '10 万円', '時期': '来月'},
              text: '予算は 10 万円。来月までに欲しい。',
            ),
          );

    expect(session.customerName, '佐藤');
    expect(session.summary, '予算は 10 万円。来月までに欲しい。');
    expect(session.answers['budget']!.value, '10 万円');
    expect(session.answers['budget']!.quote, '10 万円くらいで考えています');
    // 聞けたと判定されていない項目は、まとめに値があっても足さない。
    expect(session.remaining.single.id, 'timing');
  });
}
