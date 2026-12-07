import 'dart:math' as math;

import 'package:flutter/material.dart';

/// The glass card holding Google / Phone / Email.
/// [width] is the screen width; every size inside scales from it, so the
/// card keeps the same proportions as the design on any phone.
class AuthOptionsCard extends StatelessWidget {
  const AuthOptionsCard({
    super.key,
    required this.width,
    required this.onGoogle,
    required this.onPhone,
    required this.onEmail,
  });

  final double width;
  final VoidCallback onGoogle;
  final VoidCallback onPhone;
  final VoidCallback onEmail;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white.withAlpha(10),
        borderRadius: BorderRadius.circular(width * 0.08),
        border: Border.all(color: Colors.white.withAlpha(30)),
      ),
      child: Column(
        children: [
          _OptionRow(
            width: width,
            icon: GoogleG(size: width * 0.06),
            label: 'Continue with Google',
            onTap: onGoogle,
          ),
          _RowDivider(width: width),
          _OptionRow(
            width: width,
            icon: Icon(Icons.phone, size: width * 0.058),
            label: 'Continue with Phone',
            onTap: onPhone,
          ),
          _RowDivider(width: width),
          _OptionRow(
            width: width,
            icon: Icon(Icons.mail, size: width * 0.058),
            label: 'Continue with Email',
            onTap: onEmail,
          ),
        ],
      ),
    );
  }
}

class _RowDivider extends StatelessWidget {
  const _RowDivider({required this.width});

  final double width;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: width * 0.074),
      child: Divider(height: 1, color: Colors.white.withAlpha(20)),
    );
  }
}

class _OptionRow extends StatelessWidget {
  const _OptionRow({
    required this.width,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final double width;
  final Widget icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(width * 0.08),
      child: SizedBox(
        height: width * 0.157,
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: width * 0.074),
          child: Row(
            children: [
              SizedBox(width: width * 0.06, child: Center(child: icon)),
              SizedBox(width: width * 0.075),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: width * 0.036),
                ),
              ),
              Icon(Icons.chevron_right, color: Colors.white, size: width * 0.06),
            ],
          ),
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
