/// 商談の型と、その中身（聞き取る項目、採点の項目）。使う人が自由に増減できる。
library;

/// 手で消した項目の値。
const dismissed = '確認済み';

/// 文字起こしの 1 発言。話者は Soniox が付けた番号で、どちらが売り手かは決まっていない。
class Utterance {
  const Utterance(this.speaker, this.text);
  final String speaker;
  final String text;
}

/// 聞き取る項目。
class FieldDef {
  FieldDef({
    required this.id,
    required this.label,
    this.description = '',
    this.question = '',
  });

  factory FieldDef.fromJson(Map<String, dynamic> json) => FieldDef(
    id: json['id'] as String,
    label: json['label'] as String,
    description: json['description'] as String? ?? '',
    question: json['question'] as String? ?? '',
  );

  final String id;

  /// 画面に出す名前。
  String label;

  /// この項目が何か。Jev にそのまま渡し、客が答えたかを判定させる。
  String description;

  /// 聞くときの一言。次の一言の候補に入り、Jev が選ぶ。
  String question;

  Map<String, dynamic> toJson() => {
    'id': id,
    'label': label,
    'description': description,
    'question': question,
  };
}

/// 採点の項目。客の発言に当てはまったら、アプリが点を足す。
class SignalDef {
  SignalDef({
    required this.id,
    required this.label,
    this.description = '',
    this.points = 10,
    this.maxCount = 1,
    this.advice = '',
  });

  factory SignalDef.fromJson(Map<String, dynamic> json) => SignalDef(
    id: json['id'] as String,
    label: json['label'] as String,
    description: json['description'] as String? ?? '',
    points: json['points'] as int? ?? 0,
    maxCount: json['maxCount'] as int? ?? 0,
    advice: json['advice'] as String? ?? '',
  );

  final String id;

  /// 採点の下に根拠として出す名前。
  String label;

  /// どんな発言で数えるか。Jev にそのまま渡す。
  String description;

  /// 足す点。0 なら点は動かさない。
  int points;

  /// 数える回数の上限。0 は上限なし。
  int maxCount;

  /// 売り手への案内。次の一言の候補に入り、Jev が選ぶ。空なら候補にしない。
  String advice;

  Map<String, dynamic> toJson() => {
    'id': id,
    'label': label,
    'description': description,
    'points': points,
    'maxCount': maxCount,
    'advice': advice,
  };
}

/// 次の一言の候補。項目の質問や採点項目の「返す一言」のほかに、売り手が用意しておく一言。
/// Jev は、候補の中から、いま口にすると効く一言を選ぶ。
class LineDef {
  LineDef({required this.id, required this.line, this.when = ''});

  factory LineDef.fromJson(Map<String, dynamic> json) => LineDef(
    id: json['id'] as String,
    line: json['line'] as String? ?? '',
    when: json['when'] as String? ?? '',
  );

  final String id;

  /// 売り手が口にする一言。
  String line;

  /// どんなときに言うか。Jev にそのまま渡す。
  String when;

  Map<String, dynamic> toJson() => {'id': id, 'line': line, 'when': when};
}

/// 商談の型。何を売る場面か、何を聞き取り、何を採点し、次に何を言うか。
class DealType {
  DealType({
    required this.id,
    required this.name,
    this.description = '',
    this.opening = '',
    List<String>? terms,
    List<FieldDef>? fields,
    List<SignalDef>? signals,
    List<LineDef>? lines,
  }) : terms = terms ?? [],
       fields = fields ?? [],
       signals = signals ?? [],
       lines = lines ?? [];

  factory DealType.fromJson(Map<String, dynamic> json) => DealType(
    id: json['id'] as String,
    name: json['name'] as String,
    description: json['description'] as String? ?? '',
    opening: json['opening'] as String? ?? '',
    terms: (json['terms'] as List? ?? const []).cast<String>().toList(),
    fields: [
      for (final field in json['fields'] as List? ?? const [])
        FieldDef.fromJson(field as Map<String, dynamic>),
    ],
    signals: [
      for (final signal in json['signals'] as List? ?? const [])
        SignalDef.fromJson(signal as Map<String, dynamic>),
    ],
    // 前に保存した型には、この欄がない。
    lines: [
      for (final line in json['lines'] as List? ?? const [])
        LineDef.fromJson(line as Map<String, dynamic>),
    ],
  );

  final String id;
  String name;

  /// どんな商談か。Jev と文字起こしにそのまま渡す。
  String description;

  /// 最初の一言。最初の発言が届くまで眼鏡に出す。
  String opening;

  /// 聞き取りにくい言葉。文字起こしに先に教える。
  List<String> terms;
  List<FieldDef> fields;
  List<SignalDef> signals;

  /// 項目にも採点項目にもひも付かない、次の一言の候補。
  List<LineDef> lines;

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'description': description,
    'opening': opening,
    'terms': terms,
    'fields': [for (final field in fields) field.toJson()],
    'signals': [for (final signal in signals) signal.toJson()],
    'lines': [for (final line in lines) line.toJson()],
  };
}

/// 商談の終わりに LLM が書くまとめ。
class Summary {
  const Summary({
    this.customerName = '',
    this.fields = const {},
    this.text = '',
  });

  /// 客が名乗った名前。分からなければ空。
  final String customerName;

  /// 項目の名前 → 客の答えを短くした言葉。分からない項目は空。
  final Map<String, String> fields;

  /// 商談の要約。
  final String text;
}

/// 新しく足す型や項目の id。
String newId() => DateTime.now().microsecondsSinceEpoch.toRadixString(36);
