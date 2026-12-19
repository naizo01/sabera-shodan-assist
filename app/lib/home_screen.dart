import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'deal_editor_screen.dart';
import 'deal_store.dart';
import 'domain.dart';
import 'glasses.dart';
import 'jev.dart';
import 'talk_screen.dart';
import 'theme.dart';

/// 最初の画面。商談の型を選んで始める。型を足す、書き換えるのもここから。
/// 型を選ばずに眼鏡をタップすると、既定の型で聞き取りまで始まる。
class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.store,
    required this.glasses,
    required this.sonioxKey,
    required this.anthropicKey,
  });

  final DealStore store;
  final Glasses glasses;
  final String sonioxKey;
  final String anthropicKey;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late final StreamSubscription<GlassesGesture> _gestures;

  @override
  void initState() {
    super.initState();
    _gestures = widget.glasses.gestures.listen(_onGesture);
  }

  @override
  void dispose() {
    _gestures.cancel();
    super.dispose();
  }

  /// 眼鏡のタップ。この画面を出している間だけ受けて、既定の型で始める。
  void _onGesture(GlassesGesture gesture) {
    if (gesture != GlassesGesture.tap) return;
    if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
    final deal = widget.store.defaultDeal;
    if (deal != null) _start(deal, startNow: true);
  }

  void _start(DealType deal, {bool startNow = false}) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder:
            (_) => TalkScreen(
              deal: deal,
              glasses: widget.glasses,
              sonioxKey: widget.sonioxKey,
              anthropicKey: widget.anthropicKey,
              startNow: startNow,
            ),
      ),
    );
  }

  void _edit(DealType deal) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => DealEditorScreen(deal: deal, store: widget.store),
      ),
    );
  }

  void _add() {
    final deal = DealType(id: newId(), name: '新しい商談');
    widget.store.add(deal);
    _edit(deal);
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        body: Stack(
          children: [
            // 上のほうだけ、淡い空色をにじませる。
            const Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: 340,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [skyTop, ground],
                  ),
                ),
              ),
            ),
            SafeArea(
              child: ListenableBuilder(
                listenable: store,
                builder:
                    (context, _) => ListView(
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
                      children: [
                        Row(
                          children: [
                            const Expanded(
                              child: Text(
                                '商談アシスト',
                                style: TextStyle(
                                  color: inkSoft,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            GlassesChip(glasses: widget.glasses),
                          ],
                        ),
                        const SizedBox(height: 30),
                        const Text(
                          '聞くことが、\n視界に出る。',
                          style: TextStyle(
                            fontSize: 34,
                            height: 1.25,
                            fontWeight: FontWeight.w400,
                            letterSpacing: -0.5,
                          ),
                        ),
                        const SizedBox(height: 10),
                        const Text(
                          '商談の型を選んで始めると、次の一言と客の様子が眼鏡に出ます。',
                          style: TextStyle(
                            color: inkSoft,
                            fontSize: 15,
                            height: 1.6,
                          ),
                        ),
                        const SizedBox(height: 28),
                        for (final (index, deal) in store.deals.indexed) ...[
                          _DealCard(
                            deal: deal,
                            tint: _tints[index % _tints.length],
                            isDefault: deal == store.defaultDeal,
                            onStart: () => _start(deal),
                            onEdit: () => _edit(deal),
                            onMakeDefault: () => store.setDefault(deal),
                          ),
                          const SizedBox(height: 14),
                        ],
                        _AddButton(onTap: _add),
                      ],
                    ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 型ごとに順に使う、淡い色。
const _tints = [
  Color(0xFFDCE8F8),
  Color(0xFFFBE4D5),
  Color(0xFFE7E3FB),
  Color(0xFFF3ECD8),
];

class _DealCard extends StatelessWidget {
  const _DealCard({
    required this.deal,
    required this.tint,
    required this.isDefault,
    required this.onStart,
    required this.onEdit,
    required this.onMakeDefault,
  });

  final DealType deal;
  final Color tint;
  final bool isDefault;
  final VoidCallback onStart;
  final VoidCallback onEdit;
  final VoidCallback onMakeDefault;

  @override
  Widget build(BuildContext context) {
    return Panel(
      onTap: onStart,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (isDefault) ...[const _DefaultMark(), const SizedBox(height: 12)],
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 型の名前の 1 文字目を、目印にする。
              Container(
                width: 46,
                height: 46,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: tint,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  deal.name.isEmpty ? '?' : deal.name.characters.first,
                  style: const TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      deal.name,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -0.2,
                      ),
                    ),
                    if (deal.description.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 3),
                        child: Text(
                          deal.description,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: inkSoft,
                            fontSize: 13,
                            height: 1.5,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              IconButton(
                onPressed: onEdit,
                tooltip: '型を書き換える',
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.tune, color: inkFaint, size: 22),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [for (final field in deal.fields) _Pill(field.label)],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: Text(
                  '項目 ${deal.fields.length}・採点 ${deal.signals.length}・候補 ${nextLines(deal, deal.fields).length - 1}',
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.fade,
                  style: const TextStyle(color: inkFaint, fontSize: 12),
                ),
              ),
              if (!isDefault)
                TextButton(
                  onPressed: onMakeDefault,
                  style: TextButton.styleFrom(
                    foregroundColor: accent,
                    minimumSize: const Size(0, 38),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    textStyle: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  child: const Text('既定にする'),
                ),
              const SizedBox(width: 6),
              PillButton(label: '始める', height: 38, onPressed: onStart),
            ],
          ),
        ],
      ),
    );
  }
}

/// 既定の型のカードの上に付ける目印。
class _DefaultMark extends StatelessWidget {
  const _DefaultMark();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 5, 11, 5),
      decoration: BoxDecoration(
        color: accentWash,
        borderRadius: BorderRadius.circular(999),
      ),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.touch_app_outlined, size: 14, color: accent),
          SizedBox(width: 5),
          Text(
            '既定  ・  眼鏡のタップで始まる',
            style: TextStyle(
              color: accent,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: chip,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(text, style: const TextStyle(color: inkSoft, fontSize: 12)),
    );
  }
}

class _AddButton extends StatelessWidget {
  const _AddButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: card,
      clipBehavior: Clip.antiAlias,
      shape: const StadiumBorder(side: BorderSide(color: hairline)),
      child: InkWell(
        onTap: onTap,
        child: const SizedBox(
          height: 54,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.add, size: 18, color: accent),
              SizedBox(width: 6),
              Text(
                '商談の型を足す',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
