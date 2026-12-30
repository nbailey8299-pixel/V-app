import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class VPush {
  static Future<void> start() async {
    if (kIsWeb) return;
    try {
      await Firebase.initializeApp();
      final fm = FirebaseMessaging.instance;
      await fm.requestPermission();
      fm.onTokenRefresh.listen(_save);
      Supabase.instance.client.auth.onAuthStateChange.listen((data) async {
        try {
          if (data.event == AuthChangeEvent.signedOut) {
            await fm.deleteToken();
          } else if (data.session != null) {
            final token = await fm.getToken();
            if (token != null) await _save(token);
          }
        } catch (e) {
          debugPrint('Push token error: $e');
        }
      });
    } catch (e) {
      debugPrint('Push setup failed: $e');
    }
  }

  static Future<void> _save(String token) async {
    final db = Supabase.instance.client;
    if (db.auth.currentUser == null) return;
    try {
      await db.rpc('save_push_token', params: {'p_token': token});
    } catch (e) {
      debugPrint('Push token not saved: $e');
    }
  }
}
