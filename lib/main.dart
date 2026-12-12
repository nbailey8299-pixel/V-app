import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart' hide Config;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config.dart';
import 'screens/splash_screen.dart';
import 'style.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Load the V font before the first screen, so text does not flash in a
  // different font. If the network is slow we do not wait more than 4 s.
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
    // Supabase keeps the session on the device, so this is true if the
    // person logged in before and did not log out.
    signedIn = Supabase.instance.client.auth.currentSession != null;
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
      // Always start on the splash. It then goes to Home if you are signed
      // in, or to the login screen if you are not.
      home: SplashScreen(signedIn: signedIn),
    );
  }
}
