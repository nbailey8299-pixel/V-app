import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Saves copies of what the app loaded, so a screen can still show something
/// when there is no data. Every copy belongs to the signed-in account, so one
/// account never sees another account's saved data.
class OfflineCache {
  OfflineCache._();

  static const _prefix = 'v_cache_1';

  static String _key(String name) {
    final uid = Supabase.instance.client.auth.currentUser?.id ?? 'guest';
    return '$_prefix:$uid:$name';
  }

  /// Save [data] (anything jsonEncode accepts) under [name].
  static Future<void> save(String name, Object data) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _key(name),
        jsonEncode({'t': DateTime.now().millisecondsSinceEpoch, 'd': data}),
      );
    } catch (_) {}
  }

  /// The saved copy, or null if there is none.
  static Future<dynamic> load(String name) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_key(name));
      if (raw == null) return null;
      return (jsonDecode(raw) as Map)['d'];
    } catch (_) {
      return null;
    }
  }

  /// Remove every saved copy (for example when someone signs out).
  static Future<void> clearAll() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      for (final k in prefs.getKeys().toList()) {
        if (k.startsWith('$_prefix:')) await prefs.remove(k);
      }
    } catch (_) {}
  }
}
