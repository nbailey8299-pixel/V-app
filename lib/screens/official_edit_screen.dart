import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'home_widgets.dart' show VAvatar;

const _grey = Color(0xFF8A8A8A);
const _line = Color(0xFF1E1E1E);

/// The profile setup for Official accounts: picture, name, username, bio and
/// link. No game tags, no platforms, no gamer IDs. Pops with true when saved.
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

  Widget _label(String t) => Padding(
        padding: const EdgeInsets.fromLTRB(2, 20, 2, 8),
        child: Text(
          t,
          style: const TextStyle(color: _grey, fontSize: 12, letterSpacing: 1),
        ),
      );

  Widget _field(
    TextEditingController c,
    String hint, {
    int maxLines = 1,
    int? maxLength,
    TextInputType? type,
    String? prefix,
  }) {
    return TextField(
      controller: c,
      maxLines: maxLines,
      maxLength: maxLength,
      keyboardType: type,
      style: const TextStyle(color: Colors.white, fontSize: 15),
      decoration: InputDecoration(
        hintText: hint,
        prefixText: prefix,
        prefixStyle: const TextStyle(color: _grey, fontSize: 15),
        hintStyle: const TextStyle(color: _grey, fontSize: 14.5),
        counterStyle: const TextStyle(color: _grey),
        filled: true,
        fillColor: const Color(0xFF1A1A1A),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 13,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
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
        scrolledUnderElevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
        title: const Text(
          'Edit profile',
          style: TextStyle(color: Colors.white, fontSize: 17),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: TextButton(
              onPressed: _saving ? null : _save,
              child: _saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Text(
                      'Save',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
            ),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: _line),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 22, 16, 36),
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
                        color: const Color(0xFF3A3A3A),
                        width: 1.5,
                      ),
                    ),
                    child: _avatarBytes != null
                        ? ClipOval(
                            child: Image.memory(
                              _avatarBytes!,
                              width: 92,
                              height: 92,
                              fit: BoxFit.cover,
                            ),
                          )
                        : VAvatar(
                            url: widget.profile['avatar_url']?.toString(),
                            size: 92,
                          ),
                  ),
                  Positioned(
                    right: 0,
                    bottom: 0,
                    child: Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: const Color(0xFF2A2A2A),
                        border: Border.all(color: Colors.black, width: 2),
                      ),
                      child: const Icon(
                        Icons.camera_alt_rounded,
                        size: 15,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          _label('NAME'),
          _field(_name, 'Your organization or brand', maxLength: 40),
          _label('USERNAME'),
          _field(_user, 'username', maxLength: 20, prefix: '@'),
          _label('BIO'),
          _field(_bio, 'Tell people who you are', maxLines: 4, maxLength: 200),
          _label('LINK'),
          _field(_site, 'https://', type: TextInputType.url),
        ],
      ),
    );
  }
}
