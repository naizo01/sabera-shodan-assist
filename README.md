# 商談アシスト

スマート眼鏡 SABERA をかけた販売員の視界に、次に言う一言、まだ聞けていない項目、商談の採点を出す iOS アプリ。SABERA ハッカソン（2026-12-19）で作った。

![眼鏡の実機の表示](screenshots/05-glasses.png)

## できること

- 商談の型（聞き取る項目、採点の項目、次の一言の候補）を、アプリの中で登録して書き換えられる。
- 会話を文字起こしし、発言が 1 つ閉じるたびに、誰の発言か、どの項目を聞けたか、採点、次の一言を判定する。
- 次の一言は、候補の中から確からしさ（パーセント）を付けて選ぶ。眼鏡には第一候補の一言だけ、スマホにはほかの候補とパーセントも出す。
- 仕様を聞かれたときの答えや、迷いへの返しも、候補として出す。
- 眼鏡のつるのタップで始め、長押しで完了する。完了のあと、商談のまとめを書く。

| 一覧 | 商談中 | 型の編集 | 結果 |
|---|---|---|---|
| ![一覧](screenshots/01-home.png) | ![商談中](screenshots/02-talk.png) | ![型の編集](screenshots/03-editor.png) | ![結果](screenshots/04-result.png) |

## 作り

```
マイク ─→ Soniox（文字起こし）─→ 閉じた発言 ─→ Jev（判定）─→ 商談の状態 ─→ スマホの画面
                                                                  └─→ 眼鏡（文字 5 個 + バー）
完了 ─→ Claude（まとめ）─→ 結果の画面
```

- 文字起こしは Soniox（`stt-rt-v6`）。
- 商談中の判定は TypeSafe AI の Jev（`jev-1.16.0`）。文章は書かせず、確からしさの数字だけを受け取る。返事は中央 160 ms ほど。
- 文章を書くのは、完了のあとのまとめ（Claude Haiku 5.5）の 1 回だけ。
- 細かい作りは [judging-design.md](judging-design.md)、企画と確かめたことは [plan.md](plan.md)。

## 動かし方

Flutter 3.50、iOS のみ。眼鏡の SDK は、サブモジュールの `sabera-sdk-samples` にある Swift Package を使う。

```bash
git clone --recurse-submodules https://github.com/naizo01/sabera-shodan-assist.git
cd sabera-shodan-assist/app
cp keys.example.json keys.json
flutter run --dart-define-from-file=keys.json
```

`keys.json` に、Soniox、Anthropic、Jev の API キーを書く。`keys.json` はリポジトリに入れない。

見本の台本を本物の Jev に通して確かめるには、`app` で次を実行する。

```bash
dart run tool/eval_jev.dart
```

## そのほか

- `demo-voice/index.html`: 相手役の声を流すページ。台本（`app/lib/scripts.dart`）を直したら、`python3 demo-voice/generate.py` で作り直す（`.env` に `GEMINI_API_KEY`）。
- `app/ios/Runner/GlassesBridge.swift` は、公式サンプル `sabera-sdk-samples`（Apache License 2.0）を元にしている。
