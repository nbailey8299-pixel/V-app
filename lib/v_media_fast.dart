import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:video_compress/video_compress.dart';
import 'package:video_player/video_player.dart';

import 'offline_cache.dart';

class VMediaCache {
  VMediaCache._();

  static final Map<String, String> _mem = {};
  static final Set<String> _downloading = {};
  static final StreamController<String> _changes =
      StreamController<String>.broadcast();
  static bool _warmed = false;

  static Directory? _cacheRoot;
  static Directory? _userRoot;

  static Stream<String> get changes => _changes.stream;

  static Future<void> _ensureRoots() async {
    if (_cacheRoot != null && _userRoot != null) return;
    try {
      final tmp = await getTemporaryDirectory();
      _cacheRoot = Directory('${tmp.path}/v_media_cache');
      if (!_cacheRoot!.existsSync()) _cacheRoot!.createSync(recursive: true);
    } catch (_) {
      _cacheRoot = Directory('${Directory.systemTemp.path}/v_media_cache');
      if (!_cacheRoot!.existsSync()) _cacheRoot!.createSync(recursive: true);
    }
    try {
      final docs = await getApplicationDocumentsDirectory();
      _userRoot = Directory('${docs.path}/v_user_media');
      if (!_userRoot!.existsSync()) _userRoot!.createSync(recursive: true);
    } catch (_) {
      _userRoot = Directory('${Directory.systemTemp.path}/v_user_media');
      if (!_userRoot!.existsSync()) _userRoot!.createSync(recursive: true);
    }
  }

  static Directory _cacheDir() {
    final d = _cacheRoot ??
        Directory('${Directory.systemTemp.path}/v_media_cache');
    if (!d.existsSync()) d.createSync(recursive: true);
    return d;
  }

  static Directory _userDir() {
    final d =
        _userRoot ?? Directory('${Directory.systemTemp.path}/v_user_media');
    if (!d.existsSync()) d.createSync(recursive: true);
    return d;
  }

  static Directory userMediaDir() => _userDir();

  static Directory stickersDir() {
    final d = Directory('${_userDir().path}/stickers');
    if (!d.existsSync()) d.createSync(recursive: true);
    return d;
  }

  static String _hashUrl(String url) {
    var h1 = 0x811c9dc5;
    var h2 = 0x9e3779b9;
    for (final c in url.codeUnits) {
      h1 ^= c;
      h1 = (h1 * 0x01000193) & 0xFFFFFFFF;
      h2 ^= (c + 31);
      h2 = (h2 * 0x85ebca6b) & 0xFFFFFFFF;
    }
    return '${h1.toRadixString(16)}_${h2.toRadixString(16)}';
  }

  static Future<void> warm() async {
    if (_warmed) return;
    _warmed = true;
    await _ensureRoots();
    try {
      final raw = await OfflineCache.load('media_local_paths');
      if (raw is Map) {
        for (final e in raw.entries) {
          final p = e.value?.toString() ?? '';
          if (p.isNotEmpty && File(p).existsSync()) {
            _mem[e.key.toString()] = p;
          }
        }
      }
    } catch (_) {}
    try {
      OfflineCache.changes.listen((_) {
        unawaited(VMediaOutbox.flush());
      });
    } catch (_) {}
    Timer.periodic(const Duration(seconds: 15), (_) {
      unawaited(VMediaOutbox.flush());
    });
    unawaited(VMediaOutbox.flush());
  }

  static String? localPath(String? urlOrPath) {
    if (urlOrPath == null || urlOrPath.isEmpty) return null;
    var u = urlOrPath;
    if (u.startsWith('file://')) u = u.substring(7);
    if (u.startsWith('/')) {
      if (File(u).existsSync()) return u;
      return null;
    }
    final cached = _mem[u];
    if (cached != null && cached.isNotEmpty && File(cached).existsSync()) {
      return cached;
    }
    try {
      final dir = _cacheDir();
      final path = '${dir.path}/${_hashUrl(u)}.vimg';
      if (File(path).existsSync()) {
        _mem[u] = path;
        return path;
      }
    } catch (_) {}
    return null;
  }

  static Future<void> downloadAndCache(String? url,
      {bool persistent = false}) async {
    if (url == null || url.isEmpty) return;
    if (!url.startsWith('http://') && !url.startsWith('https://')) return;
    if (kIsWeb) return;
    if (_downloading.contains(url)) return;
    if (localPath(url) != null) return;

    _downloading.add(url);
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);
    try {
      final req = await client.getUrl(Uri.parse(url));
      final res = await req.close();
      if (res.statusCode != 200) return;

      final bytes = BytesBuilder(copy: false);
      var total = 0;
      await for (final chunk in res) {
        total += chunk.length;
        if (total > 20 * 1024 * 1024) return;
        bytes.add(chunk);
      }
      final data = bytes.takeBytes();
      if (data.isEmpty) return;

      final dir = persistent ? _userDir() : _cacheDir();
      final file = File(
          '${dir.path}/${_hashUrl(url)}.${persistent ? 'media' : 'vimg'}');
      await file.writeAsBytes(data, flush: false);
      _mem[url] = file.path;
      if (!_changes.isClosed) _changes.add(url);
      await OfflineCache.registerMediaLocalPath(url, file.path);
    } catch (_) {
    } finally {
      _downloading.remove(url);
      client.close(force: true);
    }
  }

  static Future<String?> saveRemoteToDevice(
    String url, {
    bool sticker = false,
    bool video = false,
  }) async {
    if (url.isEmpty) return localPath(url);
    final existing = localPath(url);
    if (existing != null) {
      try {
        final src = File(existing);
        final dir = sticker ? stickersDir() : _userDir();
        final dest = File('${dir.path}/${src.uri.pathSegments.last}');
        if (!dest.existsSync()) await src.copy(dest.path);
        _mem[url] = dest.path;
        await OfflineCache.registerMediaLocalPath(url, dest.path);
        return dest.path;
      } catch (_) {
        return existing;
      }
    }
    await downloadAndCache(url, persistent: true);
    return localPath(url);
  }

  static void prefetch(Iterable<String?> urls) {
    for (final u in urls) {
      if (u != null && u.isNotEmpty) {
        unawaited(downloadAndCache(u));
      }
    }
  }

  static Future<String> saveBytes(Uint8List bytes, {String ext = 'jpg'}) async {
    await _ensureRoots();
    final dir = _userDir();
    final stamp = DateTime.now().microsecondsSinceEpoch;
    final safeExt = ext.isEmpty ? 'bin' : ext;
    final file = File('${dir.path}/v_${stamp}_${bytes.length}.$safeExt');
    await file.writeAsBytes(bytes, flush: false);
    return file.path;
  }

  static Future<String> saveFile(File src, {String ext = 'bin'}) async {
    if (!src.existsSync()) return src.path;
    await _ensureRoots();
    final userPath = _userDir().path;
    if (src.parent.path.startsWith(userPath)) return src.path;
    final stamp = DateTime.now().microsecondsSinceEpoch;
    final safeExt = ext.isEmpty ? 'bin' : ext;
    final dest =
        File('${_userDir().path}/v_${stamp}_${src.lengthSync()}.$safeExt');
    try {
      await src.copy(dest.path);
      return dest.path;
    } catch (_) {
      return src.path;
    }
  }

  static Future<Uint8List> resizeImageBytes(
    Uint8List bytes, {
    int maxDim = 1080,
  }) async {
    try {
      final codec = await ui.instantiateImageCodec(bytes, targetWidth: maxDim);
      final frame = await codec.getNextFrame();
      final img = frame.image;
      final data = await img.toByteData(format: ui.ImageByteFormat.png);
      img.dispose();
      codec.dispose();
      if (data != null) return data.buffer.asUint8List();
    } catch (_) {}
    return bytes;
  }

  static Future<File> compressImageFile(File file, {int quality = 70}) async {
    try {
      final result = await FlutterImageCompress.compressAndGetFile(
        file.absolute.path,
        '${file.parent.path}/c_${DateTime.now().millisecondsSinceEpoch}.jpg',
        quality: quality,
        minWidth: 1080,
        minHeight: 1080,
      );
      if (result != null && File(result.path).existsSync()) {
        return File(result.path);
      }
    } catch (_) {}
    return file;
  }

  static Future<File> compressVideoFile(File file,
      {bool isSticker = false}) async {
    try {
      final info = await VideoCompress.compressVideo(
        file.path,
        quality:
            isSticker ? VideoQuality.LowQuality : VideoQuality.MediumQuality,
        deleteOrigin: false,
        includeAudio: !isSticker,
      );
      if (info != null && info.file != null && info.file!.existsSync()) {
        return info.file!;
      }
    } catch (_) {}
    return file;
  }

  static Future<Uint8List> readBytes(String path) {
    return compute(_readBytesSync, path);
  }

  static Uint8List _readBytesSync(String path) => File(path).readAsBytesSync();

  static Future<void> register(String remoteUrl, String localPath) async {
    if (remoteUrl.isEmpty || localPath.isEmpty) return;
    _mem[remoteUrl] = localPath;
    try {
      await OfflineCache.registerMediaLocalPath(remoteUrl, localPath);
    } catch (_) {}
  }

  static Future<XFile?> recoverLostCameraData() async {
    try {
      final resp = await ImagePicker().retrieveLostData();
      if (resp.isEmpty) return null;
      if (resp.file != null) return resp.file;
      final files = resp.files;
      if (files != null && files.isNotEmpty) return files.first;
    } catch (_) {}
    return null;
  }

  static String detectMime(Uint8List b) {
    if (b.length >= 3 && b[0] == 0xFF && b[1] == 0xD8 && b[2] == 0xFF) {
      return 'image/jpeg';
    }
    if (b.length >= 8 &&
        b[0] == 0x89 &&
        b[1] == 0x50 &&
        b[2] == 0x4E &&
        b[3] == 0x47) {
      return 'image/png';
    }
    if (b.length >= 4 &&
        b[0] == 0x47 &&
        b[1] == 0x49 &&
        b[2] == 0x46 &&
        b[3] == 0x38) {
      return 'image/gif';
    }
    if (b.length >= 12 &&
        b[0] == 0x52 &&
        b[1] == 0x49 &&
        b[2] == 0x46 &&
        b[3] == 0x46 &&
        b[8] == 0x57 &&
        b[9] == 0x45 &&
        b[10] == 0x42 &&
        b[11] == 0x50) {
      return 'image/webp';
    }
    if (b.length >= 12 &&
        b[4] == 0x66 &&
        b[5] == 0x74 &&
        b[6] == 0x79 &&
        b[7] == 0x70) {
      final brand = String.fromCharCodes(b.sublist(8, 12)).toLowerCase();
      if (brand.contains('hei') || brand.contains('mif')) return 'image/heic';
      if (brand.contains('qt')) return 'video/quicktime';
      return 'video/mp4';
    }
    return 'application/octet-stream';
  }

  static String extForMime(String mime, {String fallback = 'bin'}) {
    switch (mime) {
      case 'image/jpeg':
        return 'jpg';
      case 'image/png':
        return 'png';
      case 'image/gif':
        return 'gif';
      case 'image/webp':
        return 'webp';
      case 'image/heic':
        return 'heic';
      case 'video/mp4':
        return 'mp4';
      case 'video/quicktime':
        return 'mov';
      case 'video/webm':
        return 'webm';
      case 'video/3gpp':
        return '3gp';
      case 'audio/mp4':
      case 'audio/m4a':
        return 'm4a';
      case 'audio/mpeg':
        return 'mp3';
      case 'audio/aac':
        return 'aac';
      case 'audio/wav':
        return 'wav';
      case 'audio/ogg':
        return 'ogg';
      default:
        return fallback;
    }
  }

  static String mimeFromName(String name) {
    final p = name.toLowerCase();
    if (p.endsWith('.jpg') || p.endsWith('.jpeg')) return 'image/jpeg';
    if (p.endsWith('.png')) return 'image/png';
    if (p.endsWith('.gif')) return 'image/gif';
    if (p.endsWith('.webp')) return 'image/webp';
    if (p.endsWith('.heic')) return 'image/heic';
    if (p.endsWith('.mp4')) return 'video/mp4';
    if (p.endsWith('.mov')) return 'video/quicktime';
    if (p.endsWith('.webm')) return 'video/webm';
    if (p.endsWith('.3gp')) return 'video/3gpp';
    if (p.endsWith('.m4a')) return 'audio/mp4';
    if (p.endsWith('.mp3')) return 'audio/mpeg';
    if (p.endsWith('.aac')) return 'audio/aac';
    if (p.endsWith('.wav')) return 'audio/wav';
    if (p.endsWith('.ogg')) return 'audio/ogg';
    return 'application/octet-stream';
  }

  static String extFromName(String name) {
    final parts = name.split('.');
    if (parts.length < 2) return 'bin';
    return parts.last.toLowerCase();
  }
}

class VMediaImage extends StatefulWidget {
  const VMediaImage(
    this.url, {
    super.key,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.backgroundColor = const Color(0xFF111111),
    this.errorIcon = Icons.broken_image_outlined,
  });

  final String url;
  final double? width;
  final double? height;
  final BoxFit fit;
  final Color backgroundColor;
  final IconData errorIcon;

  @override
  State<VMediaImage> createState() => _VMediaImageState();
}

class _VMediaImageState extends State<VMediaImage> {
  StreamSubscription<String>? _sub;

  @override
  void initState() {
    super.initState();
    _sub = VMediaCache.changes.listen((url) {
      if (mounted && url == widget.url) setState(() {});
    });
    _tryCache();
  }

  @override
  void didUpdateWidget(covariant VMediaImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) _tryCache();
  }

  void _tryCache() {
    if (VMediaCache.localPath(widget.url) == null) {
      unawaited(VMediaCache.downloadAndCache(widget.url));
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  Widget _fallback() => Container(
        width: widget.width,
        height: widget.height,
        color: widget.backgroundColor,
        child: Icon(widget.errorIcon, color: const Color(0xFF8A8A8A)),
      );

  @override
  Widget build(BuildContext context) {
    final local = VMediaCache.localPath(widget.url);
    if (local != null) {
      return Image.file(
        File(local),
        width: widget.width,
        height: widget.height,
        fit: widget.fit,
        errorBuilder: (c, e, s) => _fallback(),
      );
    }
    if (widget.url.startsWith('http')) {
      return Image.network(
        widget.url,
        width: widget.width,
        height: widget.height,
        fit: widget.fit,
        loadingBuilder: (context, child, progress) =>
            progress == null ? child : _fallback(),
        errorBuilder: (c, e, s) => _fallback(),
      );
    }
    return _fallback();
  }
}

class VLocalVideoPreview extends StatefulWidget {
  const VLocalVideoPreview({
    super.key,
    required this.path,
    this.pending = false,
  });

  final String path;
  final bool pending;

  @override
  State<VLocalVideoPreview> createState() => _VLocalVideoPreviewState();
}

class _VLocalVideoPreviewState extends State<VLocalVideoPreview> {
  VideoPlayerController? _c;
  bool _ready = false;
  bool _playing = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    try {
      final c = VideoPlayerController.file(File(widget.path));
      await c.initialize();
      if (!mounted) {
        await c.dispose();
        return;
      }
      c.addListener(() {
        if (mounted && c.value.isPlaying != _playing) {
          setState(() => _playing = c.value.isPlaying);
        }
      });
      setState(() {
        _c = c;
        _ready = true;
      });
    } catch (_) {}
  }

  @override
  void dispose() {
    _c?.dispose();
    super.dispose();
  }

  String _dur(Duration d) {
    final s = (d.inSeconds % 60).toString().padLeft(2, '0');
    return '${d.inMinutes}:$s';
  }

  @override
  Widget build(BuildContext context) {
    if (!_ready || _c == null) {
      return AspectRatio(
        aspectRatio: 16 / 9,
        child: Container(
          color: const Color(0xFF111111),
          child: const Center(
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: Colors.white70,
            ),
          ),
        ),
      );
    }
    final r = _c!.value.aspectRatio.clamp(0.8, 1.78).toDouble();
    return GestureDetector(
      onTap: () {
        if (_c!.value.isPlaying) {
          _c!.pause();
        } else {
          _c!.play();
        }
      },
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: AspectRatio(
          aspectRatio: r,
          child: Stack(
            fit: StackFit.expand,
            children: [
              FittedBox(
                fit: BoxFit.cover,
                clipBehavior: Clip.hardEdge,
                child: SizedBox(
                  width: _c!.value.size.width,
                  height: _c!.value.size.height,
                  child: VideoPlayer(_c!),
                ),
              ),
              if (!_playing)
                Center(
                  child: Container(
                    width: 54,
                    height: 54,
                    decoration: const BoxDecoration(
                      color: Color(0x99000000),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.play_arrow_rounded,
                      color: Colors.white,
                      size: 34,
                    ),
                  ),
                ),
              Positioned(
                left: 10,
                bottom: 10,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: const Color(0x99000000),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    _dur(_c!.value.duration),
                    style: const TextStyle(color: Colors.white, fontSize: 12),
                  ),
                ),
              ),
              if (widget.pending)
                Positioned(
                  right: 10,
                  top: 10,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xAA000000),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.schedule, size: 12, color: Colors.white70),
                        SizedBox(width: 4),
                        Text(
                          'Uploading...',
                          style: TextStyle(
                            color: Colors.white70,
                            fontSize: 10.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class VMediaOutbox {
  VMediaOutbox._();

  static bool _flushing = false;
  static final ValueNotifier<int> homeFeedTick = ValueNotifier<int>(0);
  static final ValueNotifier<String?> uploadNotice =
      ValueNotifier<String?>(null);

  static Future<void> flush() async {
    if (_flushing) return;
    _flushing = true;
    try {
      final actions = await OfflineCache.outbox();
      if (actions.isEmpty) return;

      final chatMedia = <Map<String, dynamic>>[];
      final chatVoice = <Map<String, dynamic>>[];
      final postMedia = <Map<String, dynamic>>[];
      for (final a in actions) {
        final t = a['type']?.toString() ?? '';
        if (t == 'chat_media') chatMedia.add(a);
        if (t == 'chat_voice') chatVoice.add(a);
        if (t == 'post_media') postMedia.add(a);
      }

      for (var i = 0; i < chatMedia.length; i += 6) {
        final end = (i + 6).clamp(0, chatMedia.length);
        final chunk = chatMedia.sublist(i, end);
        await Future.wait([
          for (final a in chunk)
            () async {
              try {
                final ok = await _uploadChatMedia(a);
                if (ok) {
                  await OfflineCache.removeAction(a['_local_id'].toString());
                }
              } catch (_) {}
            }()
        ]);
      }

      await Future.wait([
        for (final a in chatVoice)
          () async {
            try {
              final ok = await _uploadChatVoice(a);
              if (ok) {
                await OfflineCache.removeAction(a['_local_id'].toString());
              }
            } catch (_) {}
          }(),
        for (final a in postMedia)
          () async {
            try {
              final ok = await _uploadPostMedia(a);
              if (ok) {
                await OfflineCache.removeAction(a['_local_id'].toString());
              }
            } catch (_) {}
          }(),
      ]);
    } catch (_) {
    } finally {
      _flushing = false;
    }
  }

  static Future<bool> _uploadChatMedia(Map<String, dynamic> action) async {
    final payload =
        Map<String, dynamic>.from(action['payload'] as Map? ?? const {});
    final localPath = action['local_media_path']?.toString() ??
        payload['local_path']?.toString() ??
        '';
    if (localPath.isEmpty || !File(localPath).existsSync()) return true;

    final sb = Supabase.instance.client;
    final cid = payload['conversation_id']?.toString() ?? '';
    final senderId = payload['sender_id']?.toString() ?? '';
    if (cid.isEmpty || senderId.isEmpty) return true;

    var uploadPath = localPath;
    var mime = payload['mime']?.toString() ?? '';
    if (mime.isEmpty || mime == 'application/octet-stream') {
      mime = VMediaCache.mimeFromName(uploadPath);
    }
    var ext = VMediaCache.extFromName(uploadPath);
    if (ext == 'bin') {
      ext = VMediaCache.extForMime(mime, fallback: 'jpg');
    }

    if (mime.startsWith('image/')) {
      try {
        final compressed = await VMediaCache.compressImageFile(File(uploadPath));
        uploadPath = compressed.path;
        mime = 'image/jpeg';
        ext = 'jpg';
      } catch (_) {}
    } else if (mime.startsWith('video/')) {
      final isSticker = payload['attachment_type'] == 'sticker';
      try {
        final compressed = await VMediaCache.compressVideoFile(
            File(uploadPath),
            isSticker: isSticker);
        uploadPath = compressed.path;
        mime = 'video/mp4';
        ext = 'mp4';
      } catch (_) {}
    }

    final stamp = DateTime.now().millisecondsSinceEpoch;
    String stickerTag = '';
    if (payload['attachment_type'] == 'sticker') {
      final rawName = payload['attachment_name']?.toString() ?? '';
      final m = RegExp(
        r'vsticker_t\d+_e\d+_(?:rounded|circle|cutout)',
      ).firstMatch(rawName);
      if (m != null) stickerTag = '_${m.group(0)}';
    }

    final path = '$senderId/$cid/$stamp$stickerTag.$ext';
    await sb.storage.from('chat-media').upload(
          path,
          File(uploadPath),
          fileOptions: FileOptions(contentType: mime, upsert: true),
        );
    final url = sb.storage.from('chat-media').getPublicUrl(path);
    await VMediaCache.register(url, uploadPath);

    await sb.from('messages').insert({
      'conversation_id': cid,
      'sender_id': senderId,
      'body': payload['body']?.toString() ?? '',
      'attachment_url': url,
      'attachment_type': payload['attachment_type']?.toString() ?? 'file',
      'attachment_name': payload['attachment_name']?.toString() ?? '',
      if (payload['reply_to'] != null) 'reply_to': payload['reply_to'],
    });
    return true;
  }

  static Future<bool> _uploadChatVoice(Map<String, dynamic> action) async {
    final payload =
        Map<String, dynamic>.from(action['payload'] as Map? ?? const {});
    final localPath = action['local_media_path']?.toString() ?? '';
    if (localPath.isEmpty || !File(localPath).existsSync()) return true;

    final sb = Supabase.instance.client;
    final cid = payload['conversation_id']?.toString() ?? '';
    final senderId = payload['sender_id']?.toString() ?? '';
    if (cid.isEmpty || senderId.isEmpty) return true;

    var ext = VMediaCache.extFromName(localPath);
    if (ext == 'bin') ext = 'm4a';
    final mime = payload['mime']?.toString().isNotEmpty == true
        ? payload['mime'].toString()
        : (ext == 'm4a' ? 'audio/mp4' : 'audio/$ext');

    final stamp = DateTime.now().millisecondsSinceEpoch;
    final remotePath = '$senderId/$cid/${stamp}_v.$ext';

    String url;
    try {
      await sb.storage.from('chat-media').upload(
            remotePath,
            File(localPath),
            fileOptions: FileOptions(contentType: mime, upsert: true),
          );
      url = sb.storage.from('chat-media').getPublicUrl(remotePath);
    } catch (_) {
      await sb.storage.from('voice-notes').upload(
            remotePath,
            File(localPath),
            fileOptions: FileOptions(contentType: mime, upsert: true),
          );
      url = sb.storage.from('voice-notes').getPublicUrl(remotePath);
    }

    await VMediaCache.register(url, localPath);

    await sb.from('messages').insert({
      'conversation_id': cid,
      'sender_id': senderId,
      'body': payload['body']?.toString() ?? '🎤 Voice message',
      'audio_url': url,
      'audio_ms': payload['audio_ms'],
      if (payload['reply_to'] != null) 'reply_to': payload['reply_to'],
    });
    return true;
  }

  static Future<bool> _uploadPostMedia(Map<String, dynamic> action) async {
    final payload =
        Map<String, dynamic>.from(action['payload'] as Map? ?? const {});
    final sb = Supabase.instance.client;
    final authorId = payload['author_id']?.toString() ?? '';
    if (authorId.isEmpty) return true;

    final stamp = DateTime.now().millisecondsSinceEpoch;
    final bucket = payload['photo_bucket']?.toString() ?? 'post-images';
    final localPaths = <String>[
      for (final p in (payload['image_local_paths'] as List? ?? const []))
        p.toString()
    ];
    final ratios = <double>[
      for (final r in (payload['image_ratios'] as List? ?? const []))
        (r as num).toDouble()
    ];

    final urls = List<String?>.filled(localPaths.length, null);

    Future<void> uploadPhoto(int i) async {
      var lp = localPaths[i];
      if (!File(lp).existsSync()) return;
      var mime = VMediaCache.mimeFromName(lp);
      var ext = VMediaCache.extFromName(lp);
      if (mime == 'application/octet-stream' || ext == 'bin') {
        final bytes = await VMediaCache.readBytes(lp);
        mime = VMediaCache.detectMime(bytes);
        ext = VMediaCache.extForMime(mime, fallback: 'jpg');
      }
      try {
        final compressed = await VMediaCache.compressImageFile(File(lp));
        lp = compressed.path;
        mime = 'image/jpeg';
        ext = 'jpg';
      } catch (_) {}

      final remotePath = '$authorId/${stamp}_$i.$ext';
      await sb.storage.from(bucket).upload(
            remotePath,
            File(lp),
            fileOptions: FileOptions(contentType: mime, upsert: true),
          );
      final url = sb.storage.from(bucket).getPublicUrl(remotePath);
      await VMediaCache.register(url, lp);
      urls[i] = url;
    }

    String? videoUrl;
    Future<void> uploadVideo() async {
      var vPath = payload['video_local_path']?.toString() ?? '';
      if (vPath.isEmpty || !File(vPath).existsSync()) return;
      var vMime = payload['video_mime']?.toString() ?? '';
      if (vMime.isEmpty || vMime == 'application/octet-stream') {
        vMime = VMediaCache.mimeFromName(vPath);
      }
      var vExt = payload['video_ext']?.toString() ??
          VMediaCache.extFromName(vPath);
      if (vExt == 'bin' || vExt.isEmpty) {
        vExt = VMediaCache.extForMime(vMime, fallback: 'mp4');
      }
      try {
        final compressed = await VMediaCache.compressVideoFile(File(vPath));
        vPath = compressed.path;
        vMime = 'video/mp4';
        vExt = 'mp4';
      } catch (_) {}

      final remotePath = '$authorId/${stamp}_v.$vExt';
      await sb.storage.from('post-videos').upload(
            remotePath,
            File(vPath),
            fileOptions: FileOptions(contentType: vMime, upsert: true),
          );
      videoUrl = sb.storage.from('post-videos').getPublicUrl(remotePath);
      await VMediaCache.register(videoUrl!, vPath);
    }

    String? audioUrl;
    Future<void> uploadAudio() async {
      final aPath = payload['audio_local_path']?.toString() ?? '';
      if (aPath.isEmpty || !File(aPath).existsSync()) return;
      final aMime = payload['audio_mime']?.toString() ?? 'audio/mp4';
      final aExt = payload['audio_ext']?.toString() ?? 'm4a';
      final remotePath = '$authorId/$stamp.$aExt';
      await sb.storage.from('post-audio').upload(
            remotePath,
            File(aPath),
            fileOptions: FileOptions(contentType: aMime, upsert: true),
          );
      audioUrl = sb.storage.from('post-audio').getPublicUrl(remotePath);
      await VMediaCache.register(audioUrl!, aPath);
    }

    uploadNotice.value = 'Uploading media...';
    await Future.wait([
      for (var i = 0; i < localPaths.length; i++) uploadPhoto(i),
      uploadVideo(),
      uploadAudio(),
    ]);
    uploadNotice.value = 'Saving post...';

    final finalUrls = <String>[
      for (final u in urls)
        if (u != null) u
    ];

    final body = (payload['body'] ?? '').toString().trim();
    final insertRow = <String, dynamic>{
      'author_id': authorId,
      'body': body.isEmpty ? null : body,
      'image_urls': finalUrls,
      'image_ratios': ratios,
      if ((payload['game_tags'] as List?)?.isNotEmpty == true)
        'game_tags': payload['game_tags'],
      if (payload['community_id'] != null)
        'community_id': payload['community_id'],
      if (audioUrl != null) 'audio_url': audioUrl,
      if (audioUrl != null) 'audio_name': payload['audio_name'] ?? '',
      if (videoUrl != null) 'video_url': videoUrl,
      if (payload['video_duration_sec'] != null)
        'video_duration_sec': payload['video_duration_sec'],
      if (payload['video_trim_start_ms'] != null)
        'video_trim_start_ms': payload['video_trim_start_ms'],
      if (payload['video_trim_end_ms'] != null)
        'video_trim_end_ms': payload['video_trim_end_ms'],
      if (payload['link'] != null) 'link': payload['link'],
      'allow_comments': payload['allow_comments'] ?? true,
      'allow_share': payload['allow_share'] ?? true,
      if (payload['audience'] != null) 'audience': payload['audience'],
      if (payload['visibility'] != null) 'visibility': payload['visibility'],
      'is_sponsored': payload['is_sponsored'] == true,
      if (payload['sponsor_type'] != null)
        'sponsor_type': payload['sponsor_type'],
      if (payload['sponsor_official_id'] != null)
        'sponsor_official_id': payload['sponsor_official_id'],
      if (payload['sponsor_status'] != null)
        'sponsor_status': payload['sponsor_status'],
      if (payload['sponsor_note'] != null)
        'sponsor_note': payload['sponsor_note'],
      if (payload['sponsor_cta'] != null) 'sponsor_cta': payload['sponsor_cta'],
      if (payload['sponsor_objective'] != null)
        'sponsor_objective': payload['sponsor_objective'],
      if (payload['sponsor_duration'] != null)
        'sponsor_duration': payload['sponsor_duration'],
      if (payload['sponsor_target_game'] != null)
        'sponsor_target_game': payload['sponsor_target_game'],
      if (payload['sponsor_target_country'] != null)
        'sponsor_target_country': payload['sponsor_target_country'],
    };

    final row = await sb.from('posts').insert(insertRow).select().single();
    final real = Map<String, dynamic>.from(row as Map);

    if (payload['is_sponsored'] == true) {
      try {
        await sb.from('sponsorship_requests').insert({
          'post_id': real['id'],
          'creator_id': authorId,
          'official_id': payload['sponsor_official_id'],
          'note': payload['sponsor_note'],
          'cta': payload['sponsor_cta'],
          'objective': payload['sponsor_objective'],
          'duration': payload['sponsor_duration'],
          'target_game': payload['sponsor_target_game'],
          'target_country': payload['sponsor_target_country'],
          'status': 'pending',
        });
      } catch (_) {}
    }

    if (payload['author_profile'] is Map) {
      real['profiles'] =
          Map<String, dynamic>.from(payload['author_profile'] as Map);
    }
    if (payload['community_id'] != null) {
      if (payload['communities_map'] is Map) {
        real['communities'] =
            Map<String, dynamic>.from(payload['communities_map'] as Map);
      } else {
        try {
          final c = await sb
              .from('communities')
              .select('id, name, avatar_url, is_verified')
              .eq('id', payload['community_id'])
              .maybeSingle();
          if (c != null) {
            real['communities'] = Map<String, dynamic>.from(c as Map);
          }
        } catch (_) {}
      }
    }
    real['liked'] = false;
    real['like_count'] = 0;
    real['comment_count'] = 0;

    final optId = payload['optimistic_id']?.toString() ?? '';
    await OfflineCache.removeListItem(
      'home_posts',
      (e) => e['id']?.toString() == optId,
    );
    await OfflineCache.prependToList('home_posts', real, maxItems: 80);
    try {
      await OfflineCache.removeListItem(
        'profile_posts_$authorId',
        (e) => e['id']?.toString() == optId,
      );
      await OfflineCache.prependToList(
        'profile_posts_$authorId',
        real,
        maxItems: 80,
      );
    } catch (_) {}
    uploadNotice.value = null;
    homeFeedTick.value++;
    return true;
  }
}