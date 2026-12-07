import 'package:flutter/material.dart';

class VColors {
  // Pure black, as in the design pictures.
  static const background = Color(0xFF000000);
  static const textSecondary = Color(0xFF9A9AA3);

  // Accent (mint green) used for links and highlights.
  // Change this one line to restyle the whole app.
  static const accent = Color(0xFF1DE9B6);
}

ThemeData buildVTheme() {
  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    scaffoldBackgroundColor: VColors.background,
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
  );
}

/// Smooth fade between screens.
Route<T> fadeRoute<T>(Widget page) {
  return PageRouteBuilder<T>(
    pageBuilder: (_, __, ___) => page,
    transitionDuration: const Duration(milliseconds: 400),
    transitionsBuilder: (_, animation, __, child) =>
        FadeTransition(opacity: animation, child: child),
  );
}
