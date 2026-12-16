import 'dart:math' as math;
import 'package:flutter/material.dart';

/// ONE badge for every verified account (Official or paid): X-style smooth
/// scalloped blue seal with a crisp white check.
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
        painter: _XSealPainter(color: color),
        child: Center(
          child: Icon(
            Icons.check_rounded,
            size: size * 0.60,
            color: Colors.white,
          ),
        ),
      ),
    );
  }
}

class _XSealPainter extends CustomPainter {
  const _XSealPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;

    final cx = size.width / 2;
    final cy = size.height / 2;
    final baseR = size.width * 0.44;
    final amp = size.width * 0.065;
    const lobes = 12;
    const steps = 180;

    final path = Path();
    for (int i = 0; i <= steps; i++) {
      final t = (i / steps) * 2 * math.pi;
      final wave = math.cos(lobes * t);
      final r = baseR + amp * wave;
      final x = cx + r * math.cos(t);
      final y = cy + r * math.sin(t);
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    path.close();
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _XSealPainter oldDelegate) =>
      oldDelegate.color != color;
}

/// The badge for a profile row, or null when the person is not verified.
Widget? verifiedBadgeFor(
  Map? profile, {
  double size = 15,
  bool officialOnly = false,
}) {
  if (profile == null) return null;

  final isOfficial = profile['account_type'] == 'official';
  if (isOfficial) return VerifiedBadge(size: size);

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