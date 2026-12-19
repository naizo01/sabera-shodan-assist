/// 見本の台本と、1 行ごとに期待する結果。
/// LLM の当たり具合の確認（tool/eval_llm.dart）と、マイクなしの通し実演で使う。
library;

const seller = '1';
const customer = '2';

class ScriptLine {
  const ScriptLine(
    this.speaker,
    this.text, {
    this.signals = const [],
    this.fields = const {},
    this.temperature,
  });

  final String speaker;
  final String text;

  /// この発言に出るはずの採点項目の id。
  final List<String> signals;

  /// この発言で埋まるはずの項目。項目の id → 値に入っているはずの言葉。
  final Map<String, String> fields;

  /// この発言のあとの採点。客の発言にだけ付ける。
  final int? temperature;
}

/// 録画用の 3 分版。送り出しかけた時点で 35、最後は 90。
///
/// 前半は、機能を説明してパンフレットを渡してしまう、売り場でよくある流れ。
/// 後半は、聞き直して眼鏡だとわかり、度付きレンズの納期から「今日決める理由」ができる。
const threeMinutes = [
  ScriptLine(seller, 'こんにちは。この眼鏡、相手の話した言葉がレンズに文字で出るんです。よければ、かけてみませんか。'),
  ScriptLine(
    customer,
    'いいんですか。あ、軽いですね。',
    signals: ['wearing_impression'],
    temperature: 10,
  ),
  ScriptLine(seller, '約 38 グラムです。見た目も普通の眼鏡と変わりません。どんな場面で使ってみたいですか。'),
  ScriptLine(
    customer,
    '職場に海外から来た同僚がいて、会議で英語が飛び交うんです。字幕が出るなら助かります。',
    signals: ['usage_scene'],
    fields: {'use': '翻訳'},
    temperature: 25,
  ),
  ScriptLine(
    seller,
    '会議だと、聞き返しにくいですよね。相手の英語が、日本語になって右目に出ます。表示は周りから見えないので、相手の顔を見たまま読めます。',
  ),
  ScriptLine(
    customer,
    '電池はどのくらいもちますか。',
    signals: ['question'],
    temperature: 35,
  ),
  ScriptLine(
    seller,
    '8 時間から 12 時間ほどもちます。カメラも付いていないので、会議室でも気兼ねなく使えます。こちらがパンフレットです。ぜひご検討ください。',
  ),
  ScriptLine(seller, 'あ、すみません。もう少しだけ。普段、眼鏡やコンタクトはお使いですか。'),
  ScriptLine(
    customer,
    '普段は眼鏡です。',
    signals: ['own_situation', 'wears_glasses'],
    fields: {'vision': '眼鏡'},
    temperature: 45,
  ),
  ScriptLine(seller, 'でしたら、度付きのレンズを別に作れます。税込 22,000 円からです。いつ頃から使い始めたいですか。'),
  ScriptLine(
    customer,
    '来月の末には、使い始めたいです。',
    signals: ['own_situation'],
    fields: {'timing': '来月'},
    temperature: 55,
  ),
  ScriptLine(seller, 'でしたら、レンズは届くまで 14 営業日ほどかかるので、早めのご注文が安心です。今日、決めていかれますか。'),
  ScriptLine(customer, 'ちなみに、おいくらですか。', signals: ['question'], temperature: 65),
  ScriptLine(seller, '本体が税込 92,400 円から、度付きのレンズと合わせて 114,400 円からです。'),
  ScriptLine(customer, 'うーん、結構しますね。', signals: ['hesitation'], temperature: 55),
  ScriptLine(seller, '翻訳も文字起こしも、機能はすべて無料で使えます。'),
  ScriptLine(
    customer,
    '買ったあとに、お金がかかることはないんですか。',
    signals: ['question'],
    temperature: 65,
  ),
  ScriptLine(seller, '機能の利用料はかかりません。'),
  ScriptLine(
    customer,
    'それなら、今日買います。',
    signals: ['decision'],
    fields: {'intent': '今日買う'},
    temperature: 90,
  ),
  ScriptLine(customer, 'それにしても、聞くことに迷いがないですね。', temperature: 90),
  ScriptLine(seller, 'この眼鏡に出ているんです。'),
];

/// 発表用の 1 分版。売り場で SABERA を売る、ひととおりの流れ。採点は 0 から始まり、最後は 70。
///
/// かけてもらう → 使う場面 → 視力（度付きレンズの案内）→ 時期 → 値段の質問（仕様の答え）
/// → 迷い（返す一言）→ 買うと決める、の順で、眼鏡に出る機能がひととおり出る。
const oneMinute = [
  ScriptLine(seller, '相手の言葉が、レンズに文字で出る眼鏡です。かけてみませんか。'),
  ScriptLine(
    customer,
    'あ、軽いですね。海外の同僚との会議で使いたいです。',
    signals: ['wearing_impression', 'usage_scene'],
    fields: {'use': '翻訳'},
    temperature: 25,
  ),
  ScriptLine(seller, '翻訳は 42 言語に対応しています。普段、眼鏡やコンタクトはお使いですか。'),
  ScriptLine(
    customer,
    '普段は眼鏡です。',
    signals: ['own_situation', 'wears_glasses'],
    fields: {'vision': '眼鏡'},
    temperature: 35,
  ),
  ScriptLine(seller, '度付きのレンズも作れます。いつ頃から使い始めたいですか。'),
  ScriptLine(
    customer,
    '来月の末には、使い始めたいです。',
    signals: ['own_situation'],
    fields: {'timing': '来月'},
    temperature: 45,
  ),
  ScriptLine(seller, 'レンズは 14 営業日ほどで届きます。今日、決めていかれますか。'),
  ScriptLine(customer, 'ちなみに、おいくらですか。', signals: ['question'], temperature: 55),
  ScriptLine(seller, '本体は税込 92,400 円からです。'),
  ScriptLine(customer, 'うーん、結構しますね。', signals: ['hesitation'], temperature: 45),
  ScriptLine(seller, '翻訳も文字起こしも、機能はすべて無料で使えます。'),
  ScriptLine(
    customer,
    'それなら、今日買います。',
    signals: ['decision'],
    fields: {'intent': '今日買う'},
    temperature: 70,
  ),
];

/// 体験会で演じる冷めた客。項目は 1 つ埋まるが、採点は 10 を超えない。
const coldCustomer = [
  ScriptLine(seller, 'よければ、かけてみませんか。'),
  ScriptLine(customer, 'いえ、見ているだけです。', signals: ['closing'], temperature: 0),
  ScriptLine(seller, 'どんな場面で使ってみたいですか。'),
  ScriptLine(customer, '特に考えていません。', temperature: 0),
  ScriptLine(seller, '普段、眼鏡やコンタクトはお使いですか。'),
  ScriptLine(
    customer,
    '眼鏡です。',
    signals: ['own_situation', 'wears_glasses'],
    fields: {'vision': '眼鏡'},
    temperature: 10,
  ),
  ScriptLine(seller, '本体は税込で 92,400 円からです。'),
  ScriptLine(customer, '高いですね。', signals: ['hesitation'], temperature: 0),
  ScriptLine(seller, '月 7,150 円のレンタルでも試せます。'),
  ScriptLine(customer, 'また来ます。', signals: ['closing'], temperature: 0),
];

/// コンタクトレンズの型の見本。客が名乗るので、名前が眼鏡に出る。
const contactFirstTime = [
  ScriptLine(seller, 'いらっしゃいませ。今日はどのようなレンズをお探しですか。'),
  ScriptLine(
    customer,
    '佐藤といいます。コンタクトは初めてなんです。',
    signals: ['own_situation'],
    fields: {'experience': '初めて'},
    temperature: 10,
  ),
  ScriptLine(seller, '佐藤様ですね。普段は眼鏡でお過ごしですか。'),
  ScriptLine(
    customer,
    'はい。でも夕方になると目が乾いて、仕事中つらいんです。',
    signals: ['trouble', 'dry_eyes'],
    temperature: 25,
  ),
  ScriptLine(seller, 'でしたら、うるおいが続くシリコーン素材がおすすめです。1 日にどのくらいの時間、着けますか。'),
  ScriptLine(
    customer,
    '平日は毎日、12 時間くらいです。',
    signals: ['own_situation'],
    fields: {'hours': '12'},
    temperature: 35,
  ),
  ScriptLine(seller, '1 日使い捨てと 2 週間交換、どちらがお好みですか。'),
  ScriptLine(
    customer,
    '手入れが面倒なので、ワンデーがいいです。',
    signals: ['own_situation'],
    fields: {'type': 'ワンデー'},
    temperature: 45,
  ),
  ScriptLine(seller, '眼科の処方箋はお持ちですか。'),
  ScriptLine(
    customer,
    '先週もらったものがあります。',
    signals: ['own_situation'],
    fields: {'prescription': 'あり'},
    temperature: 45,
  ),
  ScriptLine(seller, 'ご予算は、月にどのくらいをお考えですか。'),
  ScriptLine(
    customer,
    '月 6,000 円くらいまでなら。ちなみに、定期便だと安くなりますか。',
    signals: ['own_situation', 'question'],
    fields: {'budget': '6,000'},
    temperature: 55,
  ),
  ScriptLine(seller, 'はい、1 箱あたり 10% お安くなります。'),
  ScriptLine(
    customer,
    'それなら、定期便でお願いします。',
    signals: ['decision'],
    temperature: 80,
  ),
];

/// 商談の型の id → その型で流せる台本。
const scripts = {
  'sabera': {'3 分版': threeMinutes, '1 分版': oneMinute, '冷めた客': coldCustomer},
  'contact': {'初めての客': contactFirstTime},
};
