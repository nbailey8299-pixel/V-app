import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(
    url: Config.supabaseUrl,
    anonKey: Config.supabaseAnonKey,
  );
  runApp(const VApp());
}

class VApp extends StatelessWidget {
  const VApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'V',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF0F0F14),
      ),
      home: const ConnectionTest(),
    );
  }
}

// TEMPORARY: proves the app can reach the database. Removed later.
class ConnectionTest extends StatelessWidget {
  const ConnectionTest({super.key});

  @override
  Widget build(BuildContext context) {
    final check = Supabase.instance.client
        .rpc('is_username_available', params: {'p_username': 'gamer_one'});

    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'V',
              style: TextStyle(
                fontSize: 64,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 24),
            FutureBuilder(
              future: check,
              builder: (context, snapshot) {
                String text = 'Connecting...';
                if (snapshot.hasError) {
                  text = 'Error: ${snapshot.error}';
                } else if (snapshot.hasData) {
                  text = 'Database connected (username free: ${snapshot.data})';
                }
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Text(
                    text,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white54, fontSize: 14),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}