import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({super.key});

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen> {
  final _supabase = Supabase.instance.client;

  bool _loading = true;
  String? _error;
  int _section = 0;

  String _userSearch = '';
  bool _onlineOnly = false;
  int _verifyTab = 0;
  String _postFilter = 'all';
  String _communitySearch = '';

  final Set<String> _selReports = {};
  final Set<String> _selPosts = {};
  Map<String, dynamic>? _undoSnapshot;
  String? _undoAction;
  final Set<String> _shadowBans = {};

  int _autoHideThreshold = 5;
  bool _maintenance = false;

  final List<double> _abuseSeries =
      List.generate(12, (i) => 0.2 + 0.5 * math.sin(i / 2));

  List<Map<String, dynamic>> _authUsers = [];
  List<Map<String, dynamic>> _profiles = [];
  List<Map<String, dynamic>> _presence = [];
  List<Map<String, dynamic>> _loginLogs = [];
  List<Map<String, dynamic>> _officialApps = [];
  List<Map<String, dynamic>> _reports = [];
  List<Map<String, dynamic>> _bans = [];
  List<Map<String, dynamic>> _logs = [];
  List<Map<String, dynamic>> _posts = [];
  List<Map<String, dynamic>> _communities = [];
  List<Map<String, dynamic>> _purchases = [];
  List<Map<String, dynamic>> _sponsors = [];
  List<Map<String, dynamic>> _flags = [];
  List<Map<String, dynamic>> _weights = [];
  List<Map<String, dynamic>> _boosts = [];
  List<Map<String, dynamic>> _groups = [];
  List<Map<String, dynamic>> _impersonations = [];

  static const _bg = Color(0xFF000000);
  static const _card = Color(0xFF111111);
  static const _border = Color(0xFF222222);
  static const _muted = Color(0xFF9E9E9E);
  static const _danger = Color(0xFFE53935);
  static const _warn = Color(0xFFFFB300);
  static const _ok = Color(0xFF4CAF50);

  @override
  void initState() {
    super.initState();
    _loadAll();
  }

  Future<void> _loadAll() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final authRaw = await _supabase.rpc('admin_list_auth_users');
      final profilesRaw = await _supabase
          .from('profiles')
          .select(
              'id, username, display_name, avatar_url, account_type, is_verified, verified_at, paid_verified_until, device_id')
          .limit(500);
      final presenceRaw = await _supabase
          .from('user_presence')
          .select('user_id, last_seen')
          .limit(1000);
      final loginRaw = await _supabase
          .from('user_login_logs')
          .select('user_id, provider, device_info, logged_in_at')
          .order('logged_in_at', ascending: false)
          .limit(500);
      final appsRaw = await _supabase
          .from('official_applications')
          .select('*')
          .order('created_at', ascending: false)
          .limit(100);
      final reportsRaw = await _supabase
          .from('reports')
          .select('*')
          .order('created_at', ascending: false)
          .limit(100);
      final bansRaw = await _supabase
          .from('user_bans')
          .select('*')
          .eq('is_active', true)
          .order('created_at', ascending: false)
          .limit(100);
      final logsRaw = await _supabase
          .from('admin_activity_logs')
          .select('*')
          .order('created_at', ascending: false)
          .limit(50);
      final postsRaw = await _supabase
          .from('posts')
          .select(
              'id, author_id, body, image_urls, created_at, is_flagged, moderation_status, community_id, is_sponsored, sponsor_status, sponsor_cta, link')
          .order('created_at', ascending: false)
          .limit(100);
      final commRaw = await _supabase.rpc('admin_list_communities');
      final purchRaw = await _supabase
          .from('purchases')
          .select(
              'id, user_id, product_code, amount_ngn, reference, status, paid_at, expires_at, created_at')
          .order('created_at', ascending: false)
          .limit(100);

      List<Map<String, dynamic>> sponsors = [];
      try {
        final sr = await _supabase
            .from('sponsorship_requests')
            .select('*')
            .order('created_at', ascending: false)
            .limit(100);
        sponsors = [for (final r in sr) Map<String, dynamic>.from(r as Map)];
      } catch (_) {}
      List<Map<String, dynamic>> flags = [];
      try {
        final fr = await _supabase.from('feature_flags').select('*');
        flags = [for (final r in fr) Map<String, dynamic>.from(r as Map)];
      } catch (_) {}
      List<Map<String, dynamic>> weights = [];
      try {
        final wr = await _supabase.from('algorithm_weights').select('*');
        weights = [for (final r in wr) Map<String, dynamic>.from(r as Map)];
      } catch (_) {}
      List<Map<String, dynamic>> boosts = [];
      try {
        final br = await _supabase
            .from('post_boosts')
            .select('*')
            .order('created_at', ascending: false)
            .limit(50);
        boosts = [for (final r in br) Map<String, dynamic>.from(r as Map)];
      } catch (_) {}
      List<Map<String, dynamic>> groups = [];
      try {
        final g = await _supabase
            .from('conversations')
            .select('id, name, owner_id, created_at, is_group')
            .eq('is_group', true)
            .order('created_at', ascending: false)
            .limit(100);
        groups = [for (final r in g) Map<String, dynamic>.from(r as Map)];
      } catch (_) {}
      List<Map<String, dynamic>> impersonations = [];
      try {
        final ir = await _supabase
            .from('admin_logs')
            .select('*')
            .eq('action', 'impersonate')
            .order('created_at', ascending: false)
            .limit(50);
        impersonations = [for (final r in ir) Map<String, dynamic>.from(r as Map)];
      } catch (_) {}

      bool maint = false;
      int threshold = 5;
      for (final f in flags) {
        if (f['key'] == 'maintenance') maint = f['enabled'] == true;
        if (f['key'] == 'auto_hide_reports') {
          threshold = int.tryParse('${f['value'] ?? 5}') ?? 5;
        }
      }

      if (!mounted) return;
      setState(() {
        _authUsers = List<Map<String, dynamic>>.from(authRaw as List);
        _profiles = List<Map<String, dynamic>>.from(profilesRaw);
        _presence = List<Map<String, dynamic>>.from(presenceRaw);
        _loginLogs = List<Map<String, dynamic>>.from(loginRaw);
        _officialApps = List<Map<String, dynamic>>.from(appsRaw);
        _reports = List<Map<String, dynamic>>.from(reportsRaw);
        _bans = List<Map<String, dynamic>>.from(bansRaw);
        _logs = List<Map<String, dynamic>>.from(logsRaw);
        _posts = List<Map<String, dynamic>>.from(postsRaw);
        _communities = List<Map<String, dynamic>>.from(commRaw as List);
        _purchases = List<Map<String, dynamic>>.from(purchRaw);
        _sponsors = sponsors;
        _flags = flags;
        _weights = weights;
        _boosts = boosts;
        _groups = groups;
        _impersonations = impersonations;
        _maintenance = maint;
        _autoHideThreshold = threshold;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  // ---------- helpers ----------

  Map<String, Map<String, dynamic>> get _profileById =>
      {for (final p in _profiles) p['id'].toString(): p};

  Map<String, DateTime?> get _lastSeenById {
    final map = <String, DateTime?>{};
    for (final p in _presence) {
      final id = p['user_id']?.toString() ?? '';
      final raw = p['last_seen']?.toString();
      map[id] = raw != null ? DateTime.tryParse(raw)?.toLocal() : null;
    }
    return map;
  }

  List<Map<String, dynamic>> _loginsFor(String uid) =>
      _loginLogs.where((l) => l['user_id']?.toString() == uid).toList();

  bool _isOnline(DateTime? lastSeen) =>
      lastSeen != null && DateTime.now().difference(lastSeen).inMinutes <= 5;

  bool _isInactive14d(Map<String, dynamic> authUser, DateTime? lastSeen) {
    final raw = authUser['last_sign_in_at']?.toString();
    final last =
        lastSeen ?? (raw != null ? DateTime.tryParse(raw)?.toLocal() : null);
    if (last == null) return true;
    return DateTime.now().difference(last).inDays >= 14;
  }

  bool _isOfficial(Map<String, dynamic>? prof) =>
      (prof?['account_type'] ?? '').toString() == 'official';

  List<Map<String, dynamic>> get _verifiedNormalProfiles => _profiles
      .where((p) =>
          p['is_verified'] == true &&
          p['account_type']?.toString() != 'official')
      .toList();

  List<Map<String, dynamic>> get _officialProfiles => _profiles
      .where((p) => p['account_type']?.toString() == 'official')
      .toList();

  int get _onlineCount {
    final seen = _lastSeenById;
    return _authUsers
        .where((u) => _isOnline(seen[u['user_id']?.toString()]))
        .length;
  }

  int get _inactiveCount {
    final seen = _lastSeenById;
    return _authUsers
        .where((u) => _isInactive14d(u, seen[u['user_id']?.toString()]))
        .length;
  }

  int get _pendingApps =>
      _officialApps.where((a) => (a['status'] ?? '') == 'pending').length;

  int get _openReports =>
      _reports.where((r) => (r['status'] ?? '') == 'open').length;

  int get _flaggedPosts => _posts
      .where((p) =>
          p['is_flagged'] == true ||
          (p['moderation_status'] ?? '') == 'flagged')
      .length;

  int get _pendingSponsors =>
      _sponsors.where((s) => (s['status'] ?? '') == 'pending').length;

  int get _spamAccounts {
    final map = <String, int>{};
    for (final r in _reports) {
      final uid = r['target_user_id']?.toString();
      if (uid == null || uid.isEmpty) continue;
      if ((r['status'] ?? 'open') == 'dismissed') continue;
      map[uid] = (map[uid] ?? 0) + 1;
    }
    return map.values.where((c) => c >= 20).length;
  }

  Future<void> _runAction(Future<void> Function() action, String okMsg) async {
    try {
      await action();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(okMsg), backgroundColor: _card),
      );
      await _loadAll();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error: $e'), backgroundColor: _danger),
      );
    }
  }

  void _copyUid(String uid) {
    Clipboard.setData(ClipboardData(text: uid));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('UID copied'), backgroundColor: _card),
    );
  }

  String _timeAgo(String? iso) {
    if (iso == null) return 'never';
    final dt = DateTime.tryParse(iso)?.toLocal();
    if (dt == null) return 'unknown';
    final diff = DateTime.now().difference(dt);
    if (diff.inSeconds < 60) return '${diff.inSeconds}s ago';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return '${diff.inDays}d ago';
  }

  Future<void> _promptBan(String uid, String label) async {
    final reasonCtrl = TextEditingController();
    // 0 = permanent sentinel (null can't display as selected in DropdownButton)
    int days = 7;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          backgroundColor: _card,
          title: Text('Ban $label', style: const TextStyle(color: Colors.white)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: reasonCtrl,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(
                  labelText: 'Reason',
                  labelStyle: TextStyle(color: _muted),
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<int>(
                value: days,
                dropdownColor: _card,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(
                  labelText: 'Duration',
                  labelStyle: TextStyle(color: _muted),
                ),
                items: const [
                  DropdownMenuItem(value: 1, child: Text('1 day')),
                  DropdownMenuItem(value: 7, child: Text('7 days')),
                  DropdownMenuItem(value: 30, child: Text('30 days')),
                  DropdownMenuItem(value: 0, child: Text('Permanent')),
                ],
                onChanged: (v) => setD(() => days = v ?? 7),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel', style: TextStyle(color: _muted)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: _danger),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Ban'),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true) return;
    final reason =
        reasonCtrl.text.trim().isEmpty ? 'Admin action' : reasonCtrl.text.trim();
    final durationDays = days == 0 ? null : days;
    await _runAction(
      () => _supabase.rpc('admin_ban_user', params: {
        'target_uid': uid,
        'reason': reason,
        'duration_days': durationDays,
      }),
      'User banned',
    );
  }

  Future<void> _promptOfficialNote(String appId, bool approve) async {
    final noteCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: _card,
        title: Text(approve ? 'Approve Official' : 'Reject Application',
            style: const TextStyle(color: Colors.white)),
        content: TextField(
          controller: noteCtrl,
          style: const TextStyle(color: Colors.white),
          decoration: const InputDecoration(
            labelText: 'Review note (optional)',
            labelStyle: TextStyle(color: _muted),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel', style: TextStyle(color: _muted)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
                backgroundColor: approve ? Colors.white : _danger),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(approve ? 'Approve' : 'Reject',
                style: TextStyle(
                    color: approve ? Colors.black : Colors.white)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final note = noteCtrl.text.trim().isEmpty ? null : noteCtrl.text.trim();
    await _runAction(
      () => _supabase.rpc(
          approve ? 'admin_approve_official' : 'admin_reject_official',
          params: {
            'app_id': appId,
            'note': note,
          }),
      approve ? 'Official approved' : 'Application rejected',
    );
  }

  Future<void> _dismissReport(int reportId) async {
    await _runAction(
      () async {
        await _supabase.from('reports').update({
          'status': 'dismissed',
          'resolved_by': _supabase.auth.currentUser?.id,
          'resolved_at': DateTime.now().toUtc().toIso8601String(),
        }).eq('id', reportId);
      },
      'Report dismissed',
    );
  }

  Future<void> _moderatePost(String postId, String status, bool flag) async {
    await _runAction(
      () => _supabase.rpc('admin_moderate_post', params: {
        'target_post': postId,
        'new_status': status,
        'flag': flag,
      }),
      'Post updated',
    );
  }

  Future<void> _verifyCommunity(String cid, bool verify) async {
    await _runAction(
      () => _supabase.rpc('admin_verify_community', params: {
        'target_community': cid,
        'verify': verify,
        'vtype': 'standard',
        'note': null,
      }),
      verify ? 'Community verified' : 'Community unverified',
    );
  }

  Future<void> _promptBroadcast() async {
    final msgCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: _card,
        title: const Text('Send Community Broadcast',
            style: TextStyle(color: Colors.white)),
        content: TextField(
          controller: msgCtrl,
          maxLines: 4,
          style: const TextStyle(color: Colors.white),
          decoration: const InputDecoration(
            labelText: 'Announcement message',
            labelStyle: TextStyle(color: _muted),
            hintText: 'Write your update...',
            hintStyle: TextStyle(color: _muted),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel', style: TextStyle(color: _muted)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Send Broadcast',
                style: TextStyle(color: Colors.black)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final msg = msgCtrl.text.trim();
    if (msg.isEmpty) return;
    await _runAction(
      () => _supabase.rpc('admin_broadcast', params: {'message': msg}),
      'Broadcast sent',
    );
  }

  void _showLoginHistory(String uid, String name) {
    final logs = _loginsFor(uid);
    showModalBottomSheet(
      context: context,
      backgroundColor: _card,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('$name · Login history',
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.w600)),
              const SizedBox(height: 4),
              Text('UID: $uid',
                  style: const TextStyle(
                      color: _muted, fontSize: 11, fontFamily: 'monospace')),
              const SizedBox(height: 12),
              if (logs.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: Center(
                      child: Text('No login logs yet.',
                          style: TextStyle(color: _muted))),
                )
              else
                ConstrainedBox(
                  constraints: BoxConstraints(
                      maxHeight: MediaQuery.of(ctx).size.height * 0.5),
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: logs.length,
                    separatorBuilder: (_, __) =>
                        const Divider(color: _border, height: 1),
                    itemBuilder: (_, i) {
                      final l = logs[i];
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        child: Row(
                          children: [
                            const Icon(Icons.login, color: _muted, size: 16),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                      l['device_info']?.toString() ?? 'Device',
                                      style: const TextStyle(
                                          color: Colors.white, fontSize: 13)),
                                  Text('Provider: ${l['provider'] ?? 'app'}',
                                      style: const TextStyle(
                                          color: _muted, fontSize: 11)),
                                ],
                              ),
                            ),
                            Text(_timeAgo(l['logged_in_at']?.toString()),
                                style: const TextStyle(
                                    color: _muted, fontSize: 11)),
                          ],
                        ),
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _viewImage(String url) {
    showDialog(
      context: context,
      builder: (_) => Dialog(
        backgroundColor: Colors.black,
        insetPadding: const EdgeInsets.all(12),
        child: Stack(
          children: [
            InteractiveViewer(
              minScale: 1,
              maxScale: 4,
              child: Center(
                child: Image.network(
                  url,
                  fit: BoxFit.contain,
                  errorBuilder: (_, __, ___) => const Padding(
                    padding: EdgeInsets.all(24),
                    child: Text('Could not load image',
                        style: TextStyle(color: _muted)),
                  ),
                ),
              ),
            ),
            Positioned(
              right: 8,
              top: 8,
              child: IconButton(
                icon: const Icon(Icons.close, color: Colors.white),
                onPressed: () => Navigator.pop(context),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _proofTile(String rawPath) {
    final isUrl =
        rawPath.startsWith('http://') || rawPath.startsWith('https://');
    if (isUrl) {
      return GestureDetector(
        onTap: () => _viewImage(rawPath),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: Image.network(
            rawPath,
            width: 84,
            height: 84,
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => Container(
              width: 84,
              height: 84,
              color: _bg,
              alignment: Alignment.center,
              child: const Icon(Icons.broken_image_outlined, color: _muted),
            ),
          ),
        ),
      );
    }
    return InkWell(
      onTap: () {
        Clipboard.setData(ClipboardData(text: rawPath));
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('Proof path copied'), backgroundColor: _card),
        );
      },
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: BoxDecoration(
          color: _bg,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: _border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.attach_file, color: _muted, size: 14),
            const SizedBox(width: 4),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 200),
              child: Text(rawPath,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      color: Colors.white70, fontSize: 11)),
            ),
          ],
        ),
      ),
    );
  }

  Future<bool?> _confirm(String title, String body) {
    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: _card,
        title: Text(title, style: const TextStyle(color: Colors.white)),
        content: Text(body, style: const TextStyle(color: _muted)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: _danger),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Confirm'),
          ),
        ],
      ),
    );
  }

  // ---------- shadowban / warnings / transfer / maintenance ----------

  Future<void> _shadowToggle(String uid) async {
    if (_shadowBans.contains(uid)) {
      _shadowBans.remove(uid);
      _runAction(
        () => _supabase.from('admin_logs').insert({
          'admin_id': _supabase.auth.currentUser?.id,
          'action': 'unshadowban',
          'target_type': 'user',
          'target_id': uid,
        }),
        'Shadowban removed',
      );
    } else {
      _shadowBans.add(uid);
      _runAction(
        () => _supabase.from('admin_logs').insert({
          'admin_id': _supabase.auth.currentUser?.id,
          'action': 'shadowban',
          'target_type': 'user',
          'target_id': uid,
        }),
        'User shadowbanned',
      );
    }
    setState(() {});
  }

  Future<void> _warn(String uid) async {
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: _card,
        title: const Text('Send warning',
            style: TextStyle(color: Colors.white)),
        content: TextField(
          controller: ctrl,
          style: const TextStyle(color: Colors.white),
          decoration: const InputDecoration(
            labelText: 'Warning message',
            labelStyle: TextStyle(color: _muted),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(
                backgroundColor: _warn, foregroundColor: Colors.black),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Warn'),
          ),
        ],
      ),
    );
    if (ok != true || ctrl.text.trim().isEmpty) return;
    await _runAction(
      () => _supabase.from('admin_logs').insert({
        'admin_id': _supabase.auth.currentUser?.id,
        'action': 'warn',
        'target_type': 'user',
        'target_id': uid,
        'meta': {'message': ctrl.text.trim()},
      }),
      'Warning sent',
    );
  }

  Future<void> _forceLogout(String uid) async {
    await _runAction(
      () => _supabase.rpc('admin_force_logout', params: {'p_uid': uid}),
      'Logout requested',
    );
  }

  Future<void> _impersonate(String uid) async {
    await _runAction(
      () => _supabase.from('admin_logs').insert({
        'admin_id': _supabase.auth.currentUser?.id,
        'action': 'impersonate',
        'target_type': 'user',
        'target_id': uid,
      }),
      'Impersonation logged',
    );
  }

  Future<void> _transferOwner(String cid) async {
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: _card,
        title: const Text('Transfer community owner',
            style: TextStyle(color: Colors.white)),
        content: TextField(
          controller: ctrl,
          style: const TextStyle(color: Colors.white),
          decoration: const InputDecoration(
            labelText: 'New owner UID',
            labelStyle: TextStyle(color: _muted),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(
                backgroundColor: Colors.white, foregroundColor: Colors.black),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Transfer'),
          ),
        ],
      ),
    );
    if (ok != true || ctrl.text.trim().isEmpty) return;
    await _runAction(
      () => _supabase.rpc('admin_transfer_community_owner', params: {
        'p_cid': cid,
        'p_new': ctrl.text.trim(),
      }),
      'Owner transferred',
    );
  }

  Future<void> _toggleMaintenance() async {
    final next = !_maintenance;
    setState(() => _maintenance = next);
    await _runAction(
      () => _supabase.rpc('admin_set_flag', params: {
        'p_key': 'maintenance',
        'p_enabled': next,
        'p_msg': 'We are doing maintenance. Back very soon.',
        'p_admin_only': true,
      }),
      next ? 'Maintenance mode ON' : 'Maintenance mode OFF',
    );
  }

  void _saveUndoSnapshot(String action, Map<String, dynamic> data) {
    setState(() {
      _undoAction = action;
      _undoSnapshot = data;
    });
    Future.delayed(const Duration(seconds: 60), () {
      if (mounted && _undoAction == action) {
        setState(() {
          _undoAction = null;
          _undoSnapshot = null;
        });
      }
    });
  }

  Future<void> _restoreUndo() async {
    final snap = _undoSnapshot;
    if (snap == null) return;
    await _runAction(
      () async {
        await _supabase.from('posts').insert(snap);
      },
      'Restored last action',
    );
    setState(() {
      _undoAction = null;
      _undoSnapshot = null;
    });
  }

  // ---------- build ----------

  @override
  Widget build(BuildContext context) {
    final titles = [
      'Overview',
      'Users & Online',
      'Verification',
      'Communities',
      'Posts Section',
      'Reports & Bans',
      'Sponsorships',
      'Algorithm',
      'Feature Flags',
      'Groups',
      'Purchases',
      'Activity Logs',
      'System & Health'
    ];

    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: _bg,
        foregroundColor: Colors.white,
        elevation: 0,
        title: Text(
          'V Admin · ${titles[_section]}',
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
        actions: [
          Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
              decoration: BoxDecoration(
                color: _card,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: _border),
              ),
              child: Row(
                children: [
                  Container(
                    width: 7,
                    height: 7,
                    decoration:
                        const BoxDecoration(color: _ok, shape: BoxShape.circle),
                  ),
                  const SizedBox(width: 5),
                  Text('$_onlineCount',
                      style:
                          const TextStyle(fontSize: 12, color: Colors.white)),
                ],
              ),
            ),
          ),
          IconButton(
              icon: const Icon(Icons.campaign_outlined),
              tooltip: 'Broadcast',
              onPressed: _promptBroadcast),
          IconButton(icon: const Icon(Icons.refresh), onPressed: _loadAll),
        ],
      ),
      drawer: Drawer(
        backgroundColor: _card,
        child: SafeArea(
          child: Column(
            children: [
              const Padding(
                padding: EdgeInsets.all(16),
                child: Row(
                  children: [
                    Icon(Icons.shield_outlined, color: Colors.white),
                    SizedBox(width: 10),
                    Text('V Admin',
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.w700)),
                  ],
                ),
              ),
              const Divider(color: _border, height: 1),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  children: [
                    _drawerItem(0, Icons.grid_view_rounded, 'Overview', null),
                    _drawerItem(1, Icons.group_outlined, 'Users & Online',
                        _authUsers.length),
                    _drawerItem(
                        2, Icons.verified_outlined, 'Verification', _pendingApps),
                    _drawerItem(3, Icons.diversity_3_outlined, 'Communities',
                        _communities.length),
                    _drawerItem(4, Icons.dynamic_feed_outlined, 'Posts',
                        _flaggedPosts),
                    _drawerItem(
                        5, Icons.flag_outlined, 'Reports & Bans', _openReports),
                    _drawerItem(6, Icons.campaign_rounded, 'Sponsorships',
                        _pendingSponsors),
                    _drawerItem(7, Icons.tune_rounded, 'Algorithm', null),
                    _drawerItem(
                        8, Icons.flag_circle_outlined, 'Feature Flags', null),
                    _drawerItem(9, Icons.groups_rounded, 'Groups', _groups.length),
                    _drawerItem(10, Icons.payments_outlined, 'Purchases',
                        _purchases.length),
                    _drawerItem(11, Icons.history, 'Activity Logs', null),
                    _drawerItem(12, Icons.health_and_safety_rounded,
                        'System & Health', null),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: Colors.white))
          : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.lock_outline,
                            color: _danger, size: 42),
                        const SizedBox(height: 12),
                        const Text('Admin access required',
                            style: TextStyle(
                                color: Colors.white,
                                fontSize: 18,
                                fontWeight: FontWeight.w600)),
                        const SizedBox(height: 8),
                        Text(_error!,
                            textAlign: TextAlign.center,
                            style:
                                const TextStyle(color: _muted, fontSize: 12)),
                        const SizedBox(height: 16),
                        OutlinedButton(
                            onPressed: _loadAll, child: const Text('Retry')),
                      ],
                    ),
                  ),
                )
              : IndexedStack(
                  index: _section,
                  children: [
                    _buildOverview(),
                    _buildUsers(),
                    _buildVerification(),
                    _buildCommunities(),
                    _buildPosts(),
                    _buildReportsBans(),
                    _buildSponsors(),
                    _buildAlgorithm(),
                    _buildFlags(),
                    _buildGroups(),
                    _buildPurchases(),
                    _buildLogs(),
                    _buildSystem(),
                  ],
                ),
    );
  }

  Widget _drawerItem(int idx, IconData icon, String label, int? badge) {
    final selected = _section == idx;
    return ListTile(
      leading:
          Icon(icon, color: selected ? Colors.black : Colors.white, size: 20),
      title: Text(label,
          style: TextStyle(
              color: selected ? Colors.black : Colors.white,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
              fontSize: 14)),
      trailing: badge != null && badge > 0
          ? Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                  color: _border, borderRadius: BorderRadius.circular(12)),
              child: Text('$badge',
                  style: const TextStyle(color: Colors.white, fontSize: 11)),
            )
          : null,
      tileColor: selected ? Colors.white : null,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      onTap: () {
        Navigator.pop(context);
        setState(() => _section = idx);
      },
    );
  }

  Widget _statCard(String label, String value, String sub, {Color? accent}) =>
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
            color: _card,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: _border)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: const TextStyle(color: _muted, fontSize: 12)),
            const SizedBox(height: 8),
            Text(value,
                style: TextStyle(
                    color: accent ?? Colors.white,
                    fontSize: 24,
                    fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Text(sub, style: const TextStyle(color: _muted, fontSize: 11)),
          ],
        ),
      );

  Widget _quickBtn(String label, VoidCallback onTap) => OutlinedButton(
        style: OutlinedButton.styleFrom(
          foregroundColor: Colors.white,
          side: const BorderSide(color: _border),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
        onPressed: onTap,
        child: Text(label, style: const TextStyle(fontSize: 12)),
      );

  Widget _miniBtn(String label, Color color, VoidCallback onTap) => InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
          decoration: BoxDecoration(
            color: color.withOpacity(0.15),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: color.withOpacity(0.4)),
          ),
          child: Text(label,
              style: TextStyle(
                  color: color, fontSize: 11, fontWeight: FontWeight.w600)),
        ),
      );

  Widget _panel({required String title, required Widget child}) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
            color: _card,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: _border)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title,
                style: const TextStyle(
                    color: _muted,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.6)),
            const SizedBox(height: 10),
            child,
          ],
        ),
      );

  // ---------- Overview ----------

  Widget _buildOverview() {
    return RefreshIndicator(
      onRefresh: _loadAll,
      color: Colors.white,
      backgroundColor: _card,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text('Dashboard Overview',
              style: TextStyle(
                  color: Colors.white,
                  fontSize: 22,
                  fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          const Text('Live platform pulse from Supabase',
              style: TextStyle(color: _muted, fontSize: 13)),
          const SizedBox(height: 16),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            childAspectRatio: 1.25,
            children: [
              _statCard(
                  'Total Users', '${_authUsers.length}', 'Registered accounts'),
              _statCard('Online Now', '$_onlineCount', 'Active in last 5 min',
                  accent: _ok),
              _statCard('Inactive >14d', '$_inactiveCount', 'Needs attention',
                  accent: _warn),
              _statCard('Pending Official', '$_pendingApps', 'Official apps',
                  accent: _pendingApps > 0 ? _warn : Colors.white),
              _statCard('Official Accounts', '${_officialProfiles.length}',
                  'Permanent official'),
              _statCard('Verified Normal', '${_verifiedNormalProfiles.length}',
                  'Free / Paid verified'),
              _statCard('Open Reports', '$_openReports', 'Awaiting moderation',
                  accent: _openReports > 0 ? _danger : Colors.white),
              _statCard('Active Bans', '${_bans.length}', 'Currently restricted',
                  accent: _danger),
              _statCard(
                  'Spam Signals', '$_spamAccounts', 'Accounts with 20+ reports',
                  accent: _spamAccounts > 0 ? _danger : Colors.white),
              _statCard('Pending Sponsors', '$_pendingSponsors',
                  'Sponsorship review',
                  accent: _pendingSponsors > 0 ? _warn : Colors.white),
              _statCard('Purchases', '${_purchases.length}', 'Total records'),
            ],
          ),
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
                color: _card,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: _border)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Quick Actions',
                    style: TextStyle(
                        color: Colors.white, fontWeight: FontWeight.w600)),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _quickBtn(
                        'Users & UID', () => setState(() => _section = 1)),
                    _quickBtn('Verification Queue',
                        () => setState(() => _section = 2)),
                    _quickBtn(
                        'Communities', () => setState(() => _section = 3)),
                    _quickBtn('Posts', () => setState(() => _section = 4)),
                    _quickBtn(
                        'Reports & Bans', () => setState(() => _section = 5)),
                    _quickBtn(
                        'Sponsorships', () => setState(() => _section = 6)),
                    _quickBtn('Algorithm', () => setState(() => _section = 7)),
                    _quickBtn('Flags', () => setState(() => _section = 8)),
                    _quickBtn('Groups', () => setState(() => _section = 9)),
                    _quickBtn('Purchases', () => setState(() => _section = 10)),
                    _quickBtn(
                        'Activity Logs', () => setState(() => _section = 11)),
                    _quickBtn('System & Health',
                        () => setState(() => _section = 12)),
                    _quickBtn('Broadcast', _promptBroadcast),
                  ],
                ),
              ],
            ),
          ),
          if (_undoAction != null) ...[
            const SizedBox(height: 16),
            _panel(
              title: 'UNDO LAST ACTION',
              child: Row(
                children: [
                  Expanded(
                    child: Text('Last: $_undoAction',
                        style:
                            const TextStyle(color: Colors.white, fontSize: 12)),
                  ),
                  TextButton(
                      onPressed: _restoreUndo, child: const Text('Restore')),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ---------- Users ----------

  Widget _buildUsers() {
    final profiles = _profileById;
    final seen = _lastSeenById;

    final filtered = _authUsers.where((u) {
      final uid = u['user_id']?.toString() ?? '';
      final email = (u['email'] ?? '').toString().toLowerCase();
      final prof = profiles[uid];
      final username = (prof?['username'] ?? '').toString().toLowerCase();
      final display = (prof?['display_name'] ?? '').toString().toLowerCase();
      final q = _userSearch.toLowerCase();

      final matchesSearch = q.isEmpty ||
          email.contains(q) ||
          username.contains(q) ||
          display.contains(q) ||
          uid.toLowerCase().contains(q);

      final online = _isOnline(seen[uid]);
      if (_onlineOnly && !online) return false;
      return matchesSearch;
    }).toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  style: const TextStyle(color: Colors.white, fontSize: 14),
                  decoration: InputDecoration(
                    hintText: 'Search email, username or UID...',
                    hintStyle: const TextStyle(color: _muted),
                    prefixIcon:
                        const Icon(Icons.search, color: _muted, size: 20),
                    filled: true,
                    fillColor: _card,
                    contentPadding: const EdgeInsets.symmetric(vertical: 10),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: _border),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: Colors.white),
                    ),
                  ),
                  onChanged: (v) => setState(() => _userSearch = v.trim()),
                ),
              ),
              const SizedBox(width: 8),
              FilterChip(
                label: Text(_onlineOnly ? 'Online' : 'All'),
                selected: _onlineOnly,
                selectedColor: Colors.white,
                backgroundColor: _card,
                labelStyle: TextStyle(
                    color: _onlineOnly ? Colors.black : Colors.white,
                    fontSize: 12),
                side: const BorderSide(color: _border),
                onSelected: (v) => setState(() => _onlineOnly = v),
              ),
            ],
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _loadAll,
            color: Colors.white,
            backgroundColor: _card,
            child: filtered.isEmpty
                ? ListView(children: const [
                    SizedBox(height: 80),
                    Center(
                        child: Text('No users match',
                            style: TextStyle(color: _muted))),
                  ])
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                    itemCount: filtered.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (_, i) =>
                        _userCard(filtered[i], profiles, seen),
                  ),
          ),
        ),
      ],
    );
  }

  Widget _userCard(
    Map<String, dynamic> u,
    Map<String, Map<String, dynamic>> profiles,
    Map<String, DateTime?> seen,
  ) {
    final uid = u['user_id']?.toString() ?? '';
    final email = u['email']?.toString() ?? '—';
    final prof = profiles[uid];
    final username = prof?['username']?.toString() ?? 'no_username';
    final display = prof?['display_name']?.toString() ?? username;
    final isVerified = prof?['is_verified'] == true;
    final accountType = prof?['account_type']?.toString() ?? 'normal';
    final official = accountType == 'official';
    final lastSeen = seen[uid];
    final online = _isOnline(lastSeen);
    final loginCount = _loginsFor(uid).length;

    return GestureDetector(
      onTap: () => _showUserDetail(uid),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
            color: _card,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: _border)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 18,
                  backgroundColor: _border,
                  backgroundImage: (prof?['avatar_url'] != null &&
                          prof!['avatar_url'].toString().isNotEmpty)
                      ? NetworkImage(prof['avatar_url'].toString())
                      : null,
                  child: Text(display.isNotEmpty ? display[0].toUpperCase() : 'V',
                      style: const TextStyle(color: Colors.white, fontSize: 13)),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(display,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 14)),
                          ),
                          if (isVerified) ...[
                            const SizedBox(width: 4),
                            const Icon(Icons.verified,
                                color: Colors.blue, size: 15),
                          ],
                        ],
                      ),
                      Text('@$username · $email',
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: _muted, fontSize: 11)),
                    ],
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                      color: _border, borderRadius: BorderRadius.circular(10)),
                  child: Text(
                    online ? 'Online' : _timeAgo(u['last_sign_in_at']?.toString()),
                    style: TextStyle(
                        color: online ? _ok : _muted,
                        fontSize: 10,
                        fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            InkWell(
              onTap: () => _copyUid(uid),
              borderRadius: BorderRadius.circular(8),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                decoration: BoxDecoration(
                    color: _bg,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: _border)),
                child: Row(
                  children: [
                    const Text('UID: ',
                        style: TextStyle(color: _muted, fontSize: 11)),
                    Expanded(
                      child: Text(uid,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontFamily: 'monospace')),
                    ),
                    const Icon(Icons.copy, size: 13, color: _muted),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Text(
                  official
                      ? 'Type: Official (Permanent badge)'
                      : 'Type: $accountType${isVerified ? ' · Verified' : ''}',
                  style: const TextStyle(color: _muted, fontSize: 11),
                ),
                const Spacer(),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                if (!official && !isVerified)
                  _miniBtn(
                      'Free Verify',
                      _ok,
                      () => _runAction(
                            () => _supabase.rpc('admin_verify_free',
                                params: {'target_uid': uid}),
                            'Verified free',
                          )),
                if (!official && !isVerified)
                  _miniBtn(
                      'Paid 30d',
                      _warn,
                      () => _runAction(
                            () => _supabase.rpc('admin_approve_paid_verify',
                                params: {'target_uid': uid, 'days': 30}),
                            'Paid verification 30d',
                          )),
                if (!official && isVerified)
                  _miniBtn(
                      'Unverify',
                      _muted,
                      () => _runAction(
                            () => _supabase.rpc('admin_unverify_free',
                                params: {'target_uid': uid}),
                            'Verification removed',
                          )),
                if (official)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                    decoration: BoxDecoration(
                      color: Colors.blue.withOpacity(0.15),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.blue.withOpacity(0.4)),
                    ),
                    child: const Text('Official · Verified',
                        style: TextStyle(
                            color: Colors.blue,
                            fontSize: 11,
                            fontWeight: FontWeight.w600)),
                  ),
                _miniBtn('Ban', _danger, () => _promptBan(uid, display)),
                _miniBtn('Warn', _warn, () => _warn(uid)),
                _miniBtn(_shadowBans.contains(uid) ? 'Unshadow' : 'Shadow',
                    _muted, () => _shadowToggle(uid)),
                _miniBtn('Logins ($loginCount)', _muted,
                    () => _showLoginHistory(uid, display)),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _showUserDetail(String uid) {
    final prof = _profileById[uid];
    final name =
        (prof?['display_name'] ?? prof?['username'] ?? 'User').toString();
    final userPosts =
        _posts.where((p) => p['author_id']?.toString() == uid).length;
    final userReports =
        _reports.where((r) => r['target_user_id']?.toString() == uid).length;
    final isBanned = _bans.any((b) => b['user_id']?.toString() == uid);
    final purchased =
        _purchases.where((p) => p['user_id']?.toString() == uid).toList();

    showModalBottomSheet(
      context: context,
      backgroundColor: _card,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(name,
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 17,
                      fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              Text('UID: $uid',
                  style: const TextStyle(
                      color: _muted, fontSize: 11, fontFamily: 'monospace')),
              const SizedBox(height: 12),
              _kv('Posts', '$userPosts'),
              _kv('Reports against', '$userReports'),
              _kv('Banned', isBanned ? 'Yes' : 'No'),
              _kv('Device ID', (prof?['device_id'] ?? '—').toString()),
              _kv('Purchases', '${purchased.length}'),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () {
                        Navigator.pop(ctx);
                        _forceLogout(uid);
                      },
                      child: const Text('Force logout'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () {
                        Navigator.pop(ctx);
                        _impersonate(uid);
                      },
                      child: const Text('Impersonate'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: _danger),
                  onPressed: () {
                    Navigator.pop(ctx);
                    _promptBan(uid, name);
                  },
                  child: const Text('Ban'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _kv(String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          children: [
            Expanded(
                child: Text(k,
                    style: const TextStyle(color: _muted, fontSize: 13))),
            Text(v,
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w600)),
          ],
        ),
      );

  // ---------- Verification ----------

  Widget _buildVerification() => Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Row(
              children: [
                _verifyChip('Official Apps (${_officialApps.length})', 0),
                const SizedBox(width: 8),
                _verifyChip(
                    'Verified Normal (${_verifiedNormalProfiles.length})', 1),
              ],
            ),
          ),
          Expanded(
              child: _verifyTab == 0
                  ? _buildOfficialAppsList()
                  : _buildVerifiedNormalList()),
        ],
      );

  Widget _verifyChip(String label, int index) {
    final selected = _verifyTab == index;
    return InkWell(
      onTap: () => setState(() => _verifyTab = index),
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? Colors.white : _card,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: selected ? Colors.white : _border),
        ),
        child: Text(label,
            style: TextStyle(
                color: selected ? Colors.black : Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w600)),
      ),
    );
  }

  Widget _buildOfficialAppsList() {
    if (_officialApps.isEmpty) {
      return const Center(
          child: Text('No official applications yet',
              style: TextStyle(color: _muted)));
    }
    return RefreshIndicator(
      onRefresh: _loadAll,
      color: Colors.white,
      backgroundColor: _card,
      child: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: _officialApps.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (_, i) {
          final app = _officialApps[i];
          final status = (app['status'] ?? 'pending').toString();
          final appId = app['id']?.toString() ?? '';
          final isPending = status == 'pending';
          final proofs = (app['proof_paths'] as List?) ?? const [];
          final website = (app['website'] ?? '').toString().trim();
          final note = (app['review_note'] ?? '').toString().trim();

          Color statusColor = _muted;
          if (status == 'approved') statusColor = _ok;
          if (status == 'rejected') statusColor = _danger;
          if (status == 'pending') statusColor = _warn;

          return Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
                color: _card,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: _border)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(app['org_name']?.toString() ?? 'Unknown org',
                          style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w600,
                              fontSize: 15)),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: statusColor.withOpacity(0.15),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(status.toUpperCase(),
                          style: TextStyle(
                              color: statusColor,
                              fontSize: 10,
                              fontWeight: FontWeight.w700)),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text('${app['category'] ?? ''} · ${app['contact_email'] ?? ''}',
                    style: const TextStyle(color: _muted, fontSize: 12)),
                if (website.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  InkWell(
                    onTap: () {
                      Clipboard.setData(ClipboardData(text: website));
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                            content: Text('Website copied'),
                            backgroundColor: _card),
                      );
                    },
                    child: Text('Website: $website',
                        style:
                            const TextStyle(color: Colors.blue, fontSize: 12)),
                  ),
                ],
                if ((app['description'] ?? '').toString().isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(app['description'].toString(),
                      style:
                          const TextStyle(color: Colors.white70, fontSize: 12)),
                ],
                if (proofs.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  const Text('PROOF / SCREENSHOTS',
                      style: TextStyle(
                          color: _muted,
                          fontSize: 10.5,
                          letterSpacing: 0.8,
                          fontWeight: FontWeight.w600)),
                  const SizedBox(height: 6),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    for (final raw in proofs) _proofTile(raw.toString()),
                  ]),
                ],
                if (note.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text('Review note: $note',
                      style: const TextStyle(
                          color: Colors.white70, fontSize: 11.5)),
                ],
                const SizedBox(height: 8),
                Text('Submitted ${_timeAgo(app['created_at']?.toString())}',
                    style: const TextStyle(color: _muted, fontSize: 11)),
                if (isPending) ...[
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.white,
                              foregroundColor: Colors.black),
                          onPressed: () => _promptOfficialNote(appId, true),
                          child: const Text('Approve Official'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton(
                        style: OutlinedButton.styleFrom(
                            foregroundColor: _danger,
                            side: const BorderSide(color: _danger)),
                        onPressed: () => _promptOfficialNote(appId, false),
                        child: const Text('Reject'),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildVerifiedNormalList() {
    final verified = _verifiedNormalProfiles;
    if (verified.isEmpty) {
      return const Center(
          child: Text('No verified normal accounts yet',
              style: TextStyle(color: _muted)));
    }
    return RefreshIndicator(
      onRefresh: _loadAll,
      color: Colors.white,
      backgroundColor: _card,
      child: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: verified.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (_, i) {
          final p = verified[i];
          final uid = p['id']?.toString() ?? '';
          final name = (p['display_name'] ?? p['username'] ?? 'V user').toString();
          final username = (p['username'] ?? '').toString();
          final paidUntil = p['paid_verified_until']?.toString();
          final isPaid = paidUntil != null && paidUntil.isNotEmpty;

          return Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
                color: _card,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: _border)),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 18,
                  backgroundColor: _border,
                  backgroundImage: (p['avatar_url'] != null &&
                          p['avatar_url'].toString().isNotEmpty)
                      ? NetworkImage(p['avatar_url'].toString())
                      : null,
                  child: Text(name.isNotEmpty ? name[0].toUpperCase() : 'V',
                      style: const TextStyle(color: Colors.white, fontSize: 13)),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(name,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600)),
                          ),
                          const SizedBox(width: 4),
                          const Icon(Icons.verified,
                              color: Colors.blue, size: 15),
                        ],
                      ),
                      Text(
                          '@$username · ${isPaid ? 'Paid verification' : 'Free / Admin verified'}',
                          style: const TextStyle(
                              color: _muted, fontSize: 11.5)),
                      Text('UID: $uid',
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: _muted,
                              fontSize: 10.5,
                              fontFamily: 'monospace')),
                    ],
                  ),
                ),
                _miniBtn(
                    'Unverify',
                    _muted,
                    () => _runAction(
                          () => _supabase.rpc('admin_unverify_free',
                              params: {'target_uid': uid}),
                          'Verification removed',
                        )),
              ],
            ),
          );
        },
      ),
    );
  }

  // ---------- Communities ----------

  Widget _buildCommunities() {
    final profiles = _profileById;
    final filtered = _communities.where((c) {
      final q = _communitySearch.toLowerCase();
      if (q.isEmpty) return true;
      return (c['name'] ?? '').toString().toLowerCase().contains(q);
    }).toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: TextField(
            style: const TextStyle(color: Colors.white, fontSize: 14),
            decoration: InputDecoration(
              hintText: 'Search communities...',
              hintStyle: const TextStyle(color: _muted),
              prefixIcon: const Icon(Icons.search, color: _muted, size: 20),
              filled: true,
              fillColor: _card,
              contentPadding: const EdgeInsets.symmetric(vertical: 10),
              enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: _border)),
              focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: Colors.white)),
            ),
            onChanged: (v) => setState(() => _communitySearch = v.trim()),
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _loadAll,
            color: Colors.white,
            backgroundColor: _card,
            child: filtered.isEmpty
                ? ListView(children: const [
                    SizedBox(height: 80),
                    Center(
                        child: Text('No communities found',
                            style: TextStyle(color: _muted))),
                  ])
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                    itemCount: filtered.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (_, i) {
                      final c = filtered[i];
                      final cid = c['id']?.toString() ?? '';
                      final name = c['name']?.toString() ?? 'Untitled';
                      final ownerId = c['owner_id']?.toString() ?? '';
                      final owner = profiles[ownerId];
                      final ownerName = owner?['display_name']?.toString() ??
                          owner?['username']?.toString() ??
                          'Unknown owner';
                      final verified = c['is_verified'] == true;
                      final vtype = c['verification_type']?.toString();
                      final isPrivate = c['is_private'] == true;

                      return Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                            color: _card,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: _border)),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Row(
                                    children: [
                                      Flexible(
                                        child: Text(name,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                                color: Colors.white,
                                                fontWeight: FontWeight.w600,
                                                fontSize: 15)),
                                      ),
                                      if (verified) ...[
                                        const SizedBox(width: 5),
                                        const Icon(Icons.verified,
                                            color: Colors.blue, size: 15),
                                      ],
                                    ],
                                  ),
                                ),
                                if (isPrivate)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 7, vertical: 3),
                                    decoration: BoxDecoration(
                                        color: _border,
                                        borderRadius: BorderRadius.circular(8)),
                                    child: const Text('Private',
                                        style: TextStyle(
                                            color: _muted, fontSize: 10)),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text('Owner: $ownerName',
                                style: const TextStyle(
                                    color: _muted, fontSize: 12)),
                            if (verified && vtype != null)
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Text('Verification: $vtype',
                                    style: const TextStyle(
                                        color: _ok, fontSize: 11)),
                              ),
                            const SizedBox(height: 4),
                            Text(
                                'Created ${_timeAgo(c['created_at']?.toString())}',
                                style: const TextStyle(
                                    color: _muted, fontSize: 11)),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                if (!verified)
                                  _miniBtn('Verify', _ok,
                                      () => _verifyCommunity(cid, true)),
                                if (verified)
                                  _miniBtn('Unverify', _muted,
                                      () => _verifyCommunity(cid, false)),
                                _miniBtn('Transfer', _warn,
                                    () => _transferOwner(cid)),
                                _miniBtn('Delete', _danger, () async {
                                  final ok = await _confirm(
                                      'Delete community?',
                                      'This removes $name and its content.');
                                  if (ok != true) return;
                                  await _runAction(
                                    () => _supabase.rpc(
                                        'admin_delete_community',
                                        params: {'p_cid': cid}),
                                    'Community deleted',
                                  );
                                }),
                              ],
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ),
      ],
    );
  }

  // ---------- Posts ----------

  Widget _buildPosts() {
    final profiles = _profileById;
    final filtered = _posts.where((p) {
      final flagged = p['is_flagged'] == true ||
          (p['moderation_status'] ?? '') == 'flagged';
      final status = (p['moderation_status'] ?? 'published').toString();
      if (_postFilter == 'flagged') return flagged;
      if (_postFilter == 'published') return !flagged && status == 'published';
      return true;
    }).toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Row(
            children: [
              _postChip('All', 'all'),
              const SizedBox(width: 8),
              _postChip('Published', 'published'),
              const SizedBox(width: 8),
              _postChip('Flagged', 'flagged'),
              const Spacer(),
              if (_selPosts.isNotEmpty)
                _miniBtn(
                    'Delete Selected (${_selPosts.length})', _danger, () async {
                  final ok = await _confirm('Delete ${_selPosts.length} posts?',
                      'This cannot be undone.');
                  if (ok != true) return;
                  await _runAction(
                    () => _supabase
                        .from('posts')
                        .delete()
                        .inFilter('id', _selPosts.toList()),
                    'Selected posts deleted',
                  );
                  setState(() => _selPosts.clear());
                }),
            ],
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _loadAll,
            color: Colors.white,
            backgroundColor: _card,
            child: filtered.isEmpty
                ? ListView(children: const [
                    SizedBox(height: 80),
                    Center(
                        child: Text('No posts in this filter',
                            style: TextStyle(color: _muted))),
                  ])
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                    itemCount: filtered.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (_, i) {
                      final p = filtered[i];
                      final pid = p['id']?.toString() ?? '';
                      final authorId = p['author_id']?.toString() ?? '';
                      final author = profiles[authorId];
                      final authorName = author?['display_name']?.toString() ??
                          author?['username']?.toString() ??
                          'Unknown';
                      final body = (p['body'] ?? '').toString();
                      final flagged = p['is_flagged'] == true ||
                          (p['moderation_status'] ?? '') == 'flagged';
                      final status =
                          (p['moderation_status'] ?? 'published').toString();
                      final removed = status == 'removed';
                      final sponsored = p['is_sponsored'] == true;

                      return Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                            color: _card,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: _border)),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Checkbox(
                                  value: _selPosts.contains(pid),
                                  onChanged: (v) => setState(() {
                                    if (v == true) {
                                      _selPosts.add(pid);
                                    } else {
                                      _selPosts.remove(pid);
                                    }
                                  }),
                                ),
                                Expanded(
                                  child: Text(authorName,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.w600,
                                          fontSize: 14)),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: removed
                                        ? _danger.withOpacity(0.15)
                                        : flagged
                                            ? _warn.withOpacity(0.15)
                                            : sponsored
                                                ? Colors.purple.withOpacity(0.15)
                                                : _ok.withOpacity(0.15),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text(
                                    removed
                                        ? 'REMOVED'
                                        : flagged
                                            ? 'FLAGGED'
                                            : sponsored
                                                ? 'SPONSORED'
                                                : 'PUBLISHED',
                                    style: TextStyle(
                                      color: removed
                                          ? _danger
                                          : flagged
                                              ? _warn
                                              : sponsored
                                                  ? Colors.purpleAccent
                                                  : _ok,
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(body.isEmpty ? '(no text)' : body,
                                maxLines: 4,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    color: Colors.white70, fontSize: 12.5)),
                            const SizedBox(height: 6),
                            Text(_timeAgo(p['created_at']?.toString()),
                                style: const TextStyle(
                                    color: _muted, fontSize: 11)),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                if (flagged || removed)
                                  _miniBtn('Approve', _ok,
                                      () => _moderatePost(pid, 'published', false)),
                                if (!flagged && !removed)
                                  _miniBtn('Flag Spam', _warn,
                                      () => _moderatePost(pid, 'flagged', true)),
                                if (!removed)
                                  _miniBtn('Remove', _danger,
                                      () => _moderatePost(pid, 'removed', true)),
                                _miniBtn('Delete', _danger, () async {
                                  final ok = await _confirm('Delete post?',
                                      'This removes the post permanently.');
                                  if (ok != true) return;
                                  _saveUndoSnapshot('delete_post_$pid', p);
                                  await _runAction(
                                      () => _supabase
                                          .from('posts')
                                          .delete()
                                          .eq('id', pid),
                                      'Deleted');
                                }),
                              ],
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ),
      ],
    );
  }

  Widget _postChip(String label, String value) {
    final selected = _postFilter == value;
    return InkWell(
      onTap: () => setState(() => _postFilter = value),
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? Colors.white : _card,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: selected ? Colors.white : _border),
        ),
        child: Text(label,
            style: TextStyle(
                color: selected ? Colors.black : Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w600)),
      ),
    );
  }

  // ---------- Reports & Bans ----------

  Widget _buildReportsBans() {
    return RefreshIndicator(
      onRefresh: _loadAll,
      color: Colors.white,
      backgroundColor: _card,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              const Text('Reports Queue',
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w700)),
              const Spacer(),
              if (_selReports.isNotEmpty)
                _miniBtn(
                    'Dismiss Selected (${_selReports.length})', _muted, () async {
                  final ids = _selReports
                      .map((e) => int.tryParse(e))
                      .whereType<int>()
                      .toList();
                  if (ids.isEmpty) return;
                  await _runAction(
                    () async {
                      await _supabase.from('reports').update({
                        'status': 'dismissed',
                        'resolved_by': _supabase.auth.currentUser?.id,
                        'resolved_at': DateTime.now().toUtc().toIso8601String(),
                      }).inFilter('id', ids);
                    },
                    'Selected reports dismissed',
                  );
                  setState(() => _selReports.clear());
                }),
            ],
          ),
          const SizedBox(height: 10),
          if (_reports.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Text('No reports yet', style: TextStyle(color: _muted)),
            )
          else
            ..._reports.map((r) {
              final id = r['id'];
              final status = (r['status'] ?? 'open').toString();
              final severity = (r['severity'] ?? 'medium').toString();
              final targetType = r['target_type']?.toString() ?? 'unknown';
              final reason = r['reason']?.toString() ?? '';
              final details = r['details']?.toString() ?? '';
              final targetUser = r['target_user_id']?.toString();
              final sevColor =
                  severity == 'high' ? _danger : severity == 'medium' ? _warn : _muted;

              return Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                    color: _card,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: _border)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Checkbox(
                          value: _selReports.contains(id.toString()),
                          onChanged: (v) => setState(() {
                            if (v == true) {
                              _selReports.add(id.toString());
                            } else {
                              _selReports.remove(id.toString());
                            }
                          }),
                        ),
                        Text('#${id.toString()}',
                            style: const TextStyle(
                                color: _muted, fontSize: 12)),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(
                            color: sevColor.withOpacity(0.15),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(severity.toUpperCase(),
                              style: TextStyle(
                                  color: sevColor,
                                  fontSize: 9,
                                  fontWeight: FontWeight.w700)),
                        ),
                        const Spacer(),
                        Text(status.toUpperCase(),
                            style: const TextStyle(
                                color: _muted, fontSize: 10)),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text('$targetType · $reason',
                        style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w600,
                            fontSize: 14)),
                    if (details.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(details,
                          style:
                              const TextStyle(color: _muted, fontSize: 12)),
                    ],
                    if (status == 'open') ...[
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          _miniBtn('Dismiss', _muted,
                              () => _dismissReport(id as int)),
                          if (targetUser != null)
                            _miniBtn('Ban User', _danger,
                                () => _promptBan(targetUser, 'reported user')),
                        ],
                      ),
                    ],
                  ],
                ),
              );
            }),
          const SizedBox(height: 24),
          const Text('Active Bans',
              style: TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.w700)),
          const SizedBox(height: 10),
          if (_bans.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Text('No active bans', style: TextStyle(color: _muted)),
            )
          else
            ..._bans.map((b) {
              final uid = b['user_id']?.toString() ?? '';
              final reason = b['reason']?.toString() ?? '';
              final days = b['duration_days'];
              final durLabel = days == null ? 'Permanent' : '$days days';
              return Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                    color: _card,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: _border)),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('UID: $uid',
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontFamily: 'monospace')),
                          const SizedBox(height: 4),
                          Text('$reason · $durLabel',
                              style: const TextStyle(
                                  color: _muted, fontSize: 12)),
                        ],
                      ),
                    ),
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(
                          foregroundColor: _ok,
                          side: const BorderSide(color: _ok)),
                      onPressed: () => _runAction(
                        () => _supabase.rpc('admin_unban_user',
                            params: {'target_uid': uid}),
                        'User unbanned',
                      ),
                      child: const Text('Unban', style: TextStyle(fontSize: 11)),
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }

  // ---------- Sponsorships ----------

  Widget _buildSponsors() {
    if (_sponsors.isEmpty) {
      return const Center(
          child: Text('No sponsorships yet', style: TextStyle(color: _muted)));
    }
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _sponsors.length,
      itemBuilder: (_, i) {
        final s = _sponsors[i];
        final id = s['id'].toString();
        final status = (s['status'] ?? 'pending').toString();
        final color =
            status == 'approved' ? _ok : status == 'rejected' ? _danger : _warn;
        final cta = (s['cta'] ?? 'Visit').toString();
        final objective = (s['objective'] ?? '—').toString();
        final dur = (s['duration'] ?? '—').toString();
        final targetGame = (s['target_game'] ?? '').toString();
        final targetCountry = (s['target_country'] ?? '').toString();

        return Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
              color: _card,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: _border)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text('Sponsorship ${s['post_id']}',
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.w700)),
                  const Spacer(),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: color.withOpacity(0.15),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(status.toUpperCase(),
                        style: TextStyle(
                            color: color,
                            fontSize: 10,
                            fontWeight: FontWeight.w700)),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text('CTA: $cta · Objective: $objective · Duration: $dur',
                  style: const TextStyle(color: _muted, fontSize: 12)),
              if (targetGame.isNotEmpty || targetCountry.isNotEmpty)
                Text(
                    'Target: ${targetGame.isEmpty ? 'any' : targetGame} · ${targetCountry.isEmpty ? 'any' : targetCountry}',
                    style: const TextStyle(color: _muted, fontSize: 12)),
              const SizedBox(height: 10),
              if (status == 'pending')
                Row(
                  children: [
                    Expanded(
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                            backgroundColor: _ok, foregroundColor: Colors.black),
                        onPressed: () => _runAction(
                          () => _supabase.rpc('admin_approve_sponsorship',
                              params: {'p_id': id}),
                          'Approved',
                        ),
                        child: const Text('Approve'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                            foregroundColor: _danger,
                            side: const BorderSide(color: _danger)),
                        onPressed: () => _runAction(
                          () => _supabase.rpc('admin_reject_sponsorship',
                              params: {'p_id': id, 'p_note': 'Not eligible'}),
                          'Rejected',
                        ),
                        child: const Text('Reject'),
                      ),
                    ),
                  ],
                ),
            ],
          ),
        );
      },
    );
  }

  // ---------- Algorithm ----------

  Widget _buildAlgorithm() {
    final w = {
      for (final x in _weights)
        x['key'].toString(): (x['value'] as num?)?.toDouble() ?? 0.0
    };
    final keys = [
      'engagement_velocity',
      'skill_matchmaking',
      'feed_freshness',
      'spam_sensitivity'
    ];
    final labels = {
      'engagement_velocity': 'Engagement Velocity',
      'skill_matchmaking': 'Skill-Based Matchmaking',
      'feed_freshness': 'Content Freshness Decay',
      'spam_sensitivity': 'Spam Sensitivity',
    };
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text('ALGORITHM CONTROL',
            style: TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.w800)),
        const SizedBox(height: 12),
        for (final k in keys) ...[
          _weightSlider(k, labels[k]!, w[k] ?? 0.5),
          const SizedBox(height: 12),
        ],
        const SizedBox(height: 10),
        _panel(title: 'BOOST POST', child: _boostForm()),
        if (_boosts.isNotEmpty) ...[
          const SizedBox(height: 16),
          const Text('ACTIVE BOOSTS',
              style: TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          for (final b in _boosts) _boostTile(b),
        ],
      ],
    );
  }

  Widget _weightSlider(String key, String label, double value) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
          color: _card,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: _border)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(label,
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w600)),
              const Spacer(),
              Text('${(value * 100).round()}%',
                  style: const TextStyle(color: _muted, fontSize: 12)),
            ],
          ),
          Slider(
            value: value.clamp(0.0, 1.0),
            activeColor: Colors.blue,
            inactiveColor: _border,
            onChanged: (_) {},
            onChangeEnd: (v) => _runAction(
              () => _supabase.rpc('admin_set_weight',
                  params: {'p_key': key, 'p_value': v}),
              'Weight updated',
            ),
          ),
        ],
      ),
    );
  }

  Widget _boostForm() {
    final postCtrl = TextEditingController();
    double strength = 1.5;
    int hours = 24;
    return StatefulBuilder(
      builder: (ctx, setS) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: postCtrl,
            style: const TextStyle(color: Colors.white, fontSize: 13),
            decoration: const InputDecoration(
              hintText: 'Post ID',
              hintStyle: TextStyle(color: _muted),
              enabledBorder:
                  UnderlineInputBorder(borderSide: BorderSide(color: _border)),
              focusedBorder: UnderlineInputBorder(
                  borderSide: BorderSide(color: Colors.white)),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              const Text('Strength',
                  style: TextStyle(color: _muted, fontSize: 12)),
              Expanded(
                child: Slider(
                  value: strength,
                  min: 0.5,
                  max: 5,
                  activeColor: Colors.purpleAccent,
                  inactiveColor: _border,
                  onChanged: (v) => setS(() => strength = v),
                ),
              ),
              Text(strength.toStringAsFixed(1),
                  style: const TextStyle(color: Colors.white, fontSize: 12)),
            ],
          ),
          Wrap(
            spacing: 8,
            children: [
              for (final h in [24, 72, 168])
                ChoiceChip(
                  label: Text('${h}h'),
                  selected: hours == h,
                  onSelected: (_) => setS(() => hours = h),
                  backgroundColor: _card,
                  selectedColor: Colors.white,
                  labelStyle: TextStyle(
                      color: hours == h ? Colors.black : Colors.white,
                      fontSize: 12),
                ),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              style: FilledButton.styleFrom(
                  backgroundColor: Colors.white, foregroundColor: Colors.black),
              onPressed: () async {
                final id = postCtrl.text.trim();
                if (id.isEmpty) return;
                await _runAction(
                  () => _supabase.rpc('admin_boost_post', params: {
                    'p_post': id,
                    'p_strength': strength,
                    'p_hours': hours,
                    'p_reason': 'Admin boost',
                  }),
                  'Post boosted',
                );
              },
              child: const Text('Boost Post'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _boostTile(Map<String, dynamic> b) {
    final postId = b['post_id']?.toString() ?? '';
    final strength = b['strength']?.toString() ?? '';
    final durationHours = b['duration_hours']?.toString() ?? '';
    final ago = _timeAgo(b['created_at']?.toString());
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
          color: _card,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _border)),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "Post $postId · ${strength}x",
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w600),
                ),
                Text(
                  "${durationHours}h · $ago",
                  style: const TextStyle(color: _muted, fontSize: 11),
                ),
              ],
            ),
          ),
          const Icon(Icons.rocket_launch_rounded,
              color: Colors.purpleAccent, size: 18),
        ],
      ),
    );
  }

  // ---------- Flags ----------

  Widget _buildFlags() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text('FEATURE FLAGS',
            style: TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.w800)),
        const SizedBox(height: 12),
        for (final f in _flags) _flagRow(f),
      ],
    );
  }

  Widget _flagRow(Map<String, dynamic> f) {
    final key = f['key'].toString();
    final enabled = f['enabled'] == true;
    final msg = (f['locked_message'] ?? "We'll unlock this very soon.").toString();
    final adminOnly = f['admin_only'] == true;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
          color: _card,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: _border)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(key.toUpperCase(),
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w700)),
              const Spacer(),
              Switch(
                value: enabled,
                activeThumbColor: Colors.black,
                activeTrackColor: _ok,
                onChanged: (v) => _runAction(
                  () => _supabase.rpc('admin_set_flag', params: {
                    'p_key': key,
                    'p_enabled': v,
                    'p_msg': msg,
                    'p_admin_only': adminOnly,
                  }),
                  '$key ${v ? 'enabled' : 'locked'}',
                ),
              ),
            ],
          ),
          Text(msg, style: const TextStyle(color: _muted, fontSize: 12)),
        ],
      ),
    );
  }

  // ---------- Groups ----------

  Widget _buildGroups() {
    if (_groups.isEmpty) {
      return const Center(
          child: Text('No groups', style: TextStyle(color: _muted)));
    }
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _groups.length,
      itemBuilder: (_, i) {
        final g = _groups[i];
        final gid = g['id'].toString();
        final name = (g['name'] ?? 'Group').toString();
        return Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
              color: _card,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: _border)),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 14,
                            fontWeight: FontWeight.w600)),
                    const SizedBox(height: 4),
                    Text('Group ID: $gid',
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            color: _muted,
                            fontSize: 11,
                            fontFamily: 'monospace')),
                  ],
                ),
              ),
              _miniBtn('Delete Group', _danger, () async {
                final ok = await _confirm('Delete group?',
                    'This removes $name and its messages.');
                if (ok != true) return;
                await _runAction(
                  () => _supabase.rpc('admin_delete_group',
                      params: {'p_cid': gid}),
                  'Group deleted',
                );
              }),
            ],
          ),
        );
      },
    );
  }

  // ---------- Purchases ----------

  Widget _buildPurchases() {
    if (_purchases.isEmpty) {
      return const Center(
          child: Text('No purchases yet', style: TextStyle(color: _muted)));
    }
    final profiles = _profileById;
    return RefreshIndicator(
      onRefresh: _loadAll,
      color: Colors.white,
      backgroundColor: _card,
      child: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: _purchases.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (_, i) {
          final p = _purchases[i];
          final uid = p['user_id']?.toString() ?? '';
          final prof = profiles[uid];
          final userName = prof?['display_name']?.toString() ??
              prof?['username']?.toString() ??
              'Unknown user';
          final code = p['product_code']?.toString() ?? '—';
          final amount = p['amount_ngn'];
          final status = (p['status'] ?? '').toString();
          final ref = p['reference']?.toString() ?? '';

          Color statusColor = _muted;
          if (status == 'paid' || status == 'success') statusColor = _ok;
          if (status == 'failed' || status == 'refunded') statusColor = _danger;
          if (status == 'pending') statusColor = _warn;

          return Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
                color: _card,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: _border)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(userName,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w600,
                              fontSize: 14)),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: statusColor.withOpacity(0.15),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(status.toUpperCase(),
                          style: TextStyle(
                              color: statusColor,
                              fontSize: 10,
                              fontWeight: FontWeight.w700)),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text('Product: $code',
                    style: const TextStyle(color: _muted, fontSize: 12)),
                if (amount != null)
                  Text('Amount: ₦$amount',
                      style:
                          const TextStyle(color: Colors.white, fontSize: 12)),
                if (ref.isNotEmpty)
                  Text('Ref: $ref',
                      style: const TextStyle(color: _muted, fontSize: 11)),
                const SizedBox(height: 4),
                Text(_timeAgo(p['created_at']?.toString()),
                    style: const TextStyle(color: _muted, fontSize: 11)),
              ],
            ),
          );
        },
      ),
    );
  }

  // ---------- Logs ----------

  Widget _buildLogs() {
    if (_logs.isEmpty) {
      return const Center(
          child: Text('No admin actions logged yet',
              style: TextStyle(color: _muted)));
    }
    return RefreshIndicator(
      onRefresh: _loadAll,
      color: Colors.white,
      backgroundColor: _card,
      child: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: _logs.length,
        separatorBuilder: (_, __) => const SizedBox(height: 8),
        itemBuilder: (_, i) {
          final log = _logs[i];
          return Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
                color: _card,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: _border)),
            child: Row(
              children: [
                const Icon(Icons.history, color: _muted, size: 18),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                          log['action']
                                  ?.toString()
                                  .replaceAll('_', ' ')
                                  .toUpperCase() ??
                              '',
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w600)),
                      const SizedBox(height: 2),
                      Text(
                          'Target: ${log['target_type'] ?? ''} · ${log['target_id'] ?? ''}',
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: _muted, fontSize: 11)),
                    ],
                  ),
                ),
                Text(_timeAgo(log['created_at']?.toString()),
                    style: const TextStyle(color: _muted, fontSize: 10)),
              ],
            ),
          );
        },
      ),
    );
  }

  // ---------- System & Health ----------

  Widget _buildSystem() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text('SYSTEM & HEALTH',
            style: TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.w800)),
        const SizedBox(height: 12),
        _panel(
          title: 'MAINTENANCE MODE',
          child: Row(
            children: [
              Expanded(
                child: Text(_maintenance ? 'ON — app locked for users' : 'OFF',
                    style: const TextStyle(color: Colors.white, fontSize: 13)),
              ),
              Switch(
                value: _maintenance,
                activeThumbColor: Colors.black,
                activeTrackColor: _danger,
                onChanged: (_) => _toggleMaintenance(),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _panel(
          title: 'AUTO-HIDE AFTER REPORTS',
          child: Row(
            children: [
              Expanded(
                child: Slider(
                  value: _autoHideThreshold.toDouble(),
                  min: 1,
                  max: 20,
                  activeColor: Colors.white,
                  inactiveColor: _border,
                  divisions: 19,
                  label: '$_autoHideThreshold',
                  onChanged: (v) =>
                      setState(() => _autoHideThreshold = v.round()),
                ),
              ),
              Text('$_autoHideThreshold',
                  style: const TextStyle(color: Colors.white, fontSize: 13)),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _panel(
          title: 'ABUSE RATE (mock)',
          child: SizedBox(
            height: 100,
            child: CustomPaint(
              painter: _AbusePainter(_abuseSeries),
              child: const SizedBox.expand(),
            ),
          ),
        ),
        const SizedBox(height: 12),
        _panel(
          title: 'SYSTEM HEALTH',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _kv('Supabase', 'Connected'),
              _kv('Storage', '~${(_purchases.length * 12)} MB'),
              _kv('Realtime', 'Online'),
              _kv('Error Rate', '0.4% (mock)'),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _panel(
          title: 'ADMIN LEVELS',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: const [
              Text('• Super Admin: full access',
                  style: TextStyle(color: _muted, fontSize: 12)),
              Text('• Moderator: reports + bans',
                  style: TextStyle(color: _muted, fontSize: 12)),
              Text('• Verifier: verification queue only',
                  style: TextStyle(color: _muted, fontSize: 12)),
            ],
          ),
        ),
      ],
    );
  }
}

class _AbusePainter extends CustomPainter {
  _AbusePainter(this.points);
  final List<double> points;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty) return;
    final paint = Paint()
      ..color = Colors.redAccent
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke
      ..isAntiAlias = true;
    final path = Path();
    for (var i = 0; i < points.length; i++) {
      final x = size.width * (i / (points.length - 1));
      final y = size.height * (1 - points[i].clamp(0.0, 1.0));
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _AbusePainter old) => old.points != points;
}