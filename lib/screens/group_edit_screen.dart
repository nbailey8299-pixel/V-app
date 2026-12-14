import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _grey = Color(0xFF8A8A8A);
const _line = Color(0xFF1E1E1E);
const _blue = Color(0xFF4F8FE8);
const _maxBioWords = 30;

int _words(String t) {
  final s = t.trim();
  return s.isEmpty ? 0 : s.split(RegExp(r'\s+')).length;
}

/// Stops typing or pasting once the text would pass [max] words.
class _WordLimit extends TextInputFormatter {
  _WordLimit(this.max);
  final int max;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) =>
      _words(newValue.text) > max ? oldValue : newValue;
}

/// Edit group (admins): picture, banner, name, bio (30 words max) and what
/// members are allowed to do. Pops with true when something was saved.
class GroupEditScreen extends StatefulWidget {
  const GroupEditScreen({
    super.key,
    required this.conversationId,
    required this.name,
    this.avatarUrl,
    this.bannerUrl,
  });

  final String conversationId;
  final String name;
  final String? avatarUrl;
  final String? bannerUrl;

  @override
  State<GroupEditScreen> createState() => _GroupEditScreenState();
}

class _GroupEditScreenState extends State<GroupEditScreen> {
  final _sb = Supabase.instance.client;
  late final TextEditingController _name =
      TextEditingController(text: widget.name);
  final _bio = TextEditingController();

  Uint8List? _avatarBytes;
  Uint8List? _bannerBytes;
  bool _saving = false;

  bool _settingsOk = false;
  bool _canPin = false;
  bool _canAdd = true;

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  @override
  void dispose() {
    _name.dispose();
    _bio.dispose();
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

  Future<void> _loadSettings() async {
    try {
      final r = await _sb
          .rpc('group_get_settings', params: {'p_cid': widget.conversationId});
      final list = r as List;
      if (list.isEmpty || !mounted) return;
      final s = Map<String, dynamic>.from(list.first as Map);
      setState(() {
        _bio.text = (s['bio'] ?? '').toString();
        _canPin = s['members_can_pin'] == true;
        _canAdd = s['members_can_add'] != false;
        _settingsOk = true;
      });
    } catch (_) {}
  }

  Future<void> _pick(bool avatar) async {
    try {
      final x = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: avatar ? 900 : 1600,
        imageQuality: 85,
      );
      if (x == null) return;

      final bytes = await x.readAsBytes();
      if (!mounted) return;

      setState(() {
        if (avatar) {
          _avatarBytes = bytes;
        } else {
          _bannerBytes = bytes;
        }
      });
    } catch (_) {
      _toast('Could not open your photos.');
    }
  }

  Future<String> _upload(Uint8List bytes, String kind) async {
    final path =
        '${widget.conversationId}/${kind}_${DateTime.now().millisecondsSinceEpoch}.jpg';

    await _sb.storage.from('group-media').uploadBinary(
          path,
          bytes,
          fileOptions: const FileOptions(contentType: 'image/jpeg'),
        );

    return _sb.storage.from('group-media').getPublicUrl(path);
  }

  Future<void> _save() async {
    final name = _name.text.trim();

    if (name.isEmpty) {
      _toast('Give the group a name');
      return;
    }

    setState(() => _saving = true);

    try {
      String? avatarUrl;
      String? bannerUrl;

      if (_avatarBytes != null) avatarUrl = await _upload(_avatarBytes!, 'avatar');
      if (_bannerBytes != null) bannerUrl = await _upload(_bannerBytes!, 'banner');

      await _sb.rpc('group_update', params: {
        'p_cid': widget.conversationId,
        'p_name': name,
        'p_avatar': avatarUrl,
        'p_banner': bannerUrl,
      });

      if (_settingsOk) {
        await _sb.rpc('group_set_settings', params: {
          'p_cid': widget.conversationId,
          'p_bio': _bio.text.trim(),
          'p_can_pin': _canPin,
          'p_can_add': _canAdd,
        });
      }

      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on PostgrestException catch (e) {
      _toast(e.message);
    } on StorageException catch (e) {
      _toast('Upload failed: ${e.message}');
    } catch (_) {
      _toast('Could not save. Try again.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _banner() {
    if (_bannerBytes != null) {
      return Image.memory(
        _bannerBytes!,
        fit: BoxFit.cover,
        width: double.infinity,
        height: double.infinity,
      );
    }

    final url = widget.bannerUrl;
    if (url != null && url.isNotEmpty) {
      return Image.network(
        url,
        fit: BoxFit.cover,
        width: double.infinity,
        height: double.infinity,
        errorBuilder: (c, e, s) => _defaultBanner(),
      );
    }

    return _defaultBanner();
  }

  Widget _defaultBanner() {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF0E1A33), Color(0xFF1B1238), Color(0xFF2B1238)],
        ),
      ),
    );
  }

  Widget _avatar() {
    const size = 84.0;
    const fallback = Icon(Icons.groups_rounded, color: _grey, size: 40);

    Widget child;

    if (_avatarBytes != null) {
      child = Image.memory(
        _avatarBytes!,
        fit: BoxFit.cover,
        width: size,
        height: size,
      );
    } else if (widget.avatarUrl != null && widget.avatarUrl!.isNotEmpty) {
      child = Image.network(
        widget.avatarUrl!,
        fit: BoxFit.cover,
        width: size,
        height: size,
        errorBuilder: (c, e, s) => fallback,
      );
    } else {
      child = fallback;
    }

    return ClipOval(
      child: Container(
        width: size,
        height: size,
        color: const Color(0xFF1C1C1C),
        child: child,
      ),
    );
  }

  InputDecoration _dec(String label, {String? counter}) => InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(color: _grey),
        counterText: counter,
        counterStyle: const TextStyle(color: _grey),
        filled: true,
        fillColor: const Color(0xFF1A1A1A),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 14,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
      );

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
          'Edit group',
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
        padding: const EdgeInsets.only(bottom: 30),
        children: [
          Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.bottomCenter,
            children: [
              SizedBox(
                height: 170,
                width: double.infinity,
                child: _banner(),
              ),
              Positioned(
                right: 12,
                bottom: 12,
                child: GestureDetector(
                  onTap: () => _pick(false),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xCC000000),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: Colors.white24),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.image_outlined, size: 16, color: Colors.white),
                        SizedBox(width: 6),
                        Text(
                          'Banner',
                          style: TextStyle(color: Colors.white, fontSize: 12.5),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Positioned(
                bottom: -42,
                child: GestureDetector(
                  onTap: () => _pick(true),
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(4),
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.black,
                        ),
                        child: _avatar(),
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
            ],
          ),
          const SizedBox(height: 62),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
              controller: _name,
              maxLength: 40,
              style: const TextStyle(color: Colors.white, fontSize: 15),
              decoration: _dec('Group name').copyWith(counterText: null),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
            child: TextField(
              controller: _bio,
              minLines: 2,
              maxLines: 4,
              inputFormatters: [_WordLimit(_maxBioWords)],
              onChanged: (_) => setState(() {}),
              style: const TextStyle(color: Colors.white, fontSize: 15),
              decoration: _dec(
                'Group bio',
                counter: '${_words(_bio.text)}/$_maxBioWords words',
              ),
            ),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 8, 20, 0),
            child: Text(
              'Tap the picture or the Banner button to change them.',
              style: TextStyle(color: _grey, fontSize: 12.5),
            ),
          ),
          if (_settingsOk) ...[
            const SizedBox(height: 18),
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 0, 20, 4),
              child: Text(
                'MEMBERS CAN',
                style: TextStyle(
                    color: _grey, fontSize: 12, letterSpacing: 0.7),
              ),
            ),
            SwitchListTile(
              activeColor: _blue,
              title: const Text('Add other members',
                  style: TextStyle(color: Colors.white, fontSize: 15)),
              subtitle: const Text('Turn off so only admins can add people',
                  style: TextStyle(color: _grey, fontSize: 12.5)),
              value: _canAdd,
              onChanged: (v) => setState(() => _canAdd = v),
            ),
            SwitchListTile(
              activeColor: _blue,
              title: const Text('Pin messages',
                  style: TextStyle(color: Colors.white, fontSize: 15)),
              subtitle: const Text('Turn off so only admins can pin',
                  style: TextStyle(color: _grey, fontSize: 12.5)),
              value: _canPin,
              onChanged: (v) => setState(() => _canPin = v),
            ),
          ],
        ],
      ),
    );
  }
}
