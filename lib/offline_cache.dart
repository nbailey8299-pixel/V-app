import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Returns true if [e] looks like a network/offline failure.
bool vIsNetworkError(Object? e) {
  if (e == null) return false;
  final s = e.toString().toLowerCase();
  return s.contains('socketexception') ||
      s.contains('failed host lookup') ||
      s.contains('clientexception') ||
      s.contains('connection failed') ||
      s.contains('connection closed') ||
      s.contains('network is unreachable') ||
      s.contains('no address associated') ||
      s.contains('timed out') ||
      s.contains('timeout') ||
      s.contains('offline') ||
      s.contains('xmlhttprequest');
}

class OfflineCache {
  OfflineCache._();

  static const _prefix = 'v_cache_1';
  static const _lastUidKey = 'v_cache_last_uid';
  static const _outboxKey = 'outbox_actions';
  static const _mediaMapKey = 'media_local_paths';

  static String? _lastUid;
  static Directory? _baseDir;

  // In-memory entries: key => {'t': millis, 'd': data}
  static final Map<String, Map<String, dynamic>> _mem = {};
  static final Map<String, Future<void>> _writes = {};

  static final StreamController<int> _changes =
      StreamController<int>.broadcast();

  static Stream<int> get changes => _changes.stream;

  static void _notify() {
    if (!_changes.isClosed) {
      _changes.add(DateTime.now().millisecondsSinceEpoch);
    }
  }

  static Future<String> _resolveUid() async {
    final cur = Supabase.instance.client.auth.currentUser?.id;
    if (cur != null && cur.isNotEmpty) {
      _lastUid = cur;
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_lastUidKey, cur);
      } catch (_) {}
      return cur;
    }
    if (_lastUid != null && _lastUid!.isNotEmpty) return _lastUid!;
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_lastUidKey);
      if (saved != null && saved.isNotEmpty) {
        _lastUid = saved;
        return saved;
      }
    } catch (_) {}
    return 'guest';
  }

  static Future<Directory> _dir() async {
    if (_baseDir != null && _baseDir!.existsSync()) return _baseDir!;
    try {
      final support = await getApplicationSupportDirectory();
      final d = Directory('${support.path}/v_cache');
      if (!d.existsSync()) d.createSync(recursive: true);
      _baseDir = d;
      return d;
    } catch (_) {
      final d = Directory('${Directory.systemTemp.path}/v_cache');
      if (!d.existsSync()) d.createSync(recursive: true);
      _baseDir = d;
      return d;
    }
  }

  static Future<String> _key(String name) async {
    final uid = await _resolveUid();
    return '$uid:$name';
  }

  static String _safeName(String s) => s.replaceAll(RegExp(r'[^a-zA-Z0-9_\-\.]'), '_');

  static Future<File> _fileFor(String uid, String name) async {
    final d = await _dir();
    return File('${d.path}/${_safeName(uid)}__${_safeName(name)}.json');
  }

  static Future<void> _writeFile(File f, String jsonStr) {
    final k = f.path;
    final prev = _writes[k] ?? Future<void>.value();
    final next = prev.then((_) async {
      try {
        if (!f.parent.existsSync()) f.parent.createSync(recursive: true);
        await f.writeAsString(jsonStr, flush: false);
      } catch (_) {}
    });
    _writes[k] = next;
    return next;
  }

  // ---------------- Core cache ----------------

  static Future<void> save(String name, Object data) async {
    try {
      final uid = await _resolveUid();
      final key = '$uid:$name';
      final entry = <String, dynamic>{
        't': DateTime.now().millisecondsSinceEpoch,
        'd': data,
      };
      _mem[key] = entry;
      final f = await _fileFor(uid, name);
      await _writeFile(f, jsonEncode(entry));
      _notify();
    } catch (_) {}
  }

  static Future<dynamic> load(String name) async {
    final entry = await loadEntry(name);
    return entry?['d'];
  }

  static Future<Map<String, dynamic>?> loadEntry(String name) async {
    try {
      final uid = await _resolveUid();
      final key = '$uid:$name';
      final cached = _mem[key];
      if (cached != null) return cached;

      final f = await _fileFor(uid, name);
      if (f.existsSync()) {
        try {
          final raw = await f.readAsString();
          final decoded = jsonDecode(raw);
          if (decoded is Map) {
            final entry = Map<String, dynamic>.from(decoded);
            _mem[key] = entry;
            return entry;
          }
        } catch (_) {}
      }

      // One-time migration from old SharedPreferences cache
      try {
        final prefs = await SharedPreferences.getInstance();
        final oldKey = '$_prefix:$uid:$name';
        final oldRaw = prefs.getString(oldKey);
        if (oldRaw != null) {
          final decoded = jsonDecode(oldRaw);
          if (decoded is Map) {
            final entry = Map<String, dynamic>.from(decoded);
            _mem[key] = entry;
            await _writeFile(f, jsonEncode(entry));
            return entry;
          }
        }
      } catch (_) {}

      return null;
    } catch (_) {
      return null;
    }
  }

  static Future<bool> isFresh(String name, Duration maxAge) async {
    final entry = await loadEntry(name);
    if (entry == null) return false;
    final t = entry['t'];
    if (t is! int) return false;
    return DateTime.now().millisecondsSinceEpoch - t <= maxAge.inMilliseconds;
  }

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
    } catch (_) {}
  }

  static Future<void> clearAll() async {
    try {
      final uid = await _resolveUid();
      final prefix = '$uid:';
      _mem.removeWhere((k, _) => k.startsWith(prefix));
      final d = await _dir();
      if (d.existsSync()) {
        for (final f in d.listSync()) {
          if (f is File && f.path.contains('${_safeName(uid)}__')) {
            try {
              f.deleteSync();
            } catch (_) {}
          }
        }
      }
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

  static Future<void> prependToList(
    String name,
    Map<String, dynamic> item, {
    int maxItems = 80,
  }) async {
    final list = await loadList(name);
    list.removeWhere((e) => e['id'] != null && e['id'] == item['id']);
    list.insert(0, item);
    if (list.length > maxItems) list.removeRange(maxItems, list.length);
    await save(name, list);
  }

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
    }
  }

  // ---------------- Pending messages (chat text queue) ----------------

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
  }

  static Future<void> removePending(String localId) async {
    final list = await pending();
    list.removeWhere((m) => m['_local_id'] == localId);
    await save('pending_messages', list);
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
  }

  // ---------------- Generic Outbox ----------------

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
      '_queued_at': DateTime.now().toUtc().toIso8601String(),
    });
    await save(_outboxKey, list);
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
  }

  static Future<void> removeAction(String localId) async {
    final list = await outbox();
    list.removeWhere((a) => a['_local_id'] == localId);
    await save(_outboxKey, list);
  }

  static Future<int> flushOutbox(
    Future<bool> Function(Map<String, dynamic> action) handler, {
    int maxAttempts = 999999,
  }) async {
    final list = await outbox();
    if (list.isEmpty) return 0;

    var completed = 0;
    final remaining = <Map<String, dynamic>>[];

    for (final action in list) {
      final attempts = (action['attempts'] as int?) ?? 0;
      if (attempts >= maxAttempts) {
        remaining.add(action);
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
        remaining.add({...action, 'attempts': attempts + 1});
      }
    }

    await save(_outboxKey, remaining);
    return completed;
  }

  static Future<int> pendingCount() async {
    final a = (await outbox()).length;
    final m = (await pending()).length;
    return a + m;
  }

  // ---------------- Media local-path registry ----------------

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
    if (remoteUrl.isEmpty || localPath.isEmpty) return;
    final map = await _mediaMap();
    map[remoteUrl] = localPath;
    if (map.length > 400) {
      final keep = map.entries.skip(map.length - 400);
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
  }
}