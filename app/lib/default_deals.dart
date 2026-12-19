/// 最初から入っている商談の型。使う人は、ここから書き換えたり足したりする。
library;

import 'domain.dart';

List<DealType> defaultDeals() => [saberaDeal(), contactDeal()];

/// plan.md の商談。家電量販店でスマート眼鏡を売る。
DealType saberaDeal() => DealType(
  id: 'sabera',
  name: 'SABERA 販売',
  description: '家電量販店の売り場で、スマート眼鏡「SABERA」を来店した客に勧める。',
  opening: '「よければ、かけてみませんか」',
  terms: ['SABERA', '度付きレンズ', 'コンタクト', '遠近両用', 'レンタル', '営業日'],
  fields: [
    FieldDef(
      id: 'use',
      label: '用途',
      description:
          '客が SABERA を使いたい場面。「翻訳」「文字起こし」「原稿表示」「通知」「ナビ」「AI アシスタント」のどれかで答える。'
          '外国語の会話や会議に字幕を出したいなら「翻訳」。',
      question: '「どんな場面で使ってみたいですか」',
    ),
    FieldDef(
      id: 'vision',
      label: '視力',
      description:
          '客が普段かけているもの。「裸眼」「コンタクト」「眼鏡」「遠近両用の眼鏡」のどれかで答える。'
          '「普段は眼鏡です」「眼鏡です」なら「眼鏡」。',
      question: '「普段、眼鏡やコンタクトはお使いですか」',
    ),
    FieldDef(
      id: 'timing',
      label: '時期',
      description:
          '客がいつから使い始めたいか、いつまでに要るか。客の言葉で短く答える（「来月の末」「すぐ」「決めていない」）。'
          '度付きレンズは届くまで約 14 営業日かかるので、間に合うかを確かめるために聞く。',
      question: '「いつ頃から使い始めたいですか」',
    ),
    FieldDef(
      id: 'intent',
      label: '購入意向',
      description:
          '今日どうするか。「今日買う」「レンタルで試す」「持ち帰って考える」「買わない」のどれかで答える。'
          '客がはっきり言ったときだけ埋める。「見ているだけです」「また来ます」は立ち去りの言葉なので、埋めない。',
      question: '「今日、決めていかれますか」',
    ),
  ],
  signals: [
    SignalDef(
      id: 'wearing_impression',
      label: 'かけ心地をほめた',
      description: 'かけてみた眼鏡の重さ、かけ心地、見た目を、前向きに言う（「あ、軽いですね」「かけやすいですね」）',
      points: 10,
      maxCount: 1,
    ),
    SignalDef(
      id: 'usage_scene',
      label: '使う場面を話した',
      description:
          '自分が使う場面や、そこで機能が役に立ちそうだという期待を話す（「会議で英語が飛び交うんです。字幕が出るなら助かります」）',
      points: 15,
      maxCount: 1,
    ),
    SignalDef(
      id: 'own_situation',
      label: '自分の状況を答えた',
      description:
          '売り手に聞かれた視力や使い始めたい時期などのことに、自分の状況で答える（「普段は眼鏡です」「来月の末には、使い始めたいです」）。'
          '使う場面の話や、買うかどうかの答えは、こちらには入れない。',
      points: 10,
      maxCount: 2,
    ),
    SignalDef(
      id: 'question',
      label: '質問が出た',
      description: '客から商品のことを質問する（「電池はどのくらいもちますか」「おいくらですか」）',
      points: 10,
      maxCount: 3,
    ),
    SignalDef(
      id: 'decision',
      label: '買うと決めた',
      description: '買う、または試すと決める（「今日買います」）',
      points: 25,
      maxCount: 1,
    ),
    SignalDef(
      id: 'hesitation',
      label: '迷いを口にした',
      description:
          '客が、買うことへの迷いや不安を口にする。値段が高い、使いこなせるか心配、など（「結構しますね」「高いですね」）。'
          '質問して確かめているだけの発言（「あとでお金はかかりますか」）は、こちらには入れない。',
      points: -10,
      maxCount: 0,
      advice: '機能はすべて無料、と伝える',
    ),
    SignalDef(
      id: 'closing',
      label: '話を閉じかけた',
      description:
          '客が、買わずに話を終えて立ち去ろうとする（「また来ます」「見ているだけです」「今日はやめておきます」）。'
          '値段が高いという感想や、迷いを口にしただけの発言（「結構しますね」「高いですね」）は、こちらには入れない。',
      points: -15,
      maxCount: 0,
      advice: '月 7,150 円のレンタルで試せる、と伝える',
    ),
    SignalDef(
      id: 'wears_glasses',
      label: '眼鏡をかけている',
      description:
          '客が、普段は眼鏡（遠近両用を含む）をかけていると答える（「普段は眼鏡です」「眼鏡です」）。'
          '「自分の状況を答えた」にも当てはまるので、両方入れる。',
      points: 0,
      maxCount: 1,
      advice: '度付きレンズは別に作れる、と伝える',
    ),
  ],
  lines: [
    // 仕様を聞かれたときの答え。数字は、公式サイトで確かめたものだけ（plan.md の「参考にした情報」）。
    LineDef(
      id: 'spec_battery',
      line: '電池は 8〜12 時間もつ、と答える',
      when: '客が、電池のもちや充電のことを聞いたとき',
    ),
    LineDef(
      id: 'spec_price',
      line: '本体は税込 92,400 円から、と答える',
      when: '客が、値段を聞いたとき',
    ),
    LineDef(
      id: 'spec_cost',
      line: '買ったあとの費用はかからない。機能はすべて無料、と答える',
      when: '客が、買ったあとにお金がかかるか、月額や追加の料金があるかを聞いたとき',
    ),
    LineDef(id: 'spec_weight', line: '重さは約 38 グラム、と答える', when: '客が、重さを聞いたとき'),
    LineDef(
      id: 'spec_phone',
      line: 'iPhone でも Android でも使える、と答える',
      when: '客が、自分のスマホで使えるか、対応する機種を聞いたとき',
    ),
    LineDef(
      id: 'spec_language',
      line: '翻訳は 42 言語、と答える',
      when: '客が、翻訳できる言語を聞いたとき',
    ),
    LineDef(
      id: 'spec_camera',
      line: 'カメラは付いていない、と答える',
      when: '客が、カメラや撮影のこと、周りの人にどう見られるかを聞いたとき',
    ),
    LineDef(
      id: 'spec_lens',
      line: '度付きレンズは約 14 営業日で届く、と答える',
      when: '客が、度付きレンズがいつ届くかを聞いたとき',
    ),
    LineDef(
      id: 'answer',
      line: '聞かれたことに、まず答える',
      when: '客が、商品のことを「〜ですか」とはっきり質問し、ほかの候補に答えがないとき。感想や希望を話しただけのときは選ばない',
    ),
    LineDef(
      id: 'feel',
      line: '「かけ心地はいかがですか」',
      when: '客が眼鏡をかけたばかりで、まだ感想を言っていないとき',
    ),
    LineDef(
      id: 'concern',
      line: '「気になっている点はありますか」',
      when: '客の返事が短いとき、黙ったとき、迷っているように見えるとき',
    ),
    LineDef(
      id: 'compare',
      line: '「ほかに比べている商品はありますか」',
      when: '客が、ほかの商品や他社の話をしたとき',
    ),
  ],
);

/// 型を増やせることを見せるための見本。値段や割引は仮の内容。
DealType contactDeal() => DealType(
  id: 'contact',
  name: 'コンタクトレンズの販売',
  description: '眼鏡店の店頭で、コンタクトレンズを初めて買う客や、買い替えの客の相談に乗る。',
  opening: '「今日はどのようなレンズをお探しですか」',
  terms: ['ワンデー', '2 ウィーク', '乱視用', '遠近両用', '処方箋', '定期便', 'シリコーン'],
  fields: [
    FieldDef(
      id: 'experience',
      label: '使用歴',
      description: 'コンタクトレンズを使ったことがあるか。「初めて」「使っている」「以前使っていた」のどれかで答える。',
      question: '「コンタクトは、これまでお使いでしたか」',
    ),
    FieldDef(
      id: 'hours',
      label: '着ける時間',
      description: '1 日に何時間くらい着けるか、週に何日使うか。客の言葉で短く（「毎日 12 時間」「週末だけ」）。',
      question: '「1 日にどのくらいの時間、着けますか」',
    ),
    FieldDef(
      id: 'type',
      label: '希望の種類',
      description: '客が希望するレンズの種類。「ワンデー」「2 ウィーク」「乱視用」「遠近両用」など、短い言葉で答える。',
      question: '「1 日使い捨てと 2 週間交換、どちらがお好みですか」',
    ),
    FieldDef(
      id: 'prescription',
      label: '処方箋',
      description: '眼科の処方箋を持っているか。「あり」「なし」「期限切れ」のどれかで答える。',
      question: '「眼科の処方箋はお持ちですか」',
    ),
    FieldDef(
      id: 'budget',
      label: '予算',
      description: '1 か月あたりに出せる金額。客が言った金額を短く（「月 6,000 円まで」）。',
      question: '「ご予算は、月にどのくらいをお考えですか」',
    ),
  ],
  signals: [
    SignalDef(
      id: 'trouble',
      label: '困りごとを話した',
      description: '目の乾き、疲れ、見えにくさなど、いま困っていることを自分から話す（「夕方になると目が乾くんです」）',
      points: 15,
      maxCount: 2,
    ),
    SignalDef(
      id: 'own_situation',
      label: '自分の状況を答えた',
      description:
          '売り手に聞かれた使用歴、着ける時間、希望の種類、処方箋、予算などに、自分の状況や希望で答える'
          '（「初めてです」「毎日 12 時間くらいです」「ワンデーがいいです」）。'
          '困りごとの話や、買うかどうかの答えは、こちらには入れない。',
      points: 10,
      maxCount: 3,
    ),
    SignalDef(
      id: 'question',
      label: '質問が出た',
      description: '客から商品や買い方のことを質問する（「定期便だと安くなりますか」）',
      points: 10,
      maxCount: 3,
    ),
    SignalDef(
      id: 'decision',
      label: '買うと決めた',
      description: '買う、または申し込むと決める（「それでお願いします」）',
      points: 25,
      maxCount: 1,
    ),
    SignalDef(
      id: 'price_worry',
      label: '値段を気にした',
      description: '値段が高い、続けられるか心配だ、と口にする（「毎月だと高いですね」）',
      points: -10,
      maxCount: 0,
      advice: '定期便なら 1 箱あたり 10% 安い、と伝える',
    ),
    SignalDef(
      id: 'closing',
      label: '話を閉じかけた',
      description: '話を閉じて立ち去ろうとする（「また来ます」「少し考えます」）',
      points: -15,
      maxCount: 0,
      advice: '無料のお試しレンズを渡せる、と伝える',
    ),
    SignalDef(
      id: 'dry_eyes',
      label: '目の乾きがある',
      description:
          '目が乾く、ゴロゴロする、と話す（「夕方になると目が乾くんです」）。「困りごとを話した」にも当てはまるので、両方入れる。',
      points: 0,
      maxCount: 1,
      advice: 'うるおいが続くシリコーン素材を勧める',
    ),
  ],
  lines: [
    LineDef(
      id: 'spec_subscription',
      line: '定期便なら 1 箱あたり 10% 安い、と答える',
      when: '客が、定期便や割引のことを聞いたとき',
    ),
    LineDef(
      id: 'answer',
      line: '聞かれたことに、まず答える',
      when: '客が、商品のことを「〜ですか」とはっきり質問し、ほかの候補に答えがないとき。感想や希望を話しただけのときは選ばない',
    ),
    LineDef(
      id: 'trouble',
      line: '「いまの眼鏡で、困る場面はありますか」',
      when: '客が、まだ困りごとを話していないとき',
    ),
    LineDef(
      id: 'scene',
      line: '「お仕事や運動のときも、着けたいですか」',
      when: '客が着ける時間や使う場面を話したとき。使い方を聞いて、話を深める',
    ),
    LineDef(
      id: 'concern',
      line: '「気になっている点はありますか」',
      when: '客の返事が短いとき、黙ったとき、迷っているように見えるとき',
    ),
    LineDef(
      id: 'current',
      line: '「いまお使いのレンズに、不満はありますか」',
      when: '客が、コンタクトレンズをいま使っている、または以前使っていた、と答えたとき',
    ),
  ],
);
