import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../v_links.dart';
import 'chat_screen.dart' show ChatAvatar;
import 'home_widgets.dart' show vToast;
import 'profile_screen.dart';
import 'verified_badge.dart';

const _grey = Color(0xFF8A8A8A);
const _line = Color(0xFF1E1E1E);

class GroupInfoScreen extends StatefulWidget {
  const GroupInfoScreen({super.key, required this.conversationId});
  final String conversationId;

  @override
  State<GroupInfoScreen> createState() => _GroupInfoScreenState();
}

class _GroupInfoScreenState extends State<GroupInfoScreen> {
  final _sb = Supabase.instance.client;

  Map<String, dynamic>? _conv;
  Map<String, dynamic>? _state;
  List<Map<String, dynamic>> _members = [];
  bool _loading = true;

  String get _me => _sb.auth.currentUser?.id ?? '';

  String? get _ownerId {
    final fromConv =
        _conv?['owner_id']?.toString() ?? _state?['owner_id']?.toString();
    if (fromConv != null && fromConv.isNotEmpty) return fromConv;
    for (final m in _members) {
      if (m['role']?.toString() == 'owner') {
        return m['user_id']?.toString();
      }
    }
    return null;
  }

  String get _myRole {
    final r = _state?['my_role']?.toString();
    if (r != null && r.isNotEmpty) return r;
    final mine =
        _members.where((m) => m['user_id']?.toString() == _me).toList();
    if (mine.isNotEmpty) return (mine.first['role'] ?? 'member').toString();
    return 'member';
  }

  bool get _isOwner => _ownerId == _me || _myRole == 'owner';
  bool get _canManage => _isOwner || _myRole == 'admin';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    Map<String, dynamic>? state;
    try {
      final r = await _sb.rpc('group_state',
          params: {'p_cid': widget.conversationId});
      if (r is List && r.isNotEmpty) {
        state = Map<String, dynamic>.from(r.first as Map);
      }
    } catch (_) {}

    Map<String, dynamic>? c;
    try {
      final r = await _sb
          .from('conversations')
          .select()
          .eq('id', widget.conversationId)
          .maybeSingle();
      if (r != null) c = Map<String, dynamic>.from(r);
    } catch (_) {}

    List<Map<String, dynamic>> list = [];
    try {
      final m = await _sb.rpc('group_members',
          params: {'p_cid': widget.conversationId});
      if (m is List) {
        list = [for (final x in m) Map<String, dynamic>.from(x as Map)];
      }
    } catch (_) {}

    if (list.isEmpty) {
      try {
        final cm = await _sb
            .from('conversation_members')
            .select('user_id, role')
            .eq('conversation_id', widget.conversationId);
        list = [
          for (final r in cm)
            {'user_id': r['user_id'], 'role': r['role'] ?? 'member'}
        ];
      } catch (_) {}
    }

    final ids = [
      for (final x in list)
        if (x['user_id'] != null) x['user_id'].toString(),
    ];
    Map<String, Map<String, dynamic>> profs = {};
    if (ids.isNotEmpty) {
      try {
        final pr = await _sb
            .from('profiles')
            .select(
                'id, username, display_name, avatar_url, is_verified, account_type, paid_verified_until')
            .inFilter('id', ids);
        profs = {
          for (final p in pr)
            p['id'].toString(): Map<String, dynamic>.from(p as Map),
        };
      } catch (_) {}
    }

    final merged = [
      for (final m in list) {...m, ...?profs[m['user_id'].toString()]}
    ];

    if (!mounted) return;
    setState(() {
      _state = state;
      _conv = c;
      _members = merged;
      _loading = false;
    });
  }

  Future<void> _copyLink() async {
    await Clipboard.setData(
        ClipboardData(text: vGroupLink(widget.conversationId)));
    if (mounted) vToast(context, 'Group link copied');
  }

  Future<String?> _uploadToBucket(
      String bucket, String path, Uint8List bytes) async {
    try {
      await _sb.storage.from(bucket).uploadBinary(
            path,
            bytes,
            fileOptions: const FileOptions(contentType: 'image/jpeg'),
          );
      return _sb.storage.from(bucket).getPublicUrl(path);
    } catch (_) {
      return null;
    }
  }

  Future<void> _openEditGroup() async {
    final c = _conv ?? const {};
    final s = _state ?? const {};
    final nameCtrl = TextEditingController(
        text: (s['name'] ?? c['name'] ?? '').toString());
    final descCtrl = TextEditingController(
        text: (s['description'] ?? c['description'] ?? '').toString());

    String avatarUrl = (s['avatar_url'] ?? c['avatar_url'] ?? '').toString();
    String bannerUrl = (c['banner_url'] ?? '').toString();
    XFile? avatarFile;
    XFile? bannerFile;
    bool saving = false;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF14151A),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheet) => StatefulBuilder(
        builder: (sheet, setS) {
          Future<void> save() async {
            if (saving) return;
            setS(() => saving = true);
            final stamp = DateTime.now().millisecondsSinceEpoch;
            String finalAvatar = avatarUrl;
            String finalBanner = bannerUrl;

            try {
              if (avatarFile != null) {
                final bytes = await avatarFile!.readAsBytes();
                final url = await _uploadToBucket(
                  'avatars',
                  'groups/${widget.conversationId}_$stamp.jpg',
                  bytes,
                );
                if (url != null) finalAvatar = url;
              }
              if (bannerFile != null) {
                final bytes = await bannerFile!.readAsBytes();
                final url = await _uploadToBucket(
                  'banners',
                  'groups/${widget.conversationId}_$stamp.jpg',
                  bytes,
                );
                if (url != null) finalBanner = url;
              }
            } catch (_) {}

            final patch = <String, dynamic>{
              'name': nameCtrl.text.trim().isEmpty
                  ? 'Group'
                  : nameCtrl.text.trim(),
              'description': descCtrl.text.trim(),
              if (finalAvatar.isNotEmpty) 'avatar_url': finalAvatar,
              if (finalBanner.isNotEmpty) 'banner_url': finalBanner,
            };

            try {
              await _sb
                  .from('conversations')
                  .update(patch)
                  .eq('id', widget.conversationId);
              if (mounted && sheet.mounted) Navigator.pop(sheet);
              vToast(context, 'Group updated');
              await _load();
            } catch (_) {
              if (sheet.mounted) setS(() => saving = false);
              vToast(context, 'Could not update group.');
            }
          }

          return Padding(
            padding: EdgeInsets.only(
                bottom: MediaQuery.of(sheet).viewInsets.bottom),
            child: SafeArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Center(
                      child: Text('Edit group info',
                          style: TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.w700)),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: nameCtrl,
                      maxLength: 50,
                      style: const TextStyle(color: Colors.white),
                      decoration: const InputDecoration(
                        labelText: 'Group name',
                        labelStyle: TextStyle(color: _grey),
                        counterStyle: TextStyle(color: _grey),
                        enabledBorder: UnderlineInputBorder(
                            borderSide: BorderSide(color: _line)),
                        focusedBorder: UnderlineInputBorder(
                            borderSide: BorderSide(color: Colors.white)),
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: descCtrl,
                      maxLines: 3,
                      maxLength: 200,
                      style: const TextStyle(color: Colors.white),
                      decoration: const InputDecoration(
                        labelText: 'Description',
                        labelStyle: TextStyle(color: _grey),
                        counterStyle: TextStyle(color: _grey),
                        enabledBorder: UnderlineInputBorder(
                            borderSide: BorderSide(color: _line)),
                        focusedBorder: UnderlineInputBorder(
                            borderSide: BorderSide(color: Colors.white)),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        ChatAvatar(
                          url: avatarUrl.isEmpty ? null : avatarUrl,
                          size: 48,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () async {
                              final x = await ImagePicker().pickImage(
                                  source: ImageSource.gallery,
                                  maxWidth: 1080,
                                  imageQuality: 75);
                              if (x != null) {
                                setS(() => avatarFile = x);
                              }
                            },
                            child: Text(
                              avatarFile != null
                                  ? 'Avatar selected'
                                  : 'Change avatar',
                              style: const TextStyle(color: Colors.white),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton(
                        onPressed: () async {
                          final x = await ImagePicker().pickImage(
                              source: ImageSource.gallery,
                              maxWidth: 1280,
                              imageQuality: 75);
                          if (x != null) {
                            setS(() => bannerFile = x);
                          }
                        },
                        child: Text(
                          bannerFile != null
                              ? 'Banner selected'
                              : 'Change banner',
                          style: const TextStyle(color: Colors.white),
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    SizedBox(
                      width: double.infinity,
                      height: 46,
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                            backgroundColor: Colors.white,
                            foregroundColor: Colors.black),
                        onPressed: saving ? null : save,
                        child: saving
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2, color: Colors.black),
                              )
                            : const Text('Save changes',
                                style: TextStyle(fontWeight: FontWeight.w700)),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _openGroupSettings() async {
    bool muted = false;
    try {
      final r = await _sb
          .from('chat_mutes')
          .select('muted')
          .eq('user_id', _me)
          .eq('conversation_id', widget.conversationId)
          .maybeSingle();
      muted = r?['muted'] == true;
    } catch (_) {}

    bool locked = _conv?['locked'] == true;
    bool isPrivate = _conv?['is_private'] == true;

    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF14151A),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheet) => StatefulBuilder(
        builder: (sheet, setS) {
          Future<void> setMuted(bool v) async {
            setS(() => muted = v);
            try {
              await _sb.rpc('mute_chat',
                  params: {'p_cid': widget.conversationId, 'p_muted': v});
              if (sheet.mounted) setS(() => muted = v);
            } catch (_) {
              if (sheet.mounted) setS(() => muted = !v);
              vToast(context, 'Could not update mute.');
            }
          }

          Future<void> setLocked(bool v) async {
            setS(() => locked = v);
            try {
              await _sb
                  .from('conversations')
                  .update({'locked': v}).eq('id', widget.conversationId);
              if (sheet.mounted) setS(() => locked = v);
              _load();
            } catch (_) {
              if (sheet.mounted) setS(() => locked = !v);
              vToast(context, 'Could not update.');
            }
          }

          Future<void> setPrivate(bool v) async {
            setS(() => isPrivate = v);
            try {
              await _sb
                  .from('conversations')
                  .update({'is_private': v}).eq('id', widget.conversationId);
              if (sheet.mounted) setS(() => isPrivate = v);
              _load();
            } catch (_) {
              if (sheet.mounted) setS(() => isPrivate = !v);
              vToast(context, 'Could not update.');
            }
          }

          return SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: 14),
                const Text('Group settings',
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                SwitchListTile(
                  title: const Text('Mute notifications',
                      style: TextStyle(color: Colors.white)),
                  value: muted,
                  activeThumbColor: Colors.black,
                  activeTrackColor: Colors.white,
                  onChanged: setMuted,
                ),
                if (_canManage) ...[
                  SwitchListTile(
                    title: const Text('Only admins can send messages',
                        style: TextStyle(color: Colors.white)),
                    value: locked,
                    activeThumbColor: Colors.black,
                    activeTrackColor: Colors.white,
                    onChanged: setLocked,
                  ),
                  SwitchListTile(
                    title: const Text('Private group',
                        style: TextStyle(color: Colors.white)),
                    value: isPrivate,
                    activeThumbColor: Colors.black,
                    activeTrackColor: Colors.white,
                    onChanged: setPrivate,
                  ),
                ],
                const SizedBox(height: 10),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _openAddMembers() async {
    final me = _me;
    List<Map<String, dynamic>> people = [];
    try {
      final conns = await _sb
          .from('connections')
          .select('requester, addressee')
          .eq('status', 'accepted')
          .or('requester.eq.$me,addressee.eq.$me');
      final existing = {for (final m in _members) m['user_id'].toString()};
      final ids = [
        for (final c in conns)
          if (!existing.contains(
              (c['requester'] == me ? c['addressee'] : c['requester'])
                  .toString()))
            (c['requester'] == me ? c['addressee'] : c['requester'])
                .toString(),
      ];
      if (ids.isNotEmpty) {
        final pr = await _sb
            .from('profiles')
            .select('id, username, display_name, avatar_url')
            .inFilter('id', ids);
        people = [for (final p in pr) Map<String, dynamic>.from(p as Map)];
      }
    } catch (_) {}

    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF14151A),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Add members',
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.w700)),
            ),
            if (people.isEmpty)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Text('No connections to add',
                    style: TextStyle(color: _grey)),
              )
            else
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: people.length,
                  itemBuilder: (_, i) {
                    final p = people[i];
                    final uid = p['id'].toString();
                    final name =
                        (p['display_name'] ?? p['username'] ?? 'User')
                            .toString();
                    return ListTile(
                      leading: ChatAvatar(
                          url: p['avatar_url']?.toString(), size: 40),
                      title: Text(name,
                          style: const TextStyle(color: Colors.white)),
                      trailing: TextButton(
                        child: const Text('Add'),
                        onPressed: () async {
                          Navigator.pop(sheet);
                          await _addMember(uid);
                        },
                      ),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _addMember(String uid) async {
    try {
      try {
        await _sb.rpc('group_add_member', params: {
          'p_cid': widget.conversationId,
          'p_user': uid,
        });
      } catch (_) {
        await _sb.from('conversation_members').insert({
          'conversation_id': widget.conversationId,
          'user_id': uid,
          'role': 'member',
        });
      }
      if (mounted) vToast(context, 'Member added');
      await _load();
    } catch (_) {
      if (mounted) vToast(context, 'Could not add member.');
    }
  }

  Future<void> _makeAdmin(Map<String, dynamic> m, bool make) async {
    final uid = m['user_id'].toString();
    try {
      await _sb.rpc('group_set_role', params: {
        'p_cid': widget.conversationId,
        'p_user': uid,
        'p_role': make ? 'admin' : 'member',
      });
      vToast(context, make ? 'Made admin' : 'Removed admin');
      _load();
    } catch (e) {
      vToast(context, e.toString());
    }
  }

  Future<void> _removeMember(Map<String, dynamic> m) async {
    try {
      await _sb.rpc('group_remove_member', params: {
        'p_cid': widget.conversationId,
        'p_user': m['user_id'],
      });
      vToast(context, 'Removed from group');
      _load();
    } catch (e) {
      vToast(context, e.toString());
    }
  }

  Future<void> _deleteGroup() async {
    final name =
        (_state?['name'] ?? _conv?['name'] ?? 'this group').toString();
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        backgroundColor: const Color(0xFF111111),
        title:
            const Text('Delete group?', style: TextStyle(color: Colors.white)),
        content: Text('This deletes "$name" and all messages for everyone.',
            style: const TextStyle(color: _grey)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(d, false),
              child:
                  const Text('Cancel', style: TextStyle(color: Colors.white))),
          TextButton(
              onPressed: () => Navigator.pop(d, true),
              child: const Text('Delete',
                  style: TextStyle(color: Color(0xFFFF6B6B)))),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await _sb.rpc('leave_group_or_delete', params: {
        'p_cid': widget.conversationId,
        'p_delete': true,
      });
      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      vToast(context, 'Could not delete group.');
    }
  }

  Future<void> _leaveGroup() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        backgroundColor: const Color(0xFF111111),
        title:
            const Text('Leave group?', style: TextStyle(color: Colors.white)),
        content: const Text('You will stop receiving messages from this group.',
            style: TextStyle(color: _grey)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(d, false),
              child:
                  const Text('Cancel', style: TextStyle(color: Colors.white))),
          TextButton(
              onPressed: () => Navigator.pop(d, true),
              child: const Text('Leave',
                  style: TextStyle(color: Color(0xFFFF6B6B)))),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await _sb.rpc('leave_group_or_delete', params: {
        'p_cid': widget.conversationId,
        'p_delete': false,
      });
      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      vToast(context, 'Could not leave group.');
    }
  }

  Future<void> _memberMenu(Map<String, dynamic> m) async {
    final uid = m['user_id'].toString();
    final isOwnerTarget = uid == _ownerId || m['role'] == 'owner';
    final isAdmin = m['role'] == 'admin';
    final canManage = _canManage && !isOwnerTarget;

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF14151A),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.person_outline, color: Colors.white),
              title:
                  const Text('View profile', style: TextStyle(color: Colors.white)),
              onTap: () {
                Navigator.pop(sheet);
                Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => ProfileScreen(userId: uid),
                ));
              },
            ),
            if (_isOwner && !isOwnerTarget)
              ListTile(
                leading: Icon(
                    isAdmin ? Icons.remove_moderator : Icons.add_moderator,
                    color: Colors.white),
                title: Text(isAdmin ? 'Remove admin' : 'Make admin',
                    style: const TextStyle(color: Colors.white)),
                onTap: () {
                  Navigator.pop(sheet);
                  _makeAdmin(m, !isAdmin);
                },
              ),
            if (canManage)
              ListTile(
                leading: const Icon(Icons.person_remove_outlined,
                    color: Color(0xFFE5484D)),
                title: const Text('Remove from group',
                    style: TextStyle(color: Color(0xFFE5484D))),
                onTap: () {
                  Navigator.pop(sheet);
                  _removeMember(m);
                },
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = _conv ?? const {};
    final s = _state ?? const {};
    final rawName = (s['name'] ?? c['name'] ?? 'Group').toString().trim();
    final name = rawName.isEmpty ? 'Group' : rawName;
    final desc =
        (s['description'] ?? s['bio'] ?? c['description'] ?? '').toString().trim();
    final banner = (c['banner_url'] ?? '').toString();
    final avatar = (s['avatar_url'] ?? c['avatar_url'] ?? '').toString();

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        elevation: 0,
        scrolledUnderElevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
        title: const Text('Group info',
            style: TextStyle(color: Colors.white, fontSize: 17)),
        actions: [
          IconButton(
            onPressed: _copyLink,
            icon: const Icon(Icons.link_rounded, color: Colors.white),
          ),
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert, color: Colors.white),
            color: const Color(0xFF14151A),
            onSelected: (v) {
              if (v == 'info') {
                _load();
                vToast(context, 'Group info refreshed');
              }
              if (v == 'edit') _openEditGroup();
              if (v == 'settings') _openGroupSettings();
              if (v == 'leave') _leaveGroup();
              if (v == 'delete') _deleteGroup();
            },
            itemBuilder: (_) => [
              const PopupMenuItem(
                value: 'info',
                child: Text('Group info',
                    style: TextStyle(color: Colors.white)),
              ),
              if (_canManage)
                const PopupMenuItem(
                  value: 'edit',
                  child:
                      Text('Edit group', style: TextStyle(color: Colors.white)),
                ),
              const PopupMenuItem(
                value: 'settings',
                child:
                    Text('Settings', style: TextStyle(color: Colors.white)),
              ),
              if (!_isOwner)
                const PopupMenuItem(
                  value: 'leave',
                  child: Text('Leave group',
                      style: TextStyle(color: Color(0xFFFF6B6B))),
                ),
              if (_canManage)
                const PopupMenuItem(
                  value: 'delete',
                  child: Text('Delete group',
                      style: TextStyle(color: Color(0xFFFF6B6B))),
                ),
            ],
          ),
        ],
      ),
      body: _loading
          ? const Center(
              child: CircularProgressIndicator(
                  strokeWidth: 2, color: Colors.white))
          : ListView(
              padding: const EdgeInsets.only(bottom: 30),
              children: [
                if (banner.isNotEmpty)
                  Image.network(banner,
                      height: 160, width: double.infinity, fit: BoxFit.cover)
                else
                  Container(height: 160, color: const Color(0xFF111111)),
                Transform.translate(
                  offset: const Offset(0, -44),
                  child: Column(
                    children: [
                      ClipOval(
                        child: SizedBox(
                          width: 88,
                          height: 88,
                          child: avatar.isEmpty
                              ? Container(
                                  color: const Color(0xFF1C1C1C),
                                  child: const Icon(Icons.groups_rounded,
                                      color: _grey, size: 40),
                                )
                              : Image.network(avatar, fit: BoxFit.cover),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(name,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 20,
                              fontWeight: FontWeight.w700)),
                      const SizedBox(height: 4),
                      Text('${_members.length} members',
                          style:
                              const TextStyle(color: _grey, fontSize: 13)),
                      if (desc.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 24),
                          child: Text(desc,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                  color: Colors.white70, fontSize: 13.5)),
                        ),
                      ],
                    ],
                  ),
                ),
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _openAddMembers,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Container(
                      height: 46,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: const Color(0xFF14161C),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: _line),
                      ),
                      child: const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.person_add_alt_1_rounded,
                              color: Colors.white, size: 18),
                          SizedBox(width: 8),
                          Text('Add members',
                              style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w600)),
                        ],
                      ),
                    ),
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 18, 16, 8),
                  child: Text('MEMBERS',
                      style: TextStyle(
                          color: _grey,
                          fontSize: 11.5,
                          letterSpacing: 1.0)),
                ),
                for (final m in _members)
                  ListTile(
                    onTap: () => _memberMenu(m),
                    leading: ChatAvatar(
                        url: m['avatar_url']?.toString(), size: 44),
                    title: Row(
                      children: [
                        Flexible(
                          child: Text(
                            '${(m['display_name'] ?? m['username'] ?? 'Member')}${m['user_id'].toString() == _me ? ' (You)' : ''}',
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: 15,
                                fontWeight: FontWeight.w600),
                          ),
                        ),
                        if (verifiedBadgeFor(m, size: 14) != null) ...[
                          const SizedBox(width: 4),
                          verifiedBadgeFor(m, size: 14)!,
                        ],
                      ],
                    ),
                    subtitle: Text(
                      m['user_id'].toString() == _ownerId
                          ? 'Owner'
                          : (m['role'] == 'admin' ? 'Admin' : 'Member'),
                      style: const TextStyle(color: _grey, fontSize: 12),
                    ),
                    trailing: IconButton(
                      onPressed: () => _memberMenu(m),
                      icon: const Icon(Icons.more_vert,
                          color: Colors.white70, size: 19),
                    ),
                  ),
              ],
            ),
    );
  }
}