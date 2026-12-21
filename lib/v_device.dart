import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// A private ID for this phone's install of V. It is used to spot when two
/// accounts are used on the same phone, so a second account cannot boost the
/// first. It is only sent to V's own server.
class VDevice {
  static String? _id;

  static Future<String> id() async {
    final cached = _id;
    if (cached != null) return cached;

    final prefs = await SharedPreferences.getInstance();
    var v = prefs.getString('v_device_id');

    if (v == null || v.length < 8) {
      final r = Random.secure();
      v = List.generate(
        16,
        (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0'),
      ).join();
      await prefs.setString('v_device_id', v);
    }

    _id = v;
    return v;
  }

  /// Tell the server this account is on this phone. Safe to call often.
  static Future<void> register() async {
    try {
      if (Supabase.instance.client.auth.currentUser == null) return;
      final device = await id();
      await Supabase.instance.client
          .rpc('register_device', params: {'p_device': device});
    } catch (_) {}
  }
}
