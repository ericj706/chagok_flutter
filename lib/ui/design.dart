import 'package:material_ui/material_ui.dart';

/// React 웹(`index.css`)과 앱 UI 디자인을 통일한 차곡(CHAGOK) 색상 토큰.
abstract final class ChagokColors {
  static const bg = Color(0xFFF6F7F9);
  static const bgSub = Color(0xFFEEF0F4);
  static const surface = Color(0xFFFFFFFF);
  static const surfaceWarm = Color(0xFFF8F9FB);

  static const paper = bg;
  static const soft = bgSub;
  static const line = Color(0xFFE4E7EC);
  static const lineSoft = Color(0xFFEEF0F4);

  static const ink = Color(0xFF111C2D);
  static const ink2 = Color(0xFF344054);
  static const muted = Color(0xFF667085);
  static const muted2 = Color(0xFF98A2B3);

  static const accent = Color(0xFFF05A28);
  static const accentSoft = Color(0xFFFFF1EC);
  static const accentLine = Color(0xFFF7B8A1);

  static const gold = accent;
  static const goldLight = accentSoft;

  static const green = Color(0xFF2E7D5B);
  static const greenLight = Color(0xFFECF7F1);
  static const red = Color(0xFFD9483B);
  static const redLight = Color(0xFFFEF2F2);
  static const blue = Color(0xFF2F5E9E);
  static const blueLight = Color(0xFFEEF4FB);

  static const occupied = Color(0xFFD0D5DD);
  static const inactive = Color(0xFFE4E7EC);
}

ThemeData chagokTheme() {
  final base = ThemeData(
    useMaterial3: true,
    fontFamily: 'NotoSansKR',
    scaffoldBackgroundColor: ChagokColors.bg,
    colorScheme: ColorScheme.fromSeed(
      seedColor: ChagokColors.accent,
      primary: ChagokColors.accent,
      surface: ChagokColors.surface,
    ),
  );
  return base.copyWith(
    textTheme: base.textTheme.apply(
      bodyColor: ChagokColors.ink,
      displayColor: ChagokColors.ink,
    ),
    dividerColor: ChagokColors.line,
    appBarTheme: const AppBarTheme(
      backgroundColor: ChagokColors.surface,
      foregroundColor: ChagokColors.ink,
      elevation: 0,
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
      shape: Border(bottom: BorderSide(color: ChagokColors.line)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: ChagokColors.surface,
      hintStyle: const TextStyle(color: ChagokColors.muted, fontSize: 13),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: ChagokColors.line),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: ChagokColors.line),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: ChagokColors.accent, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: ChagokColors.red),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: ChagokColors.red, width: 1.5),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(double.infinity, 48),
        backgroundColor: ChagokColors.accent,
        foregroundColor: Colors.white,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        textStyle: const TextStyle(
          fontFamily: 'NotoSansKR',
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(double.infinity, 46),
        backgroundColor: ChagokColors.surface,
        foregroundColor: ChagokColors.ink,
        side: const BorderSide(color: ChagokColors.line),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        textStyle: const TextStyle(
          fontFamily: 'NotoSansKR',
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: ChagokColors.ink2,
        textStyle: const TextStyle(
          fontFamily: 'NotoSansKR',
          fontSize: 12,
          fontWeight: FontWeight.w500,
        ),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: ChagokColors.ink,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ),
  );
}

void showNotice(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

class PageHeader extends StatelessWidget {
  const PageHeader({
    super.key,
    required this.title,
    this.onBack,
    this.trailing,
  });

  final String title;
  final VoidCallback? onBack;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 56,
      decoration: const BoxDecoration(
        color: ChagokColors.surface,
        border: Border(bottom: BorderSide(color: ChagokColors.line)),
      ),
      child: Row(
        children: [
          if (onBack != null)
            IconButton(
              tooltip: '뒤로',
              onPressed: onBack,
              icon: const Icon(
                Icons.chevron_left,
                size: 22,
                color: ChagokColors.ink,
              ),
            )
          else
            const SizedBox(width: 20),
          Expanded(
            child: Text(
              title,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: ChagokColors.ink,
              ),
            ),
          ),
          ?trailing,
          const SizedBox(width: 12),
        ],
      ),
    );
  }
}

class FieldLabel extends StatelessWidget {
  const FieldLabel(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Text(
      text,
      style: const TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: ChagokColors.ink2,
      ),
    ),
  );
}

/// React `ChagokLogoMark` SVG를 그대로 구현한 브랜드 심볼.
class ChagokLogoMark extends StatelessWidget {
  const ChagokLogoMark({super.key, this.size = 28});
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: size,
    height: size,
    child: CustomPaint(painter: _ChagokLogoPainter()),
  );
}

class _ChagokLogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 36.0;
    final sy = size.height / 36.0;
    canvas.save();
    canvas.scale(sx, sy);

    final orangePaint = Paint()..color = ChagokColors.accent;
    final whitePaint = Paint()..color = Colors.white;
    final navyPaint = Paint()..color = const Color(0xFF122645);
    final bluePaint = Paint()..color = const Color(0xFF2C6AB8);

    // 위치 핀
    final pin = Path()
      ..moveTo(18, 2)
      ..cubicTo(11.9, 2, 7, 6.8, 7, 12.7)
      ..cubicTo(7, 18.1, 13.2, 23.3, 16.8, 26.1)
      ..arcToPoint(
        const Offset(19.2, 26.1),
        radius: const Radius.circular(1.9),
        clockwise: false,
      )
      ..cubicTo(22.8, 23.3, 29, 18.1, 29, 12.7)
      ..cubicTo(29, 6.8, 24.1, 2, 18, 2)
      ..close();
    canvas.drawPath(pin, orangePaint);

    // 핀 내부 차량 실루엣
    final car = Path()
      ..moveTo(13.5, 9.2)
      ..cubicTo(13.9, 8.3, 14.6, 7.8, 15.6, 7.8)
      ..lineTo(20.4, 7.8)
      ..cubicTo(21.4, 7.8, 22.1, 8.3, 22.5, 9.2)
      ..lineTo(23.2, 11.0)
      ..lineTo(23.6, 11.0)
      ..cubicTo(24.3, 11.0, 24.8, 11.5, 24.8, 12.2)
      ..lineTo(24.8, 15.3)
      ..cubicTo(24.8, 15.8, 24.4, 16.2, 23.9, 16.2)
      ..lineTo(23.1, 16.2)
      ..lineTo(23.1, 16.9)
      ..cubicTo(23.1, 17.4, 22.7, 17.8, 22.2, 17.8)
      ..lineTo(21.4, 17.8)
      ..cubicTo(20.9, 17.8, 20.5, 17.4, 20.5, 16.9)
      ..lineTo(20.5, 16.2)
      ..lineTo(15.5, 16.2)
      ..lineTo(15.5, 16.9)
      ..cubicTo(15.5, 17.4, 15.1, 17.8, 14.6, 17.8)
      ..lineTo(13.8, 17.8)
      ..cubicTo(13.3, 17.8, 12.9, 17.4, 12.9, 16.9)
      ..lineTo(12.9, 16.2)
      ..lineTo(12.1, 16.2)
      ..cubicTo(11.6, 16.2, 11.2, 15.8, 11.2, 15.3)
      ..lineTo(11.2, 12.2)
      ..cubicTo(11.2, 11.5, 11.7, 11.0, 12.4, 11.0)
      ..lineTo(12.8, 11.0)
      ..close();
    canvas.drawPath(car, whitePaint);

    // 앞유리
    final windshield = Path()
      ..moveTo(14.4, 9.5)
      ..lineTo(21.6, 9.5)
      ..lineTo(22.1, 11.1)
      ..lineTo(13.9, 11.1)
      ..close();
    canvas.drawPath(windshield, orangePaint);

    // 헤드라이트 & 그릴
    canvas.drawCircle(const Offset(14.1, 13.4), 1.0, orangePaint);
    canvas.drawCircle(const Offset(21.9, 13.4), 1.0, orangePaint);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(15.8, 13.1, 4.4, 0.9),
        const Radius.circular(0.45),
      ),
      orangePaint,
    );

    // 하단 적층 주차층 바
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(9, 27.2, 18, 2),
        const Radius.circular(1),
      ),
      orangePaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(8, 29.9, 20, 2),
        const Radius.circular(1),
      ),
      navyPaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(7, 32.6, 22, 2),
        const Radius.circular(1),
      ),
      bluePaint,
    );

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class ChagokLogo extends StatelessWidget {
  const ChagokLogo({
    super.key,
    this.markSize = 32,
    this.fontSize = 20,
    this.color = ChagokColors.ink,
  });

  final double markSize;
  final double fontSize;
  final Color color;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      ChagokLogoMark(size: markSize),
      const SizedBox(width: 8),
      Text(
        'CHAGOK',
        style: TextStyle(
          fontSize: fontSize,
          fontWeight: FontWeight.w800,
          letterSpacing: 2.8,
          color: color,
          height: 1,
        ),
      ),
    ],
  );
}

class Brand extends StatelessWidget {
  const Brand({super.key});

  @override
  Widget build(BuildContext context) => const ChagokLogo(markSize: 28, fontSize: 18);
}

class ChagokDialog extends StatelessWidget {
  const ChagokDialog({super.key, required this.title, required this.child});
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => Dialog(
    backgroundColor: ChagokColors.surface,
    elevation: 0,
    insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
      side: const BorderSide(color: ChagokColors.line),
    ),
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 360),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(22, 12, 22, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  tooltip: '닫기',
                  icon: const Icon(
                    Icons.close,
                    size: 18,
                    color: ChagokColors.muted,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            child,
          ],
        ),
      ),
    ),
  );
}

Future<T?> openChagokDialog<T>(BuildContext context, Widget dialog) =>
    showDialog<T>(
      context: context,
      barrierColor: ChagokColors.ink.withValues(alpha: .45),
      builder: (_) => dialog,
    );
