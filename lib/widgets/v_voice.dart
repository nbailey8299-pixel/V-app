import 'dart:async';
import 'dart:io';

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

/// Replaces the message box while recording: bin, timer, send.
/// Starts recording as soon as it appears.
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
  final _rec = AudioRecorder();
  final _watch = Stopwatch();
  Timer? _tick;
  bool _ready = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void dispose() {
    _tick?.cancel();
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
      _watch.start();
      _tick = Timer.periodic(const Duration(milliseconds: 250), (_) {
        if (!mounted) return;
        setState(() {});
        // 5 minutes is the longest voice note
        if (_watch.elapsedMilliseconds >= 300000) _send();
      });
      if (mounted) setState(() => _ready = true);
    } catch (_) {
      _say('Could not start recording.');
      widget.onCancel();
    }
  }

  Future<void> _cancel() async {
    _tick?.cancel();
    try {
      await _rec.cancel();
    } catch (_) {}
    widget.onCancel();
  }

  Future<void> _send() async {
    if (_busy) return;
    _tick?.cancel();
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
    await widget.onSend(path, ms);
  }

  @override
  Widget build(BuildContext context) {
    final blink = (_watch.elapsedMilliseconds ~/ 500).isEven;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 6, 12, 10),
      child: Row(children: [
        IconButton(
          onPressed: _busy ? null : _cancel,
          tooltip: 'Delete',
          icon: const Icon(Icons.delete_outline,
              color: Color(0xFFFF5A67), size: 25),
        ),
        AnimatedOpacity(
          duration: const Duration(milliseconds: 200),
          opacity: blink ? 1 : 0.25,
          child: Container(
            width: 10,
            height: 10,
            decoration: const BoxDecoration(
                color: Color(0xFFFF3B4F), shape: BoxShape.circle),
          ),
        ),
        const SizedBox(width: 10),
        Text(vDur(_watch.elapsed),
            style: const TextStyle(color: Colors.white, fontSize: 16)),
        const SizedBox(width: 12),
        const Expanded(
          child: Text('Recording...',
              style: TextStyle(color: Color(0xFF8A8A8A), fontSize: 14)),
        ),
        GestureDetector(
          onTap: _ready && !_busy ? _send : null,
          child: Container(
            width: 44,
            height: 44,
            decoration:
                const BoxDecoration(shape: BoxShape.circle, color: Colors.white),
            child: _busy
                ? const Padding(
                    padding: EdgeInsets.all(12),
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.black),
                  )
                : const Icon(Icons.arrow_upward, color: Colors.black),
          ),
        ),
      ]),
    );
  }
}

/// A voice note inside a bubble: play / pause, progress and time.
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

  final _p = AudioPlayer();
  StreamSubscription<PlayerState>? _stateSub;
  StreamSubscription<Duration>? _posSub;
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
    try {
      if (!_loaded) {
        setState(() => _loading = true);
        await _p.setUrl(widget.url);
        _loaded = true;
      }
      if (_current != null && _current != _p) {
        try {
          await _current!.pause();
        } catch (_) {}
      }
      _current = _p;
      _p.play();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(const SnackBar(
            content: Text('Could not play this voice message.'),
            backgroundColor: Color(0xFF1A1A1A),
          ));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final total = _total;
    final frac = total.inMilliseconds == 0
        ? 0.0
        : (_pos.inMilliseconds / total.inMilliseconds).clamp(0.0, 1.0);
    return SizedBox(
      width: 200,
      child: Row(children: [
        GestureDetector(
          onTap: _toggle,
          child: Container(
            width: 38,
            height: 38,
            decoration: const BoxDecoration(
                shape: BoxShape.circle, color: Color(0x33FFFFFF)),
            child: _loading
                ? const Padding(
                    padding: EdgeInsets.all(10),
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white),
                  )
                : Icon(
                    _playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                    color: Colors.white,
                    size: 26),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(2),
                child: LinearProgressIndicator(
                  value: frac,
                  minHeight: 3,
                  backgroundColor: Colors.white24,
                  valueColor: const AlwaysStoppedAnimation(Colors.white),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                (_playing || _pos > Duration.zero) ? vDur(_pos) : vDur(total),
                style: const TextStyle(color: Colors.white70, fontSize: 11),
              ),
            ],
          ),
        ),
      ]),
    );
  }
}
