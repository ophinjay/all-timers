import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// The Work Timer mark: four blocks, with a clock sweep at the top right.
class WorkTimerLogo extends StatelessWidget {
  const WorkTimerLogo({
    super.key,
    this.size = 64,
    this.sweepColor = BlocksColors.ink,
  });

  final double size;

  /// Use white on dark backgrounds.
  final Color sweepColor;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Work Timer logo',
      image: true,
      child: CustomPaint(
        size: Size.square(size),
        painter: _LogoPainter(sweepColor),
      ),
    );
  }
}

class _LogoPainter extends CustomPainter {
  const _LogoPainter(this.sweepColor);

  final Color sweepColor;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 64);
    void block(double x, double y, Color color) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, y, 30, 30),
          const Radius.circular(9),
        ),
        Paint()..color = color,
      );
    }

    block(0, 0, const Color(0xFFFF8A66));
    block(0, 34, const Color(0xFF7FE0AE));
    block(34, 34, const Color(0xFFFFD84D));
    canvas.drawPath(
      Path()
        ..moveTo(34, 30)
        ..lineTo(34, 0)
        ..arcToPoint(const Offset(64, 30), radius: const Radius.circular(30))
        ..close(),
      Paint()..color = sweepColor,
    );
  }

  @override
  bool shouldRepaint(_LogoPainter oldDelegate) =>
      oldDelegate.sweepColor != sweepColor;
}
