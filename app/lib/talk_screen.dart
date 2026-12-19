import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'capture.dart';
import 'domain.dart';
import 'glasses.dart';
import 'jev.dart';
import 'result_screen.dart';
import 'scripts.dart';
import 'session.dart';
import 'talk_controller.dart';
import 'theme.dart';

/// 商談中の画面。眼鏡に出している内容、聞き取った項目、会話の文字を出す。
class TalkScreen extends StatefulWidget {
  const TalkScreen({
    super.key,
    required this.deal,
    required this.glasses,
    required this.sonioxKey,
    required this.anthropicKey,
    this.startNow = false,
  });

  final DealType deal;
  final Glasses glasses;
  final String sonioxKey;
  final String anthropicKey;

  /// 開いてすぐに聞き取りを始める。眼鏡のタップで開いたときに使う。
  final bool startNow;

  @override
  State<TalkScreen> createState() => _TalkScreenState();
}

class _TalkScreenState extends State<TalkScreen> {
  late final _controller = TalkController(
    deal: widget.deal,
    glasses: widget.glasses,
    sonioxKey: widget.sonioxKey,
    anthropicKey: widget.anthropicKey,
  );
  late final StreamSubscription<GlassesGesture> _gestures;
  var _lastTap = DateTime(0);
  var _lastHold = DateTime(0);

  /// 結果の画面を上に開いている。
  var _showingResult = false;

  @override
  void initState() {
    super.initState();
    _gestures = widget.glasses.gestures.listen(_onGesture);
    if (widget.startNow) {
      // 開いたときのタップに続けて触っても、項目を消さないようにする。
      _lastTap = DateTime.now();
      _controller.start();
    }
  }

  @override
  void dispose() {
    _gestures.cancel();
    _controller.dispose();
    super.dispose();
  }

  /// 眼鏡のタッチ。タップで始め、長押しで終える。完了のあとの長押しは、同じ型でもう一度始める。
  /// 聞いている間のタップは、残りの先頭の項目を聞いたことにする。
  void _onGesture(GlassesGesture gesture) {
    if (!mounted) return;
    // 結果の画面のほかを上に開いている間は、受けない。
    final current = ModalRoute.of(context)?.isCurrent == true;
    if (!current && !_showingResult) return;
    final c = _controller;
    final now = DateTime.now();
    switch (gesture) {
      case GlassesGesture.tap:
        if (!current) return;
        // 始めるつもりで続けて触ったときに、項目まで消さないようにする。
        if (now.difference(_lastTap) < const Duration(seconds: 2)) return;
        _lastTap = now;
        if (c.running) {
          c.dismissFirst();
        } else {
          c.start();
        }
      case GlassesGesture.hold:
        // 長押しが続けて届いても、完了してすぐに始め直さないようにする。
        if (now.difference(_lastHold) < const Duration(seconds: 2)) return;
        _lastHold = now;
        if (c.running) {
          _complete();
        } else if (c.session.completed) {
          if (_showingResult) Navigator.of(context).pop();
          c.start();
        }
    }
  }

  Future<void> _complete() async {
    await _controller.complete();
    if (!mounted) return;
    _showingResult = true;
    // 始め直しても、開いている結果の画面には、終えた商談を出したままにする。
    final session = _controller.session;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder:
            (_) => ValueListenableBuilder<bool>(
              valueListenable: _controller.summarizing,
              builder:
                  (context, summarizing, _) => ResultScreen(
                    session: session,
                    summarizing: summarizing,
                    glasses: widget.glasses,
                  ),
            ),
      ),
    );
    _showingResult = false;
  }

  @override
  Widget build(BuildContext context) {
    final demos = scripts[widget.deal.id] ?? const {};
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        final c = _controller;
        final notice =
            c.error ??
            (c.micSilent ? 'マイクから音が届いていません。マイクの許可と入力を確かめてください。' : null);
        return Scaffold(
          appBar: AppBar(
            title: Text(widget.deal.name),
            actions: [
              CaptureButton(glasses: widget.glasses),
              if (demos.isNotEmpty)
                PopupMenuButton<String>(
                  tooltip: '見本の台本を流す',
                  icon: const Icon(Icons.play_circle_outline, color: inkSoft),
                  onSelected: (name) => c.playScript(demos[name]!),
                  itemBuilder:
                      (_) => [
                        for (final name in demos.keys)
                          PopupMenuItem(
                            value: name,
                            child: Text('見本を流す: $name'),
                          ),
                      ],
                ),
            ],
          ),
          body: SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                  child: Scene(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        GlassesView(
                          session: c.session,
                          flash: c.flash,
                          options: c.nextOptions,
                        ),
                        const SizedBox(height: 10),
                        _Live(controller: c),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  child: Row(
                    children: [
                      GlassesChip(glasses: widget.glasses),
                      const Spacer(),
                      Segmented<MicSource>(
                        options: const {
                          MicSource.phone: 'スマホのマイク',
                          MicSource.glasses: '眼鏡のマイク',
                        },
                        selected: c.micSource,
                        onChanged: c.setMic,
                      ),
                    ],
                  ),
                ),
                if (notice != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 9,
                      ),
                      decoration: BoxDecoration(
                        color: warnWash,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        notice,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: warn,
                          fontSize: 13,
                          height: 1.4,
                        ),
                      ),
                    ),
                  ),
                Expanded(
                  child: Stack(
                    children: [
                      ListView(
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 108),
                        children: [
                          _Fields(
                            session: c.session,
                            onDismiss: c.running ? c.dismiss : null,
                          ),
                          const SizedBox(height: 20),
                          _Transcript(utterances: c.utterances, roles: c.roles),
                        ],
                      ),
                      // 下のボタンの後ろで、一覧が薄れて消えるようにする。
                      const Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        height: 112,
                        child: IgnorePointer(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [Color(0x00F4F6FB), ground, ground],
                                stops: [0, 0.4, 1],
                              ),
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        left: 16,
                        right: 16,
                        bottom: 12,
                        child: PillButton(
                          label: c.running ? '完了' : '開始',
                          dark: c.running,
                          onPressed: c.running ? _complete : c.start,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// 眼鏡に出している内容を、スマホの見た目で映す。上から、客の名前と採点、
/// 直近に点が動いた理由、残りの項目、次の一言。
/// 次の一言のほかの候補は、眼鏡には出さず、ここにだけ小さく出す。
class GlassesView extends StatelessWidget {
  const GlassesView({
    super.key,
    required this.session,
    this.flash,
    this.options = const [],
  });

  final Session session;

  /// 項目が聞けた直後に、残りの項目の位置へ少しだけ出す知らせ（「視力 を聞けた」）。
  final String? flash;

  /// Jev が確からしさを付けた、次の一言の候補。高い順。
  final List<NextOption> options;

  @override
  Widget build(BuildContext context) {
    final name =
        session.customerName.isEmpty
            ? session.deal.name
            : '${session.customerName} 様';
    final total = session.deal.fields.length;
    return GlassCard(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
      child: AnimatedSize(
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOutCubic,
        alignment: Alignment.topCenter,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              '眼鏡の表示',
              style: TextStyle(
                color: inkFaint,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            // 長い名前は、切らずに縮めて 1 行に収める。
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                name,
                maxLines: 1,
                style: const TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w600,
                  letterSpacing: -0.2,
                ),
              ),
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                Expanded(child: _Bar(fraction: session.temperature / 100)),
                const SizedBox(width: 12),
                const Text(
                  '採点',
                  style: TextStyle(color: inkFaint, fontSize: 11),
                ),
                _Count(session.temperature),
              ],
            ),
            const SizedBox(height: 10),
            if (session.completed)
              Text(
                '完了  聞けた ${session.answers.length} / $total',
                style: const TextStyle(color: inkSoft, fontSize: 14),
              )
            else ...[
              if (session.evidence.isNotEmpty) ...[
                _Evidence(session.evidence),
                const SizedBox(height: 12),
              ],
              _Remaining(fields: session.remaining, flash: flash),
              const SizedBox(height: 12),
              _NextLines(fallback: session.nextLine, options: options),
            ],
          ],
        ),
      ),
    );
  }
}

/// 数字が変わるとき、数えるように動かす。
class _Count extends StatelessWidget {
  const _Count(this.value);

  final int value;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(end: value.toDouble()),
      duration: const Duration(milliseconds: 500),
      curve: Curves.easeOutCubic,
      builder:
          // 2 桁までは幅をそろえて、数字が動いてもバーの長さが変わらないようにする。
          (context, shown, _) => ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 40),
            child: Text(
              '${shown.round()}',
              textAlign: TextAlign.right,
              style: const TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.w500,
                letterSpacing: -0.5,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ),
    );
  }
}

/// 採点のバー。
class _Bar extends StatelessWidget {
  const _Bar({required this.fraction});

  final double fraction;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(999),
      child: SizedBox(
        height: 6,
        child: ColoredBox(
          color: track,
          child: AnimatedFractionallySizedBox(
            duration: const Duration(milliseconds: 500),
            curve: Curves.easeOutCubic,
            alignment: Alignment.centerLeft,
            widthFactor: fraction,
            child: const DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.all(Radius.circular(999)),
                gradient: LinearGradient(colors: [accentLight, accent]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 直近に点が動いた理由。下がったときは色を変える。
class _Evidence extends StatelessWidget {
  const _Evidence(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final down = text.startsWith('−');
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: down ? warnWash : accentWash,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: down ? warn : accent,
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

/// まだ聞けていない項目。項目が聞けた直後は、その知らせを出す。
class _Remaining extends StatelessWidget {
  const _Remaining({required this.fields, required this.flash});

  final List<FieldDef> fields;
  final String? flash;

  /// 右の端で、項目が薄れて消える幅。
  static const _fade = 24.0;

  @override
  Widget build(BuildContext context) {
    final flash = this.flash;
    final Widget content;
    if (flash != null) {
      content = Row(
        key: ValueKey(flash),
        children: [
          const Icon(Icons.check_circle, size: 16, color: accent),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              flash,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: accent,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      );
    } else if (fields.isEmpty) {
      content = const Align(
        key: ValueKey('none'),
        alignment: Alignment.centerLeft,
        child: Text('残り  なし', style: TextStyle(color: inkSoft, fontSize: 13)),
      );
    } else {
      // 入りきらないときは、右の端で切れずに薄れて消えるようにする。
      content = ShaderMask(
        key: const ValueKey('rest'),
        blendMode: BlendMode.dstIn,
        shaderCallback:
            (rect) => LinearGradient(
              colors: const [Colors.white, Colors.white, Color(0x00FFFFFF)],
              stops: [0, 1 - _fade / rect.width, 1],
            ).createShader(rect),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              Text(
                '残り ${fields.length}',
                style: const TextStyle(
                  color: inkSoft,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              for (final field in fields)
                Container(
                  margin: const EdgeInsets.only(left: 6),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: chip,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    field.label,
                    style: const TextStyle(color: inkSoft, fontSize: 12),
                  ),
                ),
              const SizedBox(width: _fade),
            ],
          ),
        ),
      );
    }
    return SizedBox(
      height: 24,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 250),
        child: content,
      ),
    );
  }
}

/// 売り手が次に口にする一言。カードの中でいちばん目立たせる。
/// Jev が候補ごとに付けた確からしさを添えて、高い順に並べる。
class _NextLines extends StatelessWidget {
  const _NextLines({required this.fallback, required this.options});

  /// 候補がまだないときに出す一言。
  final String fallback;
  final List<NextOption> options;

  /// 2 つ目からの候補は、この割合に届くものを 2 つまで出す。
  static const _minorPercent = 5;

  @override
  Widget build(BuildContext context) {
    final top = options.firstOrNull;
    final others =
        [
          for (final option in options.skip(1))
            if (option.percent >= _minorPercent) option,
        ].take(2).toList();
    final line = top?.line ?? fallback;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
      decoration: BoxDecoration(
        color: accentWash,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text(
                '次の一言',
                style: TextStyle(
                  color: accent,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Spacer(),
              if (top != null)
                const Text(
                  'Jev が見た確からしさ',
                  style: TextStyle(color: inkFaint, fontSize: 10.5),
                ),
            ],
          ),
          const SizedBox(height: 3),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 300),
                  layoutBuilder:
                      (current, previous) => Stack(
                        alignment: Alignment.topLeft,
                        children: [...previous, if (current != null) current],
                      ),
                  child: Text(
                    line,
                    key: ValueKey(line),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 16,
                      height: 1.45,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              if (top != null) ...[
                const SizedBox(width: 10),
                _Percent(top.percent, strong: true),
              ],
            ],
          ),
          if (top != null) ...[
            const SizedBox(height: 8),
            _Meter(fraction: top.probability, strong: true),
          ],
          for (final option in others) ...[
            const SizedBox(height: 9),
            Row(
              children: [
                Expanded(
                  child: Text(
                    option.line,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: inkSoft, fontSize: 13),
                  ),
                ),
                const SizedBox(width: 10),
                SizedBox(
                  width: 44,
                  child: _Meter(fraction: option.probability),
                ),
                const SizedBox(width: 6),
                _Percent(option.percent),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// 確からしさの数字。変わるときは、数えるように動かす。
class _Percent extends StatelessWidget {
  const _Percent(this.value, {this.strong = false});

  final int value;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(end: value.toDouble()),
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeOutCubic,
      builder:
          // 幅をそろえて、数字が動いても隣の文字が揺れないようにする。
          (context, shown, _) => ConstrainedBox(
            constraints: BoxConstraints(minWidth: strong ? 50 : 34),
            child: Text(
              '${shown.round()}%',
              textAlign: TextAlign.right,
              style: TextStyle(
                color: strong ? accent : inkSoft,
                fontSize: strong ? 20 : 12.5,
                height: strong ? 1.2 : null,
                fontWeight: FontWeight.w600,
                letterSpacing: strong ? -0.3 : 0,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
    );
  }
}

/// 確からしさのバー。
class _Meter extends StatelessWidget {
  const _Meter({required this.fraction, this.strong = false});

  final double fraction;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(999),
      child: SizedBox(
        height: 4,
        child: ColoredBox(
          color: Colors.white,
          child: AnimatedFractionallySizedBox(
            duration: const Duration(milliseconds: 350),
            curve: Curves.easeOutCubic,
            alignment: Alignment.centerLeft,
            widthFactor: fraction.clamp(0.0, 1.0),
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: const BorderRadius.all(Radius.circular(999)),
                gradient: LinearGradient(
                  colors:
                      strong
                          ? const [accentLight, accent]
                          : const [Color(0x994C7DF3), Color(0x994C7DF3)],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// いま聞いているかを示すカプセルと、聞こえている言葉。
class _Live extends StatelessWidget {
  const _Live({required this.controller});

  final TalkController controller;

  static const _weights = [0.55, 0.85, 1.0, 0.7, 0.45];

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final running = c.running;
    final state =
        !running
            ? (c.glasses.device == null ? '「開始」で聞き取りを始めます' : '眼鏡のタップか「開始」で始めます')
            : '聞いています';
    // いま聞こえている途中の言葉。
    final partial = running ? c.partial : '';
    // 見本を流している間は、直近の発言を出す。
    final spoken =
        running && c.demo && c.utterances.isNotEmpty
            ? c.utterances.last.text
            : '';
    return Row(
      children: [
        Container(
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: night,
            borderRadius: BorderRadius.circular(999),
            boxShadow: const [
              BoxShadow(
                color: Color(0x33101828),
                blurRadius: 14,
                offset: Offset(0, 6),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _Orb(active: running),
              const SizedBox(width: 9),
              ValueListenableBuilder<double>(
                valueListenable: c.micLevel,
                builder: (context, level, _) {
                  // 小さな声でも動きが見えるように、平方根で持ち上げる。
                  final lift = min(1.0, sqrt(level) * 1.6);
                  return Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final weight in _weights)
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 120),
                          width: 3,
                          height: 4 + 18 * lift * weight,
                          margin: const EdgeInsets.symmetric(horizontal: 1.5),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(
                              alpha: running ? 0.95 : 0.35,
                            ),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Container(
            height: 40,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            alignment: Alignment.centerLeft,
            decoration: BoxDecoration(
              color: card,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: hairline),
            ),
            child:
                partial.isNotEmpty
                    // 長くなったら、いま話している側（末尾）を見せる。
                    ? SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      reverse: true,
                      child: Text(
                        partial,
                        maxLines: 1,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    )
                    : AnimatedSwitcher(
                      duration: const Duration(milliseconds: 200),
                      layoutBuilder:
                          (current, previous) => Stack(
                            alignment: Alignment.centerLeft,
                            children: [
                              ...previous,
                              if (current != null) current,
                            ],
                          ),
                      child: Text(
                        spoken.isEmpty ? state : spoken,
                        key: ValueKey(spoken.isEmpty ? state : spoken),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style:
                            spoken.isEmpty
                                ? const TextStyle(color: inkSoft, fontSize: 14)
                                : const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w500,
                                ),
                      ),
                    ),
          ),
        ),
      ],
    );
  }
}

/// 聞き取る項目と、いま分かっている値。
class _Fields extends StatelessWidget {
  const _Fields({required this.session, required this.onDismiss});

  final Session session;

  /// まだ聞けていない項目を、手で確認済みにする。null なら押せない。
  final void Function(FieldDef field)? onDismiss;

  @override
  Widget build(BuildContext context) {
    final fields = session.deal.fields;
    final onDismiss = this.onDismiss;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4),
          child: Caption(
            '聞き取った項目  ${session.answers.length} / ${fields.length}',
          ),
        ),
        const SizedBox(height: 8),
        Panel(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            children: [
              for (final (index, field) in fields.indexed) ...[
                if (index > 0) const Divider(indent: 16, endIndent: 16),
                _FieldLine(
                  field: field,
                  answer: session.answers[field.id],
                  onDismiss: onDismiss == null ? null : () => onDismiss(field),
                ),
              ],
              if (fields.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  child: Text(
                    'この型には、聞き取る項目がありません。',
                    style: TextStyle(color: inkSoft),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _FieldLine extends StatelessWidget {
  const _FieldLine({
    required this.field,
    required this.answer,
    required this.onDismiss,
  });

  final FieldDef field;
  final FieldAnswer? answer;
  final VoidCallback? onDismiss;

  static const _clear = Color(0x00E8EEFC);

  @override
  Widget build(BuildContext context) {
    final answer = this.answer;
    final onDismiss = this.onDismiss;
    // 値が入った瞬間だけ、行を淡く光らせる。値が変わると、頭からやり直す。
    return TweenAnimationBuilder<Color?>(
      key: ValueKey(answer?.value),
      tween: ColorTween(
        begin: answer == null ? _clear : accentWash,
        end: _clear,
      ),
      duration: const Duration(milliseconds: 1400),
      curve: Curves.easeOut,
      builder:
          (context, color, child) =>
              ColoredBox(color: color ?? _clear, child: child),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: SizedBox(
          height: 46,
          child: Row(
            children: [
              SizedBox(
                width: 104,
                child: Text(
                  field.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: inkSoft),
                ),
              ),
              Expanded(
                child: Text(
                  answer?.value ?? '—',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style:
                      answer == null
                          ? const TextStyle(color: inkFaint)
                          : const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                ),
              ),
              if (answer != null)
                const Padding(
                  padding: EdgeInsets.only(right: 8),
                  child: Icon(Icons.check_circle, size: 18, color: accent),
                )
              else if (onDismiss != null)
                IconButton(
                  onPressed: onDismiss,
                  tooltip: '聞いたことにする',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(
                    Icons.check_circle_outline,
                    size: 18,
                    color: inkFaint,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 会話の文字。新しい発言を上に出す。Jev が見分けた話者を、頭の丸に出す。
class _Transcript extends StatelessWidget {
  const _Transcript({required this.utterances, required this.roles});

  final List<Utterance> utterances;

  /// 発言 → 客の発言か。まだ判定していない発言は入っていない。
  final Map<Utterance, bool> roles;

  @override
  Widget build(BuildContext context) {
    if (utterances.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(padding: EdgeInsets.only(left: 4), child: Caption('会話')),
        const SizedBox(height: 10),
        for (final utterance in utterances.reversed)
          Padding(
            padding: const EdgeInsets.only(bottom: 10, left: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 22,
                  height: 22,
                  margin: const EdgeInsets.only(top: 1),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: roles[utterance] == true ? accentWash : track,
                    shape: BoxShape.circle,
                  ),
                  child: Text(
                    switch (roles[utterance]) {
                      true => '客',
                      false => '売',
                      null => '…',
                    },
                    style: TextStyle(
                      color: roles[utterance] == true ? accent : inkSoft,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    utterance.text,
                    style: const TextStyle(height: 1.5),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// 聞いている間、ゆっくり明滅する丸。
class _Orb extends StatefulWidget {
  const _Orb({required this.active});

  final bool active;

  @override
  State<_Orb> createState() => _OrbState();
}

class _OrbState extends State<_Orb> with SingleTickerProviderStateMixin {
  late final _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  @override
  void initState() {
    super.initState();
    if (widget.active) _pulse.repeat(reverse: true);
  }

  @override
  void didUpdateWidget(_Orb old) {
    super.didUpdateWidget(old);
    if (widget.active == old.active) return;
    if (widget.active) {
      _pulse.repeat(reverse: true);
    } else {
      _pulse
        ..stop()
        ..value = 0;
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _pulse,
      builder: (context, _) {
        final glow = Curves.easeInOut.transform(_pulse.value);
        return Container(
          width: 16,
          height: 16,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(
              center: const Alignment(-0.3, -0.4),
              colors:
                  widget.active
                      ? const [Color(0xFFC6D8FF), accentLight]
                      : const [Color(0xFF7D89A6), Color(0xFF4A5674)],
            ),
            boxShadow: [
              if (widget.active)
                BoxShadow(
                  color: accentLight.withValues(alpha: 0.45 + 0.4 * glow),
                  blurRadius: 6 + 10 * glow,
                  spreadRadius: glow,
                ),
            ],
          ),
        );
      },
    );
  }
}
