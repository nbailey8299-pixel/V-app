import 'package:flutter/material.dart';

import '../style.dart';

/// Dark background with the diagonal accent streaks.
/// Drawn as simple static shapes (no blur, no animation) so it stays
/// light on low-end phones.
class VBackground extends StatelessWidget {
  const VBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        const RepaintBoundary(
          child: CustomPaint(painter: _StreakPainter()),
        ),
        child,
      ],
    );
  }
}

class _StreakPainter extends CustomPainter {
  const _StreakPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    Paint fill(double opacity) => Paint()
      ..color = VColors.accent.withAlpha((opacity * 255).round());

    Paint line(double opacity, double width) => Paint()
      ..color = VColors.accent.withAlpha((opacity * 255).round())
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round;

    Path poly(List<Offset> points) {
      final path = Path()..moveTo(points.first.dx, points.first.dy);
      for (final p in points.skip(1)) {
        path.lineTo(p.dx, p.dy);
      }
      path.close();
      return path;
    }

    void streak(Offset a, Offset b, {double strength = 1}) {
      canvas.drawLine(a, b, line(0.16 * strength, 10)); // soft glow
      canvas.drawLine(a, b, line(0.9 * strength, 2.5)); // bright core
    }

    // Soft diagonal slabs.
    canvas.drawPath(
      poly([Offset(w * 0.28, 0), Offset(w * 0.55, 0), Offset(0, h * 0.30), Offset(0, h * 0.19)]),
      fill(0.07),
    );
    canvas.drawPath(
      poly([Offset(w, h * 0.22), Offset(w, h * 0.42), Offset(w * 0.60, h * 0.64), Offset(w * 0.60, h * 0.52)]),
      fill(0.05),
    );
    canvas.drawPath(
      poly([Offset(w, h * 0.66), Offset(w, h * 0.80), Offset(w * 0.70, h), Offset(w * 0.38, h)]),
      fill(0.09),
    );

    // Bright streaks.
    streak(Offset(w * 0.28, 0), Offset(0, h * 0.19));
    streak(Offset(w * 0.18, 0), Offset(0, h * 0.115), strength: 0.45);
    streak(Offset(w, h * 0.78), Offset(w * 0.66, h));
    streak(Offset(w, h * 0.86), Offset(w * 0.78, h), strength: 0.45);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
