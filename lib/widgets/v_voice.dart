import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:record/record.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const String kVoiceText = '🎤 Voice message';
const _grey = Color(0xFF8A8A8A);
const _waveIdle = Color(0xFF5C6278);
const _waveActive = Color(0xFFFFFFFF);
const _pillBg = Color(0xFF1B1E2B);
const _pillBorder = Color(0xFF262A3B);

Future<String> vUploadVoice(String path) async {
  final sb = Supabase.instance.client;
  final uid = sb.auth.currentUser?.id ?? 'anon';
  final stamp = DateTime.now().millisecondsSinceEpoch;
  final file = File(path);
  final ext = path.contains('.') ? path.split('.').last.toLowerCase() : 'm4a';
  final contentType = ext == 'm4a' ? 'audio/mp4' : 'audio/$ext';

  Future<String> tryBucket(String bucket) async {
    final remote = '$uid/voice_$stamp.$ext';
    await sb.storage.from(bucket).upload(
          remote,
          file,
          fileOptions: FileOptions(contentType: contentType, upsert: true),
        );
    return sb.storage.from(bucket).getPublicUrl(remote);
  }

  try {
    return await tryBucket('chat-media');
  } catch (_) {
    return await tryBucket('voice-notes');
  }
}

List<double> _barsFor(String seed, int count) {
  final h = seed.hashCode;
  final rnd = math.Random(h);
  return List<double>.generate(count, (i) {
    final wave = math.sin(i * 0.55) * 0.35 + 0.65;
    final rand = 0.55 + rnd.nextDouble() * 0.45;
    return (wave * rand).clamp(0.22, 1.0);
  });
}

String _fmtDur(Duration d) {
  final m = d.inMinutes.toString().padLeft(2, '0');
  final s = (d.inSeconds % 60).toString().padLeft(2, '0');
  return '$m:$s';
}

class VVoicePlayer extends StatefulWidget {
  const VVoicePlayer({
    super.key,
    required this.url,
    required this.ms,
    this.bare = false,
  });

  final String url;
  final int ms;
  final bool bare;

  @override
  State<VVoicePlayer> createState() => _VVoicePlayerState();
}

class _VVoicePlayerState extends State<VVoicePlayer> {
  final _player = AudioPlayer();
  StreamSubscription<Duration>? _posSub;
  StreamSubscription<PlayerState>? _stateSub;

  bool _ready = false;
  bool _playing = false;
  Duration _pos = Duration.zero;
  Duration _dur = Duration.zero;
  late List<double> _bars;

  @override
  void initState() {
    super.initState();
    _bars = _barsFor(widget.url, 34);
    _dur = Duration(milliseconds: widget.ms > 0 ? widget.ms : 5000);
    _init();
  }

  Future<void> _init() async {
    try {
      final d = await _player.setUrl(widget.url);
      if (d != null && d.inMilliseconds > 0) _dur = d;
      try {
        await _player.setLoopMode(LoopMode.off);
      } catch (_) {}

      _posSub = _player.positionStream.listen((p) {
        if (mounted) setState(() => _pos = p);
      });

      _stateSub = _player.playerStateStream.listen((s) {
        if (!mounted) return;
        final p = s.playing && s.processingState != ProcessingState.completed;
        if (p != _playing) setState(() => _playing = p);
        if (s.processingState == ProcessingState.completed) {
          _player.seek(Duration.zero);
          _player.pause();
          if (mounted) setState(() => _pos = Duration.zero);
        }
      });

      if (mounted) setState(() => _ready = true);
    } catch (_) {}
  }

  @override
  void dispose() {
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
      } else {
        // IMPORTANT: do not await play(); just_audio's play() completes
        // only when playback ends/pauses, which would hang the button.
        unawaited(_player.play());
      }
    } catch (_) {}
  }

  Widget _content() {
    final totalMs = _dur.inMilliseconds > 0 ? _dur.inMilliseconds : 1;
    final progress = (_pos.inMilliseconds / totalMs).clamp(0.0, 1.0);
    final playedCount = (progress * _bars.length).floor();

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        GestureDetector(
          onTap: _ready ? _toggle : null,
          child: Container(
            width: 36,
            height: 36,
            decoration: const BoxDecoration(
              color: Color(0xFF2B3046),
              shape: BoxShape.circle,
            ),
            child: Icon(
              _playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
              color: Colors.white,
              size: 22,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: 28,
              width: 150,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  for (var i = 0; i < _bars.length; i++)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 1.4),
                      child: Container(
                        width: 2.2,
                        height: 6 + (_bars[i] * 20),
                        decoration: BoxDecoration(
                          color: i <= playedCount ? _waveActive : _waveIdle,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 2),
            Text(
              _fmtDur(_playing || _pos > Duration.zero ? _pos : _dur),
              style: const TextStyle(color: _grey, fontSize: 10.5),
            ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.bare) return _content();

    return Container(
      padding: const EdgeInsets.fromLTRB(10, 10, 12, 10),
      decoration: BoxDecoration(
        color: _pillBg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _pillBorder),
      ),
      child: _content(),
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
          '${Directory.systemTemp.path}/v_voice_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _rec.start(const RecordConfig(encoder: AudioEncoder.aacLc), path: p);
      _path = p;

      // Live amplitude trace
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
    // dB typically between -45 and -10 for speech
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
    final showBars = _bars.isEmpty
        ? List<double>.filled(28, 0.18)
        : _bars;

    return SizedBox(
      height: 26,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          for (final v in showBars)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 1.2),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 90),
                width: 2.2,
                height: 5 + (v * 19),
                decoration: BoxDecoration(
                  color: _paused
                      ? const Color(0xFF5C6278)
                      : const Color(0xFFFFFFFF),
                  borderRadius: BorderRadius.circular(2),
                ),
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
              child: Container(
                width: 36,
                height: 36,
                decoration: const BoxDecoration(
                  color: Color(0xFF2B3046),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  _paused ? Icons.play_arrow_rounded : Icons.pause_rounded,
                  color: Colors.white,
                  size: 21,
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
                          padding: EdgeInsets.only(right: 6),
                          child: Icon(Icons.fiber_manual_record,
                              color: Color(0xFFFF4D67), size: 10),
                        ),
                      Text(
                        _paused ? 'Paused  0:$label' : '0:$label',
                        style: TextStyle(
                          color: _paused
                              ? const Color(0xFFB8C0D4)
                              : Colors.white70,
                          fontSize: 12,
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
                width: 40,
                height: 40,
                decoration: const BoxDecoration(
                  color: Color(0xFF6D5DF6),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.arrow_upward_rounded,
                    color: Colors.white, size: 20),
              ),
            ),
          ],
        ),
      ),
    );
  }
}