import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Text saved in the message body for a voice note (used in previews).
const kVoiceText = '🎤 Voice message';

String vDur(Duration d) =>
    '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

/// Uploads a recording to the "voice" bucket and returns its public link.
Future<String> vUploadVoice(String path) async {
  final sb = Supabase.instance.client;
  final name =
      '${sb.auth.currentUser!.id}/${DateTime.now().millisecondsSinceEpoch}.m4a';
  final bytes = await File(path).readAsBytes();
  await sb.storage.from('voice').uploadBinary(
        name,
        bytes,
        fileOptions: const FileOptions(contentType: 'audio/mp4'),
      );
  try {
    await File(path).delete();
  } catch (_) {}
  return sb.storage.from('voice').getPublicUrl(name);
}

/// Replaces the message box while recording: live waveform, timer, bin, send.
class VRecordBar extends StatefulWidget {
  const VRecordBar({super.key, required this.onCancel, required this.onSend});

  final VoidCallback onCancel;

  /// Called with the file path and the length in milliseconds.
  /// The parent should upload, send, then hide this bar.
  final Future<void> Function(String path, int ms) onSend;

  @override
  State<VRecordBar> createState() => _VRecordBarState();
}

class _VRecordBarState extends State<VRecordBar> {
  static const _barCount = 24;
  static const _accent = Color(0xFF20D58F);
  static const _surface = Color(0xFF101714);
  static const _border = Color(0xFF1E2A24);
  static const _red = Color(0xFFFF3B4F);

  final _rec = AudioRecorder();
  final _watch = Stopwatch();
  final List<double> _levels = List<double>.filled(_barCount, 0.12);

  StreamSubscription<Amplitude>? _ampSub;
  Timer? _tick;
  DateTime? _lastAmpAt;
  bool _ready = false;
  bool _busy = false;

  String? _pendingPath;
  int _pendingMs = 0;

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void dispose() {
    _tick?.cancel();
    _ampSub?.cancel();
    _rec.dispose();
    super.dispose();
  }

  void _say(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(msg),
        backgroundColor: const Color(0xFF1A1A1A),
        duration: const Duration(seconds: 2),
      ));
  }

  void _pushLevel(double v) {
    if (!mounted) return;
    setState(() {
      _levels.removeAt(0);
      _levels.add(v.clamp(0.08, 1.0));
    });
  }

  double _normalizeAmplitude(Amplitude amp) {
    // record returns dBFS (<= 0) on Android/iOS; guard other platforms too.
    if (amp.current <= 0) {
      final db = amp.current.clamp(-55.0, 0.0);
      return ((db + 55.0) / 55.0).clamp(0.08, 1.0);
    }
    final maxAmp = amp.max > 0 ? amp.max : 1.0;
    return (amp.current / maxAmp).clamp(0.08, 1.0);
  }

  Future<void> _start() async {
    try {
      if (!await _rec.hasPermission()) {
        _say('Allow the microphone to record voice messages.');
        widget.onCancel();
        return;
      }
      final dir = await getTemporaryDirectory();
      await _rec.start(
        const RecordConfig(
          encoder: AudioEncoder.aacLc,
          bitRate: 64000,
          sampleRate: 44100,
        ),
        path: '${dir.path}/v_${DateTime.now().millisecondsSinceEpoch}.m4a',
      );

      _ampSub = _rec
          .onAmplitudeChanged(const Duration(milliseconds: 100))
          .listen((amp) {
        _lastAmpAt = DateTime.now();
        _pushLevel(_normalizeAmplitude(amp));
      });

      _watch.start();
      _tick = Timer.periodic(const Duration(milliseconds: 110), (_) {
        if (!mounted) return;
        final now = DateTime.now();
        // Fallback breathing waveform when platform pauses amplitude events.
        if (_lastAmpAt == null ||
            now.difference(_lastAmpAt!).inMilliseconds > 260) {
          final t = _watch.elapsedMilliseconds / 1000.0;
          final breath = 0.14 + 0.10 * (0.5 + 0.5 * sin(t * 6.0));
          _pushLevel(breath);
        } else {
          setState(() {});
        }
        if (_watch.elapsedMilliseconds >= 300000) _send(); // 5 min cap
      });

      if (mounted) setState(() => _ready = true);
    } catch (_) {
      _say('Could not start recording.');
      widget.onCancel();
    }
  }

  Future<void> _cancel() async {
    if (_busy) return;
    _tick?.cancel();
    _ampSub?.cancel();
    try {
      await _rec.cancel();
    } catch (_) {}
    if (_pendingPath != null) {
      try {
        await File(_pendingPath!).delete();
      } catch (_) {}
    }
    widget.onCancel();
  }

  Future<void> _send() async {
    if (_busy) return;

    if (_pendingPath == null) {
      _tick?.cancel();
      _ampSub?.cancel();
      _watch.stop();
      if (mounted) setState(() => _busy = true);

      final ms = _watch.elapsedMilliseconds;
      String? path;
      try {
        path = await _rec.stop();
      } catch (_) {}

      if (path == null || ms < 700) {
        _say('Hold on a little longer to record.');
        widget.onCancel();
        return;
      }

      _pendingPath = path;
      _pendingMs = ms;
    }

    try {
      await widget.onSend(_pendingPath!, _pendingMs);
      // Parent should hide this bar after successful send.
    } catch (_) {
      _say('Could not send voice note. Tap send to retry.');
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final blink = (_watch.elapsedMilliseconds ~/ 500).isEven;
    final elapsed = vDur(_watch.elapsed);

    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 6, 10, 10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        decoration: BoxDecoration(
          color: _surface,
          borderRadius: BorderRadius.circular(28),
          border: Border.all(color: _border),
        ),
        child: Row(
          children: [
            IconButton(
              onPressed: _busy ? null : _cancel,
              tooltip: 'Delete',
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 38, minHeight: 38),
              icon: const Icon(
                Icons.delete_outline_rounded,
                color: Color(0xFFFF5A67),
                size: 23,
              ),
            ),
            const SizedBox(width: 2),
            AnimatedOpacity(
              duration: const Duration(milliseconds: 200),
              opacity: blink ? 1 : 0.3,
              child: Container(
                width: 9,
                height: 9,
                decoration: const BoxDecoration(
                  color: _red,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: Color(0x66FF3B4F),
                      blurRadius: 8,
                      spreadRadius: 2,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              elapsed,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 14,
                fontWeight: FontWeight.w600,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: SizedBox(
                height: 30,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: List.generate(_barCount, (i) {
                    final level = _levels[i];
                    final h = 4.0 + level * 22.0;
                    return AnimatedContainer(
                      duration: const Duration(milliseconds: 90),
                      curve: Curves.easeOut,
                      width: 2.6,
                      height: h,
                      margin: const EdgeInsets.symmetric(horizontal: 1.6),
                      decoration: BoxDecoration(
                        color: Color.lerp(
                          _accent.withOpacity(0.55),
                          _accent,
                          level,
                        ),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    );
                  }),
                ),
              ),
            ),
            const SizedBox(width: 10),
            GestureDetector(
              onTap: _ready && !_busy ? _send : null,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: _busy ? const Color(0xFF1A2420) : Colors.white,
                ),
                child: _busy
                    ? const Padding(
                        padding: EdgeInsets.all(11),
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: _accent,
                        ),
                      )
                    : const Icon(
                        Icons.arrow_upward_rounded,
                        color: Colors.black,
                        size: 22,
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A voice note inside a bubble: play / pause, waveform progress and time.
/// Only one voice note plays at a time.
class VVoicePlayer extends StatefulWidget {
  const VVoicePlayer({super.key, required this.url, required this.ms});

  final String url;
  final int ms;

  @override
  State<VVoicePlayer> createState() => _VVoicePlayerState();
}

class _VVoicePlayerState extends State<VVoicePlayer> {
  static AudioPlayer? _current;
  static const _barCount = 26;

  final _p = AudioPlayer();
  StreamSubscription<PlayerState>? _stateSub;
  StreamSubscription<Duration>? _posSub;

  late final List<double> _bars;
  bool _loaded = false;
  bool _loading = false;
  bool _playing = false;
  bool _done = false;
  Duration _pos = Duration.zero;

  Duration get _total {
    final d = _p.duration;
    return (d != null && d > Duration.zero)
        ? d
        : Duration(milliseconds: widget.ms);
  }

  @override
  void initState() {
    super.initState();

    // Deterministic waveform shape per voice note.
    final seed = widget.url.hashCode ^ widget.ms;
    final rnd = Random(seed);
    _bars = List.generate(_barCount, (i) {
      final edge = (i < 3 || i > _barCount - 4) ? 0.65 : 1.0;
      final wave = 0.5 + 0.5 * sin(i * 0.55 + (seed % 10));
      final val = (0.35 * wave + 0.65 * rnd.nextDouble()).clamp(0.18, 1.0);
      return val * edge;
    });

    _posSub = _p.positionStream.listen((d) {
      if (mounted) setState(() => _pos = d);
    });
    _stateSub = _p.playerStateStream.listen((s) {
      if (!mounted) return;
      if (s.processingState == ProcessingState.completed) {
        if (_done) return;
        _done = true;
        _p.pause();
        _p.seek(Duration.zero);
        setState(() {
          _playing = false;
          _pos = Duration.zero;
        });
      } else {
        _done = false;
        setState(() => _playing = s.playing);
      }
    });
  }

  @override
  void dispose() {
    if (_current == _p) _current = null;
    _stateSub?.cancel();
    _posSub?.cancel();
    _p.dispose();
    super.dispose();
  }

  Future<void> _toggle() async {
    if (_playing) {
      await _p.pause();
      return;
    }
    if (_loading) return;
    if (widget.url.isEmpty) {
      _snack('Voice message unavailable.');
      return;
    }

    try {
      if (!_loaded) {
        setState(() => _loading = true);
        await _p.setAudioSource(
          AudioSource.uri(Uri.parse(widget.url)),
        );
        _loaded = true;
      }
      if (_current != null && _current != _p) {
        try {
          await _current!.pause();
        } catch (_) {}
      }
      _current = _p;
      // Don't await play(): just_audio's play() completes when playback ends.
      unawaited(_p.play());
    } catch (_) {
      _snack('Could not play this voice message.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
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

  @override
  Widget build(BuildContext context) {
    final total = _total;
    final frac = total.inMilliseconds == 0
        ? 0.0
        : (_pos.inMilliseconds / total.inMilliseconds).clamp(0.0, 1.0);

    return SizedBox(
      width: 210,
      child: Row(
        children: [
          GestureDetector(
            onTap: _toggle,
            child: Container(
              width: 38,
              height: 38,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: Color(0x33FFFFFF),
              ),
              child: _loading
                  ? const Padding(
                      padding: EdgeInsets.all(10),
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Icon(
                      _playing
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                      color: Colors.white,
                      size: 26,
                    ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  height: 26,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: List.generate(_barCount, (i) {
                      final barFrac = (i + 0.5) / _barCount;
                      final played = frac >= barFrac;
                      final h = 5.0 + _bars[i] * 18.0;
                      return Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 0.9),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 90),
                            height: h,
                            decoration: BoxDecoration(
                              color: played
                                  ? Colors.white
                                  : Colors.white.withOpacity(0.26),
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                        ),
                      );
                    }),
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  (_playing || _pos > Duration.zero)
                      ? vDur(_pos)
                      : vDur(total),
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 11,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}