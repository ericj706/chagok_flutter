import 'package:material_ui/material_ui.dart';

import 'design.dart';

class ChagokLogo extends StatelessWidget {
  const ChagokLogo({super.key, this.size = 28, this.showWordmark = true});

  final double size;
  final bool showWordmark;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'CHAGOK',
    excludeSemantics: true,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        CustomPaint(size: Size.square(size), painter: _ChagokMark()),
        if (showWordmark) ...[
          const SizedBox(width: 8),
          Text(
            'CHAGOK',
            style: TextStyle(
              color: ChagokColors.ink,
              fontSize: size >= 36 ? 20 : 14,
              fontWeight: FontWeight.w800,
              letterSpacing: size >= 36 ? 2.8 : 1.96,
            ),
          ),
        ],
      ],
    ),
  );
}

// Uses the same 36 × 36 artwork as the React ChagokLogo mark.
class _ChagokMark extends CustomPainter {
  static final _pin = Path()
    ..moveTo(18, 2)
    ..cubicTo(11.9, 2, 7, 6.8, 7, 12.7)
    ..cubicTo(7, 18.1, 13.2, 23.3, 16.8, 26.1)
    ..quadraticBezierTo(18, 27.05, 19.2, 26.1)
    ..cubicTo(22.8, 23.3, 29, 18.1, 29, 12.7)
    ..cubicTo(29, 6.8, 24.1, 2, 18, 2)
    ..close();

  static final _car = Path()
    ..moveTo(13.5, 9.2)
    ..cubicTo(13.9, 8.3, 14.6, 7.8, 15.6, 7.8)
    ..lineTo(20.4, 7.8)
    ..cubicTo(21.4, 7.8, 22.1, 8.3, 22.5, 9.2)
    ..lineTo(23.2, 11)
    ..lineTo(23.6, 11)
    ..quadraticBezierTo(24.8, 11, 24.8, 12.2)
    ..lineTo(24.8, 15.3)
    ..quadraticBezierTo(24.8, 16.2, 23.9, 16.2)
    ..lineTo(23.1, 16.2)
    ..lineTo(23.1, 16.9)
    ..quadraticBezierTo(23.1, 17.8, 22.2, 17.8)
    ..lineTo(21.4, 17.8)
    ..quadraticBezierTo(20.5, 17.8, 20.5, 16.9)
    ..lineTo(20.5, 16.2)
    ..lineTo(16.3, 16.2)
    ..lineTo(16.3, 16.9)
    ..quadraticBezierTo(16.3, 17.8, 15.4, 17.8)
    ..lineTo(14.6, 17.8)
    ..quadraticBezierTo(13.7, 17.8, 13.7, 16.9)
    ..lineTo(13.7, 16.2)
    ..lineTo(12.9, 16.2)
    ..quadraticBezierTo(12, 16.2, 12, 15.3)
    ..lineTo(12, 12.2)
    ..quadraticBezierTo(12, 11, 13.2, 11)
    ..lineTo(13.6, 11)
    ..close();

  static final _windshield = Path()
    ..moveTo(14.4, 9.5)
    ..lineTo(21.6, 9.5)
    ..lineTo(22.1, 11.1)
    ..lineTo(13.9, 11.1)
    ..close();

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.shortestSide / 36;
    final accent = Paint()..color = ChagokColors.accent;
    canvas.save();
    canvas.scale(scale);
    canvas.drawPath(_pin, accent);
    canvas.drawPath(_car, Paint()..color = Colors.white);
    canvas.drawPath(_windshield, accent);
    canvas.drawCircle(const Offset(14.1, 13.4), 1, accent);
    canvas.drawCircle(const Offset(21.9, 13.4), 1, accent);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(15.8, 13.1, 4.4, 0.9),
        const Radius.circular(0.45),
      ),
      accent,
    );

    for (final (left, top, width, color) in const [
      (9.0, 27.2, 18.0, ChagokColors.accent),
      (8.0, 29.9, 20.0, Color(0xFF122645)),
      (7.0, 32.6, 22.0, Color(0xFF2C6AB8)),
    ]) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(left, top, width, 2),
          const Radius.circular(1),
        ),
        Paint()..color = color,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _ChagokMark oldDelegate) => false;
}
