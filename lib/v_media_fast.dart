import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:video_player/video_player.dart';

import 'offline_cache.dart';

class VMediaCache {
  VMediaCache._();
  static final Map<String, String> _mem = {};
  static bool _warmed = false;

  static Future<void> warm() async {
    if (_warmed) return;
    _warmed = true;
    try {
      final raw = await OfflineCache.load('media_local_paths');
      if (raw is Map) {
        for (final e in raw.entries) {
          final p = e.value?.toString() ?? '';
          if (p.isNotEmpty) _mem[e.key.toString()] = p;
        }
      }
    } catch (_) {}
    try {
      OfflineCache.changes.listen((_) {
        unawaited(VMediaOutbox.flush());
      });
    } catch (_) {}
    Timer.periodic(const Duration(seconds: 20), (_) {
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
    if (cached != null && cached.isNotEmpty) {
      if (File(cached).existsSync()) return cached;
      _mem.remove(u);
    }
    return null;
  }

  static Future<String> saveBytes(Uint8List bytes, {String ext = 'jpg'}) async {
    final dir = Directory('${Directory.systemTemp.path}/v_media');
    if (!dir.existsSync()) dir.createSync(recursive: true);
    final stamp = DateTime.now().microsecondsSinceEpoch;
    final safeExt = ext.isEmpty ? 'bin' : ext;
    final file = File('${dir.path}/v_${stamp}_${bytes.length}.$safeExt');
    await file.writeAsBytes(bytes, flush: false);
    return file.path;
  }

  static Future<String> saveFile(File src, {String ext = 'bin'}) async {
    if (src.parent.path.contains('${Platform.pathSeparator}v_media')) {
      return src.path;
    }
    final dir = Directory('${Directory.systemTemp.path}/v_media');
    if (!dir.existsSync()) dir.createSync(recursive: true);
    final stamp = DateTime.now().microsecondsSinceEpoch;
    final safeExt = ext.isEmpty ? 'bin' : ext;
    final dest = File('${dir.path}/v_${stamp}_${src.lengthSync()}.$safeExt');
    try {
      await src.copy(dest.path);
      return dest.path;
    } catch (_) {
      return src.path;
    }
  }

  static Future<Uint8List> readBytes(String path) {
    return compute(_readBytesSync, path);
  }

  static Uint8List _readBytesSync(String path) =>
      File(path).readAsBytesSync();

  static Future<void> register(String remoteUrl, String localPath) async {
    if (remoteUrl.isEmpty || localPath.isEmpty) return;
    _mem[remoteUrl] = localPath;
    try {
      await OfflineCache.registerMediaLocalPath(remoteUrl, localPath);
    } catch (_) {}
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

class VMediaImage extends StatelessWidget {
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

  Widget _fallback() => Container(
        width: width,
        height: height,
        color: backgroundColor,
        child: Icon(errorIcon, color: const Color(0xFF8A8A8A)),
      );

  @override
  Widget build(BuildContext context) {
    final local = VMediaCache.localPath(url);
    if (local != null) {
      return Image.file(
        File(local),
        width: width,
        height: height,
        fit: fit,
        errorBuilder: (c, e, s) => _fallback(),
      );
    }
    if (url.startsWith('http')) {
      return Image.network(
        url,
        width: width,
        height: height,
        fit: fit,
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

  static Future<void> flush() async {
    if (_flushing) return;
    _flushing = true;
    try {
      await OfflineCache.flushOutbox(_handle, maxAttempts: 999999);
    } catch (_) {
    } finally {
      _flushing = false;
    }
  }

  static Future<bool> _handle(Map<String, dynamic> action) async {
    final type = action['type']?.toString() ?? '';
    if (type == 'chat_media') return _uploadChatMedia(action);
    if (type == 'post_media') return _uploadPostMedia(action);
    return false;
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

    var mime = payload['mime']?.toString() ?? '';
    if (mime.isEmpty || mime == 'application/octet-stream') {
      mime = VMediaCache.mimeFromName(localPath);
    }
    var ext = VMediaCache.extFromName(localPath);
    if (ext == 'bin') {
      ext = VMediaCache.extForMime(mime, fallback: 'jpg');
    }

    final stamp = DateTime.now().millisecondsSinceEpoch;
    final path = '$senderId/$cid/$stamp.$ext';
    await sb.storage.from('chat-media').upload(
          path,
          File(localPath),
          fileOptions: FileOptions(contentType: mime),
        );
    final url = sb.storage.from('chat-media').getPublicUrl(path);
    await VMediaCache.register(url, localPath);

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

  static Future<bool> _uploadPostMedia(Map<String, dynamic> action) async {
    final payload =
        Map<String, dynamic>.from(action['payload'] as Map? ?? const {});
    final sb = Supabase.instance.client;
    final authorId = payload['author_id']?.toString() ?? '';
    if (authorId.isEmpty) return true;

    final stamp = DateTime.now().millisecondsSinceEpoch;
    final bucket = payload['photo_bucket']?.toString() ?? 'post-images';
    final localPaths = [
      for (final p in (payload['image_local_paths'] as List? ?? const []))
        p.toString()
    ];
    final ratios = [
      for (final r in (payload['image_ratios'] as List? ?? const []))
        (r as num).toDouble()
    ];

    final urls = <String>[];
    for (var i = 0; i < localPaths.length; i++) {
      final lp = localPaths[i];
      if (!File(lp).existsSync()) continue;
      var mime = VMediaCache.mimeFromName(lp);
      var ext = VMediaCache.extFromName(lp);
      if (mime == 'application/octet-stream') {
        final bytes = await VMediaCache.readBytes(lp);
        mime = VMediaCache.detectMime(bytes);
        ext = VMediaCache.extForMime(mime, fallback: 'jpg');
      }
      final remotePath = '$authorId/${stamp}_$i.$ext';
      await sb.storage.from(bucket).upload(
            remotePath,
            File(lp),
            fileOptions: FileOptions(contentType: mime),
          );
      final url = sb.storage.from(bucket).getPublicUrl(remotePath);
      await VMediaCache.register(url, lp);
      urls.add(url);
    }

    String? videoUrl;
    final vPath = payload['video_local_path']?.toString() ?? '';
    if (vPath.isNotEmpty && File(vPath).existsSync()) {
      final vMime = payload['video_mime']?.toString() ?? 'video/mp4';
      final vExt = VMediaCache.extFromName(vPath);
      final remotePath = '$authorId/$stamp.$vExt';
      await sb.storage.from('post-videos').upload(
            remotePath,
            File(vPath),
            fileOptions: FileOptions(contentType: vMime),
          );
      videoUrl = sb.storage.from('post-videos').getPublicUrl(remotePath);
      await VMediaCache.register(videoUrl, vPath);
    }

    String? audioUrl;
    final aPath = payload['audio_local_path']?.toString() ?? '';
    if (aPath.isNotEmpty && File(aPath).existsSync()) {
      final aMime = payload['audio_mime']?.toString() ?? 'audio/mp4';
      final aExt = payload['audio_ext']?.toString() ?? 'm4a';
      final remotePath = '$authorId/$stamp.$aExt';
      await sb.storage.from('post-audio').upload(
            remotePath,
            File(aPath),
            fileOptions: FileOptions(contentType: aMime),
          );
      audioUrl = sb.storage.from('post-audio').getPublicUrl(remotePath);
      await VMediaCache.register(audioUrl, aPath);
    }

    final body = (payload['body'] ?? '').toString().trim();
    final row = await sb.from('posts').insert({
      'author_id': authorId,
      'body': body.isEmpty ? null : body,
      'image_urls': urls,
      'image_ratios': ratios,
      if ((payload['game_tags'] as List?)?.isNotEmpty == true)
        'game_tags': payload['game_tags'],
      if (payload['community_id'] != null)
        'community_id': payload['community_id'],
      if (audioUrl != null) 'audio_url': audioUrl,
      if (audioUrl != null) 'audio_name': payload['audio_name'] ?? '',
      if (videoUrl != null) 'video_url': videoUrl,
    }).select().single();

    final real = Map<String, dynamic>.from(row as Map);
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
    homeFeedTick.value++;
    return true;
  }
}