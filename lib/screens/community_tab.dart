import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../offline_cache.dart';
import '../v_media_fast.dart';
import 'community_screen.dart';
import 'community_widgets.dart';

const _grey = Color(0xFF8E96A5);
const _soft = Color(0xFFD5DAE3);
const _green = Color(0xFF4ADE80);
const _line = Color(0xFF262A33);

final ValueNotifier<double> commBannerOpacity = ValueNotifier<double>(0.6);

Future<void> initCommBannerOpacity() async {
  final prefs = await SharedPreferences.getInstance();
  final v = prefs.getDouble('comm_banner_opacity');
  if (v != null) {
    commBannerOpacity.value = v.clamp(0.0, 1.0);
  }
}

Future<void> setCommBannerOpacity(double v) async {
  final clamped = v.clamp(0.0, 1.0);
  commBannerOpacity.value = clamped;
  final prefs = await SharedPreferences.getInstance();
  await prefs.setDouble('comm_banner_opacity', clamped);
}

class CommunityTab extends StatefulWidget {
  const CommunityTab({super.key});

  @override
  State<CommunityTab> createState() => _CommunityTabState();
}

class _CommunityTabState extends State<CommunityTab> {
  final _sb = Supabase.instance.client;

  bool _loading = true;
  bool _offline = false;
  List<Map<String, dynamic>> _mine = [];
  List<Map<String, dynamic>> _discover = [];
  final Map<String, bool> _muted = {};
  final Map<String, String> _roles = {};
  bool _suppress = false;

  bool _hideSuggestions = false;
  final Set<String> _dismissedSuggestions = {};

  @override
  void initState() {
    super.initState();
    initCommBannerOpacity();
    _loadSuggestionPrefs();
    _load();
  }

  Future<void> _loadSuggestionPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _hideSuggestions = prefs.getBool('comm_hide_suggestions') ?? false;
      _dismissedSuggestions
        ..clear()
        ..addAll(prefs.getStringList('comm_dismissed_suggestions') ?? []);
    });
  }

  Future<void> _toggleHideSuggestions() async {
    final next = !_hideSuggestions;
    setState(() => _hideSuggestions = next);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('comm_hide_suggestions', next);
  }

  Future<void> _dismissSuggestion(String id) async {
    setState(() => _dismissedSuggestions.add(id));
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
        'comm_dismissed_suggestions', _dismissedSuggestions.toList());
  }

  void _toast(String msg, {int secs = 2}) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(msg),
        backgroundColor: const Color(0xFF1A1A1A),
        duration: Duration(seconds: secs),
      ));
  }

  Future<void> _hydrateFromCache() async {
    final cachedMine = await OfflineCache.loadList('comm_mine');
    final cachedDiscover = await OfflineCache.loadList('comm_discover');
    final cachedMuted = await OfflineCache.load('comm_muted');
    final cachedRoles = await OfflineCache.load('comm_roles');

    if (!mounted) return;
    if (cachedMuted is Map) {
      _muted
        ..clear()
        ..addAll({
          for (final e in cachedMuted.entries)
            e.key.toString(): e.value == true,
        });
    }
    if (cachedRoles is Map) {
      _roles
        ..clear()
        ..addAll({
          for (final e in cachedRoles.entries) e.key.toString(): '${e.value}',
        });
    }
    if (cachedMine.isNotEmpty || cachedDiscover.isNotEmpty) {
      setState(() {
        _mine = cachedMine;
        _discover = cachedDiscover;
        _loading = false;
      });
      VMediaCache.prefetch([
        for (final c in _mine) ...[
          c['avatar_url']?.toString(),
          c['banner_url']?.toString(),
        ],
        for (final c in _discover.take(20)) ...[
          c['avatar_url']?.toString(),
          c['banner_url']?.toString(),
        ],
      ]);
    }
  }

  Future<void> _enrichBanners(List<Map<String, dynamic>> rows) async {
    final missingIds = [
      for (final c in rows)
        if ((c['banner_url'] ?? '').toString().isEmpty && c['id'] != null)
          c['id'].toString()
    ];
    if (missingIds.isEmpty) return;
    try {
      final banners = await _sb
          .from('communities')
          .select('id, banner_url')
          .inFilter('id', missingIds);
      final map = {
        for (final b in banners)
          b['id'].toString(): b['banner_url']?.toString()
      };
      for (final c in rows) {
        final id = c['id'].toString();
        if ((c['banner_url'] ?? '').toString().isEmpty &&
            map[id] != null &&
            map[id]!.isNotEmpty) {
          c['banner_url'] = map[id];
        }
      }
    } catch (_) {}
  }

  Future<void> _load() async {
    await _hydrateFromCache();
    final uid = _sb.auth.currentUser?.id;
    if (uid == null) {
      if (mounted) {
        setState(() {
          _loading = false;
          if (_mine.isEmpty && _discover.isEmpty) _offline = true;
        });
      }
      return;
    }

    if (mounted && (_mine.isNotEmpty || _discover.isNotEmpty)) {
      _loading = false;
    }

    try {
      final mem = await _sb
          .from('community_members')
          .select('community_id, muted, role')
          .eq('user_id', uid)
          .eq('status', 'active');
      final ids = <String>{};
      _muted.clear();
      _roles.clear();
      for (final r in mem) {
        final id = r['community_id'].toString();
        ids.add(id);
        _muted[id] = r['muted'] == true;
        _roles[id] = r['role'].toString();
      }

      final all = await _sb
          .from('community_overview')
          .select()
          .order('is_verified', ascending: false)
          .order('member_count', ascending: false)
          .limit(120);

      final list = [for (final r in all) Map<String, dynamic>.from(r as Map)];
      await _enrichBanners(list);

      final mine = list.where((c) => ids.contains(c['id'].toString())).toList();
      final other =
          list.where((c) => !ids.contains(c['id'].toString())).toList();

      await OfflineCache.save('comm_mine', mine);
      await OfflineCache.save('comm_discover', other);
      await OfflineCache.save('comm_muted', _muted);
      await OfflineCache.save('comm_roles', _roles);

      if (!mounted) return;
      setState(() {
        _mine = mine;
        _discover = other;
        _loading = false;
        _offline = false;
      });
      VMediaCache.prefetch([
        for (final c in mine) ...[
          c['avatar_url']?.toString(),
          c['banner_url']?.toString(),
        ],
        for (final c in other.take(20)) ...[
          c['avatar_url']?.toString(),
          c['banner_url']?.toString(),
        ],
      ]);
    } catch (e) {
      if (!mounted) return;
      if (_mine.isNotEmpty || _discover.isNotEmpty) {
        setState(() {
          _loading = false;
          _offline = true;
        });
      } else {
        setState(() {
          _loading = false;
          _offline = vIsNetworkError(e);
        });
        if (!vIsNetworkError(e)) {
          _toast('Could not load communities.');
        }
      }
    }
  }

  Future<void> _open(String id) async {
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => CommunityScreen(communityId: id),
    ));
    if (mounted) _load();
  }

  Future<void> _join(Map<String, dynamic> c) async {
    final id = c['id'].toString();
    if (c['is_private'] == true) {
      await _requestJoin(c);
      return;
    }
    try {
      try {
        await _sb.rpc('join_community', params: {'cid': id});
      } catch (_) {
        await _sb.from('community_members').insert({
          'community_id': id,
          'user_id': _sb.auth.currentUser!.id,
          'role': 'member',
          'status': 'active',
        });
      }
      if (mounted) _open(id);
    } on PostgrestException catch (e) {
      if (e.code == '23505') {
        if (mounted) _open(id);
      } else {
        _toast('Could not join: ${e.message}');
      }
    } catch (e) {
      if (vIsNetworkError(e)) {
        _toast('No connection. Try again when online.');
      } else {
        final t = e.toString();
        _toast(t.contains('removed')
            ? "You can't join this community."
            : 'Could not join. Try again.');
      }
    }
  }

  Future<void> _requestJoin(Map<String, dynamic> c) async {
    final ok = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: const Color(0xFF14171B),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheet) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                c['name'].toString(),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'This community is private. Send a request to join?',
                textAlign: TextAlign.center,
                style: TextStyle(color: _grey, fontSize: 14),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(sheet, false),
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: Color(0xFF2A2F3D)),
                      ),
                      child: const Text('Cancel',
                          style: TextStyle(color: Colors.white)),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      onPressed: () => Navigator.pop(sheet, true),
                      style: FilledButton.styleFrom(
                        backgroundColor: kCommAccent,
                        foregroundColor: Colors.black,
                      ),
                      child: const Text('Request to join'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (ok != true) return;
    try {
      await _sb.from('community_join_requests').insert({
        'community_id': c['id'],
        'user_id': _sb.auth.currentUser!.id,
        'status': 'pending',
      });
      _toast('Request sent.');
    } catch (_) {
      _toast('Could not send request.');
    }
  }

  Future<void> _toggleMute(String id) async {
    final next = !(_muted[id] ?? false);
    setState(() => _muted[id] = next);
    try {
      await _sb.rpc('set_community_muted', params: {'cid': id, 'p_muted': next});
      await OfflineCache.save('comm_muted', _muted);
    } catch (_) {
      if (mounted) setState(() => _muted[id] = !next);
      _toast('Could not update.');
    }
  }

  Future<void> _create() async {
    final ctrl = TextEditingController();
    var private = false;
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          backgroundColor: const Color(0xFF1A1A1A),
          title: const Text('New community',
              style: TextStyle(color: Colors.white, fontSize: 16)),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
              controller: ctrl,
              maxLength: 40,
              autofocus: true,
              style: const TextStyle(color: Colors.white, fontSize: 14.5),
              decoration: const InputDecoration(
                hintText: 'Community name',
                hintStyle: TextStyle(color: _grey),
                counterStyle: TextStyle(color: _grey),
              ),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              activeColor: kCommAccent,
              title: const Text('Private',
                  style: TextStyle(color: Colors.white, fontSize: 14)),
              subtitle: const Text('Hidden from discovery',
                  style: TextStyle(color: _grey, fontSize: 12)),
              value: private,
              onChanged: (v) => set(() => private = v),
            ),
          ]),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child:
                  const Text('Cancel', style: TextStyle(color: Colors.white)),
            ),
            TextButton(
              onPressed: () => Navigator.pop(
                  ctx, {'name': ctrl.text.trim(), 'private': private}),
              child: const Text('Create', style: TextStyle(color: kCommAccent)),
            ),
          ],
        ),
      ),
    );
    ctrl.dispose();
    final name = (result?['name'] ?? '').toString();
    if (result == null || name.isEmpty) return;

    try {
      final id = (await _sb.rpc('create_community', params: {'p_name': name}))
          .toString();
      if (result['private'] == true) {
        try {
          await _sb.from('communities').update({'is_private': true}).eq('id', id);
        } catch (_) {}
      }
      if (mounted) _open(id);
    } catch (_) {
      _toast('Could not create community.');
    }
  }

  Future<bool> _confirm(String title, String body, String action) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1A1A1A),
        title: Text(title,
            style: const TextStyle(color: Colors.white, fontSize: 16)),
        content:
            Text(body, style: const TextStyle(color: _grey, fontSize: 13.5)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel', style: TextStyle(color: Colors.white)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child:
                Text(action, style: const TextStyle(color: Color(0xFFF43F5E))),
          ),
        ],
      ),
    );
    return ok == true;
  }

  void _manage(Map<String, dynamic> c) {
    _suppress = true;
    final id = c['id'].toString();
    final owner = _roles[id] == 'owner';
    final muted = _muted[id] ?? false;

    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF14171B),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 14),
            Text(c['name'].toString(),
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            ListTile(
              leading: Icon(
                  muted
                      ? Icons.notifications_none
                      : Icons.notifications_off_outlined,
                  color: Colors.white),
              title: Text(muted ? 'Unmute' : 'Mute',
                  style: const TextStyle(color: Colors.white)),
              onTap: () {
                Navigator.pop(ctx);
                _toggleMute(id);
              },
            ),
            if (!owner)
              ListTile(
                leading: const Icon(Icons.logout, color: Color(0xFFF43F5E)),
                title: const Text('Exit community',
                    style: TextStyle(color: Color(0xFFF43F5E))),
                onTap: () async {
                  Navigator.pop(ctx);
                  if (!await _confirm('Exit community?',
                      'You will stop receiving messages from ${c['name']}.',
                      'Exit')) {
                    return;
                  }
                  try {
                    await _sb.rpc('leave_community', params: {'cid': id});
                    _load();
                  } catch (_) {
                    _toast('Could not exit.');
                  }
                },
              ),
            if (owner)
              ListTile(
                leading: const Icon(Icons.delete_outline,
                    color: Color(0xFFF43F5E)),
                title: const Text('Delete community',
                    style: TextStyle(color: Color(0xFFF43F5E))),
                onTap: () async {
                  Navigator.pop(ctx);
                  if (!await _confirm(
                      'Delete community?',
                      'This removes ${c['name']} and all its messages for everyone.',
                      'Delete')) {
                    return;
                  }
                  try {
                    final res = await _sb.rpc('request_delete_community',
                        params: {'p_cid': id});
                    if (res == 'scheduled') {
                      _toast('Community will delete in 24h (>50 members).');
                    }
                    _load();
                  } catch (_) {
                    _toast('Could not delete.');
                  }
                },
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Widget _label(String t) => Padding(
        padding: const EdgeInsets.fromLTRB(18, 16, 16, 10),
        child: Text(t,
            style: const TextStyle(
                color: _grey,
                fontSize: 11.5,
                letterSpacing: 0.8,
                fontWeight: FontWeight.w600)),
      );

  Widget _pill(String label, VoidCallback onTap) => GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(
            color: const Color(0xFF1B1F27),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFF2E3440)),
          ),
          child: Text(label,
              style: const TextStyle(color: Colors.white, fontSize: 12.5)),
        ),
      );

  Widget _card(Map<String, dynamic> c,
      {required bool joined, required double bannerOpacity}) {
    final id = c['id'].toString();
    final members = (c['member_count'] ?? 0) as int;
    final online = (c['online_count'] ?? 0) as int;
    final bio = (c['description'] ?? '').toString().trim();
    final banner = (c['banner_url'] ?? '').toString();
    final tags = [
      for (final t in (c['tags'] as List? ?? const [])) t.toString()
    ].take(3).toList();

    final ann = (c['last_announcement'] ?? '').toString().trim();
    final pinned = (c['pinned_body'] ?? '').toString().trim();
    final last = (c['last_body'] ?? '').toString().trim();
    final lastSender = (c['last_sender'] ?? '').toString();

    String? line2;
    if (pinned.isNotEmpty) {
      line2 = '\u{1F4CC} Pinned: $pinned';
    } else if (last.isNotEmpty) {
      line2 = '\u{1F4AC} $lastSender: $last';
    }

    final showPreview = joined || ann.isNotEmpty || line2 != null;
    final showBanner = banner.isNotEmpty && bannerOpacity > 0.01;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: _line),
            color: const Color(0xFF101218),
          ),
          child: Stack(
            children: [
              if (showBanner)
                Positioned.fill(
                  child: Opacity(
                    opacity: bannerOpacity,
                    child: VMediaImage(
                      banner,
                      fit: BoxFit.cover,
                      backgroundColor: const Color(0xFF101218),
                    ),
                  ),
                ),
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: showBanner
                          ? [
                              Color.fromRGBO(11, 13, 18,
                                  bannerOpacity > 0.75 ? 0.15 : 0.45),
                              Color.fromRGBO(11, 13, 18,
                                  bannerOpacity > 0.75 ? 0.55 : 0.82),
                              const Color.fromRGBO(11, 13, 18, 0.96),
                            ]
                          : const [
                              Color(0xFF14161D),
                              Color(0xFF0D0E13),
                            ],
                    ),
                  ),
                ),
              ),
              Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: () {
                    if (_suppress) {
                      _suppress = false;
                      return;
                    }
                    joined ? _open(id) : _join(c);
                  },
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            CommunityAvatar(
                                url: c['avatar_url']?.toString(), size: 50),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(children: [
                                    Flexible(
                                      child: Text(c['name'].toString(),
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 15,
                                              fontWeight: FontWeight.w600)),
                                    ),
                                    if (c['is_verified'] == true) ...[
                                      const SizedBox(width: 5),
                                      const VerifiedBadge(size: 14),
                                    ],
                                    if (c['is_private'] == true) ...[
                                      const SizedBox(width: 5),
                                      const Icon(Icons.lock_outline,
                                          size: 13, color: _grey),
                                    ],
                                  ]),
                                  const SizedBox(height: 2),
                                  Text(bio.isEmpty ? 'Community' : bio,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                          color: _soft, fontSize: 12.5)),
                                  const SizedBox(height: 2),
                                  Text.rich(
                                    TextSpan(children: [
                                      TextSpan(
                                          text: '${fmtCount(members)} Members'),
                                      const TextSpan(text: ' \u2022 '),
                                      TextSpan(
                                        text: '${fmtCount(online)} Online',
                                        style: TextStyle(
                                            color:
                                                online > 0 ? _green : _grey),
                                      ),
                                    ]),
                                    style: const TextStyle(
                                        color: _grey, fontSize: 12.5),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Column(children: [
                              _pill(
                                joined
                                    ? 'Enter'
                                    : (c['is_private'] == true
                                        ? 'Request'
                                        : 'Join'),
                                () => joined ? _open(id) : _join(c),
                              ),
                              if (joined) ...[
                                const SizedBox(height: 6),
                                const Text('Joined',
                                    style: TextStyle(
                                        color: _grey, fontSize: 11.5)),
                              ],
                            ]),
                          ],
                        ),
                        if (showPreview) ...[
                          const SizedBox(height: 12),
                          Container(
                              height: 1, color: const Color(0xFF22262E)),
                          const SizedBox(height: 10),
                          Text(
                            ann.isNotEmpty
                                ? '\u{1F4E2} Announcement: $ann'
                                : 'No announcements yet.',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                color: ann.isNotEmpty ? _soft : _grey,
                                fontSize: 12.5,
                                height: 1.3),
                          ),
                          if (line2 != null) ...[
                            const SizedBox(height: 6),
                            Text(line2,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    color: _grey, fontSize: 12.5)),
                          ],
                        ],
                        if (tags.isNotEmpty || joined) ...[
                          const SizedBox(height: 10),
                          Row(children: [
                            Expanded(
                              child:
                                  Wrap(spacing: 6, runSpacing: 6, children: [
                                for (final t in tags)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 10, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF1B1F27),
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                    child: Text(t,
                                        style: const TextStyle(
                                            color: _soft, fontSize: 11.5)),
                                  ),
                              ]),
                            ),
                            if (joined)
                              GestureDetector(
                                onTap: () => _toggleMute(id),
                                child: Padding(
                                  padding: const EdgeInsets.all(4),
                                  child: Icon(
                                    (_muted[id] ?? false)
                                        ? Icons.notifications_off_outlined
                                        : Icons.notifications_none,
                                    color: _grey,
                                    size: 19,
                                  ),
                                ),
                              ),
                          ]),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _discoverSquare(Map<String, dynamic> c, double bannerOpacity) {
    final id = c['id'].toString();
    final members = (c['member_count'] ?? 0) as int;
    final banner = (c['banner_url'] ?? '').toString();
    final showBanner = banner.isNotEmpty && bannerOpacity > 0.01;

    return GestureDetector(
      onTap: () => _join(c),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: Container(
          width: 140,
          margin: const EdgeInsets.only(right: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: _line),
            color: const Color(0xFF14161D),
          ),
          child: Stack(
            children: [
              if (showBanner)
                Positioned.fill(
                  child: Opacity(
                    opacity: bannerOpacity,
                    child: VMediaImage(
                      banner,
                      fit: BoxFit.cover,
                      backgroundColor: const Color(0xFF14161D),
                    ),
                  ),
                ),
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: showBanner
                          ? [
                              Color.fromRGBO(
                                  0, 0, 0, bannerOpacity > 0.75 ? 0.15 : 0.35),
                              Color.fromRGBO(15, 17, 23,
                                  bannerOpacity > 0.75 ? 0.55 : 0.85),
                              const Color(0xFA0F1117),
                            ]
                          : const [
                              Color(0xFF14161D),
                              Color(0xFF0F1117),
                            ],
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    CommunityAvatar(url: c['avatar_url']?.toString(), size: 52),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(
                            c['name'].toString(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        if (c['is_verified'] == true) ...[
                          const SizedBox(width: 4),
                          const VerifiedBadge(size: 12),
                        ],
                        if (c['is_private'] == true) ...[
                          const SizedBox(width: 4),
                          const Icon(Icons.lock_outline, size: 11, color: _grey),
                        ],
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text('${fmtCount(members)} members',
                        style: const TextStyle(color: _grey, fontSize: 11)),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 6),
                      decoration: BoxDecoration(
                        color: kCommAccent,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        c['is_private'] == true ? 'Request' : 'Join',
                        style: const TextStyle(
                          color: Colors.black,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Positioned(
                right: 4,
                top: 4,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _dismissSuggestion(id),
                  child: Container(
                    width: 24,
                    height: 24,
                    decoration: const BoxDecoration(
                      color: Color(0x99000000),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.close,
                        size: 14, color: Colors.white70),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(
        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
      );
    }

    final nothing = _mine.isEmpty && _discover.isEmpty;

    final visibleDiscover = [
      for (final c in _discover)
        if (!_dismissedSuggestions.contains(c['id'].toString())) c
    ];

    return ValueListenableBuilder<double>(
      valueListenable: commBannerOpacity,
      builder: (context, bannerOpacity, _) {
        return Stack(
          children: [
            RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.only(bottom: 96),
                children: [
                  if (_offline)
                    const Padding(
                      padding: EdgeInsets.fromLTRB(18, 8, 18, 0),
                      child: Row(children: [
                        Icon(Icons.cloud_off_rounded, size: 15, color: _grey),
                        SizedBox(width: 8),
                        Text("You're offline. Showing saved communities.",
                            style: TextStyle(color: _grey, fontSize: 12.5)),
                      ]),
                    ),
                  if (visibleDiscover.isNotEmpty) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 16, 12, 10),
                      child: Row(
                        children: [
                          const Expanded(
                            child: Text('SUGGESTED COMMUNITIES',
                                style: TextStyle(
                                    color: _grey,
                                    fontSize: 11.5,
                                    letterSpacing: 0.8,
                                    fontWeight: FontWeight.w600)),
                          ),
                          if (!_hideSuggestions)
                            GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: _toggleHideSuggestions,
                              child: const Padding(
                                padding: EdgeInsets.symmetric(
                                    horizontal: 6, vertical: 2),
                                child: Text('Hide',
                                    style: TextStyle(
                                        color: _grey, fontSize: 11.5)),
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (!_hideSuggestions)
                      SizedBox(
                        height: 182,
                        child: ListView.builder(
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          itemCount: visibleDiscover.take(8).length,
                          itemBuilder: (context, i) => _discoverSquare(
                              visibleDiscover[i], bannerOpacity),
                        ),
                      )
                    else
                      Padding(
                        padding: const EdgeInsets.fromLTRB(18, 0, 18, 8),
                        child: GestureDetector(
                          onTap: _toggleHideSuggestions,
                          child: const Text('Show suggestions',
                              style: TextStyle(
                                  color: kCommAccent, fontSize: 12.5)),
                        ),
                      ),
                  ],
                  if (_mine.isNotEmpty) ...[
                    _label('YOUR COMMUNITIES'),
                    for (final c in _mine)
                      HoldDetector(
                        onDown: () => _suppress = false,
                        onHold: () => _manage(c),
                        child: _card(c,
                            joined: true, bannerOpacity: bannerOpacity),
                      ),
                  ],
                  if (nothing)
                    Padding(
                      padding: const EdgeInsets.all(48),
                      child: Center(
                        child: Text(
                          _offline
                              ? "You're offline.\nConnect once to load communities."
                              : 'No communities yet.',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                              color: _grey, fontSize: 13, height: 1.4),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Positioned(
              right: 16,
              bottom: 16,
              child: GestureDetector(
                onTap: _create,
                child: Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color(0xFF2A3252), Color(0xFF151928)],
                    ),
                    border:
                        Border.all(color: const Color(0xFF48527A), width: 1.2),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x55000000),
                        blurRadius: 12,
                        offset: Offset(0, 4),
                      ),
                    ],
                  ),
                  child:
                      const Icon(Icons.add_rounded, color: Colors.white, size: 26),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}