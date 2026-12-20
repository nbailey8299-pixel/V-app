import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class OfflineCache {
  OfflineCache._();

  static const _prefix = 'v_cache_1';
  static const _outboxKey = 'outbox_actions';
  static const _mediaMapKey = 'media_local_paths';

  /// Broadcasts when outbox/cache changes so UI can show sync/offline state.
  static final StreamController<int> _changes =
      StreamController<int>.broadcast();

  static Stream<int> get changes => _changes.stream;

  static void _notify() {
    if (!_changes.isClosed) _changes.add(DateTime.now().millisecondsSinceEpoch);
  }

  static String _key(String name) {
    final uid = Supabase.instance.client.auth.currentUser?.id ?? 'guest';
    return '$_prefix:$uid:$name';
  }

  // ---------------- Core cache ----------------

  static Future<void> save(String name, Object data) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _key(name),
        jsonEncode({
          't': DateTime.now().millisecondsSinceEpoch,
          'd': data,
        }),
      );
    } catch (_) {}
  }

  /// Returns the raw cached data (existing behavior).
  static Future<dynamic> load(String name) async {
    final entry = await loadEntry(name);
    return entry?['d'];
  }

  /// Returns {'t': millis, 'd': data} or null.
  static Future<Map<String, dynamic>?> loadEntry(String name) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_key(name));
      if (raw == null) return null;
      final decoded = jsonDecode(raw);
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
      return null;
    } catch (_) {
      return null;
    }
  }

  /// True if cached entry exists and is newer than [maxAge].
  static Future<bool> isFresh(String name, Duration maxAge) async {
    final entry = await loadEntry(name);
    if (entry == null) return false;
    final t = entry['t'];
    if (t is! int) return false;
    return DateTime.now().millisecondsSinceEpoch - t <= maxAge.inMilliseconds;
  }

  /// Cache-then-network helper for screens:
  /// 1. Immediately hands cached data to [onData] (if any).
  /// 2. Runs [fetch] and updates cache + [onData] if online/successful.
  /// 3. If [fetch] fails offline, keeps cached data.
  static Future<void> cacheThenNetwork<T>({
    required String name,
    required Future<T> Function() fetch,
    required void Function(T data, {required bool fromCache}) onData,
    Duration maxAge = const Duration(minutes: 2),
  }) async {
    final cached = await load(name);
    if (cached != null) {
      try {
        onData(cached as T, fromCache: true);
      } catch (_) {}
    }

    try {
      final fresh = await fetch();
      await save(name, fresh as Object);
      onData(fresh, fromCache: false);
    } catch (_) {
      // Offline or request failed: keep showing cache.
    }
  }

  static Future<void> clearAll() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      for (final k in prefs.getKeys().toList()) {
        if (k.startsWith('$_prefix:')) await prefs.remove(k);
      }
      _notify();
    } catch (_) {}
  }

  // ---------------- Optimistic list patching ----------------

  static Future<List<Map<String, dynamic>>> loadList(String name) async {
    final raw = await load(name);
    if (raw is List) {
      return [
        for (final x in raw)
          if (x is Map) Map<String, dynamic>.from(x),
      ];
    }
    return [];
  }

  /// Prepends an item (e.g. new post/comment/message) to a cached list.
  static Future<void> prependToList(
    String name,
    Map<String, dynamic> item, {
    int maxItems = 60,
  }) async {
    final list = await loadList(name);
    list.removeWhere((e) => e['id'] != null && e['id'] == item['id']);
    list.insert(0, item);
    if (list.length > maxItems) list.removeRange(maxItems, list.length);
    await save(name, list);
    _notify();
  }

  /// Updates an item in a cached list where [match] returns true.
  static Future<void> updateListItem(
    String name,
    bool Function(Map<String, dynamic> item) match,
    Map<String, dynamic> patch,
  ) async {
    final list = await loadList(name);
    var changed = false;
    for (var i = 0; i < list.length; i++) {
      if (match(list[i])) {
        list[i] = {...list[i], ...patch};
        changed = true;
      }
    }
    if (changed) {
      await save(name, list);
      _notify();
    }
  }

  static Future<void> removeListItem(
    String name,
    bool Function(Map<String, dynamic> item) match,
  ) async {
    final list = await loadList(name);
    final before = list.length;
    list.removeWhere(match);
    if (list.length != before) {
      await save(name, list);
      _notify();
    }
  }

  // ---------------- Pending messages (legacy chat API) ----------------

  static Future<List<Map<String, dynamic>>> pending() async {
    final raw = await load('pending_messages');
    if (raw is List) {
      return [
        for (final x in raw)
          if (x is Map) Map<String, dynamic>.from(x),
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
    _notify();
  }

  static Future<void> removePending(String localId) async {
    final list = await pending();
    list.removeWhere((m) => m['_local_id'] == localId);
    await save('pending_messages', list);
    _notify();
  }

  static Future<void> updatePending(
    String localId,
    Map<String, dynamic> data,
  ) async {
    final list = await pending();
    for (var i = 0; i < list.length; i++) {
      if (list[i]['_local_id'] == localId) {
        list[i] = {...list[i], ...data};
        break;
      }
    }
    await save('pending_messages', list);
    _notify();
  }

  // ---------------- Generic Outbox (post / comment / like / status / media) ----------------

  static Future<List<Map<String, dynamic>>> outbox() async {
    final raw = await load(_outboxKey);
    if (raw is List) {
      return [
        for (final x in raw)
          if (x is Map) Map<String, dynamic>.from(x),
      ];
    }
    return [];
  }

  /// Queue any offline action.
  /// Example:
  /// queueAction(type: 'comment', payload: {'post_id': id, 'text': 'hi'});
  static Future<String> queueAction({
    required String type,
    required Map<String, dynamic> payload,
    String? localMediaPath,
  }) async {
    final list = await outbox();
    final localId =
        'act_${DateTime.now().microsecondsSinceEpoch}_${payload.hashCode}';
    list.add({
      '_local_id': localId,
      'type': type,
      'payload': payload,
      if (localMediaPath != null) 'local_media_path': localMediaPath,
      'status': 'pending',
      'attempts': 0,
      '_queued_at': DateTime.now().toIso8601String(),
    });
    await save(_outboxKey, list);
    _notify();
    return localId;
  }

  static Future<void> updateAction(
    String localId,
    Map<String, dynamic> patch,
  ) async {
    final list = await outbox();
    for (var i = 0; i < list.length; i++) {
      if (list[i]['_local_id'] == localId) {
        list[i] = {...list[i], ...patch};
        break;
      }
    }
    await save(_outboxKey, list);
    _notify();
  }

  static Future<void> removeAction(String localId) async {
    final list = await outbox();
    list.removeWhere((a) => a['_local_id'] == localId);
    await save(_outboxKey, list);
    _notify();
  }

  /// Flush queued actions oldest-first.
  /// [handler] must return true if the action succeeded and can be removed.
  /// Stops immediately if offline/error so items stay queued for next time.
  static Future<int> flushOutbox(
    Future<bool> Function(Map<String, dynamic> action) handler, {
    int maxAttempts = 5,
  }) async {
    final list = await outbox();
    if (list.isEmpty) return 0;

    var completed = 0;
    final remaining = <Map<String, dynamic>>[];

    for (final action in list) {
      final localId = action['_local_id']?.toString() ?? '';
      final attempts = (action['attempts'] as int?) ?? 0;

      if (attempts >= maxAttempts) {
        remaining.add(action); // keep for user to see/manual retry
        continue;
      }

      try {
        final ok = await handler(action);
        if (ok) {
          completed++;
        } else {
          remaining.add({...action, 'attempts': attempts + 1});
        }
      } catch (_) {
        // Likely offline/network: bump attempt count and stop early
        remaining.add({...action, 'attempts': attempts + 1});
      }
    }

    await save(_outboxKey, remaining);
    _notify();
    return completed;
  }

  static Future<int> pendingCount() async {
    final a = (await outbox()).length;
    final m = (await pending()).length;
    return a + m;
  }

  // ---------------- Media local-path registry (metadata only) ----------------
  // Stores remoteUrl -> localFilePath so offline widgets can render files.
  // Do NOT store image bytes here; SharedPreferences is for small JSON only.

  static Future<Map<String, String>> _mediaMap() async {
    final raw = await load(_mediaMapKey);
    if (raw is Map) {
      return raw.map((k, v) => MapEntry(k.toString(), v.toString()));
    }
    return {};
  }

  static Future<void> registerMediaLocalPath(
    String remoteUrl,
    String localPath,
  ) async {
    final map = await _mediaMap();
    map[remoteUrl] = localPath;
    if (map.length > 300) {
      final keep = map.entries.skip(map.length - 300);
      await save(_mediaMapKey, Map.fromEntries(keep));
    } else {
      await save(_mediaMapKey, map);
    }
  }

  static Future<String?> localPathForMedia(String remoteUrl) async {
    final map = await _mediaMap();
    return map[remoteUrl];
  }

  static Future<void> clearMediaPaths() async {
    await save(_mediaMapKey, <String, String>{});
    _notify();
  }
}