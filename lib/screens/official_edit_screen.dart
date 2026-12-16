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
  String? _bannerUrl;
  Uint8List? _avatarBytes;
  Uint8List? _bannerBytes;
  bool _saving = false;

  static final _userRe = RegExp(r'^[a-z0-9_.]{3,20}$');

  @override
  void initState() {
    super.initState();
    _avatarUrl = widget.profile['avatar_url']?.toString();
    _bannerUrl = widget.profile['banner_url']?.toString();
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
      var banner = _bannerUrl;
      if (_avatarBytes != null) {
        avatar = await _upload('avatars', 'avatar.jpg', _avatarBytes!);
      }
      if (_bannerBytes != null) {
        banner = await _upload('banners', 'banner.jpg', _bannerBytes!);
      }

      await _sb.from('profiles').update({
        'display_name': _display.text.trim(),
        'username': username,
        'bio': _bio.text.trim(),
        'website': _website.text.trim().isEmpty ? null : _website.text.trim(),
        'avatar_url': avatar,
        'banner_url': banner,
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