import 'package:flutter/material.dart';

import '../style.dart';
import '../widgets/v_logo.dart';
import 'auth_landing_screen.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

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
    Future.delayed(const Duration(milliseconds: 2400), () {
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        fadeRoute(const AuthLandingScreen()),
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
    return Scaffold(
      backgroundColor: Colors.black,
      body: FadeTransition(
        opacity: CurvedAnimation(parent: _controller, curve: Curves.easeOut),
        child: const _SplashContent(),
      ),
    );
  }
}

/// Layout measured from the design picture (941 px wide), so it keeps the
/// same proportions on every screen size.
class _SplashContent extends StatelessWidget {
  const _SplashContent();

  static const _tagline = 'YOUR SOCIAL GAMING APP';

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.of(context).size.width;

    final logoWidth = width * 0.2295; // V is 23% of the screen width
    final fontSize = width * 0.0269; // tagline letter size
    final targetTextWidth = width * 0.5452; // tagline is 54.5% of the width
    final gap = width * 0.0468 - fontSize * 0.2; // space between V and tagline

    final style = TextStyle(
      color: Colors.white,
      fontSize: fontSize,
      fontWeight: FontWeight.w300,
      height: 1,
    );

    // Find the letter spacing that makes the tagline exactly as wide as
    // it is in the design.
    final painter = TextPainter(
      text: TextSpan(text: _tagline, style: style),
      textDirection: TextDirection.ltr,
    )..layout();
    final spacing = (targetTextWidth - painter.width) / (_tagline.length - 1);

    return Align(
      // The whole block sits a touch below the exact centre, like the design.
      alignment: const Alignment(0, 0.016),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          VLogo(width: logoWidth),
          SizedBox(height: gap),
          Padding(
            // Cancels the extra space Flutter adds after the last letter.
            padding: EdgeInsets.only(left: spacing),
            child: Text(
              _tagline,
              maxLines: 1,
              softWrap: false,
              style: style.copyWith(letterSpacing: spacing),
            ),
          ),
        ],
      ),
    );
  }
}
