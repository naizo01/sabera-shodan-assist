import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:sabera_hud/default_deals.dart';
import 'package:sabera_hud/domain.dart';
import 'package:sabera_hud/hud.dart';
import 'package:sabera_hud/jev.dart';
import 'package:sabera_hud/session.dart';

void main() {
  test('始まりは、商談名、採点 0、残りの項目、最初の一言。動いた点は出さない', () {
    final texts = buildHud(Session(saberaDeal())).map((t) => t.text).toList();

    expect(texts, [
      'SABERA 販売',
      '採点 0',
      '',
      '残り　[用途]　[視力]　[時期]　[購入意向]',
      '→ 「よければ、かけてみませんか」',
    ]);
  });

  test('根拠と、いちばん確からしい次の一言を出す。確からしさの数字は出さない', () {
    final session = Session(saberaDeal())..apply(
      const Verdict(
        fromCustomer: true,
        signals: ['own_situation', 'wears_glasses'],
        fields: ['vision'],
        next: [
          NextOption('advise_wears_glasses', '度付きレンズは別に作れる、と伝える', 0.8),
          NextOption('ask_timing', '「いつ頃から使い始めたいですか」', 0.15),
          NextOption('ask_vision', '「普段、眼鏡やコンタクトはお使いですか」', 0.03),
          NextOption(doneKey, doneLine, 0.02),
        ],
      ),
      '普段は眼鏡です。',
    );
    final texts = buildHud(session).map((t) => t.text).toList();

    // ほかの候補は、眼鏡には出さない。
    expect(texts, [
      'SABERA 販売',
      '採点 10',
      '(+10)',
      '残り　[用途]　[時期]　[購入意向]',
      '→ 度付きレンズは別に作れる、と伝える',
    ]);
  });

  test('動いた点は、直近の客の発言で採点が動いたときだけ、括弧で出す', () {
    String moved(Session session) => buildHud(session)[2].text;
    final session = Session(saberaDeal())..apply(
      const Verdict(
        fromCustomer: true,
        signals: ['wearing_impression', 'usage_scene'],
      ),
      '軽いですね。会議で使いたいです。',
    );
    expect(moved(session), '(+25)');

    session.apply(
      const Verdict(fromCustomer: true, signals: ['hesitation']),
      'うーん、結構しますね。',
    );
    expect(moved(session), '(−10)');

    // 売り手の発言では、そのまま残す。
    session.apply(const Verdict(fromCustomer: false), '機能はすべて無料です。');
    expect(moved(session), '(−10)');

    // 客が話しても、採点が動かなければ消す。
    session.apply(const Verdict(fromCustomer: true), 'そうなんですね。');
    expect(moved(session), '');
  });

  test('項目がすべて聞けたら「残り  なし」', () {
    final session = Session(saberaDeal())..apply(
      const Verdict(
        fromCustomer: true,
        fields: ['use', 'vision', 'timing', 'intent'],
      ),
      '',
    );

    expect(buildHud(session)[3].text, '残り  なし');
    expect(buildHud(session)[4].text, '→ 完了を押す');
  });

  test('完了のあとは、名前と結果の 2 行になる', () {
    final session =
        Session(saberaDeal())
          ..apply(const Verdict(fromCustomer: true, fields: ['use']), '翻訳です')
          ..applySummary(const Summary(customerName: '佐藤'))
          ..completed = true;

    expect(buildHud(session).map((t) => t.text), [
      '佐藤 様',
      '完了  聞けた 1 / 4  採点 0',
    ]);
  });

  test('まとめが届いたら、完了の表示の下に、文ごとに分けて足す', () {
    final session =
        Session(saberaDeal())
          ..applySummary(
            const Summary(
              text: '海外の同僚との会議で使いたいと話した。値段に迷ったが、機能が無料と聞いて今日の購入を決めた。',
            ),
          )
          ..completed = true;

    final texts = buildHud(session);
    expect(texts.map((t) => t.text), [
      'SABERA 販売',
      '完了  聞けた 0 / 4  採点 0',
      '海外の同僚との会議で使いたいと話した。',
      '値段に迷ったが、機能が無料と聞いて今日の購入を決めた。',
    ]);
    // 1 文目は 1 行、2 文目は 2 行。重ならないように、上から詰めて置く。
    expect(texts[2].y + texts[2].height, lessThanOrEqualTo(texts[3].y));
    expect(texts[3].height, 80);
  });

  test('長い名前や文でも、キャンバスの制限（8 個、1 個 178 バイト、画面の中）に収まる', () {
    final long = 'とても長い文' * 40;
    final deal = DealType(
      id: 'long',
      name: long,
      opening: long,
      fields: [
        for (var i = 0; i < 12; i++) FieldDef(id: '$i', label: '長い名前の項目 $i'),
      ],
      signals: [SignalDef(id: 's', label: long, advice: long)],
    );
    final sessions = [
      Session(deal),
      Session(deal)
        ..apply(
          Verdict(
            fromCustomer: true,
            signals: const ['s'],
            next: [
              NextOption('advise_s', long, 0.5),
              NextOption('ask_0', long, 0.3),
              NextOption('ask_1', long, 0.2),
            ],
          ),
          '',
        )
        ..applySummary(Summary(customerName: long)),
      Session(deal)..completed = true,
      Session(deal)
        ..applySummary(Summary(text: '$long。$long。$long。'))
        ..completed = true,
      for (final deal in defaultDeals()) Session(deal),
    ];

    for (final session in sessions) {
      final texts = buildHud(session);
      expect(texts.map((t) => t.id).toSet(), hasLength(texts.length));
      for (final text in texts) {
        expect(text.id, inInclusiveRange(0, 7));
        expect(utf8.encode(text.text).length, lessThanOrEqualTo(178));
        expect(text.x + text.width, lessThanOrEqualTo(hudWidth));
        expect(text.y + text.height, lessThanOrEqualTo(hudHeight));
      }
    }
  });

  test('幅に収まらない文字は「…」で切る。半角は半分の幅で数える', () {
    expect(clip('あいうえお', 5), 'あいうえお');
    expect(clip('あいうえおか', 5), 'あいうえ…');
    expect(clip('iPhone です', 5), 'iPhone …');
    expect(clip('', 5), '');
  });

  test('採点のバーは、採点の割合だけ左から塗る', () {
    final pixels = barPixels(50);

    expect(pixels, hasLength(barWidth * barHeight));
    final lastRow = pixels.sublist(barWidth * (barHeight - 1));
    expect(lastRow.where((p) => p == 255), hasLength(272));
    expect(lastRow.where((p) => p == 64), hasLength(272));
    expect(barPixels(0).toSet(), {64});
    expect(barPixels(100).toSet(), {255});
  });
}
