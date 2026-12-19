import 'domain.dart';
import 'jev.dart';

/// 聞けた項目の値と、根拠になった発言。
class FieldAnswer {
  const FieldAnswer(this.value, this.quote);

  /// 商談の間は、客の発言そのもの。終わりのまとめで、短い言葉に替わる。
  final String value;

  /// 根拠になった発言。手で消した項目では空。
  final String quote;
}

/// 採点項目を数えた 1 回分。結果の画面に並べる。
class TempEvent {
  const TempEvent(this.signal, this.temperature, this.quote);
  final SignalDef signal;

  /// 数えたあとの採点。
  final int temperature;
  final String quote;
}

/// 1 回の商談の状態。点を足すのも、次の一言を決めるのもここ。
class Session {
  Session(this.deal);

  final DealType deal;

  /// 採点。0 から始まり、0 から 100 の間で動く。
  int temperature = 0;

  /// 客の名前と要約。商談の終わりのまとめで入る。
  String customerName = '';
  String summary = '';

  /// 直近に点が動いた採点項目。スマホに出す。
  String evidence = '';

  /// 直近の客の発言で動いた点。動かなければ 0。眼鏡に出す。
  int moved = 0;

  /// 最初の判定が済んだか。済むまでは最初の一言を出す。
  bool started = false;
  bool completed = false;

  /// 項目の id → 聞けた値。
  final answers = <String, FieldAnswer>{};
  final history = <TempEvent>[];
  final _counts = <String, int>{};

  /// Jev が直近の客の発言から選んだ、次の一言の候補。
  List<NextOption> _next = const [];

  List<FieldDef> get remaining => [
    for (final field in deal.fields)
      if (!answers.containsKey(field.id)) field,
  ];

  /// 次の一言の候補。確からしい順。もう聞けた項目の質問は外す。
  List<NextOption> get nextOptions => openOptions(_next, answers.keys);

  /// 売り手が次に口にする一言。Jev が選んだ候補の先頭。
  /// 候補がまだなければ、最初の一言、残りの先頭の質問の順に選ぶ。
  String get nextLine {
    final options = nextOptions;
    if (options.isNotEmpty) return options.first.line;
    if (!started && deal.opening.isNotEmpty) return deal.opening;
    final rest = remaining;
    return rest.isEmpty ? doneLine : askLine(rest.first);
  }

  /// Jev の判定を 1 回分取り込む。[quote] は判定した発言。新しく聞けた項目を返す。
  /// 売り手の発言では、何も動かさない。次の一言も、客の次の発言までそのまま残す。
  List<FieldDef> apply(Verdict verdict, String quote) {
    started = true;
    if (!verdict.fromCustomer) return const [];

    // 一度聞けた項目は、あとの発言で書き換えない。
    final filled = <FieldDef>[];
    for (final field in deal.fields) {
      if (!verdict.fields.contains(field.id) || answers.containsKey(field.id)) {
        continue;
      }
      answers[field.id] = FieldAnswer(quote, quote);
      filled.add(field);
    }
    final before = temperature;
    for (final signal in deal.signals) {
      if (verdict.signals.contains(signal.id)) _count(signal, quote);
    }
    moved = temperature - before;
    _next = verdict.next;
    return filled;
  }

  /// 商談の終わりのまとめを取り込む。聞けた項目の値を、短い言葉に替える。
  void applySummary(Summary summary) {
    if (summary.customerName.isNotEmpty) customerName = summary.customerName;
    if (summary.text.isNotEmpty) this.summary = summary.text;
    for (final field in deal.fields) {
      final value = summary.fields[field.label]?.trim() ?? '';
      final answer = answers[field.id];
      // 判定は Jev のもの。聞けていない項目と、手で消した項目は足さない。
      if (value.isEmpty || answer == null || answer.quote.isEmpty) continue;
      answers[field.id] = FieldAnswer(value, answer.quote);
    }
  }

  /// 項目を手で消す。眼鏡のタップでは残りの先頭を消す。
  void dismiss(FieldDef field) {
    answers.putIfAbsent(field.id, () => const FieldAnswer(dismissed, ''));
  }

  void dismissFirst() {
    final rest = remaining;
    if (rest.isNotEmpty) dismiss(rest.first);
  }

  /// 上限を超えた採点項目は数えない。採点は 0 から 100 で止める。
  void _count(SignalDef signal, String quote) {
    final count = _counts[signal.id] ?? 0;
    if (signal.maxCount > 0 && count >= signal.maxCount) return;
    _counts[signal.id] = count + 1;
    if (signal.points != 0) {
      temperature = (temperature + signal.points).clamp(0, 100).toInt();
      evidence = '${signedPoints(signal.points)} ${signal.label}';
    }
    history.add(TempEvent(signal, temperature, quote));
  }
}

/// 点を符号付きで書く。+10、−15。
String signedPoints(int points) => points < 0 ? '−${points.abs()}' : '+$points';
