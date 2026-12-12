import 'package:flutter/material.dart';

import 'auth_landing_screen.dart';
import 'home_screen.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, this.signedIn = false});

  /// true = go to Home after the splash, false = go to the login screen.
  final bool signedIn;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..forward();

  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(milliseconds: 2200), () {
      if (!mounted) return;
      // An instant change of scene: no fade, no slide, so the V does not
      // blend into the next page.
      Navigator.of(context).pushReplacement(
        PageRouteBuilder<void>(
          transitionDuration: Duration.zero,
          reverseTransitionDuration: Duration.zero,
          pageBuilder: (context, animation, secondaryAnimation) =>
              widget.signedIn ? const HomeScreen() : const AuthLandingScreen(),
        ),
      );
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.of(context).size.width * 0.34;
    return Scaffold(
      backgroundColor: Colors.black,
      body: Center(
        child: FadeTransition(
          opacity: CurvedAnimation(parent: _controller, curve: Curves.easeOut),
          child: CustomPaint(
            size: Size(width, width / 1.5519),
            painter: _VPainter(),
          ),
        ),
      ),
    );
  }
}

class _VPainter extends CustomPainter {
  static const List<List<Offset>> _shapes = [
    [
      Offset(0.0000, 0.0024),
      Offset(0.0473, 0.0296),
      Offset(0.0932, 0.0703),
      Offset(0.1348, 0.1238),
      Offset(0.1745, 0.1917),
      Offset(0.2120, 0.2764),
      Offset(0.3937, 0.7292),
      Offset(0.4678, 0.9241),
      Offset(0.4931, 0.9992),
      Offset(0.5543, 0.8554),
      Offset(0.6541, 0.6470),
      Offset(0.8791, 0.2117),
      Offset(0.7514, 0.2572),
      Offset(0.7478, 0.2612),
      Offset(0.6238, 0.5439),
      Offset(0.4956, 0.8594),
      Offset(0.2187, 0.0016),
    ],
    [
      Offset(0.9995, 0.0008),
      Offset(0.7808, 0.0016),
      Offset(0.7174, 0.1246),
      Offset(0.5347, 0.4617),
      Offset(0.6083, 0.4265),
      Offset(0.7324, 0.1965),
      Offset(0.9192, 0.1278),
    ],
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFFEDEDEB)
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;
    for (final shape in _shapes) {
      final path = Path()
        ..moveTo(shape.first.dx * size.width, shape.first.dy * size.height);
      for (final p in shape.skip(1)) {
        path.lineTo(p.dx * size.width, p.dy * size.height);
      }
      path.close();
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _VPainter old) => false;
}
