import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'home_widgets.dart' show VAvatar;
import 'profile_screen.dart';

const _grey = Color(0xFF8A8A8A);

String _ago(String iso) {
  final t = DateTime.tryParse(iso)?.toLocal();
  if (t == null) return '';

  final d = DateTime.now().difference(t);
  if (d.inMinutes < 1) return 'now';
  if (d.inMinutes < 60) return '${d.inMinutes}m';
  if (d.inHours < 24) return '${d.inHours}h';
  return '${d.inDays}d';
}

String _text(String type) {
  switch (type) {
    case 'like':
      return 'liked your post';
    case 'comment':
      return 'commented on your post';
    case 'follow':
      return 'started following you';
    case 'message':
      return 'sent you a message';
    default:
      return 'sent you a notification';
  }
}

class NotificationsPage extends StatefulWidget {
  const NotificationsPage({super.key});

  @override
  State<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends State<NotificationsPage> {
  final _sb = Supabase.instance.client;

  late Future<List<Map<String, dynamic>>> _items = _load();

  Future<List<Map<String, dynamic>>> _load() async {
    final uid = _sb.auth.currentUser?.id;
    if (uid == null) return [];

    final rows = await _sb
        .from('notifications')
        .select(
          'id, actor_id, type, post_id, read, created_at, '
          'profiles!actor_id(username, display_name, avatar_url)',
        )
        .eq('user_id', uid)
        .order('created_at', ascending: false)
        .limit(50);

    final list = [
      for (final r in rows) Map<String, dynamic>.from(r as Map),
    ];

    // Everything is marked as read once you have opened the page.
    // The list above still remembers which ones were new.
    if (list.any((n) => n['read'] != true)) {
      try {
        await _sb
            .from('notifications')
            .update({'read': true})
            .eq('user_id', uid)
            .eq('read', false);
      } catch (_) {}
    }

    return list;
  }

  Future<void> _refresh() async {
    setState(() => _items = _load());
    try {
      await _items;
    } catch (_) {}
  }

  Widget _row(Map<String, dynamic> n) {
    final p = n['profiles'] as Map?;
    final name =
        (p?['display_name'] ?? p?['username'] ?? 'V user').toString();
    final unread = n['read'] != true;

    return InkWell(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => ProfileScreen(userId: n['actor_id'].toString()),
        ),
      ),
      child: Container(
        color: unread ? const Color(0x174F8FE8) : Colors.transparent,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            VAvatar(url: p?['avatar_url']?.toString(), size: 44),
            const SizedBox(width: 12),
            Expanded(
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: name,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    TextSpan(text: ' ${_text(n['type'].toString())}'),
                  ],
                ),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 14.5,
                  height: 1.3,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Text(
              _ago((n['created_at'] ?? '').toString()),
              style: const TextStyle(color: _grey, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
        title: const Text(
          'Notifications',
          style: TextStyle(color: Colors.white, fontSize: 17),
        ),
      ),
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: _items,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const SizedBox.shrink();
          }

          if (snap.hasError) {
            return Padding(
              padding: const EdgeInsets.all(32),
              child: Center(
                child: Text(
                  'Could not load notifications.\n\n${snap.error}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: _grey, fontSize: 12),
                ),
              ),
            );
          }

          final items = snap.data ?? [];

          if (items.isEmpty) {
            return const Center(
              child: Text(
                'No notifications yet.',
                style: TextStyle(color: _grey),
              ),
            );
          }

          return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView.builder(
              physics: const AlwaysScrollableScrollPhysics(),
              itemCount: items.length,
              itemBuilder: (context, i) => _row(items[i]),
            ),
          );
        },
      ),
    );
  }
}
