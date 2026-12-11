import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:video_player/video_player.dart';

const _grey = Color(0xFF8A8A8A);
const _dark = Color(0xFF111111);

/// Full screen viewer for one person's live statuses.
/// - tap the right side: next, tap the left side: back
/// - press and hold: pause
/// - your own statuses have a delete button
class StatusViewerScreen extends StatefulWidget {
  const StatusViewerScreen({
    super.key,
    required this.authorId,
    required this.name,
    required this.avatarUrl,
    required this.mine,
  });

  final String authorId;
  final String name;
  final String? avatarUrl;
  final bool mine;

  @override
  State<StatusViewerScreen> createState() => _StatusViewerScreenState();
}

class _StatusViewerScreenState extends State<StatusViewerScreen>
    with SingleTickerProviderStateMixin {
  final _sb = Supabase.instance.client;
  late final AnimationController _anim;

  List<Map<String, dynamic>> _items = [];
  bool _loading = true;
  bool _ready = false;
  int _index = 0;
  int _token = 0;
  VideoPlayerController? _video;

  @override
  void initState() {
    super.initState();
    _anim = AnimationController(vsync: this)
      ..addStatusListener((s) {
        if (s == AnimationStatus.completed) _next();
      });
    _load();
  }

  @override
  void dispose() {
    _token++;
    _anim.dispose();
    _video?.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final rows = await _sb
          .from('statuses')
          .select('id, media_url, media_type, caption, created_at')
          .eq('author_id', widget.authorId)
          .gt('expires_at', DateTime.now().toUtc().toIso8601String())
          .order('created_at', ascending: true);
      _items = List<Map<String, dynamic>>.from(rows);
    } catch (_) {
      _items = [];
    }
    if (!mounted) return;
    if (_items.isEmpty) {
      setState(() => _loading = false);
      return;
    }
    setState(() => _loading = false);
    _start(0);
  }

  Future<void> _start(int i) async {
    final token = ++_token;
    _anim.stop();
    _anim.value = 0;
    final old = _video;
    _video = null;
    if (mounted) {
      setState(() {
        _index = i;
        _ready = false;
      });
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => old?.dispose());

    final item = _items[i];
    if (item['media_type'] == 'video') {
      final c = VideoPlayerController.networkUrl(
          Uri.parse(item['media_url'].toString()));
      try {
        await c.initialize();
      } catch (_) {
        await c.dispose();
        if (token == _token && mounted) {
          _anim.duration = const Duration(seconds: 4);
          setState(() => _ready = true);
          _anim.forward(from: 0);
        }
        return;
      }
      if (token != _token || !mounted) {
        await c.dispose();
        return;
      }
      var d = c.value.duration;
      if (d == Duration.zero || d.inSeconds > 30) {
        d = const Duration(seconds: 30);
      }
      _video = c;
      c.setLooping(false);
      c.play();
      _anim.duration = d;
      setState(() => _ready = true);
      _anim.forward(from: 0);
    } else {
      _anim.duration = const Duration(seconds: 5);
      setState(() => _ready = true);
      _anim.forward(from: 0);
    }
  }

  void _next() {
    if (_index < _items.length - 1) {
      _start(_index + 1);
    } else {
      _close();
    }
  }

  void _prev() {
    if (_index > 0) {
      _start(_index - 1);
    } else {
      _start(0);
    }
  }

  void _close() {
    if (mounted) Navigator.of(context).pop();
  }

  void _hold(bool on) {
    if (on) {
      _anim.stop();
      _video?.pause();
    } else {
      _video?.play();
      _anim.forward();
    }
  }

  Future<void> _delete() async {
    _anim.stop();
    _video?.pause();
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        backgroundColor: _dark,
        title: const Text('Delete this status?',
            style: TextStyle(color: Colors.white)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(d).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(d).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true) {
      _video?.play();
      _anim.forward();
      return;
    }
    final item = _items[_index];
    try {
      await _sb.from('statuses').delete().eq('id', item['id']);
      try {
        final url = item['media_url'].toString();
        final marker = '/status-media/';
        final at = url.indexOf(marker);
        if (at != -1) {
          await _sb.storage
              .from('status-media')
              .remove([url.substring(at + marker.length)]);
        }
      } catch (_) {}
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not delete the status.')),
        );
      }
      _video?.play();
      _anim.forward();
      return;
    }
    _items.removeAt(_index);
    if (_items.isEmpty) {
      _close();
    } else {
      _start(_index >= _items.length ? _items.length - 1 : _index);
    }
  }

  String _ago(String? iso) {
    final t = DateTime.tryParse(iso ?? '')?.toLocal();
    if (t == null) return '';
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 1) return 'now';
    if (d.inMinutes < 60) return '${d.inMinutes}m ago';
    return '${d.inHours}h ago';
  }

  Widget _avatar() {
    final url = widget.avatarUrl;
    const empty = ColoredBox(
      color: Color(0xFF1C1C1C),
      child: Icon(Icons.person, color: _grey, size: 20),
    );
    return ClipOval(
      child: SizedBox(
        width: 36,
        height: 36,
        child: (url == null || url.isEmpty)
            ? empty
            : Image.network(url,
                fit: BoxFit.cover, errorBuilder: (c, e, s) => empty),
      ),
    );
  }

  Widget _media() {
    if (!_ready) {
      return const Center(
        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
      );
    }
    final item = _items[_index];
    if (item['media_type'] == 'video') {
      final v = _video;
      if (v == null || !v.value.isInitialized) {
        return const Center(
          child: Icon(Icons.videocam_off_outlined, color: _grey, size: 40),
        );
      }
      return Center(
        child: AspectRatio(
          aspectRatio: v.value.aspectRatio,
          child: VideoPlayer(v),
        ),
      );
    }
    return SizedBox.expand(
      child: Image.network(
        item['media_url'].toString(),
        fit: BoxFit.contain,
        loadingBuilder: (c, child, p) => p == null
            ? child
            : const Center(
                child: CircularProgressIndicator(
                    strokeWidth: 2, color: Colors.white),
              ),
        errorBuilder: (c, e, s) => const Center(
          child: Icon(Icons.broken_image_outlined, color: _grey, size: 40),
        ),
      ),
    );
  }

  Widget _bars() {
    return AnimatedBuilder(
      animation: _anim,
      builder: (context, _) => Row(children: [
        for (var i = 0; i < _items.length; i++)
          Expanded(
            child: Container(
              height: 3,
              margin: const EdgeInsets.symmetric(horizontal: 2),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(2),
                child: LinearProgressIndicator(
                  value: i < _index ? 1 : (i == _index ? _anim.value : 0),
                  backgroundColor: Colors.white24,
                  valueColor: const AlwaysStoppedAnimation(Colors.white),
                ),
              ),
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
        body: Center(
          child:
              CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
        ),
      );
    }
    if (_items.isEmpty) {
      return Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black,
          iconTheme: const IconThemeData(color: Colors.white),
        ),
        body: const Center(
          child: Text('No status to show.', style: TextStyle(color: _grey)),
        ),
      );
    }
    final item = _items[_index];
    final caption = (item['caption'] ?? '').toString();

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(children: [
        Positioned.fill(child: _media()),
        // tap left = back, tap right = next, hold = pause
        Positioned.fill(
          child: Row(children: [
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _prev,
                onLongPressStart: (_) => _hold(true),
                onLongPressEnd: (_) => _hold(false),
              ),
            ),
            Expanded(
              flex: 2,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _next,
                onLongPressStart: (_) => _hold(true),
                onLongPressEnd: (_) => _hold(false),
              ),
            ),
          ]),
        ),
        // top: bars and who posted it
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              _bars(),
              const SizedBox(height: 10),
              Row(children: [
                const SizedBox(width: 6),
                _avatar(),
                const SizedBox(width: 10),
                Expanded(
                  child: Row(children: [
                    Flexible(
                      child: Text(widget.name,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 15,
                              fontWeight: FontWeight.w600)),
                    ),
                    const SizedBox(width: 8),
                    Text(_ago(item['created_at']?.toString()),
                        style: const TextStyle(color: Colors.white70, fontSize: 12)),
                  ]),
                ),
                if (widget.mine)
                  IconButton(
                    onPressed: _delete,
                    icon: const Icon(Icons.delete_outline, color: Colors.white),
                  ),
                IconButton(
                  onPressed: _close,
                  icon: const Icon(Icons.close, color: Colors.white),
                ),
              ]),
            ]),
          ),
        ),
        if (caption.isNotEmpty)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: IgnorePointer(
              child: Container(
                padding: EdgeInsets.fromLTRB(
                    20, 40, 20, 24 + MediaQuery.of(context).padding.bottom),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0x00000000), Color(0xCC000000)],
                  ),
                ),
                child: Text(caption,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        color: Colors.white, fontSize: 16, height: 1.35)),
              ),
            ),
          ),
      ]),
    );
  }
}
