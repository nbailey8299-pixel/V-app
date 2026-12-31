// profile_setup_screen.dart

import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../widgets/v_logo.dart';
import 'home_screen.dart';
import 'profile_parts.dart';

const _grey = Color(0xFF8A8A8A);
const _line = Color(0xFF2D2D2D);
const _fill = Color(0xFF121212);
const _blue = Color(0xFF4DA3FF);

class ProfileSetupScreen extends StatefulWidget {
  const ProfileSetupScreen({super.key, this.editing = false});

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
  final _search = TextEditingController();
  final _gameUid = TextEditingController();
  final _links = List.generate(3, (_) => TextEditingController());

  bool _loading = true;
  bool _saving = false;
  String? _avatarUrl, _bannerUrl;
  Uint8List? _avatarBytes, _bannerBytes;
  List<String> _allGames = [];
  List<String> _suggested = [];
  final Set<String> _tags = {};
  String? _uidGame;
  bool _searchOpen = false;

  static final _userRe = RegExp(r'^[a-z0-9_.]{3,20}$');
  static final _uidRe = RegExp(r'^[A-Za-z0-9#_-]{4,24}$');

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void dispose() {
    for (final c in [_username, _display, _bio, _search, _gameUid, ..._links]) {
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
        _gameUid.text = (p['game_uid'] ?? '').toString();
        final ug = (p['game_uid_game'] ?? '').toString();
        _uidGame = ug.isEmpty ? null : ug;
        _avatarUrl = p['avatar_url']?.toString();
        _bannerUrl = p['banner_url']?.toString();
        _tags.addAll(List<String>.from(p['game_tags'] ?? []));
        final links = List<String>.from(p['links'] ?? []);
        for (var i = 0; i < links.length && i < 3; i++) {
          _links[i].text = links[i];
        }
      }
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(msg),
        backgroundColor: const Color(0xFF1A1A1A),
      ));
  }

  int get _words {
    final t = _bio.text.trim();
    return t.isEmpty ? 0 : t.split(RegExp(r'\s+')).length;
  }

  String? get _missing {
    if (!_userRe.hasMatch(_username.text.trim().toLowerCase())) {
      return 'Username: 3 to 20 letters, numbers, _ or .';
    }
    if (visibleText(_display.text).isEmpty) return 'Add a display name';
    if (_words > 30) return 'Bio is over 30 words';
    if (_tags.isEmpty) return 'Pick at least 1 game tag';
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
          fileOptions:
              const FileOptions(upsert: true, contentType: 'image/jpeg'),
        );
    final url = _sb.storage.from(bucket).getPublicUrl(path);
    return '$url?v=${DateTime.now().millisecondsSinceEpoch}';
  }

  List<String> get _shown {
    final q = _search.text.trim().toLowerCase();
    if (q.isEmpty) {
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
      } else if (_tags.length < 5) {
        _tags.add(g);
      } else {
        _snack('You can pick up to 5 game tags.');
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

  Future<void> _save() async {
    final missing = _missing;
    if (missing != null) {
      _snack(missing);
      return;
    }

    setState(() => _saving = true);
    try {
      var avatar = _avatarUrl, banner = _bannerUrl;
      if (_avatarBytes != null) {
        avatar = await _upload('avatars', 'avatar.jpg', _avatarBytes!);
      }
      if (_bannerBytes != null) {
        banner = await _upload('banners', 'banner.jpg', _bannerBytes!);
      }
      final uidText = _gameUid.text.trim();
      await _sb.from('profiles').update({
        'username': _username.text.trim().toLowerCase(),
        'display_name': _display.text.trim(),
        'bio': _bio.text.trim(),
        'game_tags': _tags.toList(),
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

  Widget _label(String t) => Padding(
        padding: const EdgeInsets.only(top: 22, bottom: 6),
        child: Text(t.toUpperCase(),
            style: const TextStyle(
                color: _grey, fontSize: 11.5, letterSpacing: 1.1)),
      );

  Widget _field(
    TextEditingController c,
    String hint, {
    List<TextInputFormatter>? formatters,
    int? maxLength,
    String? prefix,
    double size = 15,
    FontWeight? weight,
  }) {
    return TextField(
      controller: c,
      onChanged: (_) => setState(() {}),
      inputFormatters: formatters,
      maxLength: maxLength,
      cursorColor: Colors.white,
      style: TextStyle(color: Colors.white, fontSize: size, fontWeight: weight),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(color: _grey, fontSize: size),
        prefixText: prefix,
        prefixStyle: TextStyle(color: _grey, fontSize: size),
        counterText: '',
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(vertical: 10),
        enabledBorder:
            const UnderlineInputBorder(borderSide: BorderSide(color: _line)),
        focusedBorder: const UnderlineInputBorder(
            borderSide: BorderSide(color: Colors.white)),
      ),
    );
  }

  Widget _chip(String label, bool on, VoidCallback onTap, {IconData? icon}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
        decoration: BoxDecoration(
          color: on ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: on ? Colors.white : _line),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) ...[
            Icon(icon, size: 15, color: on ? Colors.black : Colors.white),
            const SizedBox(width: 5),
          ],
          Text(label,
              style: TextStyle(
                  color: on ? Colors.black : Colors.white, fontSize: 13.5)),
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
      img = const Center(child: VLogo(width: 40));
    }
    return GestureDetector(
      onTap: () => _pick(true),
      child: Stack(clipBehavior: Clip.none, children: [
        Container(
          width: 82,
          height: 82,
          padding: const EdgeInsets.all(1.5),
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            color: Color(0xFF8A8A8A),
          ),
          child: Container(
            padding: const EdgeInsets.all(3),
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.black,
            ),
            child: ClipOval(child: SizedBox.expand(child: img)),
          ),
        ),
        Positioned(
          right: 0,
          bottom: 2,
          child: Container(
            padding: const EdgeInsets.all(5),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: const Color(0xFF2A2A2A),
              border: Border.all(color: Colors.black, width: 2),
            ),
            child:
                const Icon(Icons.camera_alt, size: 13, color: Colors.white),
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
    const bannerH = 126.0;

    return Scaffold(
      backgroundColor: Colors.black,
      body: ListView(
        padding: EdgeInsets.zero,
        children: [
          SizedBox(height: top),
          SizedBox(
            height: 50,
            child: Stack(children: [
              Center(
                child: Text(
                  widget.editing ? 'Edit Profile' : 'Set up profile',
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 16.5,
                      fontWeight: FontWeight.w600),
                ),
              ),
              if (Navigator.of(context).canPop())
                Align(
                  alignment: Alignment.centerLeft,
                  child: IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.chevron_left,
                        color: Colors.white, size: 30),
                  ),
                ),
              Align(
                alignment: Alignment.centerRight,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _saving ? null : _save,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    child: _saving
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                                strokeWidth: 2, color: Colors.white))
                        : Text('Save',
                            style: TextStyle(
                                color: _missing == null ? _blue : _grey,
                                fontSize: 16.5,
                                fontWeight: FontWeight.w600)),
                  ),
                ),
              ),
            ]),
          ),
          SizedBox(
            height: bannerH + 42,
            child: Stack(clipBehavior: Clip.none, children: [
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: bannerH,
                child: GestureDetector(
                  onTap: () => _pick(false),
                  child: Stack(fit: StackFit.expand, children: [
                    _banner(),
                    Positioned(
                      right: 12,
                      bottom: 10,
                      child: Container(
                        padding: const EdgeInsets.all(7),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.black.withAlpha(150),
                          border: Border.all(color: _line),
                        ),
                        child: const Icon(Icons.add_a_photo_outlined,
                            size: 15, color: Colors.white),
                      ),
                    ),
                  ]),
                ),
              ),
              Positioned(left: 19, top: bannerH - 41, child: _avatar()),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 40),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _label('Display name'),
                _field(_display, 'Display name',
                    maxLength: 30, size: 19, weight: FontWeight.w600),
                _label('Username'),
                _field(
                  _username,
                  'username',
                  prefix: '@',
                  maxLength: 20,
                  size: 16,
                  formatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[a-zA-Z0-9_.]'))
                  ],
                ),
                _label('Bio'),
                Container(
                  padding: const EdgeInsets.fromLTRB(13, 10, 13, 8),
                  decoration: BoxDecoration(
                    color: _fill,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: _line),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      TextField(
                        controller: _bio,
                        onChanged: (_) => setState(() {}),
                        maxLines: 4,
                        minLines: 2,
                        cursorColor: Colors.white,
                        style:
                            const TextStyle(color: Colors.white, fontSize: 15),
                        decoration: const InputDecoration(
                          border: InputBorder.none,
                          isDense: true,
                          contentPadding: EdgeInsets.zero,
                          hintText: 'Write a short bio',
                          hintStyle: TextStyle(color: _grey),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text('$_words/30 words',
                          style: TextStyle(
                              color: _words > 30 ? Colors.white : _grey,
                              fontSize: 11.5)),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 22, bottom: 10),
                  child: Row(children: [
                    Text('GAME TAGS  ${_tags.length}/5',
                        style: const TextStyle(
                            color: _grey, fontSize: 11.5, letterSpacing: 1.1)),
                    const SizedBox(width: 10),
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => setState(() {
                        _searchOpen = !_searchOpen;
                        if (!_searchOpen) _search.clear();
                      }),
                      child: Icon(_searchOpen ? Icons.close : Icons.search,
                          size: 18, color: _grey),
                    ),
                  ]),
                ),
                if (_searchOpen) ...[
                  _field(_search, 'Search games', maxLength: 40),
                  const SizedBox(height: 10),
                ],
                Wrap(spacing: 7, runSpacing: 7, children: [
                  if (_canRequest)
                    _chip('Request "${_search.text.trim()}"', false,
                        _requestGame,
                        icon: Icons.add),
                  for (final g in _shown)
                    _chip(g, _tags.contains(g), () => _toggleTag(g)),
                ]),
                _label('Links (max 3)'),
                for (var i = 0; i < 3; i++)
                  Row(children: [
                    SizedBox(
                        width: 32,
                        child: Align(
                            alignment: Alignment.centerLeft,
                            child: linkIcon(_links[i].text))),
                    Expanded(
                        child: _field(_links[i], 'Paste link ${i + 1}',
                            maxLength: 200)),
                  ]),
                _label('Game UID'),
                if (_tags.isEmpty)
                  const Text(
                      'Pick your game tags first, then choose the game your UID is for.',
                      style: TextStyle(color: _grey, fontSize: 13))
                else ...[
                  Wrap(spacing: 7, runSpacing: 7, children: [
                    for (final g in _tags)
                      _chip(g, _uidGame == g, () {
                        setState(() => _uidGame = _uidGame == g ? null : g);
                      }),
                  ]),
                  const SizedBox(height: 6),
                  _field(
                    _gameUid,
                    _uidGame == null
                        ? 'Pick a game above, then enter your UID'
                        : 'Your $_uidGame UID',
                    prefix: _uidGame == null ? null : 'UID: ',
                    maxLength: 24,
                    formatters: [
                      FilteringTextInputFormatter.allow(
                          RegExp(r'[A-Za-z0-9#_-]')),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}