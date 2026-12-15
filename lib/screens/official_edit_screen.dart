import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'home_widgets.dart' show VAvatar;

const _bg = Color(0xFF08090D);
const _fieldBg = Color(0xFF0F1116);
const _fieldLine = Color(0xFF262933);
const _cardBg = Color(0xFF0E1015);
const _line = Color(0xFF1B1D24);
const _grey = Color(0xFF8A8A8A);
const _saveBlue = Color(0xFF3B9CFF);

const _categories = <String>[
  'Gaming / Technology',
  'Game studio',
  'Publisher',
  'Esports',
  'Creator or streamer',
  'Brand',
  'Other',
];

/// The profile setup for Official accounts: picture, name, username, bio,
/// one link and a category. No game tags, no platforms, no gamer IDs, no
/// country. Pops with true when saved.
class OfficialEditScreen extends StatefulWidget {
  const OfficialEditScreen({super.key, required this.profile});

  final Map<String, dynamic> profile;

  @override
  State<OfficialEditScreen> createState() => _OfficialEditScreenState();
}

class _OfficialEditScreenState extends State<OfficialEditScreen> {
  final _sb = Supabase.instance.client;

  late final _name = TextEditingController(
      text: (widget.profile['display_name'] ?? '').toString());
  late final _user = TextEditingController(
      text: (widget.profile['username'] ?? '').toString());
  late final _bio =
      TextEditingController(text: (widget.profile['bio'] ?? '').toString());
  late final _site = TextEditingController(
      text: (widget.profile['website'] ?? '').toString());

  late String? _category = (widget.profile['category'] ?? '').toString().isEmpty
      ? null
      : widget.profile['category'].toString();

  Uint8List? _avatarBytes;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _user.dispose();
    _bio.dispose();
    _site.dispose();
    super.dispose();
  }

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(msg),
        backgroundColor: const Color(0xFF1A1A1A),
        duration: const Duration(seconds: 2),
      ));
  }

  Future<void> _pickAvatar() async {
    try {
      final x = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 900,
        imageQuality: 85,
      );
      if (x == null) return;

      final bytes = await x.readAsBytes();
      if (!mounted) return;
      setState(() => _avatarBytes = bytes);
    } catch (_) {
      _toast('Could not open your photos.');
    }
  }

  Future<void> _pickCategory() async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: const Color(0xFF111111),
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 16),
            const Text(
              'Category',
              style: TextStyle(
                color: Colors.white,
                fontSize: 17,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            for (final c in _categories)
              ListTile(
                title: Text(c, style: const TextStyle(color: Colors.white)),
                trailing: c == _category
                    ? const Icon(Icons.check, color: Colors.white)
                    : null,
                onTap: () => Navigator.of(sheet).pop(c),
              ),
            ListTile(
              title: const Text('None', style: TextStyle(color: _grey)),
              onTap: () => Navigator.of(sheet).pop(''),
            ),
          ],
        ),
      ),
    );

    if (picked == null) return;
    setState(() => _category = picked.isEmpty ? null : picked);
  }

  Future<void> _save() async {
    final uid = _sb.auth.currentUser?.id;
    if (uid == null) return;

    final name = _name.text.trim();
    var username = _user.text.trim().toLowerCase();
    if (username.startsWith('@')) username = username.substring(1);

    if (name.isEmpty) {
      _toast('Enter a name');
      return;
    }

    if (!RegExp(r'^[a-z0-9_]{3,20}$').hasMatch(username)) {
      _toast('Username: 3 to 20 letters, numbers or _');
      return;
    }

    setState(() => _saving = true);

    try {
      String? avatarUrl;

      if (_avatarBytes != null) {
        final path = '$uid/avatar_${DateTime.now().millisecondsSinceEpoch}.jpg';

        await _sb.storage.from('profile-media').uploadBinary(
              path,
              _avatarBytes!,
              fileOptions: const FileOptions(contentType: 'image/jpeg'),
            );

        avatarUrl = _sb.storage.from('profile-media').getPublicUrl(path);
      }

      final site = _site.text.trim();

      await _sb.from('profiles').update({
        'display_name': name,
        'username': username,
        'bio': _bio.text.trim(),
        'website': site.isEmpty ? null : site,
        'category': _category,
        if (avatarUrl != null) 'avatar_url': avatarUrl,
      }).eq('id', uid);

      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on PostgrestException catch (e) {
      _toast(e.code == '23505' ? 'That username is already taken' : e.message);
    } on StorageException catch (e) {
      _toast('Upload failed: ${e.message}');
    } catch (_) {
      _toast('Could not save. Try again.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  // ----------------------------------------------------------------- views
  Widget _topBar() {
    return Container(
      height: 56,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: _line)),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          const Text(
            'Edit Profile',
            style: TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => Navigator.of(context).maybePop(),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.close, color: Colors.white, size: 24),
                  SizedBox(width: 10),
                  Text(
                    'Cancel',
                    style: TextStyle(color: Colors.white, fontSize: 16),
                  ),
                ],
              ),
            ),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _saving ? null : _save,
              child: _saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: _saveBlue,
                      ),
                    )
                  : const Text(
                      'Save',
                      style: TextStyle(
                        color: _saveBlue,
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _label(String t) => Padding(
        padding: const EdgeInsets.fromLTRB(2, 22, 2, 9),
        child: Text(
          t,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),
      );

  InputDecoration _decoration({String? hint, String? prefix}) {
    OutlineInputBorder b() => OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: _fieldLine),
        );

    return InputDecoration(
      hintText: hint,
      prefixText: prefix,
      prefixStyle: const TextStyle(color: _grey, fontSize: 16),
      hintStyle: const TextStyle(color: _grey, fontSize: 15.5),
      counterText: '',
      filled: true,
      fillColor: _fieldBg,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
      enabledBorder: b(),
      focusedBorder: b(),
      border: b(),
    );
  }

  Widget _bioField() {
    return Stack(
      children: [
        TextField(
          controller: _bio,
          maxLines: 4,
          minLines: 4,
          maxLength: 160,
          onChanged: (_) => setState(() {}),
          style: const TextStyle(color: Colors.white, fontSize: 16, height: 1.3),
          decoration: _decoration(hint: 'Tell people who you are').copyWith(
            contentPadding: const EdgeInsets.fromLTRB(16, 15, 16, 34),
          ),
        ),
        Positioned(
          right: 16,
          bottom: 10,
          child: Text(
            '${_bio.text.length}/160',
            style: const TextStyle(color: _grey, fontSize: 13.5),
          ),
        ),
      ],
    );
  }

  Widget _card() {
    return Container(
      margin: const EdgeInsets.only(top: 26),
      decoration: BoxDecoration(
        color: _cardBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _line),
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Links',
                  style: TextStyle(color: _grey, fontSize: 13.5),
                ),
                TextField(
                  controller: _site,
                  keyboardType: TextInputType.url,
                  style: const TextStyle(color: Colors.white, fontSize: 16),
                  decoration: const InputDecoration(
                    hintText: 'Add link',
                    hintStyle: TextStyle(color: _grey, fontSize: 16),
                    isDense: true,
                    contentPadding: EdgeInsets.only(top: 6),
                    border: InputBorder.none,
                  ),
                ),
              ],
            ),
          ),
          Container(height: 1, color: _line),
          InkWell(
            onTap: _pickCategory,
            borderRadius: const BorderRadius.vertical(
              bottom: Radius.circular(14),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Category',
                          style: TextStyle(color: _grey, fontSize: 13.5),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _category ?? 'None',
                          style: TextStyle(
                            color: _category == null ? _grey : Colors.white,
                            fontSize: 16,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right_rounded, color: _grey),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      body: SafeArea(
        child: Column(
          children: [
            _topBar(),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 30, 16, 40),
                children: [
                  Center(
                    child: GestureDetector(
                      onTap: _pickAvatar,
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(3),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: const Color(0xFF8F95A3),
                                width: 2,
                              ),
                            ),
                            child: _avatarBytes != null
                                ? ClipOval(
                                    child: Image.memory(
                                      _avatarBytes!,
                                      width: 104,
                                      height: 104,
                                      fit: BoxFit.cover,
                                    ),
                                  )
                                : VAvatar(
                                    url: widget.profile['avatar_url']
                                        ?.toString(),
                                    size: 104,
                                  ),
                          ),
                          Positioned(
                            right: 0,
                            bottom: 0,
                            child: Container(
                              width: 34,
                              height: 34,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: const Color(0xFF22252E),
                                border: Border.all(color: _bg, width: 2),
                              ),
                              child: const Icon(
                                Icons.photo_camera_outlined,
                                size: 18,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  _label('Name'),
                  TextField(
                    controller: _name,
                    maxLength: 40,
                    style: const TextStyle(color: Colors.white, fontSize: 16),
                    decoration: _decoration(hint: 'Your organization or brand'),
                  ),
                  _label('Username'),
                  TextField(
                    controller: _user,
                    maxLength: 20,
                    style: const TextStyle(color: Colors.white, fontSize: 16),
                    decoration: _decoration(hint: 'username', prefix: '@'),
                  ),
                  _label('Bio'),
                  _bioField(),
                  _card(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
