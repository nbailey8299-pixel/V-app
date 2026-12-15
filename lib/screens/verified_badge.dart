import 'dart:math' as math;
import 'package:flutter/material.dart';

/// ONE badge for every verified account (Official or paid): a compact
/// X-style scalloped badge with a crisp white check on every page.
const vVerifiedBlue = Color(0xFF3B82F6);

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
        painter: _ScallopedBadgePainter(color: color),
        child: Center(
          child: Icon(
            Icons.check_rounded,
            size: size * 0.62,
            color: Colors.white,
          ),
        ),
      ),
    );
  }
}

class _ScallopedBadgePainter extends CustomPainter {
  const _ScallopedBadgePainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;

    final center = Offset(size.width / 2, size.height / 2);
    final outerRadius = size.width / 2;
    final innerRadius = outerRadius * 0.84;
    const points = 12;
    const totalSteps = points * 2;

    final path = Path();
    for (int i = 0; i < totalSteps; i++) {
      final angle = (i * math.pi / points) - (math.pi / 2);
      final r = i.isEven ? outerRadius : innerRadius;
      final x = center.dx + r * math.cos(angle);
      final y = center.dy + r * math.sin(angle);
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
  bool shouldRepaint(covariant _ScallopedBadgePainter oldDelegate) =>
      oldDelegate.color != color;
}

/// The badge for a profile row, or null when the person is not verified.
/// Set [officialOnly] to true when a screen should only show the badge for
/// official accounts (`account_type == 'official'`).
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
