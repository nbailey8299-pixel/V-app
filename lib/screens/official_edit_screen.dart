import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../widgets/v_logo.dart';
import 'profile_parts.dart';

const _grey = Color(0xFF8A8A8A);
const _line = Color(0xFF2D2D2D);
const _fill = Color(0xFF121212);
const _blue = Color(0xFF4DA3FF);

class OfficialEditScreen extends StatefulWidget {
  const OfficialEditScreen({super.key, required this.profile});

  final Map<String, dynamic> profile;

  @override
  State<OfficialEditScreen> createState() => _OfficialEditScreenState();
}

class _OfficialEditScreenState extends State<OfficialEditScreen> {
  final _sb = Supabase.instance.client;
  final _picker = ImagePicker();

  late final _display = TextEditingController(
      text: (widget.profile['display_name'] ?? '').toString());
  late final _username = TextEditingController(
      text: (widget.profile['username'] ?? '').toString());
  late final _bio = TextEditingController(
      text: (widget.profile['bio'] ?? '').toString());
  late final _website = TextEditingController(
      text: (widget.profile['website'] ?? '').toString());

  String? _avatarUrl;
  Uint8List? _avatarBytes;
  bool _saving = false;

  static final _userRe = RegExp(r'^[a-z0-9_.]{3,20}$');

  @override
  void initState() {
    super.initState();
    _avatarUrl = widget.profile['avatar_url']?.toString();
  }

  @override
  void dispose() {
    _display.dispose();
    _username.dispose();
    _bio.dispose();
    _website.dispose();
    super.dispose();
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

  Future<void> _pickAvatar() async {
    final f = await _picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 640,
      imageQuality: 85,
    );
    if (f == null) return;
    final bytes = await f.readAsBytes();
    setState(() => _avatarBytes = bytes);
  }

  Future<String> _uploadAvatar(Uint8List bytes) async {
    final path = '${_sb.auth.currentUser!.id}/avatar.jpg';
    await _sb.storage.from('avatars').uploadBinary(
          path,
          bytes,
          fileOptions:
              const FileOptions(upsert: true, contentType: 'image/jpeg'),
        );
    final url = _sb.storage.from('avatars').getPublicUrl(path);
    return '$url?v=${DateTime.now().millisecondsSinceEpoch}';
  }

  Future<void> _save() async {
    final username = _username.text.trim().toLowerCase();
    if (!_userRe.hasMatch(username)) {
      _snack('Username: 3 to 20 letters, numbers, _ or .');
      return;
    }
    if (visibleText(_display.text).isEmpty) {
      _snack('Add a display name');
      return;
    }

    setState(() => _saving = true);
    try {
      var avatar = _avatarUrl;
      if (_avatarBytes != null) {
        avatar = await _uploadAvatar(_avatarBytes!);
      }

      await _sb.from('profiles').update({
        'display_name': _display.text.trim(),
        'username': username,
        'bio': _bio.text.trim(),
        'website': _website.text.trim().isEmpty ? null : _website.text.trim(),
        'avatar_url': avatar,
      }).eq('id', _sb.auth.currentUser!.id);

      if (!mounted) return;
      Navigator.of(context).pop(true);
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

  Widget _avatarPicker() {
    Widget img;
    if (_avatarBytes != null) {
      img = Image.memory(_avatarBytes!, fit: BoxFit.cover);
    } else if (_avatarUrl != null && _avatarUrl!.isNotEmpty) {
      img = Image.network(
        _avatarUrl!,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => const Center(child: VLogo(width: 46)),
      );
    } else {
      img = const Center(child: VLogo(width: 46));
    }

    return Center(
      child: GestureDetector(
        onTap: _pickAvatar,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            ClipOval(
              child: SizedBox(
                width: 88,
                height: 88,
                child: img,
              ),
            ),
            Positioned(
              right: -2,
              bottom: -2,
              child: Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xFF1F1F22),
                  border: Border.all(color: Colors.black, width: 2),
                ),
                child: const Icon(Icons.camera_alt,
                    size: 14, color: Colors.white),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.of(context).padding.top;

    return Scaffold(
      backgroundColor: Colors.black,
      body: ListView(
        padding: EdgeInsets.zero,
        children: [
          SizedBox(height: top),
          SizedBox(
            height: 50,
            child: Stack(children: [
              const Center(
                child: Text('Edit Official Profile',
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: 16.5,
                        fontWeight: FontWeight.w600)),
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: IconButton(
                  onPressed: () => Navigator.of(context).pop(false),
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
                        : const Text('Save',
                            style: TextStyle(
                                color: _blue,
                                fontSize: 16.5,
                                fontWeight: FontWeight.w600)),
                  ),
                ),
              ),
            ]),
          ),
          const SizedBox(height: 18),
          _avatarPicker(),
          const SizedBox(height: 10),
          const Center(
            child: Text(
              'Tap to change profile picture',
              style: TextStyle(color: _grey, fontSize: 12),
            ),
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
                  child: TextField(
                    controller: _bio,
                    onChanged: (_) => setState(() {}),
                    maxLines: 4,
                    minLines: 2,
                    cursorColor: Colors.white,
                    style: const TextStyle(color: Colors.white, fontSize: 15),
                    decoration: const InputDecoration(
                      border: InputBorder.none,
                      isDense: true,
                      contentPadding: EdgeInsets.zero,
                      hintText: 'Write a short bio',
                      hintStyle: TextStyle(color: _grey),
                    ),
                  ),
                ),
                _label('Website / Link'),
                _field(_website, 'https://...', maxLength: 200),
              ],
            ),
          ),
        ],
      ),
    );
  }
}