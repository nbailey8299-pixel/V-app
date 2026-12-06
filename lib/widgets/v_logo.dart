import 'package:flutter/material.dart';

/// The V logo, drawn in code so it stays sharp at any size.
class VLogo extends StatelessWidget {
  const VLogo({super.key, this.width = 120});

  final double width;

  static const double _aspect = 530 / 380;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      height: width / _aspect,
      child: CustomPaint(painter: _VLogoPainter()),
    );
  }
}

class _VLogoPainter extends CustomPainter {
  static const _left = [
    Offset(8, 13),
    Offset(107, 19),
    Offset(297, 314),
    Offset(262, 370),
    Offset(48, 30),
  ];
  static const _right = [
    Offset(515, 13),
    Offset(422, 19),
    Offset(277, 258),
    Offset(306, 300),
    Offset(472, 52),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 530;
    final sy = size.height / 380;

    Path shape(List<Offset> points) {
      final path = Path()..moveTo(points.first.dx * sx, points.first.dy * sy);
      for (final p in points.skip(1)) {
        path.lineTo(p.dx * sx, p.dy * sy);
      }
      path.close();
      return path;
    }

    final bounds = Offset.zero & size;

    final leftPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFFFFFFFF), Color(0xFFE4E4E4)],
      ).createShader(bounds);

    final rightPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topRight,
        end: Alignment.bottomLeft,
        colors: [Color(0xFFD9D9D9), Color(0xFF6E6E6E)],
      ).createShader(bounds);

    canvas.drawPath(shape(_left), leftPaint);
    canvas.drawPath(shape(_right), rightPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
