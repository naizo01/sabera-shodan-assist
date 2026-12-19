/// 眼鏡のキャンバス（576 × 360）に出す中身。スマホの画面にも同じものを映す。
library;

import 'dart:convert';
import 'dart:typed_data';

import 'session.dart';

const hudWidth = 576;
const hudHeight = 360;

/// 採点のバーを置く場所。1 行目のすぐ下に、横いっぱいに引く。
const barX = 16;
const barY = 50;
const barWidth = 544;
const barHeight = 8;

/// 1 行に入る文字数の目安。全角 1 文字を 1 と数える。
const _lineUnits = 20.0;

/// 何行かにわたる文字を置くときの、1 行の高さ。
const _lineHeight = 40;

/// キャンバスに置く文字 1 個。id は 0 から 7、文字は UTF-8 で 178 バイトまで。
class HudText {
  const HudText(this.id, this.x, this.y, this.width, this.height, this.text);
  final int id;
  final int x;
  final int y;
  final int width;
  final int height;
  final String text;
}

/// いまの状態から、キャンバスの文字を並べる。1 行目に、商談名、採点、動いた点。
/// その下に、残りの項目、次の一言。動いた点は、直近の客の発言で採点が動いたときだけ、
/// 採点から間を空けて括弧で出す（「採点 45    (+10)」）。
/// 残りの項目は、ひと目で分かれるように、1 つずつ括弧で囲み、間を空けて並べる。
/// 次の一言は、Jev がいちばん確からしいとした候補だけを出す。
/// 点が動いた理由、確からしさの数字、ほかの候補は、文字が増えて迷うので、スマホにだけ出す。
/// 完了のあとは、名前、聞けた数と採点、商談のまとめ。まとめは、届いてから足される。
List<HudText> buildHud(Session session) {
  final name =
      session.customerName.isEmpty
          ? session.deal.name
          : '${session.customerName} 様';
  if (session.completed) {
    final total = session.deal.fields.length;
    final texts = [
      HudText(0, 16, 6, 544, 40, clip(name, _lineUnits)),
      HudText(
        1,
        16,
        52,
        544,
        40,
        '完了  聞けた ${session.answers.length} / $total  採点 ${session.temperature}',
      ),
    ];
    // まとめは 2 文。1 つの文字は 178 バイトまでなので、文ごとに分け、上から詰めて置く。
    var y = 108;
    for (final (index, sentence) in _sentences(session.summary).indexed) {
      final text = clip(sentence, _lineUnits * 3);
      final lines = (_units(text) / _lineUnits).ceil().clamp(1, 3);
      texts.add(HudText(2 + index, 16, y, 544, lines * _lineHeight, text));
      y += lines * _lineHeight + 8;
    }
    return texts;
  }
  final rest = session.remaining;
  final remaining =
      rest.isEmpty
          ? '残り  なし'
          : '残り　${rest.map((field) => '[${field.label}]').join('　')}';
  final options = session.nextOptions;
  final top = options.isEmpty ? session.nextLine : options.first.line;
  final moved = session.moved == 0 ? '' : '(${signedPoints(session.moved)})';
  return [
    HudText(0, 16, 6, 290, 40, clip(name, 10)),
    HudText(1, 316, 6, 120, 40, '採点 ${session.temperature}'),
    HudText(2, 468, 6, 92, 40, moved),
    HudText(3, 16, 66, 544, 36, clip(remaining, _lineUnits)),
    HudText(4, 16, 114, 544, 116, clip('→ $top', _lineUnits * 3)),
  ];
}

/// 文を「。」で分ける。3 文目からあとは、2 文目につなげる。
List<String> _sentences(String text) {
  final all = [
    for (final match in RegExp('[^。]+。?').allMatches(text.trim()))
      match.group(0)!.trim(),
  ];
  if (all.length <= 2) return all;
  return [all.first, all.skip(1).join()];
}

/// 文字の幅。全角は 1、半角は 0.5 と数える。
double _units(String text) =>
    text.runes.fold(0, (sum, rune) => sum + (rune < 0x80 ? 0.5 : 1));

/// 文字を幅 [units] に収める。全角は 1、半角は 0.5 と数え、はみ出す分は「…」にする。
/// 眼鏡が 1 つの文字で受け取れる 178 バイトも超えないようにする。
String clip(String text, double units) {
  final runes = text.runes.toList();
  var used = 0.0;
  var bytes = 0;
  // 「…」（幅 1、3 バイト）を付けても収まる文字数。
  var cut = 0;
  for (var i = 0; i < runes.length; i++) {
    used += runes[i] < 0x80 ? 0.5 : 1;
    bytes += utf8.encode(String.fromCharCode(runes[i])).length;
    if (used > units || bytes > 178) {
      return '${String.fromCharCodes(runes.take(cut))}…';
    }
    if (used <= units - 1 && bytes <= 175) cut = i + 1;
  }
  return text;
}

/// 採点のバーの画素。1 画素 1 バイトで、左上から行ごとに並べる。
/// 塗りと地の 2 色だけにして、圧縮後に小さく収まるようにする。
Uint8List barPixels(int temperature) {
  final filled = barWidth * temperature ~/ 100;
  final pixels = Uint8List(barWidth * barHeight);
  for (var i = 0; i < pixels.length; i++) {
    pixels[i] = i % barWidth < filled ? 255 : 64;
  }
  return pixels;
}
