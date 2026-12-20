import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class OfflineCache {
  OfflineCache._();

  static const _prefix = 'v_cache_1';

  static String _key(String name) {
    final uid = Supabase.instance.client.auth.currentUser?.id ?? 'guest';
    return '$_prefix:$uid:$name';
  }

  static Future<void> save(String name, Object data) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _key(name),
        jsonEncode({'t': DateTime.now().millisecondsSinceEpoch, 'd': data}),
      );
    } catch (_) {}
  }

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

  static Future<void> clearAll() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      for (final k in prefs.getKeys().toList()) {
        if (k.startsWith('$_prefix:')) await prefs.remove(k);
      }
    } catch (_) {}
  }

  // ---------------- Pending messages (offline send queue) ----------------

  static Future<List<Map<String, dynamic>>> pending() async {
    final raw = await load('pending_messages');
    if (raw is List) {
      return [
        for (final x in raw) Map<String, dynamic>.from(x as Map),
      ];
    }
    return [];
  }

  static Future<void> queueMessage(Map<String, dynamic> msg) async {
    final list = await pending();
    list.add({
      ...msg,
      '_local_id':
          'local_${DateTime.now().microsecondsSinceEpoch}_${msg.hashCode}',
      '_queued_at': DateTime.now().toIso8601String(),
    });
    await save('pending_messages', list);
  }

  static Future<void> removePending(String localId) async {
    final list = await pending();
    list.removeWhere((m) => m['_local_id'] == localId);
    await save('pending_messages', list);
  }

  static Future<void> updatePending(String localId, Map<String, dynamic> data) async {
    final list = await pending();
    for (var i = 0; i < list.length; i++) {
      if (list[i]['_local_id'] == localId) {
        list[i] = {...list[i], ...data};
        break;
      }
    }
    await save('pending_messages', list);
  }
}