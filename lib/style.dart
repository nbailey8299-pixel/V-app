import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class VColors {
  // Pure black background, as in the design pictures.
  static const background = Color(0xFF000000);

  // Main text: a very soft white. Pure white on pure black looks thick and
  // slightly blurry, this reads sharper. Used for all default text.
  static const text = Color(0xFFF2F2F2);

  static const textSecondary = Color(0xFF9A9AA3);

  // Accent (mint green) used for links and highlights.
  // Change this one line to restyle the whole app.
  static const accent = Color(0xFF1DE9B6);
}

/// The font every V screen uses, on every phone: Inter.
/// Change the font for the whole app by changing the word "inter" below
/// (for example to GoogleFonts.dmSansTextTheme).
TextTheme _vTextTheme(TextTheme base) {
  return GoogleFonts.interTextTheme(base).apply(
    bodyColor: VColors.text,
    displayColor: VColors.text,
  );
}

ThemeData buildVTheme() {
  final base = ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    scaffoldBackgroundColor: VColors.background,
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
  );
  return base.copyWith(
    textTheme: _vTextTheme(base.textTheme),
    primaryTextTheme: _vTextTheme(base.primaryTextTheme),
    colorScheme: base.colorScheme.copyWith(
      surface: VColors.background,
      onSurface: VColors.text,
    ),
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
