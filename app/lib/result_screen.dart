import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'capture.dart';
import 'deal_editor_screen.dart';
import 'glasses.dart';
import 'session.dart';
import 'theme.dart';

/// 完了を押したあとの画面。客の名前と要約、聞けた項目、採点の動きを並べる。
/// 名前と要約は、商談が終わってから LLM が書く。届くまでは、書いている途中だと出す。
class ResultScreen extends StatelessWidget {
  const ResultScreen({
    super.key,
    required this.session,
    this.summarizing = false,
    this.glasses,
  });

  final Session session;

  /// 眼鏡の完了の表示を撮るために受け取る。null なら撮るボタンは出さない。
  final Glasses? glasses;

  /// 名前と要約を、LLM が書いている途中か。
  final bool summarizing;

  @override
  Widget build(BuildContext context) {
    final fields = session.deal.fields;
    // 名前が聞けていれば名前を、聞けていなければ商談名を大きく出す。
    final named = session.customerName.isNotEmpty;
    final title = named ? '${session.customerName} 様' : session.deal.name;
    final subtitle =
        named ? session.deal.name : (summarizing ? '' : 'お名前は聞けていません');
    return Scaffold(
      appBar: AppBar(
        title: const Text('商談の結果'),
        actions: [
          if (glasses case final glasses?) CaptureButton(glasses: glasses),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          Scene(
            padding: const EdgeInsets.all(14),
            child: GlassCard(
              padding: const EdgeInsets.all(18),
              child: Row(
                children: [
                  _Gauge(temperature: session.temperature),
                  const SizedBox(width: 18),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: const TextStyle(
                            fontSize: 21,
                            height: 1.3,
                            fontWeight: FontWeight.w600,
                            letterSpacing: -0.2,
                          ),
                        ),
                        if (subtitle.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            subtitle,
                            style: const TextStyle(
                              color: inkSoft,
                              fontSize: 13,
                            ),
                          ),
                        ],
                        if (summarizing) ...[
                          const SizedBox(height: 12),
                          const Row(
                            children: [
                              SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: accent,
                                ),
                              ),
                              SizedBox(width: 10),
                              Text(
                                'まとめを書いています',
                                style: TextStyle(color: inkSoft, fontSize: 13),
                              ),
                            ],
                          ),
                        ] else if (session.summary.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          Text(
                            session.summary,
                            style: const TextStyle(fontSize: 14, height: 1.55),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
          Padding(
            padding: const EdgeInsets.only(left: 4),
            child: Caption(
              '聞き取った項目  ${session.answers.length} / ${fields.length}',
            ),
          ),
          const SizedBox(height: 8),
          Panel(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Column(
              children: [
                for (final (index, field) in fields.indexed) ...[
                  if (index > 0) const Divider(),
                  _FieldRow(
                    label: field.label,
                    question: field.question,
                    answer: session.answers[field.id],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 24),
          const Padding(
            padding: EdgeInsets.only(left: 4),
            child: Caption('採点の動き'),
          ),
          const SizedBox(height: 8),
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (session.history.isEmpty)
                  const Text(
                    '採点が動く発言はありませんでした。',
                    style: TextStyle(color: inkSoft),
                  )
                else
                  SizedBox(
                    height: 92,
                    child: CustomPaint(
                      painter: _TrendPainter([
                        10,
                        for (final event in session.history) event.temperature,
                      ]),
                    ),
                  ),
                for (final event in session.history) ...[
                  const SizedBox(height: 14),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      PointsBadge(event.signal.points),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              event.signal.label,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              '「${event.quote}」',
                              style: const TextStyle(
                                color: inkSoft,
                                fontSize: 13,
                                height: 1.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '${event.temperature}',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 28),
          PillButton(
            label: '商談の型の一覧へ',
            onPressed:
                () => Navigator.of(context).popUntil((route) => route.isFirst),
          ),
          const SizedBox(height: 14),
          const Text(
            '眼鏡を長押しすると、同じ型でもう一度始まります。',
            textAlign: TextAlign.center,
            style: TextStyle(color: inkFaint, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

class _FieldRow extends StatelessWidget {
  const _FieldRow({
    required this.label,
    required this.question,
    required this.answer,
  });

  final String label;
  final String question;
  final FieldAnswer? answer;

  @override
  Widget build(BuildContext context) {
    final answer = this.answer;
    // 聞けなかった項目は色を変えて、聞くはずだった質問を添える。
    // 聞けた項目には、根拠の発言を添える。値がまだ発言そのものなら、重ねて出さない。
    final note =
        answer == null
            ? question
            : (answer.quote.isEmpty || answer.quote == answer.value
                ? ''
                : '「${answer.quote}」');
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            answer == null ? Icons.error_outline : Icons.check_circle,
            color: answer == null ? warn : accent,
            size: 20,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(label, style: const TextStyle(color: inkSoft)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        answer?.value ?? '聞けなかった',
                        style: TextStyle(
                          color: answer == null ? warn : ink,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
                if (note.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      note,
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
        ],
      ),
    );
  }
}

/// 最後の採点を、輪で示す。画面を開いたときに、0 から回して見せる。
class _Gauge extends StatelessWidget {
  const _Gauge({required this.temperature});

  final int temperature;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: temperature.toDouble()),
      duration: const Duration(milliseconds: 900),
      curve: Curves.easeOutCubic,
      builder:
          (context, shown, _) => SizedBox(
            width: 96,
            height: 96,
            child: CustomPaint(
              painter: _GaugePainter(shown / 100),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    '${shown.round()}',
                    style: const TextStyle(
                      fontSize: 32,
                      height: 1.1,
                      fontWeight: FontWeight.w500,
                      letterSpacing: -0.5,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                  const Text(
                    '採点',
                    style: TextStyle(color: inkSoft, fontSize: 11),
                  ),
                ],
              ),
            ),
          ),
    );
  }
}

class _GaugePainter extends CustomPainter {
  const _GaugePainter(this.fraction);

  final double fraction;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(4);
    final stroke =
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 7
          ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, 0, 2 * pi, false, stroke..color = track);
    if (fraction <= 0) return;
    canvas.drawArc(
      rect,
      -pi / 2,
      2 * pi * fraction,
      false,
      stroke
        ..shader = const LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [accentLight, accent],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_GaugePainter old) => old.fraction != fraction;
}

/// 採点の動きを折れ線で描く。縦は 0 から 100。線の下を淡く塗る。
class _TrendPainter extends CustomPainter {
  const _TrendPainter(this.values);

  final List<int> values;

  @override
  void paint(Canvas canvas, Size size) {
    // 点が線からはみ出さないように、上下を少し空ける。
    const inset = 6.0;
    final height = size.height - inset * 2;
    Offset point(int index) => Offset(
      values.length == 1 ? 0 : size.width * index / (values.length - 1),
      inset + height * (1 - values[index] / 100),
    );
    final line = Path()..moveTo(point(0).dx, point(0).dy);
    for (var i = 1; i < values.length; i++) {
      line.lineTo(point(i).dx, point(i).dy);
    }
    final area =
        Path.from(line)
          ..lineTo(size.width, size.height)
          ..lineTo(0, size.height)
          ..close();
    final rect = Offset.zero & size;
    canvas.drawPath(
      area,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [accent.withValues(alpha: 0.20), accent.withValues(alpha: 0)],
        ).createShader(rect),
    );
    canvas.drawPath(
      line,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round
        ..color = accent,
    );
    for (var i = 0; i < values.length; i++) {
      canvas.drawCircle(point(i), 4, Paint()..color = card);
      canvas.drawCircle(
        point(i),
        4,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = accent,
      );
    }
  }

  @override
  bool shouldRepaint(_TrendPainter old) => old.values != values;
}
