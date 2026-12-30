import 'package:flutter/material.dart';
import 'sponsor_catalog.dart';

const _grey = Color(0xFF8A8A90);
const _bg = Color(0xFF08080A);
const _panel = Color(0xFF121215);
const _border = Color(0xFF26262B);
const _danger = Color(0xFFFF5C6C);

class SponsorData {
  const SponsorData({
    required this.link,
    required this.cta,
    required this.objective,
    required this.duration,
    this.targetGame = '',
    this.targetApp = '',
    this.targetCountry = '',
    this.note = '',
  });

  final String link;
  final String cta;
  final String objective;
  final String duration;
  final String targetGame;
  final String targetApp;
  final String targetCountry;
  final String note;
}

Future<SponsorData?> openSponsorScreen(
  BuildContext context, {
  SponsorData? initial,
  List<String> games = const [],
  List<String> apps = const [],
  List<String> countries = const [],
}) {
  return Navigator.of(context).push<SponsorData>(
    MaterialPageRoute(
      builder: (_) => SponsorPostScreen(
        initial: initial,
        games: games,
        apps: apps,
        countries: countries,
      ),
    ),
  );
}

class SponsorPostScreen extends StatefulWidget {
  const SponsorPostScreen({
    super.key,
    this.initial,
    this.games = const [],
    this.apps = const [],
    this.countries = const [],
  });

  final SponsorData? initial;
  final List<String> games;
  final List<String> apps;
  final List<String> countries;

  @override
  State<SponsorPostScreen> createState() => _SponsorPostScreenState();
}

class _SponsorPostScreenState extends State<SponsorPostScreen> {
  late final _link = TextEditingController(text: widget.initial?.link ?? '');
  late final _note = TextEditingController(text: widget.initial?.note ?? '');

  String _cta = 'Visit';
  String _objective = 'Traffic';
  String _duration = '24h';
  String _game = '';
  String _app = '';
  String _country = '';

  static const _ctas = [
    'Visit',
    'Play',
    'Shop',
    'Learn more',
    'Install now',
    'Sign up',
    'Event sign',
    'Connect',
  ];

  static const _objectives = [
    'Awareness',
    'Traffic',
    'Engagement',
    'App Installs',
    'Sign-ups',
    'Event Promo',
    'Community Growth',
  ];

  static const _durations = ['24h', '3d', '7d'];

  @override
  void initState() {
    super.initState();
    final init = widget.initial;
    if (init != null) {
      _cta = _ctas.contains(init.cta) ? init.cta : 'Visit';
      _objective =
          _objectives.contains(init.objective) ? init.objective : 'Traffic';
      _duration = _durations.contains(init.duration) ? init.duration : '24h';
      _game = init.targetGame;
      _app = init.targetApp;
      _country = init.targetCountry;
    }
    _link.addListener(_onLinkChanged);
  }

  void _onLinkChanged() => setState(() {});

  @override
  void dispose() {
    _link.removeListener(_onLinkChanged);
    _link.dispose();
    _note.dispose();
    super.dispose();
  }

  List<String> _mergeUnique(List<String> primary, List<String> fallback) {
    final seen = <String>{};
    final out = <String>[];
    for (final raw in [...primary, ...fallback]) {
      final v = raw.trim();
      if (v.isEmpty || v.toLowerCase() == 'any') continue;
      if (seen.add(v.toLowerCase())) out.add(v);
    }
    return out;
  }

  List<String> get _allGames =>
      _mergeUnique(widget.games, SponsorCatalog.allGames);
  List<String> get _allApps =>
      _mergeUnique(widget.apps, SponsorCatalog.allApps);
  List<String> get _allCountries =>
      _mergeUnique(widget.countries, SponsorCatalog.allCountries);

  Uri? _parseHttpUri(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    final candidate = trimmed.contains('://') ? trimmed : 'https://$trimmed';
    final uri = Uri.tryParse(candidate);
    if (uri == null || !uri.hasAuthority || !uri.host.contains('.')) {
      return null;
    }
    if (uri.scheme != 'http' && uri.scheme != 'https') return null;
    return uri;
  }

  bool get _valid => _parseHttpUri(_link.text) != null;

  void _save() {
    final uri = _parseHttpUri(_link.text);
    if (uri == null) return;
    Navigator.of(context).pop(SponsorData(
      link: uri.toString(),
      cta: _cta,
      objective: _objective,
      duration: _duration,
      targetGame: _game,
      targetApp: _app,
      targetCountry: _country,
      note: _note.text.trim(),
    ));
  }

  Future<void> _openPicker({
    required String title,
    required String hint,
    required List<String> items,
    required String current,
    required ValueChanged<String> onPick,
  }) async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: _panel,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _CatalogSearchSheet(
        title: title,
        hint: hint,
        items: items,
        current: current,
      ),
    );
    if (picked != null) {
      onPick(picked);
    }
  }

  Widget _sectionHeader(
    String label, {
    VoidCallback? onSearch,
  }) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 18, 2, 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(
                color: _grey,
                fontSize: 11.5,
                letterSpacing: 0.9,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          if (onSearch != null)
            InkWell(
              onTap: onSearch,
              borderRadius: BorderRadius.circular(14),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: _panel,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: _border),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.search_rounded, color: Colors.white70, size: 14),
                    SizedBox(width: 4),
                    Text(
                      'Search',
                      style: TextStyle(
                        color: Colors.white70,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _field({
    required TextEditingController ctrl,
    required String hint,
    int maxLength = 200,
    int maxLines = 1,
    bool showClear = false,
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
        cursorColor: Colors.white,
        style: const TextStyle(color: Colors.white, fontSize: 14),
        decoration: InputDecoration(
          counterText: '',
          border: InputBorder.none,
          hintText: hint,
          hintStyle: const TextStyle(color: _grey, fontSize: 13.5),
          contentPadding: const EdgeInsets.symmetric(vertical: 12),
          suffixIcon: showClear && ctrl.text.isNotEmpty
              ? IconButton(
                  icon: const Icon(Icons.close, color: _grey, size: 17),
                  onPressed: () {
                    ctrl.clear();
                    setState(() {});
                  },
                )
              : null,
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
          InkWell(
            onTap: () => onPick(o),
            borderRadius: BorderRadius.circular(18),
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

  Widget _targetChips({
    required List<String> suggestions,
    required String selected,
    required ValueChanged<String> onPick,
  }) {
    final chips = <String>['Any'];
    for (final s in suggestions) {
      if (!chips.contains(s)) chips.add(s);
    }
    if (selected.isNotEmpty && !chips.contains(selected)) {
      chips.add(selected);
    }
    return _segmented(
      chips,
      selected.isEmpty ? 'Any' : selected,
      (v) => onPick(v == 'Any' ? '' : v),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasLinkText = _link.text.trim().isNotEmpty;
    final showLinkError = hasLinkText && !_valid;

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
                      color: Colors.white70,
                      fontSize: 12.5,
                      height: 1.35,
                    ),
                  ),
                ),
              ],
            ),
          ),
          _sectionHeader('DESTINATION LINK'),
          _field(
            ctrl: _link,
            hint: 'https://...',
            maxLength: 300,
            showClear: true,
          ),
          if (showLinkError)
            const Padding(
              padding: EdgeInsets.only(top: 6, left: 4),
              child: Text(
                'Enter a valid website link (e.g. https://example.com).',
                style: TextStyle(color: _danger, fontSize: 11.5),
              ),
            ),
          _sectionHeader('CALL TO ACTION'),
          _segmented(_ctas, _cta, (v) => setState(() => _cta = v)),
          _sectionHeader('OBJECTIVE'),
          _segmented(
            _objectives,
            _objective,
            (v) => setState(() => _objective = v),
          ),
          _sectionHeader('DURATION'),
          _segmented(
            _durations,
            _duration,
            (v) => setState(() => _duration = v),
          ),
          _sectionHeader(
            'TARGET GAME (OPTIONAL)',
            onSearch: () => _openPicker(
              title: 'Select game',
              hint: 'Search games...',
              items: _allGames,
              current: _game,
              onPick: (v) => setState(() => _game = v),
            ),
          ),
          _targetChips(
            suggestions: SponsorCatalog.topGameSuggestions,
            selected: _game,
            onPick: (v) => setState(() => _game = v),
          ),
          _sectionHeader(
            'TARGET APP (OPTIONAL)',
            onSearch: () => _openPicker(
              title: 'Select app',
              hint: 'Search apps...',
              items: _allApps,
              current: _app,
              onPick: (v) => setState(() => _app = v),
            ),
          ),
          _targetChips(
            suggestions: SponsorCatalog.topAppSuggestions,
            selected: _app,
            onPick: (v) => setState(() => _app = v),
          ),
          _sectionHeader(
            'TARGET COUNTRY (OPTIONAL)',
            onSearch: () => _openPicker(
              title: 'Select country',
              hint: 'Search countries...',
              items: _allCountries,
              current: _country,
              onPick: (v) => setState(() => _country = v),
            ),
          ),
          _targetChips(
            suggestions: SponsorCatalog.topCountrySuggestions,
            selected: _country,
            onPick: (v) => setState(() => _country = v),
          ),
          _sectionHeader('NOTE TO ADMIN (OPTIONAL)'),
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

class _CatalogSearchSheet extends StatefulWidget {
  const _CatalogSearchSheet({
    required this.title,
    required this.hint,
    required this.items,
    required this.current,
  });

  final String title;
  final String hint;
  final List<String> items;
  final String current;

  @override
  State<_CatalogSearchSheet> createState() => _CatalogSearchSheetState();
}

class _CatalogSearchSheetState extends State<_CatalogSearchSheet> {
  final _searchCtrl = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final q = _query.trim().toLowerCase();
    final filtered = q.isEmpty
        ? widget.items
        : widget.items.where((e) => e.toLowerCase().contains(q)).toList();

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom,
        ),
        child: SizedBox(
          height: MediaQuery.of(context).size.height * 0.65,
          child: Column(
            children: [
              const SizedBox(height: 12),
              Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xFF33333A),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: Row(
                  children: [
                    Text(
                      widget.title,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const Spacer(),
                    if (widget.current.isNotEmpty)
                      TextButton(
                        onPressed: () => Navigator.of(context).pop(''),
                        child: const Text(
                          'Clear',
                          style: TextStyle(color: _grey, fontSize: 12.5),
                        ),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                child: Container(
                  height: 40,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1A1A1F),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: _border),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.search, color: _grey, size: 18),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: _searchCtrl,
                          autofocus: true,
                          onChanged: (v) => setState(() => _query = v),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 14,
                          ),
                          decoration: InputDecoration(
                            hintText: widget.hint,
                            hintStyle: const TextStyle(
                              color: _grey,
                              fontSize: 13.5,
                            ),
                            border: InputBorder.none,
                            isDense: true,
                          ),
                        ),
                      ),
                      if (_query.isNotEmpty)
                        GestureDetector(
                          onTap: () {
                            _searchCtrl.clear();
                            setState(() => _query = '');
                          },
                          child: const Icon(
                            Icons.close,
                            color: _grey,
                            size: 17,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: filtered.isEmpty
                    ? const Center(
                        child: Text(
                          'No matches found.',
                          style: TextStyle(color: _grey, fontSize: 13),
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        itemCount: filtered.length,
                        itemBuilder: (_, i) {
                          final item = filtered[i];
                          final on = item == widget.current;
                          return InkWell(
                            borderRadius: BorderRadius.circular(10),
                            onTap: () => Navigator.of(context).pop(item),
                            child: Container(
                              height: 44,
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 12),
                              margin: const EdgeInsets.only(bottom: 4),
                              decoration: BoxDecoration(
                                color: on
                                    ? Colors.white.withAlpha(20)
                                    : const Color(0xFF16161A),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: on ? Colors.white : _border,
                                ),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      item,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 13.5,
                                        fontWeight: on
                                            ? FontWeight.w600
                                            : FontWeight.w400,
                                      ),
                                    ),
                                  ),
                                  if (on)
                                    const Icon(
                                      Icons.check,
                                      color: Colors.white,
                                      size: 18,
                                    ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
