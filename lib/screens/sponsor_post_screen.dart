import 'package:flutter/material.dart';

const _grey = Color(0xFF8A8A90);
const _bg = Color(0xFF08080A);
const _panel = Color(0xFF121215);
const _border = Color(0xFF26262B);

class SponsorData {
  const SponsorData({
    required this.link,
    required this.cta,
    required this.objective,
    required this.duration,
    this.targetGame = '',
    this.targetCountry = '',
    this.note = '',
  });

  final String link;
  final String cta;
  final String objective;
  final String duration;
  final String targetGame;
  final String targetCountry;
  final String note;
}

Future<SponsorData?> openSponsorScreen(
  BuildContext context, {
  SponsorData? initial,
  List<String> games = const [],
}) {
  return Navigator.of(context).push<SponsorData>(
    MaterialPageRoute(
      builder: (_) => SponsorPostScreen(initial: initial, games: games),
    ),
  );
}

class SponsorPostScreen extends StatefulWidget {
  const SponsorPostScreen({
    super.key,
    this.initial,
    this.games = const [],
  });

  final SponsorData? initial;
  final List<String> games;

  @override
  State<SponsorPostScreen> createState() => _SponsorPostScreenState();
}

class _SponsorPostScreenState extends State<SponsorPostScreen> {
  late final _link = TextEditingController(text: widget.initial?.link ?? '');
  late final _country =
      TextEditingController(text: widget.initial?.targetCountry ?? '');
  late final _note = TextEditingController(text: widget.initial?.note ?? '');

  String _cta = 'Visit';
  String _objective = 'Traffic';
  String _duration = '24h';
  String _game = '';

  static const _ctas = ['Visit', 'Play', 'Shop', 'Learn more'];
  static const _objectives = ['Awareness', 'Traffic', 'Engagement'];
  static const _durations = ['24h', '3d', '7d'];

  @override
  void initState() {
    super.initState();
    final init = widget.initial;
    if (init != null) {
      _cta = _ctas.contains(init.cta) ? init.cta : 'Visit';
      _objective =
          _objectives.contains(init.objective) ? init.objective : 'Traffic';
      _duration =
          _durations.contains(init.duration) ? init.duration : '24h';
      _game = init.targetGame;
    }
  }

  @override
  void dispose() {
    _link.dispose();
    _country.dispose();
    _note.dispose();
    super.dispose();
  }

  bool get _valid => _link.text.trim().isNotEmpty;

  void _save() {
    if (!_valid) return;
    Navigator.of(context).pop(SponsorData(
      link: _link.text.trim(),
      cta: _cta,
      objective: _objective,
      duration: _duration,
      targetGame: _game,
      targetCountry: _country.text.trim(),
      note: _note.text.trim(),
    ));
  }

  Widget _section(String label) => Padding(
        padding: const EdgeInsets.fromLTRB(2, 18, 2, 8),
        child: Text(
          label,
          style: const TextStyle(
            color: _grey,
            fontSize: 11.5,
            letterSpacing: 0.9,
            fontWeight: FontWeight.w600,
          ),
        ),
      );

  Widget _field({
    required TextEditingController ctrl,
    required String hint,
    int maxLength = 200,
    int maxLines = 1,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: _panel,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _border),
      ),
      child: TextField(
        controller: ctrl,
        maxLength: maxLength,
        maxLines: maxLines,
        onChanged: (_) => setState(() {}),
        cursorColor: Colors.white,
        style: const TextStyle(color: Colors.white, fontSize: 14),
        decoration: InputDecoration(
          counterText: '',
          border: InputBorder.none,
          hintText: hint,
          hintStyle: const TextStyle(color: _grey, fontSize: 13.5),
          contentPadding: const EdgeInsets.symmetric(vertical: 12),
        ),
      ),
    );
  }

  Widget _segmented(
    List<String> options,
    String value,
    ValueChanged<String> onPick,
  ) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final o in options)
          GestureDetector(
            onTap: () => onPick(o),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: value == o ? Colors.white : _panel,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: value == o ? Colors.white : _border,
                ),
              ),
              child: Text(
                o,
                style: TextStyle(
                  color: value == o ? Colors.black : Colors.white70,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final games = widget.games;

    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: _bg,
        elevation: 0,
        scrolledUnderElevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
        title: const Text(
          'Sponsor post',
          style: TextStyle(color: Colors.white, fontSize: 17),
        ),
        actions: [
          TextButton(
            onPressed: _valid ? _save : null,
            child: Text(
              'Save',
              style: TextStyle(
                color: _valid ? Colors.white : _grey,
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFF111216),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFF262B3A)),
            ),
            child: const Row(
              children: [
                Icon(Icons.campaign_rounded, color: Colors.white70, size: 20),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Sponsored posts are reviewed by V before they go live. '
                    'Payment will be requested after approval.',
                    style: TextStyle(
                        color: Colors.white70, fontSize: 12.5, height: 1.35),
                  ),
                ),
              ],
            ),
          ),
          _section('DESTINATION LINK'),
          _field(
            ctrl: _link,
            hint: 'https://...',
            maxLength: 300,
          ),
          _section('CALL TO ACTION'),
          _segmented(_ctas, _cta, (v) => setState(() => _cta = v)),
          _section('OBJECTIVE'),
          _segmented(
              _objectives, _objective, (v) => setState(() => _objective = v)),
          _section('DURATION'),
          _segmented(_durations, _duration, (v) => setState(() => _duration = v)),
          if (games.isNotEmpty) ...[
            _section('TARGET GAME (OPTIONAL)'),
            _segmented(
              ['Any', ...games.take(12)],
              _game.isEmpty ? 'Any' : _game,
              (v) => setState(() => _game = v == 'Any' ? '' : v),
            ),
          ],
          _section('TARGET COUNTRY (OPTIONAL)'),
          _field(
            ctrl: _country,
            hint: 'e.g. Nigeria',
            maxLength: 60,
          ),
          _section('NOTE TO ADMIN (OPTIONAL)'),
          _field(
            ctrl: _note,
            hint: 'Anything we should know about this sponsorship?',
            maxLength: 300,
            maxLines: 3,
          ),
        ],
      ),
    );
  }
}