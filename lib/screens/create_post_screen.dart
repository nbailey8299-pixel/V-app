import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../widgets/auth_kit.dart' show showAuthError;

const _grey = Color(0xFF8A8A8A);
const _dark = Color(0xFF111111);

class _Pic {
  _Pic(this.bytes, this.ratio);
  final Uint8List bytes;
  final double ratio; // width / height
}

/// Opened by the Plus in the bottom nav. Text + up to 4 photos.
/// Photos are shrunk (max 1600 px, quality 80) before upload.
class CreatePostScreen extends StatefulWidget {
  const CreatePostScreen({super.key});

  @override
  State<CreatePostScreen> createState() => _CreatePostScreenState();
}

class _CreatePostScreenState extends State<CreatePostScreen> {
  final _sb = Supabase.instance.client;
  final _picker = ImagePicker();
  final _text = TextEditingController();
  final List<_Pic> _pics = [];
  bool _posting = false;
  String _name = '';
  String? _avatar;

  @override
  void initState() {
    super.initState();
    _loadMe();
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _loadMe() async {
    try {
      final p = await _sb
          .from('profiles')
          .select('display_name, username, avatar_url')
          .eq('id', _sb.auth.currentUser!.id)
          .maybeSingle();
      if (p == null || !mounted) return;
      setState(() {
        _name = (p['display_name'] ?? p['username'] ?? '').toString();
        _avatar = p['avatar_url']?.toString();
      });
    } catch (_) {}
  }

  bool get _ok =>
      !_posting && (_text.text.trim().isNotEmpty || _pics.isNotEmpty);

  Future<void> _addPhotos() async {
    final room = 4 - _pics.length;
    if (room <= 0) {
      showAuthError(context, 'You can add up to 4 photos.');
      return;
    }
    try {
      final files = await _picker.pickMultiImage(
        maxWidth: 1600,
        imageQuality: 80,
      );
      for (final f in files.take(room)) {
        final bytes = await f.readAsBytes();
        final img = await ui.decodeImageFromList(bytes);
        final ratio = img.width / img.height;
        img.dispose();
        if (!mounted) return;
        setState(() => _pics.add(_Pic(bytes, ratio)));
      }
    } catch (_) {
      if (mounted) showAuthError(context, 'Could not open your photos.');
    }
  }

  Future<void> _post() async {
    setState(() => _posting = true);
    try {
      final uid = _sb.auth.currentUser!.id;
      final stamp = DateTime.now().millisecondsSinceEpoch;
      final urls = <String>[];
      final ratios = <double>[];
      for (var i = 0; i < _pics.length; i++) {
        final path = '$uid/${stamp}_$i.jpg';
        await _sb.storage.from('post-images').uploadBinary(
              path,
              _pics[i].bytes,
              fileOptions: const FileOptions(contentType: 'image/jpeg'),
            );
        urls.add(_sb.storage.from('post-images').getPublicUrl(path));
        ratios.add(double.parse(_pics[i].ratio.toStringAsFixed(3)));
      }
      final body = _text.text.trim();
      await _sb.from('posts').insert({
        'body': body.isEmpty ? null : body,
        'image_urls': urls,
        'image_ratios': ratios,
      });
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on StorageException catch (e) {
      if (mounted) showAuthError(context, 'Photo upload failed: ${e.message}');
    } on PostgrestException catch (e) {
      if (mounted) showAuthError(context, e.message);
    } catch (_) {
      if (mounted) showAuthError(context, 'Could not post. Try again.');
    } finally {
      if (mounted) setState(() => _posting = false);
    }
  }

  Widget _thumb(int i) {
    return Padding(
      padding: const EdgeInsets.only(left: 10),
      child: SizedBox(
        width: 94,
        height: 94,
        child: Stack(clipBehavior: Clip.none, children: [
          Positioned.fill(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: Image.memory(_pics[i].bytes, fit: BoxFit.cover),
            ),
          ),
          Positioned(
            top: -6,
            right: -6,
            child: GestureDetector(
              onTap: () => setState(() => _pics.removeAt(i)),
              child: Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  color: Colors.black,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 1.5),
                ),
                child: const Icon(Icons.close, size: 14, color: Colors.white),
              ),
            ),
          ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 14),
          child: Column(children: [
            Row(children: [
              IconButton(
                onPressed: () => Navigator.of(context).pop(false),
                icon: const Icon(Icons.close, color: Colors.white, size: 28),
              ),
              const Expanded(
                child: Center(
                  child: Text('Create Post',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.w600)),
                ),
              ),
              GestureDetector(
                onTap: _ok ? _post : null,
                child: Container(
                  height: 38,
                  padding: const EdgeInsets.symmetric(horizontal: 22),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: _ok ? Colors.white : const Color(0xFF1A1A1A),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: _posting
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: Colors.black))
                      : Text('Post',
                          style: TextStyle(
                              color: _ok ? Colors.black : _grey,
                              fontSize: 15,
                              fontWeight: FontWeight.w600)),
                ),
              ),
            ]),
            const SizedBox(height: 10),
            Row(children: [
              ClipOval(
                child: Container(
                  width: 52,
                  height: 52,
                  color: const Color(0xFF1C1C1C),
                  child: (_avatar != null && _avatar!.isNotEmpty)
                      ? Image.network(_avatar!, fit: BoxFit.cover)
                      : const Icon(Icons.person, color: _grey, size: 30),
                ),
              ),
              const SizedBox(width: 12),
              Text(_name.isEmpty ? 'You' : _name,
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 17,
                      fontWeight: FontWeight.w600)),
            ]),
            const SizedBox(height: 8),
            Expanded(
              child: TextField(
                controller: _text,
                autofocus: true,
                maxLines: null,
                expands: true,
                maxLength: 2000,
                textAlignVertical: TextAlignVertical.top,
                cursorColor: Colors.white,
                onChanged: (_) => setState(() {}),
                buildCounter: (context,
                        {required currentLength,
                        required isFocused,
                        maxLength}) =>
                    null,
                style: const TextStyle(color: Colors.white, fontSize: 19),
                decoration: const InputDecoration(
                  border: InputBorder.none,
                  hintText: "What's on your mind?",
                  hintStyle: TextStyle(color: _grey, fontSize: 19),
                ),
              ),
            ),
            SizedBox(
              height: 100,
              child: ListView(
                scrollDirection: Axis.horizontal,
                clipBehavior: Clip.none,
                children: [
                  if (_pics.length < 4)
                    GestureDetector(
                      onTap: _addPhotos,
                      child: Container(
                        width: 94,
                        height: 94,
                        decoration: BoxDecoration(
                          color: _dark,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: const Icon(Icons.add_photo_alternate_outlined,
                            color: Colors.white, size: 34),
                      ),
                    ),
                  for (var i = 0; i < _pics.length; i++) _thumb(i),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerRight,
              child: Text('${_pics.length} / 4',
                  style: const TextStyle(color: _grey, fontSize: 14)),
            ),
          ]),
        ),
      ),
    );
  }
}
