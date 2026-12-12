import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config.dart';
import 'screens/splash_screen.dart';
import 'style.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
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
