/// 画面の色と、どの画面でも使う小さな部品。
/// 白と淡い空色の明るい地に、濃い青を、いま大事なところにだけ使う。黒は使わず、紺にする。
library;

import 'dart:math';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'glasses.dart';

const ground = Color(0xFFF4F6FB);
const card = Colors.white;
const hairline = Color(0x140B1B3F);
const ink = Color(0xFF0B1220);
const inkSoft = Color(0xFF586178);
const inkFaint = Color(0xFF949CB0);
const accent = Color(0xFF1D4FD7);
const accentLight = Color(0xFF4C7DF3);
const accentWash = Color(0xFFE8EEFC);
const warn = Color(0xFFD9442E);
const warnWash = Color(0xFFFCECE8);
const chip = Color(0xFFEEF1F7);
const track = Color(0xFFE1E7F2);
const night = Color(0xFF0E1A36);
const nightLight = Color(0xFF24355F);
const skyTop = Color(0xFFCBD9F2);
const skyBottom = Color(0xFFE9EFFA);

/// カードの下に落とす、やわらかい影。
const softShadow = [
  BoxShadow(color: Color(0x100B1B3F), blurRadius: 24, offset: Offset(0, 8)),
  BoxShadow(color: Color(0x0A0B1B3F), blurRadius: 2, offset: Offset(0, 1)),
];

ThemeData buildTheme() {
  const scheme = ColorScheme.light(
    primary: accent,
    onPrimary: Colors.white,
    secondary: accent,
    onSecondary: Colors.white,
    surface: ground,
    onSurface: ink,
    error: warn,
    outline: hairline,
  );
  OutlineInputBorder border(Color color, [double width = 1]) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: color, width: width),
      );
  return ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: ground,
    splashFactory: NoSplash.splashFactory,
    highlightColor: const Color(0x0A0B1B3F),
    iconTheme: const IconThemeData(color: ink),
    appBarTheme: const AppBarTheme(
      backgroundColor: ground,
      foregroundColor: ink,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      centerTitle: true,
      systemOverlayStyle: SystemUiOverlayStyle.dark,
      titleTextStyle: TextStyle(
        color: ink,
        fontSize: 16,
        fontWeight: FontWeight.w600,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: accent),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: card,
      hintStyle: const TextStyle(color: inkFaint),
      contentPadding: const EdgeInsets.all(14),
      border: border(hairline),
      enabledBorder: border(hairline),
      focusedBorder: border(accent, 1.5),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: ground,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      dragHandleColor: Color(0x330B1B3F),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: card,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: card,
      surfaceTintColor: Colors.transparent,
      elevation: 10,
      shadowColor: const Color(0x330B1B3F),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: night,
      contentTextStyle: const TextStyle(color: Colors.white, fontSize: 14),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    dividerTheme: const DividerThemeData(
      color: hairline,
      thickness: 1,
      space: 1,
    ),
  );
}

/// 押している間、少し縮める。押せる部品の手ごたえにする。
class _Press extends StatefulWidget {
  const _Press({required this.builder});

  /// 押した、離したを受け取る口を渡すので、InkWell の onHighlightChanged につなぐ。
  final Widget Function(ValueChanged<bool> onHighlight) builder;

  @override
  State<_Press> createState() => _PressState();
}

class _PressState extends State<_Press> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    return AnimatedScale(
      scale: _down ? 0.975 : 1,
      duration: const Duration(milliseconds: 120),
      curve: Curves.easeOut,
      child: widget.builder((down) => setState(() => _down = down)),
    );
  }
}

/// 白いカード。一覧の 1 件や、まとまった情報を載せる。
class Panel extends StatelessWidget {
  const Panel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.onTap,
  });

  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(22);
    return _Press(
      builder:
          (onHighlight) => DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: radius,
              boxShadow: softShadow,
            ),
            child: Material(
              color: card,
              clipBehavior: Clip.antiAlias,
              shape: RoundedRectangleBorder(
                borderRadius: radius,
                side: const BorderSide(color: hairline),
              ),
              child: InkWell(
                onTap: onTap,
                onHighlightChanged: onHighlight,
                child: Padding(padding: padding, child: child),
              ),
            ),
          ),
    );
  }
}

/// 淡い空色の面。いちばん見せたいカードの後ろに敷く。下のほうに白い波を重ねる。
class Scene extends StatelessWidget {
  const Scene({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(12),
  });

  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(28),
      child: CustomPaint(
        painter: const _ScenePainter(),
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

class _ScenePainter extends CustomPainter {
  const _ScenePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [skyTop, skyBottom],
        ).createShader(rect),
    );
    for (final (index, alpha) in const [0.30, 0.40, 0.55].indexed) {
      final base = size.height * (0.50 + 0.15 * index);
      final height = 14.0 - 3 * index;
      final path = Path()..moveTo(0, base);
      for (var x = 0.0; x <= size.width + 8; x += 8) {
        final turn = x / size.width * 2 * pi * (1.1 + 0.35 * index);
        path.lineTo(x, base + sin(turn + index * 1.7) * height);
      }
      path
        ..lineTo(size.width, size.height)
        ..lineTo(0, size.height)
        ..close();
      canvas.drawPath(
        path,
        Paint()..color = Colors.white.withValues(alpha: alpha),
      );
    }
  }

  @override
  bool shouldRepaint(_ScenePainter old) => false;
}

/// [Scene] の上に浮かべる、白いカード。
class GlassCard extends StatelessWidget {
  const GlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
  });

  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: hairline),
        boxShadow: const [
          BoxShadow(
            color: Color(0x240B1B3F),
            blurRadius: 30,
            offset: Offset(0, 12),
          ),
        ],
      ),
      child: child,
    );
  }
}

/// 丸みのあるボタン。画面でいちばん押してほしい操作に使う。
/// [dark] は、聞き取りを終えるような、区切りの操作に使う。
class PillButton extends StatelessWidget {
  const PillButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.dark = false,
    this.height = 56,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool dark;
  final double height;

  @override
  Widget build(BuildContext context) {
    final onPressed = this.onPressed;
    final base = dark ? night : accent;
    return _Press(
      builder:
          (onHighlight) => AnimatedContainer(
            duration: const Duration(milliseconds: 250),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(999),
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: dark ? const [nightLight, night] : [accentLight, base],
              ),
              boxShadow: [
                BoxShadow(
                  color: base.withValues(alpha: 0.30),
                  blurRadius: 18,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Material(
              color: Colors.transparent,
              clipBehavior: Clip.antiAlias,
              shape: const StadiumBorder(
                side: BorderSide(color: Color(0x40FFFFFF)),
              ),
              child: InkWell(
                onTap:
                    onPressed == null
                        ? null
                        : () {
                          HapticFeedback.lightImpact();
                          onPressed();
                        },
                onHighlightChanged: onHighlight,
                child: SizedBox(
                  height: height,
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Text(
                        label,
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: height >= 50 ? 17 : 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
    );
  }
}

/// 2 つから 4 つの中から 1 つを選ぶ切り替え。選んだものだけ白く浮く。
class Segmented<T> extends StatelessWidget {
  const Segmented({
    super.key,
    required this.options,
    required this.selected,
    required this.onChanged,
    this.expand = false,
  });

  /// 値 → 表示する文字。
  final Map<T, String> options;
  final T selected;
  final ValueChanged<T> onChanged;

  /// 横いっぱいに広げて、等分する。
  final bool expand;

  @override
  Widget build(BuildContext context) {
    Widget segment(T value, String label) {
      final on = value == selected;
      final cell = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onChanged(value),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          alignment: expand ? Alignment.center : null,
          decoration: BoxDecoration(
            color: on ? card : card.withValues(alpha: 0),
            borderRadius: BorderRadius.circular(999),
            boxShadow: [
              BoxShadow(
                color: Color(on ? 0x1A0B1B3F : 0x000B1B3F),
                blurRadius: 6,
                offset: const Offset(0, 1),
              ),
            ],
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: on ? ink : inkSoft,
            ),
          ),
        ),
      );
      return expand ? Expanded(child: cell) : cell;
    }

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: track,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
        children: [
          for (final entry in options.entries) segment(entry.key, entry.value),
        ],
      ),
    );
  }
}

/// まとまりの上に置く小さな見出し。
class Caption extends StatelessWidget {
  const Caption(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        color: inkSoft,
        fontSize: 13,
        fontWeight: FontWeight.w500,
      ),
    );
  }
}

/// 眼鏡がつながっているかを示す。つながっていなければ、押してつなぐ。
/// つながっていれば、押して外す。違う眼鏡につないだときに、選び直せるようにする。
class GlassesChip extends StatelessWidget {
  const GlassesChip({super.key, required this.glasses});

  final Glasses glasses;

  Future<void> _connect(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await glasses.connect();
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('眼鏡につなげません: $e')));
    }
  }

  Future<void> _forget(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await glasses.forget();
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('眼鏡を外せません: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: glasses,
      builder: (context, _) {
        final device = glasses.device;
        return Material(
          color: card,
          clipBehavior: Clip.antiAlias,
          shape: const StadiumBorder(side: BorderSide(color: hairline)),
          child: InkWell(
            onTap:
                device == null
                    ? () => _connect(context)
                    : () => _forget(context),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: device == null ? inkFaint : accent,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    device ?? '眼鏡につなぐ',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
