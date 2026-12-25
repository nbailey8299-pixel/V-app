import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart' hide Config;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config.dart';
import 'screens/splash_screen.dart';
import 'style.dart';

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
}

class VApp extends StatelessWidget {
  const VApp({super.key, this.signedIn = false});

  final bool signedIn;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'V',
      debugShowCheckedModeBanner: false,
      theme: buildVTheme(),
      home: SplashScreen(signedIn: signedIn),
    );
  }
}