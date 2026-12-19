import 'package:material_ui/material_ui.dart';

import 'deal_store.dart';
import 'domain.dart';
import 'jev.dart';
import 'session.dart';
import 'theme.dart';

/// 商談の型を書き換える画面。聞き取る項目、採点の項目、次の一言の候補を、足す、消す、書き換える。
/// どれも、商談の間に Jev が判定する中身になる。
/// 書き換えるたびに保存する。
class DealEditorScreen extends StatefulWidget {
  const DealEditorScreen({super.key, required this.deal, required this.store});

  final DealType deal;
  final DealStore store;

  @override
  State<DealEditorScreen> createState() => _DealEditorScreenState();
}

class _DealEditorScreenState extends State<DealEditorScreen> {
  DealType get _deal => widget.deal;

  late final _name = TextEditingController(text: _deal.name);
  late final _description = TextEditingController(text: _deal.description);
  late final _opening = TextEditingController(text: _deal.opening);
  late final _terms = TextEditingController(text: _deal.terms.join('、'));

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    _opening.dispose();
    _terms.dispose();
    super.dispose();
  }

  void _changed(VoidCallback change) {
    setState(change);
    widget.store.save();
  }

  Future<void> _editField(FieldDef? existing) async {
    final field = existing ?? FieldDef(id: newId(), label: '');
    final result = await showModalBottomSheet<_SheetResult>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _FieldSheet(field: field, isNew: existing == null),
    );
    if (result == null) return;
    _changed(() {
      if (result == _SheetResult.delete) {
        _deal.fields.remove(field);
      } else if (existing == null) {
        _deal.fields.add(field);
      }
    });
  }

  Future<void> _editSignal(SignalDef? existing) async {
    final signal = existing ?? SignalDef(id: newId(), label: '');
    final result = await showModalBottomSheet<_SheetResult>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _SignalSheet(signal: signal, isNew: existing == null),
    );
    if (result == null) return;
    _changed(() {
      if (result == _SheetResult.delete) {
        _deal.signals.remove(signal);
      } else if (existing == null) {
        _deal.signals.add(signal);
      }
    });
  }

  Future<void> _editLine(LineDef? existing) async {
    final line = existing ?? LineDef(id: newId(), line: '');
    final result = await showModalBottomSheet<_SheetResult>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _LineSheet(line: line, isNew: existing == null),
    );
    if (result == null) return;
    _changed(() {
      if (result == _SheetResult.delete) {
        _deal.lines.remove(line);
      } else if (existing == null) {
        _deal.lines.add(line);
      }
    });
  }

  Future<void> _confirmDelete() async {
    final navigator = Navigator.of(context);
    final yes = await showDialog<bool>(
      context: context,
      builder:
          (context) => AlertDialog(
            title: const Text('この型を消しますか'),
            content: Text('「${_deal.name}」を消します。元には戻せません。'),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text('やめる'),
              ),
              TextButton(
                onPressed: () => Navigator.of(context).pop(true),
                child: const Text('消す', style: TextStyle(color: warn)),
              ),
            ],
          ),
    );
    if (yes != true) return;
    widget.store.remove(_deal);
    navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('商談の型'),
        actions: [
          IconButton(
            onPressed: _confirmDelete,
            tooltip: 'この型を消す',
            icon: const Icon(Icons.delete_outline, color: inkSoft),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
        children: [
          _Labeled(
            '商談名',
            TextField(
              controller: _name,
              onChanged: (value) => _changed(() => _deal.name = value),
            ),
          ),
          _Labeled(
            'どんな商談か',
            TextField(
              controller: _description,
              minLines: 2,
              maxLines: 4,
              decoration: const InputDecoration(
                hintText: '売る場所、相手、売るもの。AI はこの説明を読んで判定します',
              ),
              onChanged: (value) => _changed(() => _deal.description = value),
            ),
          ),
          _Labeled(
            '最初の一言',
            TextField(
              controller: _opening,
              decoration: const InputDecoration(hintText: '「よければ、かけてみませんか」'),
              onChanged: (value) => _changed(() => _deal.opening = value),
            ),
          ),
          _Labeled(
            '聞き取りにくい言葉',
            TextField(
              controller: _terms,
              minLines: 1,
              maxLines: 3,
              decoration: const InputDecoration(hintText: '商品名や専門用語を「、」で区切って'),
              onChanged:
                  (value) => _changed(() {
                    _deal.terms = [
                      for (final term in value.split(RegExp('[、,]')))
                        if (term.trim().isNotEmpty) term.trim(),
                    ];
                  }),
            ),
          ),
          const SizedBox(height: 12),
          _SectionHeader(
            title: '聞き取る項目',
            note: '客が答えたかを、会話から AI が判定します。まだ聞けていない項目の質問は、次の一言の候補になります。',
            onAdd: () => _editField(null),
          ),
          ReorderableListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            buildDefaultDragHandles: false,
            itemCount: _deal.fields.length,
            onReorderItem:
                (from, to) => _changed(() {
                  _deal.fields.insert(to, _deal.fields.removeAt(from));
                }),
            proxyDecorator:
                (child, _, _) =>
                    Material(color: Colors.transparent, child: child),
            itemBuilder: (context, index) {
              final field = _deal.fields[index];
              return Padding(
                key: ValueKey(field.id),
                padding: const EdgeInsets.only(bottom: 8),
                child: _Row(
                  title: field.label,
                  subtitle:
                      field.question.isEmpty
                          ? field.description
                          : field.question,
                  onTap: () => _editField(field),
                  trailing: ReorderableDragStartListener(
                    index: index,
                    child: const Padding(
                      padding: EdgeInsets.all(8),
                      child: Icon(Icons.drag_handle, color: inkFaint),
                    ),
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 20),
          _SectionHeader(
            title: '採点の項目',
            note: '客の発言に当てはまると、採点が動きます。返す一言を書いておくと、次の一言の候補になります。',
            onAdd: () => _editSignal(null),
          ),
          for (final signal in _deal.signals)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _Row(
                leading: PointsBadge(signal.points),
                title: signal.label,
                subtitle:
                    signal.advice.isEmpty
                        ? signal.description
                        : '返す一言: ${signal.advice}',
                onTap: () => _editSignal(signal),
                trailing: _chevron,
              ),
            ),
          const SizedBox(height: 20),
          _SectionHeader(
            title: '次の一言の候補',
            note:
                'Jev がこの中から、いま口にすると効く一言を、確からしさを付けて選びます。'
                '項目の質問と、採点の項目の「返す一言」も、ここに並びます。',
            onAdd: () => _editLine(null),
          ),
          for (final field in _deal.fields)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _Row(
                leading: const _Tag('項目'),
                title: askLine(field),
                subtitle: '「${field.label}」がまだ聞けていないとき',
                subtitleLines: 2,
                onTap: () => _editField(field),
                trailing: _chevron,
              ),
            ),
          for (final signal in _deal.signals)
            if (signal.advice.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _Row(
                  leading: const _Tag('採点'),
                  title: signal.advice,
                  subtitle: '客の発言が「${signal.label}」に当てはまったとき',
                  subtitleLines: 2,
                  onTap: () => _editSignal(signal),
                  trailing: _chevron,
                ),
              ),
          for (final line in _deal.lines)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _Row(
                leading: const _Tag('自由', strong: true),
                title: line.line,
                subtitle: line.when,
                subtitleLines: 2,
                onTap: () => _editLine(line),
                trailing: _chevron,
              ),
            ),
        ],
      ),
    );
  }
}

const _chevron = Padding(
  padding: EdgeInsets.all(8),
  child: Icon(Icons.chevron_right, color: inkFaint),
);

/// 候補がどこから来たかを示す札。自由に足した候補は、色を変える。
class _Tag extends StatelessWidget {
  const _Tag(this.label, {this.strong = false});

  final String label;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 46,
      height: 30,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: strong ? accentWash : chip,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: strong ? accent : inkSoft,
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

enum _SheetResult { save, delete }

/// 点の大きさと向きを示す札。0 点は、採点を動かさない項目。
class PointsBadge extends StatelessWidget {
  const PointsBadge(this.points, {super.key});

  final int points;

  @override
  Widget build(BuildContext context) {
    final color = points > 0 ? accent : (points < 0 ? warn : inkSoft);
    return Container(
      width: 46,
      height: 30,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: points > 0 ? accentWash : (points < 0 ? warnWash : chip),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        points == 0 ? '±0' : signedPoints(points),
        style: TextStyle(
          color: color,
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _Labeled extends StatelessWidget {
  const _Labeled(this.label, this.child);

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [Caption(label), const SizedBox(height: 8), child],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.title,
    required this.note,
    required this.onAdd,
  });

  final String title;
  final String note;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w400,
                    letterSpacing: -0.3,
                  ),
                ),
              ),
              TextButton.icon(
                onPressed: onAdd,
                icon: const Icon(Icons.add, size: 18),
                label: const Text('足す'),
              ),
            ],
          ),
          Text(
            note,
            style: const TextStyle(color: inkSoft, fontSize: 13, height: 1.5),
          ),
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.title,
    required this.subtitle,
    required this.onTap,
    required this.trailing,
    this.leading,
    this.subtitleLines = 1,
  });

  final Widget? leading;
  final String title;
  final String subtitle;

  /// 下の文を何行まで出すか。
  final int subtitleLines;
  final VoidCallback onTap;
  final Widget trailing;

  @override
  Widget build(BuildContext context) {
    final leading = this.leading;
    return Panel(
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(16, 12, 6, 12),
      child: Row(
        children: [
          if (leading != null) ...[leading, const SizedBox(width: 12)],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title.isEmpty ? '名前なし' : title,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (subtitle.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      subtitle,
                      maxLines: subtitleLines,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: inkSoft,
                        fontSize: 13,
                        height: 1.4,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          trailing,
        ],
      ),
    );
  }
}

/// 下から出る入力欄の枠。キーボードが出ても、入力欄が隠れないようにする。
class _Sheet extends StatelessWidget {
  const _Sheet({
    required this.title,
    required this.children,
    required this.onSave,
    required this.onDelete,
    this.deleteLabel = 'この項目を消す',
  });

  final String title;
  final List<Widget> children;
  final VoidCallback onSave;
  final String deleteLabel;

  /// null なら「消す」は出さない。
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final onDelete = this.onDelete;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              title,
              style: const TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w400,
                letterSpacing: -0.3,
              ),
            ),
            const SizedBox(height: 16),
            ...children,
            const SizedBox(height: 4),
            PillButton(label: '保存', onPressed: onSave),
            if (onDelete != null)
              TextButton(
                onPressed: onDelete,
                child: Text(deleteLabel, style: const TextStyle(color: warn)),
              ),
          ],
        ),
      ),
    );
  }
}

class _FieldSheet extends StatefulWidget {
  const _FieldSheet({required this.field, required this.isNew});

  final FieldDef field;
  final bool isNew;

  @override
  State<_FieldSheet> createState() => _FieldSheetState();
}

class _FieldSheetState extends State<_FieldSheet> {
  late final _label = TextEditingController(text: widget.field.label);
  late final _description = TextEditingController(
    text: widget.field.description,
  );
  late final _question = TextEditingController(text: widget.field.question);

  @override
  void dispose() {
    _label.dispose();
    _description.dispose();
    _question.dispose();
    super.dispose();
  }

  void _save() {
    if (_label.text.trim().isEmpty) return;
    widget.field
      ..label = _label.text.trim()
      ..description = _description.text.trim()
      ..question = _question.text.trim();
    Navigator.of(context).pop(_SheetResult.save);
  }

  @override
  Widget build(BuildContext context) {
    return _Sheet(
      title: widget.isNew ? '聞き取る項目を足す' : '聞き取る項目',
      onSave: _save,
      onDelete:
          widget.isNew
              ? null
              : () => Navigator.of(context).pop(_SheetResult.delete),
      children: [
        _Labeled(
          '項目の名前',
          TextField(
            controller: _label,
            autofocus: widget.isNew,
            decoration: const InputDecoration(hintText: '予算'),
          ),
        ),
        _Labeled(
          'この項目は何か',
          TextField(
            controller: _description,
            minLines: 2,
            maxLines: 5,
            decoration: const InputDecoration(
              hintText: '客が出せる金額。言った金額をそのまま短く（「月 5,000 円まで」）',
            ),
          ),
        ),
        _Labeled(
          '聞くときの一言（次の一言の候補）',
          TextField(
            controller: _question,
            decoration: const InputDecoration(hintText: '「ご予算はどのくらいですか」'),
          ),
        ),
      ],
    );
  }
}

class _LineSheet extends StatefulWidget {
  const _LineSheet({required this.line, required this.isNew});

  final LineDef line;
  final bool isNew;

  @override
  State<_LineSheet> createState() => _LineSheetState();
}

class _LineSheetState extends State<_LineSheet> {
  late final _line = TextEditingController(text: widget.line.line);
  late final _when = TextEditingController(text: widget.line.when);

  @override
  void dispose() {
    _line.dispose();
    _when.dispose();
    super.dispose();
  }

  void _save() {
    if (_line.text.trim().isEmpty) return;
    widget.line
      ..line = _line.text.trim()
      ..when = _when.text.trim();
    Navigator.of(context).pop(_SheetResult.save);
  }

  @override
  Widget build(BuildContext context) {
    return _Sheet(
      title: widget.isNew ? '次の一言の候補を足す' : '次の一言の候補',
      onSave: _save,
      onDelete:
          widget.isNew
              ? null
              : () => Navigator.of(context).pop(_SheetResult.delete),
      deleteLabel: 'この候補を消す',
      children: [
        _Labeled(
          '口にする一言',
          TextField(
            controller: _line,
            autofocus: widget.isNew,
            decoration: const InputDecoration(hintText: '「気になっている点はありますか」'),
          ),
        ),
        _Labeled(
          'どんなときに言うか',
          TextField(
            controller: _when,
            minLines: 2,
            maxLines: 4,
            decoration: const InputDecoration(
              hintText: '客の返事が短いとき、迷っているように見えるとき。Jev はこの説明を読んで選びます',
            ),
          ),
        ),
      ],
    );
  }
}

class _SignalSheet extends StatefulWidget {
  const _SignalSheet({required this.signal, required this.isNew});

  final SignalDef signal;
  final bool isNew;

  @override
  State<_SignalSheet> createState() => _SignalSheetState();
}

class _SignalSheetState extends State<_SignalSheet> {
  late final _label = TextEditingController(text: widget.signal.label);
  late final _description = TextEditingController(
    text: widget.signal.description,
  );
  late final _advice = TextEditingController(text: widget.signal.advice);
  late int _points = widget.signal.points;
  late int _maxCount = widget.signal.maxCount;

  @override
  void dispose() {
    _label.dispose();
    _description.dispose();
    _advice.dispose();
    super.dispose();
  }

  void _save() {
    if (_label.text.trim().isEmpty) return;
    widget.signal
      ..label = _label.text.trim()
      ..description = _description.text.trim()
      ..advice = _advice.text.trim()
      ..points = _points
      ..maxCount = _maxCount;
    Navigator.of(context).pop(_SheetResult.save);
  }

  void _step(int delta) =>
      setState(() => _points = (_points + delta).clamp(-50, 50).toInt());

  @override
  Widget build(BuildContext context) {
    final color = _points > 0 ? accent : (_points < 0 ? warn : inkSoft);
    return _Sheet(
      title: widget.isNew ? '採点の項目を足す' : '採点の項目',
      onSave: _save,
      onDelete:
          widget.isNew
              ? null
              : () => Navigator.of(context).pop(_SheetResult.delete),
      children: [
        _Labeled(
          '項目の名前',
          TextField(
            controller: _label,
            autofocus: widget.isNew,
            decoration: const InputDecoration(hintText: '質問が出た'),
          ),
        ),
        _Labeled(
          'どんな発言で数えるか',
          TextField(
            controller: _description,
            minLines: 2,
            maxLines: 5,
            decoration: const InputDecoration(
              hintText: '客から商品のことを質問する（「おいくらですか」）',
            ),
          ),
        ),
        _Labeled(
          '採点に足す点',
          Row(
            children: [
              _StepButton(icon: Icons.remove, onPressed: () => _step(-5)),
              Expanded(
                child: Text(
                  _points == 0 ? '0（点は動かさない）' : signedPoints(_points),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: color,
                    fontSize: 26,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              _StepButton(icon: Icons.add, onPressed: () => _step(5)),
            ],
          ),
        ),
        _Labeled(
          '1 回の商談で数える回数',
          Segmented<int>(
            expand: true,
            options: const {1: '1 回', 2: '2 回', 3: '3 回', 0: '何度でも'},
            selected: _maxCount,
            onChanged: (value) => setState(() => _maxCount = value),
          ),
        ),
        _Labeled(
          '返す一言（次の一言の候補。なくてもよい）',
          TextField(
            controller: _advice,
            decoration: const InputDecoration(hintText: '分割払いができる、と伝える'),
          ),
        ),
      ],
    );
  }
}

/// 点を 5 ずつ増減する、丸いボタン。
class _StepButton extends StatelessWidget {
  const _StepButton({required this.icon, required this.onPressed});

  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: card,
      clipBehavior: Clip.antiAlias,
      shape: const CircleBorder(side: BorderSide(color: hairline)),
      child: InkWell(
        onTap: onPressed,
        child: SizedBox(width: 46, height: 46, child: Icon(icon, size: 20)),
      ),
    );
  }
}
