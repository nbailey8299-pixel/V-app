import 'dart:math' as math;
import 'package:flutter/material.dart';

const vVerifiedBlue = Color(0xFF1D9BF0);

class VerifiedBadge extends StatelessWidget {
  const VerifiedBadge({
    super.key,
    this.size = 15,
    this.color = vVerifiedBlue,
  });

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _XBadgePainter(color: color),
      ),
    );
  }
}

class _XBadgePainter extends CustomPainter {
  const _XBadgePainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final center = Offset(s / 2, s / 2);
    final outer = s / 2;

    // Smooth 8-scallop seal like X / Instagram / Meta
    final inner = outer * 0.875;
    const lobes = 8;
    const steps = 360;

    final seal = Path();
    for (int i = 0; i <= steps; i++) {
      final t = (i / steps) * 2 * math.pi;
      // Smooth cosine wave = soft rounded bumps, no sharp zigzag
      final wave = 0.5 + 0.5 * math.cos(lobes * t);
      final r = inner + (outer - inner) * wave;
      final x = center.dx + r * math.cos(t);
      final y = center.dy + r * math.sin(t);
      if (i == 0) {
        seal.moveTo(x, y);
      } else {
        seal.lineTo(x, y);
      }
    }
    seal.close();

    final fill = Paint()
      ..color = color
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;
    canvas.drawPath(seal, fill);

    // Bold X-style checkmark
    final check = Path()
      ..moveTo(s * 0.30, s * 0.52)
      ..lineTo(s * 0.43, s * 0.65)
      ..lineTo(s * 0.72, s * 0.34);

    final checkPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.145
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true;

    canvas.drawPath(check, checkPaint);
  }

  @override
  bool shouldRepaint(covariant _XBadgePainter oldDelegate) =>
      oldDelegate.color != color;
}

Widget? verifiedBadgeFor(
  Map? profile, {
  double size = 15,
  bool officialOnly = false,
}) {
  if (profile == null) return null;

  final isOfficial = profile['account_type'] == 'official';
  if (isOfficial) {
    return VerifiedBadge(size: size);
  }

  if (officialOnly) return null;

  if (profile['is_verified'] == true) {
    return VerifiedBadge(size: size);
  }

  final until = DateTime.tryParse('${profile['paid_verified_until']}');
  if (until != null && until.isAfter(DateTime.now())) {
    return VerifiedBadge(size: size);
  }

  return null;
}