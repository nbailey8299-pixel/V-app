import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'home_screen.dart';
import 'profile_parts.dart';

// Profile screen palette: pure black, white and grey only.
const _grey = Color(0xFF8A8A8A);
const _line = Color(0xFF3A3A3A);
const _fill = Color(0xFF121212);

const _platformList = ['PC', 'PlayStation', 'Xbox', 'Mobile', 'Switch'];
const _lookingList = ['Squad', 'Casual play', 'Ranked', 'Friends'];

/// Used right after sign-up, and again later to edit the profile
/// (tap the profile picture on Home).
class ProfileSetupScreen extends StatefulWidget {
  const ProfileSetupScreen({super.key, this.editing = false});

  /// true = opened from the profile (go back and refresh after saving)
  /// false = first time after sign-up (go on to Home)
  final bool editing;

  @override
  State<ProfileSetupScreen> createState() => _ProfileSetupScreenState();
}

class _ProfileSetupScreenState extends State<ProfileSetupScreen> {
  final _sb = Supabase.instance.client;
  final _picker = ImagePicker();

  final _username = TextEditingController();
  final _display = TextEditingController();
  final _bio = TextEditingController();
  final _country = TextEditingController();
  final _search = TextEditingController();
  final _gameUid = TextEditingController();
  final _links = List.generate(3, (_) => TextEditingController());
  final _ids = {
    'Discord': TextEditingController(),
    'PSN': TextEditingController(),
    'Steam': TextEditingController(),
    'Xbox': TextEditingController(),
  };

  bool _loading = true;
  bool _saving = false;
  String? _avatarUrl, _bannerUrl;
  Uint8List? _avatarBytes, _bannerBytes;
  List<String> _allGames = [];
  List<String> _suggested = [];
  final Set<String> _tags = {};
  final Set<String> _platforms = {};
  String? _lookingFor;
  String? _uidGame;

  static final _userRe = RegExp(r'^[a-z0-9_.]{3,20}$');
  static final _uidRe = RegExp(r'^[A-Za-z0-9#_-]{4,24}$');

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void dispose() {
    for (final c in [_username, _display, _bio, _country, _search, _gameUid]) {
      c.dispose();
    }
    for (final c in [..._ids.values, ..._links]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _init() async {
    try {
      final uid = _sb.auth.currentUser!.id;
      final p =
          await _sb.from('profiles').select().eq('id', uid).maybeSingle();
      final games =
          await _sb.from('games').select('name, suggested').order('name');
      _allGames = [for (final g in games) g['name'].toString()];
      _suggested = [
        for (final g in games)
          if (g['suggested'] == true) g['name'].toString(),
      ];
      if (p != null) {
        _username.text = (p['username'] ?? '').toString();
        _display.text = (p['display_name'] ?? '').toString();
        _bio.text = (p['bio'] ?? '').toString();
        _country.text = (p['country'] ?? '').toString();
        _lookingFor = p['looking_for']?.toString();
        _gameUid.text = (p['game_uid'] ?? '').toString();
        final ug = (p['game_uid_game'] ?? '').toString();
        _uidGame = ug.isEmpty ? null : ug;
        _avatarUrl = p['avatar_url']?.toString();
        _bannerUrl = p['banner_url']?.toString();
        _tags.addAll(List<String>.from(p['game_tags'] ?? []));
        _platforms.addAll(List<String>.from(p['platforms'] ?? []));
        final links = List<String>.from(p['links'] ?? []);
        for (var i = 0; i < links.length && i < 3; i++) {
          _links[i].text = links[i];
        }
        final ids = Map<String, dynamic>.from(p['gamer_ids'] ?? {});
        for (final e in _ids.entries) {
          e.value.text = (ids[e.key] ?? '').toString();
        }
      }
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  void _snack(String msg) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(msg),
        backgroundColor: const Color(0xFF1A1A1A),
      ));
  }

  // ---- validation ----
  int get _words {
    final t = _bio.text.trim();
    return t.isEmpty ? 0 : t.split(RegExp(r'\s+')).length;
  }

  String? get _missing {
    if (!_userRe.hasMatch(_username.text.trim().toLowerCase())) {
      return 'Username: 3 to 20 letters, numbers, _ or .';
    }
    if (_display.text.trim().isEmpty) return 'Add a display name';
    if (_words > 30) return 'Bio is over 30 words';
    if (_tags.length < 2) return 'Pick at least 2 game tags';
    if (_links.any(
        (c) => c.text.trim().isNotEmpty && linkUri(c.text) == null)) {
      return 'One of your links is not valid';
    }
    final u = _gameUid.text.trim();
    if (u.isNotEmpty) {
      if (_uidGame == null || !_tags.contains(_uidGame)) {
        return 'Pick the game your UID is for';
      }
      if (!_uidRe.hasMatch(u)) {
        return 'UID: 4 to 24 letters, numbers, # _ or -';
      }
    }
    return null;
  }

  // ---- images ----
  Future<void> _pick(bool avatar) async {
    final f = await _picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: avatar ? 512 : 1280,
      imageQuality: 80,
    );
    if (f == null) return;
    final bytes = await f.readAsBytes();
    setState(() {
      if (avatar) {
        _avatarBytes = bytes;
      } else {
        _bannerBytes = bytes;
      }
    });
  }

  Future<String> _upload(String bucket, String name, Uint8List bytes) async {
    final path = '${_sb.auth.currentUser!.id}/$name';
    await _sb.storage.from(bucket).uploadBinary(
          path,
          bytes,
          fileOptions: const FileOptions(upsert: true, contentType: 'image/jpeg'),
        );
    final url = _sb.storage.from(bucket).getPublicUrl(path);
    return '$url?v=${DateTime.now().millisecondsSinceEpoch}';
  }

  // ---- game tags ----
  List<String> get _shown {
    final q = _search.text.trim().toLowerCase();
    if (q.isEmpty) {
      // nothing typed: your own tags first, then the suggested games
      return [
        ..._tags,
        ..._suggested.where((g) => !_tags.contains(g)),
      ];
    }
    final list =
        _allGames.where((g) => g.toLowerCase().contains(q)).toList();
    list.sort((a, b) =>
        (_tags.contains(b) ? 1 : 0) - (_tags.contains(a) ? 1 : 0));
    return list.take(30).toList();
  }

  bool get _canRequest {
    final q = _search.text.trim().toLowerCase();
    return q.length >= 2 && !_allGames.any((g) => g.toLowerCase() == q);
  }

  void _toggleTag(String g) {
    setState(() {
      if (_tags.contains(g)) {
        _tags.remove(g);
        if (_uidGame == g) _uidGame = null;
      } else if (_tags.length < 7) {
        _tags.add(g);
      } else {
        _snack('You can pick up to 7 game tags.');
      }
    });
  }

  Future<void> _requestGame() async {
    final name = _search.text.trim();
    try {
      await _sb.from('game_requests').insert({'name': name});
      setState(() => _search.clear());
      _snack('Thanks! We will review "$name".');
    } on PostgrestException catch (e) {
      _snack(e.message);
    }
  }

  // Small pencil beside the displayed name opens a focused editor.
  Future<void> _editName(TextEditingController controller, String title,
      {int maxLength = 30, List<TextInputFormatter>? formatters}) async {
    final draft = TextEditingController(text: controller.text);
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: const Color(0xFF171717),
        title: Text(title, style: const TextStyle(color: Colors.white)),
        content: TextField(
          controller: draft,
          autofocus: true,
          maxLength: maxLength,
          inputFormatters: formatters,
          cursorColor: Colors.white,
          style: const TextStyle(color: Colors.white),
          decoration: const InputDecoration(
            counterStyle: TextStyle(color: _grey),
            enabledBorder: UnderlineInputBorder(
              borderSide: BorderSide(color: _line),
            ),
            focusedBorder: UnderlineInputBorder(
              borderSide: BorderSide(color: Colors.white),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel', style: TextStyle(color: _grey)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Save', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
    if (saved == true && mounted) {
      controller.text = draft.text.trim();
      setState(() {});
    }
    draft.dispose();
  }

  Widget _nameLine(String value, String placeholder, VoidCallback onEdit,
      {bool secondary = false}) {
    return Row(
      children: [
        Expanded(
          child: Text(
            value.isEmpty ? placeholder : value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: value.isEmpty ? _grey : Colors.white,
              fontSize: secondary ? 16 : 18,
              fontWeight: secondary ? FontWeight.w400 : FontWeight.w500,
            ),
          ),
        ),
        GestureDetector(
          onTap: onEdit,
          behavior: HitTestBehavior.opaque,
          child: const Padding(
            padding: EdgeInsets.all(5),
            child: Icon(Icons.edit_outlined, size: 14, color: _grey),
          ),
        ),
      ],
    );
  }

  // ---- save ----
  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      var avatar = _avatarUrl, banner = _bannerUrl;
      if (_avatarBytes != null) {
        avatar = await _upload('avatars', 'avatar.jpg', _avatarBytes!);
      }
      if (_bannerBytes != null) {
        banner = await _upload('banners', 'banner.jpg', _bannerBytes!);
      }
      final ids = <String, String>{
        for (final e in _ids.entries)
          if (e.value.text.trim().isNotEmpty) e.key: e.value.text.trim(),
      };
      final uidText = _gameUid.text.trim();
      await _sb.from('profiles').update({
        'username': _username.text.trim().toLowerCase(),
        'display_name': _display.text.trim(),
        'bio': _bio.text.trim(),
        'country': _country.text.trim(),
        'looking_for': _lookingFor,
        'platforms': _platforms.toList(),
        'game_tags': _tags.toList(),
        'gamer_ids': ids,
        'links': [
          for (final c in _links)
            if (linkUri(c.text) != null) linkUri(c.text).toString(),
        ],
        'game_uid': uidText.isEmpty ? null : uidText,
        'game_uid_game': uidText.isEmpty ? null : _uidGame,
        'avatar_url': avatar,
        'banner_url': banner,
      }).eq('id', _sb.auth.currentUser!.id);
      if (!mounted) return;
      if (widget.editing) {
        Navigator.of(context).pop(true);
      } else {
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const HomeScreen()),
          (route) => false,
        );
      }
    } on PostgrestException catch (e) {
      _snack(e.code == '23505' ? 'That username is taken.' : e.message);
    } catch (_) {
      _snack('Could not save. Try again.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  // ---- small builders ----
  Widget _label(String t) => Padding(
        padding: const EdgeInsets.only(top: 26, bottom: 10),
        child: Text(t.toUpperCase(),
            style: const TextStyle(
                color: _grey, fontSize: 12, letterSpacing: 1.2)),
      );

  Widget _field(
    TextEditingController c,
    String hint, {
    List<TextInputFormatter>? formatters,
    int? maxLength,
  }) {
    return TextField(
      controller: c,
      onChanged: (_) => setState(() {}),
      inputFormatters: formatters,
      maxLength: maxLength,
      cursorColor: Colors.white,
      style: const TextStyle(color: Colors.white, fontSize: 15),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(color: _grey),
        counterText: '',
        isDense: true,
        filled: true,
        fillColor: _fill,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: _line),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Colors.white),
        ),
      ),
    );
  }

  Widget _chip(String label, bool on, VoidCallback onTap, {IconData? icon}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: BoxDecoration(
          color: on ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: on ? Colors.white : _line),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) ...[
            Icon(icon, size: 16, color: on ? Colors.black : Colors.white),
            const SizedBox(width: 6),
          ],
          Text(label,
              style: TextStyle(
                  color: on ? Colors.black : Colors.white, fontSize: 14)),
        ]),
      ),
    );
  }

  Widget _banner() {
    if (_bannerBytes != null) {
      return Image.memory(_bannerBytes!, fit: BoxFit.cover);
    }
    if (_bannerUrl != null && _bannerUrl!.isNotEmpty) {
      return Image.network(_bannerUrl!, fit: BoxFit.cover);
    }
    return Container(color: const Color(0xFF1C1C1C));
  }

  Widget _avatar() {
    Widget img;
    if (_avatarBytes != null) {
      img = Image.memory(_avatarBytes!, fit: BoxFit.cover);
    } else if (_avatarUrl != null && _avatarUrl!.isNotEmpty) {
      img = Image.network(_avatarUrl!, fit: BoxFit.cover);
    } else {
      img = const Icon(Icons.person, color: _grey, size: 48);
    }
    return GestureDetector(
      onTap: () => _pick(true),
      child: Stack(clipBehavior: Clip.none, children: [
        Container(
          width: 96,
          height: 96,
          padding: const EdgeInsets.all(2.5),
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF54E7F0), Color(0xFF6B8CFF), Color(0xFFB45BFF)],
            ),
          ),
          child: Container(
            padding: const EdgeInsets.all(3),
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.black,
            ),
            child: ClipOval(child: Center(child: img)),
          ),
        ),
        Positioned(
          right: 0,
          bottom: 0,
          child: Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white,
              border: Border.all(color: Colors.black, width: 2),
            ),
            child: const Icon(Icons.camera_alt, size: 14, color: Colors.black),
          ),
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(
        backgroundColor: Colors.black,
        body: Center(child: CircularProgressIndicator(color: Colors.white)),
      );
    }
    final top = MediaQuery.of(context).padding.top;
    final bannerH = top + 140;
    final missing = _missing;
    final ready = missing == null;

    return Scaffold(
      backgroundColor: Colors.black,
      body: ListView(
        padding: EdgeInsets.zero,
        children: [
          SizedBox(
            height: bannerH + 60,
            child: Stack(clipBehavior: Clip.none, children: [
              // banner, fading into the black background
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: bannerH,
                child: GestureDetector(
                  onTap: () => _pick(false),
                  child: Stack(fit: StackFit.expand, children: [
                    _banner(),
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Colors.transparent, Colors.black],
                          stops: [0.35, 1.0],
                        ),
                      ),
                    ),
                    Positioned(
                      top: top + 10,
                      right: 14,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 7),
                        decoration: BoxDecoration(
                          color: Colors.black.withAlpha(150),
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: _line),
                        ),
                        child: const Row(mainAxisSize: MainAxisSize.min, children: [
                          Icon(Icons.image_outlined,
                              size: 15, color: Colors.white),
                          SizedBox(width: 6),
                          Text('Banner',
                              style: TextStyle(
                                  color: Colors.white, fontSize: 13)),
                        ]),
                      ),
                    ),
                  ]),
                ),
              ),
              if (Navigator.of(context).canPop())
                Positioned(
                  top: top + 8,
                  left: 12,
                  child: GestureDetector(
                    onTap: () => Navigator.of(context).pop(),
                    child: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.black.withAlpha(150),
                        border: Border.all(color: _line),
                      ),
                      child: const Icon(Icons.chevron_left,
                          color: Colors.white),
                    ),
                  ),
                ),
              Positioned(left: 19, top: bannerH - 49, child: _avatar()),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 40),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _nameLine(
                  _display.text,
                  'Display name',
                  () => _editName(_display, 'Display name'),
                ),
                _nameLine(
                  _username.text.isEmpty ? '' : '@${_username.text}',
                  'Username',
                  () => _editName(
                    _username,
                    'Username',
                    maxLength: 20,
                    formatters: [
                      FilteringTextInputFormatter.allow(
                          RegExp(r'[a-zA-Z0-9_.]'))
                    ],
                  ),
                  secondary: true,
                ),
                _label('Game tags  ${_tags.length}/7'),
                _field(_search, 'Search 700+ games', maxLength: 40),
                const SizedBox(height: 12),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  if (_canRequest)
                    _chip('Request "${_search.text.trim()}"', false,
                        _requestGame,
                        icon: Icons.add),
                  for (final g in _shown)
                    _chip(g, _tags.contains(g), () => _toggleTag(g)),
                ]),
                _label('Bio'),
                TextField(
                  controller: _bio,
                  onChanged: (_) => setState(() {}),
                  maxLines: 3,
                  minLines: 1,
                  cursorColor: Colors.white,
                  style: const TextStyle(color: Colors.white, fontSize: 16),
                  decoration: const InputDecoration(
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: EdgeInsets.zero,
                    hintText: 'Write a short bio',
                    hintStyle: TextStyle(color: _grey),
                  ),
                ),
                const SizedBox(height: 4),
                Text('$_words/30 words',
                    style: TextStyle(
                        color: _words > 30 ? Colors.white : _grey,
                        fontSize: 12)),
                _label('Links (max 3)'),
                for (var i = 0; i < 3; i++) ...[
                  Row(children: [
                    SizedBox(
                        width: 34,
                        child: Align(
                            alignment: Alignment.centerLeft,
                            child: linkIcon(_links[i].text))),
                    Expanded(
                        child: _field(_links[i], 'Paste link ${i + 1}',
                            maxLength: 200)),
                  ]),
                  const SizedBox(height: 8),
                ],
                _label('Game UID'),
                if (_tags.isEmpty)
                  const Text('Pick your game tags first, then choose the game your UID is for.',
                      style: TextStyle(color: _grey, fontSize: 13))
                else ...[
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    for (final g in _tags)
                      _chip(g, _uidGame == g, () {
                        setState(() => _uidGame = _uidGame == g ? null : g);
                      }),
                  ]),
                  const SizedBox(height: 10),
                  _field(
                    _gameUid,
                    _uidGame == null ? 'Pick a game above, then enter your UID' : 'Your $_uidGame UID',
                    maxLength: 24,
                    formatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9#_-]')),
                    ],
                  ),
                ],
                _label('Platforms'),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final p in _platformList)
                    _chip(p, _platforms.contains(p), () {
                      setState(() {
                        if (!_platforms.remove(p)) _platforms.add(p);
                      });
                    }),
                ]),
                _label('Looking for'),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final l in _lookingList)
                    _chip(l, _lookingFor == l, () {
                      setState(() => _lookingFor = _lookingFor == l ? null : l);
                    }),
                ]),
                _label('Gamer IDs'),
                for (final e in _ids.entries) ...[
                  _field(e.value, e.key, maxLength: 40),
                  const SizedBox(height: 8),
                ],
                _label('Country'),
                _field(_country, 'Country', maxLength: 40),
                const SizedBox(height: 32),
                if (!ready)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Text(missing ?? '',
                        style: const TextStyle(color: _grey, fontSize: 13)),
                  ),
                GestureDetector(
                  onTap: ready && !_saving ? _save : null,
                  child: Container(
                    height: 56,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: ready ? Colors.white : _fill,
                      borderRadius: BorderRadius.circular(28),
                      border: Border.all(color: ready ? Colors.white : _line),
                    ),
                    child: _saving
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(
                                strokeWidth: 2, color: Colors.black))
                        : Text('Save profile',
                            style: TextStyle(
                                color: ready ? Colors.black : _grey,
                                fontSize: 17,
                                fontWeight: FontWeight.w600)),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}