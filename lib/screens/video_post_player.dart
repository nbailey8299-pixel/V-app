import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

const _dark = Color(0xFF111111);
const _grey = Color(0xFF8A8A8A);

String _dur(Duration d) {
  final m = d.inMinutes;
  final s = (d.inSeconds % 60).toString().padLeft(2, '0');
  return '$m:$s';
}

class VideoPostPlayer extends StatefulWidget {
  const VideoPostPlayer({
    super.key,
    required this.url,
    this.trimStartMs,
    this.trimEndMs,
  });

  final String url;
  final int? trimStartMs;
  final int? trimEndMs;

  static final Set<_VideoPostPlayerState> _instances = {};

  static void pauseAll() {
    for (final s in List<_VideoPostPlayerState>.from(_instances)) {
      s._pause();
    }
  }

  @override
  State<VideoPostPlayer> createState() => _VideoPostPlayerState();
}

class _VideoPostPlayerState extends State<VideoPostPlayer>
    with WidgetsBindingObserver {
  static _VideoPostPlayerState? _current;

  VideoPlayerController? _c;
  bool _failed = false;
  bool _muted = false;

  int get _trimStart => widget.trimStartMs ?? 0;
  int get _trimEnd => widget.trimEndMs ?? 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    VideoPostPlayer._instances.add(this);
    _init();
  }

  @override
  void didUpdateWidget(covariant VideoPostPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) {
      _c?.removeListener(_tick);
      _c?.dispose();
      _c = null;
      _failed = false;
      _init();
    } else if (oldWidget.trimStartMs != widget.trimStartMs ||
        oldWidget.trimEndMs != widget.trimEndMs) {
      _seekToStart();
    }
  }

  Future<void> _init() async {
    try {
      final c = VideoPlayerController.networkUrl(Uri.parse(widget.url));
      _c = c;
      await c.initialize();
      await c.setLooping(_trimEnd <= 0);
      if (_trimStart > 0) {
        await c.seekTo(Duration(milliseconds: _trimStart));
      }
      c.addListener(_tick);
      if (mounted) setState(() {});
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _seekToStart() async {
    final c = _c;
    if (c == null || !c.value.isInitialized) return;
    await c.seekTo(Duration(milliseconds: _trimStart));
  }

  void _tick() {
    final c = _c;
    if (!mounted || c == null) return;

    final pos = c.value.position.inMilliseconds;
    if (_trimEnd > 0 && c.value.isPlaying && pos >= _trimEnd) {
      if (_trimStart > 0) {
        c.pause();
        c.seekTo(Duration(milliseconds: _trimStart));
      } else {
        c.pause();
        c.seekTo(Duration.zero);
      }
    }

    final currentRoute = ModalRoute.of(context);
    final routeActive = currentRoute == null || currentRoute.isCurrent;
    if (c.value.isPlaying && (!_onScreen() || !routeActive)) {
      c.pause();
    }

    setState(() {});
  }

  bool _onScreen() {
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.attached) return false;

    final top = box.localToGlobal(Offset.zero).dy;
    final screen = MediaQuery.of(context).size.height;

    return top + box.size.height > 90 && top < screen - 50;
  }

  void _pause() {
    final c = _c;
    if (c != null && c.value.isPlaying) {
      c.pause();
      if (mounted) setState(() {});
    }
  }

  void _toggle() {
    final c = _c;
    if (c == null || !c.value.isInitialized) return;

    if (c.value.isPlaying) {
      c.pause();
    } else {
      if (_current != null && _current != this) _current!._pause();
      _current = this;

      final pos = c.value.position.inMilliseconds;
      if (_trimEnd > 0 &&
          (pos < _trimStart || pos >= _trimEnd - 50)) {
        c.seekTo(Duration(milliseconds: _trimStart));
      }
      c.play();
    }

    setState(() {});
  }

  void _toggleMute() {
    final c = _c;
    if (c == null) return;

    setState(() => _muted = !_muted);
    c.setVolume(_muted ? 0 : 1);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      _pause();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    VideoPostPlayer._instances.remove(this);
    if (_current == this) _current = null;
    _c?.removeListener(_tick);
    _c?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;

    if (_failed) {
      return AspectRatio(
        aspectRatio: 16 / 9,
        child: Container(
          color: _dark,
          child: const Center(
            child: Icon(Icons.videocam_off_outlined, color: _grey, size: 30),
          ),
        ),
      );
    }

    if (c == null || !c.value.isInitialized) {
      return AspectRatio(
        aspectRatio: 16 / 9,
        child: Container(
          color: _dark,
          child: const Center(
            child: SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.white54,
              ),
            ),
          ),
        ),
      );
    }

    final ratio = c.value.aspectRatio.clamp(0.8, 1.78).toDouble();
    final playing = c.value.isPlaying;

    final start = _trimStart;
    final end = _trimEnd > 0 ? _trimEnd : c.value.duration.inMilliseconds;
    final totalTrim = (end - start) > 0 ? (end - start) : 1;
    final currentMs = (c.value.position.inMilliseconds - start)
        .clamp(0, totalTrim)
        .toInt();
    final progress = currentMs / totalTrim;

    return AspectRatio(
      aspectRatio: ratio,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _toggle,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(
              color: Colors.black,
              child: FittedBox(
                fit: BoxFit.cover,
                clipBehavior: Clip.hardEdge,
                child: SizedBox(
                  width: c.value.size.width,
                  height: c.value.size.height,
                  child: VideoPlayer(c),
                ),
              ),
            ),
            if (!playing)
              Center(
                child: Container(
                  width: 62,
                  height: 62,
                  decoration: const BoxDecoration(
                    color: Color(0x99000000),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.play_arrow_rounded,
                    color: Colors.white,
                    size: 40,
                  ),
                ),
              ),
            if (!playing)
              Positioned(
                left: 12,
                bottom: 14,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0x99000000),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    _dur(Duration(milliseconds: totalTrim)),
                    style: const TextStyle(color: Colors.white, fontSize: 12),
                  ),
                ),
              ),
            Positioned(
              right: 10,
              bottom: 14,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _toggleMute,
                child: Container(
                  width: 32,
                  height: 32,
                  decoration: const BoxDecoration(
                    color: Color(0x99000000),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    _muted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
                    color: Colors.white,
                    size: 18,
                  ),
                ),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 2,
                backgroundColor: Colors.white12,
                valueColor: const AlwaysStoppedAnimation(Colors.white),
              ),
            ),
          ],
        ),
      ),
    );
  }
}