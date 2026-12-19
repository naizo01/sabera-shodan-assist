# 商談アシスト

スマート眼鏡 SABERA をかけた販売員の視界に、**次に言う一言**、**まだ聞けていない項目**、**商談の採点**を出す iOS アプリ。SABERA ハッカソン（2026-12-19）で作った。

<p align="center">
  <img src="screenshots/readme/glasses-flow.gif" width="624" alt="眼鏡の実機に出た、1 分の商談の表示">
</p>
<p align="center">眼鏡の実機の表示を、そのまま撮ったもの（1 分の商談）</p>

## 眼鏡に出るもの

<img src="screenshots/readme/glasses-vision.png" width="520" alt="商談中の眼鏡の表示">

| 場所 | 出るもの |
|---|---|
| 1 行目の左 | 商談の型の名前 |
| 1 行目の中央 | 採点（0〜100）。下のバーも同じ値 |
| 1 行目の右 | 直近の客の発言で動いた点。動いたときだけ出る |
| 2 行目 | まだ聞けていない項目。聞けたものから消える |
| 3 行目 | 次に言う一言。いちばん確からしい候補を 1 つだけ |

売り手は客と話しながら読むので、眼鏡の文字は絞っている。点が動いた理由、ほかの候補、確からしさの数字は、スマホにだけ出す。

操作は眼鏡のつるで行う。タップで聞き取りを始め、長押しで完了する。

## 1 分の商談で、眼鏡はこう変わる

売り場で SABERA を売る 1 分の台本を、相手役の声で流し、眼鏡の実機で撮った。

| 客の発言 | 眼鏡の表示 | 起きたこと |
|---|---|---|
| （始まり） | <img src="screenshots/readme/glasses-start.png" width="400"> | 最初の一言を出す。聞き取る項目は 4 つ |
| 「あ、軽いですね。海外の同僚との会議で使いたいです。」 | <img src="screenshots/readme/glasses-use.png" width="400"> | 「用途」が聞けて、残りから消える。翻訳の仕様を答えるよう出す |
| 「普段は眼鏡です。」 | <img src="screenshots/readme/glasses-vision.png" width="400"> | 「視力」が聞けた。眼鏡の客への返しを出す |
| 「来月の末には、使い始めたいです。」 | <img src="screenshots/readme/glasses-timing.png" width="400"> | 「時期」が聞けた。残る「購入意向」の質問を出す |
| 「ちなみに、おいくらですか。」 | <img src="screenshots/readme/glasses-price.png" width="400"> | 質問には、型に入れておいた仕様で答える |
| 「うーん、結構しますね。」 | <img src="screenshots/readme/glasses-hesitation.png" width="400"> | 迷いで採点が下がる。迷いへの返しを出す |
| 「それなら、今日買います。」 | <img src="screenshots/readme/glasses-decision.png" width="400"> | 項目が 4 つとも聞けた |
| （つるを長押しして完了） | <img src="screenshots/readme/glasses-summary.png" width="400"> | 商談のまとめを出す |

撮った画像はすべて [screenshots/glasses](screenshots/glasses) にある。

## スマホの画面

| 商談の型を選ぶ | 商談中 | 結果 |
|---|---|---|
| <img src="screenshots/01-home.png" width="260"> | <img src="screenshots/02-talk.png" width="260"> | <img src="screenshots/04-result.png" width="260"> |
| 型を選んで始める。眼鏡のタップでも始まる | 眼鏡と同じ内容に加えて、点が動いた理由、ほかの候補とその確からしさ、聞けた項目を出す | 採点、まとめ、聞けた項目の値、採点の動きを残す |

## 商談の型は、アプリの中で作れる

何を聞き、どんな発言で採点を動かし、何を言うかは、商談の型として登録する。SABERA の販売と、コンタクトレンズの販売の 2 つを、はじめから入れてある。

| 聞き取る項目 | 採点の項目 | 次の一言の候補 |
|---|---|---|
| <img src="screenshots/readme/editor-fields.png" width="260"> | <img src="screenshots/readme/editor-signals.png" width="260"> | <img src="screenshots/03-editor.png" width="260"> |
| 客から聞きたいことと、聞くときの一言 | 採点を動かす発言と、足し引きする点、返す一言 | 項目の質問、採点の返す一言、仕様の答えなどの自由な一言。この中から次の一言が選ばれる |

## 仕組み

```mermaid
flowchart LR
  mic["マイク"] --> stt["Soniox<br>文字起こし"]
  stt -- "閉じた発言" --> jev["Jev<br>話者・項目・採点・次の一言"]
  jev --> state["商談の状態"]
  state --> phone["スマホの画面"]
  state --> glasses["SABERA の表示"]
  finish["完了"] --> claude["Claude<br>まとめ"]
  claude --> phone
  claude --> glasses
```

- **文字起こし**: Soniox（`stt-rt-v6`）。
- **商談中の判定**: TypeSafe AI の Jev（`jev-1.16.0`）。発言が 1 つ閉じるたびに、誰の発言か、どの項目が聞けたか、どの採点の項目に当たるか、次の一言はどれかを、1 回の問い合わせで判定する。文章は書かせず、確からしさの数字だけを受け取るので、返事は中央 160 ms ほどで届く。
- **まとめ**: 文章を書くのは、完了のあとのまとめ（Claude Haiku 5.5）の 1 回だけ。
- **眼鏡**: SABERA SDK 1.3.1。文字 5 個と、採点のバーの画像 1 枚を送る。上の眼鏡の画像は、SDK の `captureScreenshot` で撮った。

細かい作りは [judging-design.md](judging-design.md)、企画と確かめたことは [plan.md](plan.md) に書いた。

## 動かし方

Flutter 3.50、iOS のみ。眼鏡の SDK は、サブモジュールの `sabera-sdk-samples` にある Swift Package を使う。

```bash
git clone --recurse-submodules https://github.com/naizo01/sabera-shodan-assist.git
cd sabera-shodan-assist/app
cp keys.example.json keys.json
flutter run --dart-define-from-file=keys.json
```

`keys.json` に、Soniox、Anthropic、Jev の API キーを書く。`keys.json` はリポジトリに入れない。

眼鏡がなくても、商談の画面の右上のボタンから見本の台本を流せば、判定と表示の動きを確かめられる。

見本の台本を本物の Jev に通して、判定が期待どおりかを確かめるには、`app` で次を実行する。

```bash
dart run tool/eval_jev.dart
```

## そのほか

- `demo-voice/index.html`: 相手役の声を流すページ。台本（`app/lib/scripts.dart`）を直したら、`python3 demo-voice/generate.py` で作り直す（`.env` に `GEMINI_API_KEY`）。
- `app/ios/Runner/GlassesBridge.swift` は、公式サンプル `sabera-sdk-samples`（Apache License 2.0）を元にしている。
