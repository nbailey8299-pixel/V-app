import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../style.dart';

/// The glass card holding Google / Phone / Email.
class AuthOptionsCard extends StatelessWidget {
  const AuthOptionsCard({
    super.key,
    required this.onGoogle,
    required this.onPhone,
    required this.onEmail,
  });

  final VoidCallback onGoogle;
  final VoidCallback onPhone;
  final VoidCallback onEmail;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white.withAlpha(10),
        borderRadius: BorderRadius.circular(32),
        border: Border.all(color: Colors.white.withAlpha(30)),
      ),
      child: Column(
        children: [
          _OptionRow(
            icon: const GoogleG(size: 28),
            label: 'Continue with Google',
            onTap: onGoogle,
          ),
          const _RowDivider(),
          _OptionRow(
            icon: const Icon(Icons.phone, size: 26),
            label: 'Continue with Phone',
            onTap: onPhone,
          ),
          const _RowDivider(),
          _OptionRow(
            icon: const Icon(Icons.mail, size: 26),
            label: 'Continue with Email',
            onTap: onEmail,
          ),
        ],
      ),
    );
  }
}

class _RowDivider extends StatelessWidget {
  const _RowDivider();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Divider(height: 1, color: Colors.white.withAlpha(20)),
    );
  }
}

class _OptionRow extends StatelessWidget {
  const _OptionRow({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final Widget icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(32),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        child: Row(
          children: [
            SizedBox(width: 36, child: Center(child: icon)),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(left: 24),
                child: Text(label, style: const TextStyle(fontSize: 18)),
              ),
            ),
            const Icon(Icons.chevron_right, color: Colors.white),
          ],
        ),
      ),
    );
  }
}

/// Simple drawn approximation of the Google "G".
/// Swap for the official logo asset before launch.
class GoogleG extends StatelessWidget {
  const GoogleG({super.key, this.size = 28});

  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: const CustomPaint(painter: _GoogleGPainter()),
    );
  }
}

class _GoogleGPainter extends CustomPainter {
  const _GoogleGPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = size.width * 0.2;
    final rect = Rect.fromLTWH(
      stroke / 2,
      stroke / 2,
      size.width - stroke,
      size.height - stroke,
    );
    const deg = math.pi / 180;

    Paint arcPaint(Color c) => Paint()
      ..color = c
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;

    canvas.drawArc(rect, -140 * deg, 95 * deg, false, arcPaint(const Color(0xFFEA4335)));
    canvas.drawArc(rect, 135 * deg, 90 * deg, false, arcPaint(const Color(0xFFFBBC05)));
    canvas.drawArc(rect, 45 * deg, 90 * deg, false, arcPaint(const Color(0xFF34A853)));
    canvas.drawArc(rect, 0, 45 * deg, false, arcPaint(const Color(0xFF4285F4)));

    final center = size.center(Offset.zero);
    canvas.drawRect(
      Rect.fromLTRB(center.dx, center.dy - stroke / 2, size.width, center.dy + stroke / 2),
      Paint()..color = const Color(0xFF4285F4),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
