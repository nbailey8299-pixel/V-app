import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart' hide Config;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config.dart';
import 'screens/splash_screen.dart';
import 'style.dart';
import 'v_push.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  try {
    await GoogleFonts.pendingFonts([
      GoogleFonts.inter(fontWeight: FontWeight.w400),
      GoogleFonts.inter(fontWeight: FontWeight.w500),
      GoogleFonts.inter(fontWeight: FontWeight.w600),
      GoogleFonts.inter(fontWeight: FontWeight.w700),
    ]).timeout(const Duration(seconds: 4));
  } catch (e) {
    debugPrint('Font preload skipped: $e');
  }

  var signedIn = false;
  try {
    await Supabase.initialize(
      url: Config.supabaseUrl,
      anonKey: Config.supabaseAnonKey,
    ).timeout(const Duration(seconds: 8));

    signedIn = Supabase.instance.client.auth.currentSession != null;

    if (signedIn) {
      try {
        await Supabase.instance.client.rpc(
          'log_my_login',
          params: {'device_info': 'V mobile session'},
        ).timeout(const Duration(seconds: 3));
      } catch (_) {}
    }
  } catch (e) {
    debugPrint('Supabase init failed: $e');
  }
  runApp(VApp(signedIn: signedIn));
  VPush.start();
}

class VApp extends StatelessWidget {
  const VApp({super.key, this.signedIn = false});

  final bool signedIn;

  @override
  Widget build(BuildContext context) {
    final base = buildVTheme();
    return MaterialApp(
      title: 'V',
      debugShowCheckedModeBanner: false,
      theme: base.copyWith(
        snackBarTheme: SnackBarThemeData(
          behavior: SnackBarBehavior.floating,
          backgroundColor: const Color(0xFF1A1A1A),
          contentTextStyle: const TextStyle(
            color: Colors.white,
            fontSize: 13.5,
            fontWeight: FontWeight.w500,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: const BorderSide(color: Color(0xFF2A2A2A)),
          ),
          insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        ),
      ),
      home: SplashScreen(signedIn: signedIn),
    );
  }
}