import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../v_media_fast.dart';

const String kVoiceText = '🎤 Voice message';
const _grey = Color(0xFF8A8A8A);
const _waveIdle = Color(0xFF5C6278);
const _waveActive = Color(0xFFFFFFFF);
const _pillBg = Color(0xFF1B1E2B);
const _pillBorder = Color(0xFF252938);

Future<String> vUploadVoice(String path) async {
  final sb = Supabase.instance.client;
  final uid = sb.auth.currentUser?.id ?? 'anon';
  final stamp = DateTime.now().millisecondsSinceEpoch;
  final file = File(path);
  final ext = path.contains('.') ? path.split('.').last.toLowerCase() : 'm4a';
  final contentType = ext == 'm4a' ? 'audio/mp4' : 'audio/$ext';

  Future<String> tryBucket(String bucket) async {
    final remote = '$uid/voice_${stamp}_${file.lengthSync()}.$ext';
    await sb.storage.from(bucket).upload(
          remote,
          file,
          fileOptions: FileOptions(contentType: contentType, upsert: true),
        );
    return sb.storage.from(bucket).getPublicUrl(remote);
  }

  String url;
  try {
    url = await tryBucket('chat-media');
  } catch (_) {
    url = await tryBucket('voice-notes');
  }
  await VMediaCache.register(url, path);
  return url;
}

List<double> _barsFor(String seed, int ms, int count) {
  final fullSeed = '$seed|$ms';
  var h = 0x811c9dc5;
  for (final c in fullSeed.codeUnits) {
    h ^= c;
    h = (h * 0x01000193) & 0xFFFFFFFF;
  }
  final rnd = math.Random(h);
  final bars = <double>[];
  double cur = 0.35 + rnd.nextDouble() * 0.25;
  for (var i = 0; i < count; i++) {
    final r = rnd.nextDouble();
    double delta = (rnd.nextDouble() - 0.5) * 0.38;
    if (r < 0.16) {
      delta += 0.42 + rnd.nextDouble() * 0.38;
    } else if (r > 0.86) {
      delta -= 0.22 + rnd.nextDouble() * 0.15;
    }
    cur = (cur + delta).clamp(0.14, 1.0);
    cur = (cur * 0.86 + 0.44 * 0.14).clamp(0.14, 1.0);
    final harmonic = math.sin(i * 0.48 + (h % 7)) * 0.10;
    bars.add((cur + harmonic).clamp(0.14, 1.0));
  }
  return bars;
}

String _fmtDur(Duration d) {
  final m = d.inMinutes.toString().padLeft(2, '0');
  final s = (d.inSeconds % 60).toString().padLeft(2, '0');
  return '$m:$s';
}

String _hashStr(String s) {
  var h1 = 0x811c9dc5;
  for (final c in s.codeUnits) {
    h1 ^= c;
    h1 = (h1 * 0x01000193) & 0xFFFFFFFF;
  }
  return h1.toRadixString(16);
}

class VVoicePlayer extends StatefulWidget {
  const VVoicePlayer({
    super.key,
    required this.url,
    required this.ms,
    this.trailing,
    this.widthFactor = 0.72,
  });

  final String url;
  final int ms;
  final Widget? trailing;
  final double widthFactor;

  @override
  State<VVoicePlayer> createState() => _VVoicePlayerState();
}

class _VVoicePlayerState extends State<VVoicePlayer> {
  static _VVoicePlayerState? _active;

  final _player = AudioPlayer();
  StreamSubscription<Duration>? _posSub;
  StreamSubscription<PlayerState>? _stateSub;

  bool _ready = false;
  bool _playing = false;
  Duration _pos = Duration.zero;
  Duration _dur = Duration.zero;
  late List<double> _bars;
  int _loadToken = 0;

  @override
  void initState() {
    super.initState();
    _bars = _barsFor(widget.url, widget.ms, 38);
    _dur = Duration(milliseconds: widget.ms > 0 ? widget.ms : 5000);
    _init();
  }

  @override
  void didUpdateWidget(covariant VVoicePlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url || oldWidget.ms != widget.ms) {
      _bars = _barsFor(widget.url, widget.ms, 38);
      _dur = Duration(milliseconds: widget.ms > 0 ? widget.ms : 5000);
      _pos = Duration.zero;
      _playing = false;
      _ready = false;
      _init();
    }
  }

  Future<String?> _persistentLocalPath(String url) async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final vdir = Directory('${dir.path}/v_voice_cache');
      if (!vdir.existsSync()) vdir.createSync(recursive: true);
      final f = File('${vdir.path}/${_hashStr(url)}.m4a');
      return f.existsSync() ? f.path : null;
    } catch (_) {
      return null;
    }
  }

  Future<void> _backgroundDownload(String url) async {
    if (!url.startsWith('http')) return;
    try {
      final existing = await _persistentLocalPath(url);
      if (existing != null) return;
      final dir = await getApplicationDocumentsDirectory();
      final vdir = Directory('${dir.path}/v_voice_cache');
      if (!vdir.existsSync()) vdir.createSync(recursive: true);
      final dest = '${vdir.path}/${_hashStr(url)}.m4a';
      final client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 15);
      try {
        final req = await client.getUrl(Uri.parse(url));
        final res = await req.close();
        if (res.statusCode != 200) return;
        final bb = BytesBuilder(copy: false);
        var total = 0;
        await for (final chunk in res) {
          total += chunk.length;
          if (total > 12 * 1024 * 1024) return;
          bb.add(chunk);
        }
        await File(dest).writeAsBytes(bb.takeBytes(), flush: false);
        await VMediaCache.register(url, dest);
      } finally {
        client.close(force: true);
      }
    } catch (_) {}
  }

  Future<void> _init() async {
    final token = ++_loadToken;
    _posSub?.cancel();
    _stateSub?.cancel();
    _posSub = null;
    _stateSub = null;
    try {
      await _player.stop();
    } catch (_) {}
    if (!mounted || token != _loadToken) return;

    final raw = widget.url;
    String? local;
    local = await _persistentLocalPath(raw);
    local ??= VMediaCache.localPath(raw);
    if (local != null && !File(local).existsSync()) local = null;

    String target = raw;
    bool isFile = false;
    if (local != null) {
      target = local;
      isFile = true;
    } else if (!raw.startsWith('http://') && !raw.startsWith('https://')) {
      final p = raw.startsWith('file://') ? raw.substring(7) : raw;
      if (File(p).existsSync()) {
        target = p;
        isFile = true;
      }
    }

    try {
      Duration? d;
      if (isFile) {
        d = await _player.setFilePath(target);
      } else {
        d = await _player.setUrl(target);
        unawaited(_backgroundDownload(raw));
      }
      if (!mounted || token != _loadToken) return;
      if (d != null && d.inMilliseconds > 0) _dur = d;
      try {
        await _player.setLoopMode(LoopMode.off);
      } catch (_) {}

      _posSub = _player.positionStream.listen((p) {
        if (mounted && token == _loadToken) setState(() => _pos = p);
      });
      _stateSub = _player.playerStateStream.listen((s) {
        if (!mounted || token != _loadToken) return;
        final p = s.playing && s.processingState != ProcessingState.completed;
        if (p != _playing) setState(() => _playing = p);
        if (s.processingState == ProcessingState.completed) {
          _player.seek(Duration.zero);
          _player.pause();
          if (mounted) setState(() => _pos = Duration.zero);
          if (_active == this) _active = null;
        }
      });
      if (mounted && token == _loadToken) setState(() => _ready = true);
    } catch (_) {
      if (mounted && token == _loadToken) setState(() => _ready = false);
    }
  }

  Future<void> _pause() async {
    try {
      await _player.pause();
    } catch (_) {}
  }

  @override
  void dispose() {
    if (_active == this) _active = null;
    _loadToken++;
    _posSub?.cancel();
    _stateSub?.cancel();
    _player.dispose();
    super.dispose();
  }

  Future<void> _toggle() async {
    if (!_ready) return;
    try {
      if (_playing) {
        await _player.pause();
        if (_active == this) _active = null;
      } else {
        if (_active != null && _active != this) {
          await _active!._pause();
        }
        _active = this;
        unawaited(_player.play());
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final totalMs = _dur.inMilliseconds > 0 ? _dur.inMilliseconds : 1;
    final progress = (_pos.inMilliseconds / totalMs).clamp(0.0, 1.0);
    final playedCount = (progress * _bars.length).floor();
    final pillWidth = MediaQuery.of(context).size.width * widget.widthFactor;

    return Container(
      width: pillWidth,
      padding: const EdgeInsets.fromLTRB(12, 9, 14, 8),
      decoration: BoxDecoration(
        color: _pillBg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _pillBorder, width: 0.9),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _ready ? _toggle : null,
            child: SizedBox(
              width: 24,
              height: 24,
              child: Icon(
                _playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                color: Colors.white,
                size: 23,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  height: 24,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      for (var i = 0; i < _bars.length; i++)
                        Container(
                          width: 1.5,
                          height: 3 + (_bars[i] * 21),
                          decoration: BoxDecoration(
                            color: i < playedCount ? _waveActive : _waveIdle,
                            borderRadius: BorderRadius.circular(1.2),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Text(
                      _fmtDur(_playing || _pos > Duration.zero ? _pos : _dur),
                      style: const TextStyle(
                        color: _grey,
                        fontSize: 9.5,
                        height: 1.0,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const Spacer(),
                    if (widget.trailing != null) widget.trailing!,
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class VRecordBar extends StatefulWidget {
  const VRecordBar({super.key, required this.onCancel, required this.onSend});

  final VoidCallback onCancel;
  final void Function(String path, int ms) onSend;

  @override
  State<VRecordBar> createState() => _VRecordBarState();
}

class _VRecordBarState extends State<VRecordBar> {
  final _rec = AudioRecorder();
  Timer? _timer;
  StreamSubscription<Amplitude>? _ampSub;

  int _ms = 0;
  bool _starting = true;
  bool _paused = false;
  bool _finished = false;
  String? _path;

  final List<double> _bars = [];
  double _smooth = 0.18;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    try {
      final has = await _rec.hasPermission();
      if (!has) {
        if (mounted) widget.onCancel();
        return;
      }
      final p =
          '${Directory.systemTemp.path}/v_voice_${DateTime.now().microsecondsSinceEpoch}.m4a';
      await _rec.start(const RecordConfig(encoder: AudioEncoder.aacLc), path: p);
      _path = p;
      try {
        _ampSub = _rec
            .onAmplitudeChanged(const Duration(milliseconds: 80))
            .listen(_onAmp);
      } catch (_) {}
      if (mounted) setState(() => _starting = false);
      _timer = Timer.periodic(const Duration(milliseconds: 100), (_) {
        if (!mounted || _finished) return;
        if (!_paused) {
          setState(() => _ms += 100);
          if (_ms >= 60000) _finish();
        }
      });
    } catch (_) {
      if (mounted) widget.onCancel();
    }
  }

  void _onAmp(Amplitude amp) {
    if (!mounted || _paused || _finished) return;
    final db = amp.current;
    final norm = ((db + 45) / 45).clamp(0.08, 1.0);
    _smooth = (_smooth * 0.65 + norm * 0.35).clamp(0.08, 1.0);
    setState(() {
      _bars.add(_smooth);
      if (_bars.length > 36) _bars.removeAt(0);
    });
  }

  Future<void> _togglePause() async {
    if (_starting || _finished) return;
    try {
      if (_paused) {
        await _rec.resume();
        if (mounted) setState(() => _paused = false);
      } else {
        await _rec.pause();
        if (mounted) setState(() => _paused = true);
      }
    } catch (_) {}
  }

  Future<void> _finish() async {
    if (_finished) return;
    _finished = true;
    _timer?.cancel();
    _ampSub?.cancel();
    try {
      final p = await _rec.stop();
      final finalPath = p ?? _path;
      final totalMs = _ms;
      if (finalPath != null && totalMs > 400) {
        widget.onSend(finalPath, totalMs);
      } else {
        widget.onCancel();
      }
    } catch (_) {
      widget.onCancel();
    }
  }

  Future<void> _cancel() async {
    if (_finished) return;
    _finished = true;
    _timer?.cancel();
    _ampSub?.cancel();
    try {
      await _rec.stop();
      if (_path != null && File(_path!).existsSync()) {
        File(_path!).deleteSync();
      }
    } catch (_) {}
    widget.onCancel();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _ampSub?.cancel();
    _rec.dispose();
    super.dispose();
  }

  Widget _liveWave() {
    final showBars = _bars.isEmpty ? List<double>.filled(32, 0.18) : _bars;
    return SizedBox(
      height: 24,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          for (final v in showBars)
            AnimatedContainer(
              duration: const Duration(milliseconds: 90),
              width: 1.5,
              height: 3 + (v * 21),
              decoration: BoxDecoration(
                color: _paused ? const Color(0xFF5C6278) : const Color(0xFFFFFFFF),
                borderRadius: BorderRadius.circular(1.2),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final secs = (_ms / 1000).floor();
    final label = secs < 10 ? '0$secs' : '$secs';

    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 10),
      child: Container(
        padding: const EdgeInsets.fromLTRB(6, 8, 8, 8),
        decoration: BoxDecoration(
          color: _pillBg,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: _pillBorder),
        ),
        child: Row(
          children: [
            IconButton(
              onPressed: _cancel,
              icon: const Icon(Icons.close, color: Colors.white70, size: 20),
            ),
            GestureDetector(
              onTap: _togglePause,
              child: SizedBox(
                width: 28,
                height: 28,
                child: Icon(
                  _paused ? Icons.play_arrow_rounded : Icons.pause_rounded,
                  color: Colors.white,
                  size: 22,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _liveWave(),
                  const SizedBox(height: 2),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (!_paused)
                        const Padding(
                          padding: EdgeInsets.only(right: 5),
                          child: Icon(Icons.fiber_manual_record,
                              color: Color(0xFFFF4D67), size: 9),
                        ),
                      Text(
                        _paused ? 'Paused  0:$label' : '0:$label',
                        style: TextStyle(
                          color: _paused
                              ? const Color(0xFFB8C0D4)
                              : Colors.white70,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            GestureDetector(
              onTap: (_starting || _finished) ? null : _finish,
              child: Container(
                width: 38,
                height: 38,
                decoration: const BoxDecoration(
                  color: Color(0xFF6D5DF6),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.arrow_upward_rounded,
                    color: Colors.white, size: 19),
              ),
            ),
          ],
        ),
      ),
    );
  }
}