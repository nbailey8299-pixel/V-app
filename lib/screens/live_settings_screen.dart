import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../live_config.dart';

class LiveSettingsScreen extends StatefulWidget {
  const LiveSettingsScreen({super.key, required this.config});
  final LiveConfig config;

  @override
  State<LiveSettingsScreen> createState() => _LiveSettingsScreenState();
}

class _LiveSettingsScreenState extends State<LiveSettingsScreen> {
  late LiveConfig _cfg;

  @override
  void initState() {
    super.initState();
    _cfg = widget.config.copyWith();
  }

  Widget _section(String title) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 8),
        child: Text(title,
            style: const TextStyle(
              color: Color(0xFF8A8A8A),
              fontSize: 11.5,
              letterSpacing: 1.0,
              fontWeight: FontWeight.w600,
            )),
      );

  Widget _tile(
          {required String label,
          required String subtitle,
          required VoidCallback onTap}) =>
      ListTile(
        title: Text(label,
            style: const TextStyle(color: Colors.white, fontSize: 14.5)),
        subtitle: Text(subtitle,
            style: const TextStyle(color: Color(0xFF8A8A8A), fontSize: 12)),
        trailing:
            const Icon(Icons.chevron_right_rounded, color: Color(0xFF8A8A8A)),
        onTap: onTap,
      );

  Widget _switchTile(String label, bool value, ValueChanged<bool> onChanged) =>
      SwitchListTile(
        title:
            Text(label, style: const TextStyle(color: Colors.white, fontSize: 14.5)),
        value: value,
        onChanged: onChanged,
        activeThumbColor: Colors.black,
        activeTrackColor: Colors.white,
        inactiveThumbColor: const Color(0xFF9A9AA2),
        inactiveTrackColor: const Color(0xFF1E1E24),
      );

  Widget _choiceTile(String label, String sub, bool selected, VoidCallback onTap) =>
      ListTile(
        title:
            Text(label, style: const TextStyle(color: Colors.white, fontSize: 14.5)),
        subtitle: sub.isEmpty
            ? null
            : Text(sub,
                style: const TextStyle(color: Color(0xFF8A8A8A), fontSize: 12)),
        leading: Icon(
          selected
              ? Icons.radio_button_checked_rounded
              : Icons.radio_button_off_rounded,
          color: selected ? Colors.white : const Color(0xFF8A8A8A),
          size: 20,
        ),
        onTap: onTap,
      );

  Widget _slotsTile() {
    const options = [0, 2, 3, 4];
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          for (final s in options)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: GestureDetector(
                  onTap: () => setState(() => _cfg.squadSlots = s),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    decoration: BoxDecoration(
                      color: _cfg.squadSlots == s
                          ? Colors.white
                          : const Color(0xFF111111),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                          color: _cfg.squadSlots == s
                              ? Colors.white
                              : const Color(0xFF262626)),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      s == 0 ? 'Off' : '$s',
                      style: TextStyle(
                        color:
                            _cfg.squadSlots == s ? Colors.black : Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _editTitle() async {
    final ctrl = TextEditingController(text: _cfg.title);
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        backgroundColor: const Color(0xFF111111),
        title: const Text('Live title', style: TextStyle(color: Colors.white)),
        content: TextField(
          controller: ctrl,
          maxLength: 60,
          style: const TextStyle(color: Colors.white),
          decoration: const InputDecoration(
            hintText: 'What is this live about?',
            hintStyle: TextStyle(color: Color(0xFF8A8A8A)),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(d, false),
              child: const Text('Cancel')),
          TextButton(
              onPressed: () => Navigator.pop(d, true),
              child: const Text('Save')),
        ],
      ),
    );
    if (ok == true) {
      setState(() => _cfg.title = ctrl.text.trim());
    }
  }

  Future<void> _pickGame() async {
    final sb = Supabase.instance.client;
    List<String> games = [];
    try {
      final rows = await sb.from('games').select('name').order('name');
      games = [for (final r in rows) r['name'].toString()];
    } catch (_) {}

    if (!mounted) return;
    final picked = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: const Color(0xFF111111),
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Pick a game',
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.w700)),
            ),
            Flexible(
              child: games.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.all(24),
                      child: Text('No games yet',
                          style: TextStyle(color: Color(0xFF8A8A8A))),
                    )
                  : ListView.builder(
                      shrinkWrap: true,
                      itemCount: games.length + 1,
                      itemBuilder: (_, i) {
                        if (i == 0) {
                          return ListTile(
                            title: const Text('None',
                                style: TextStyle(color: Color(0xFF8A8A8A))),
                            onTap: () => Navigator.pop(sheet, ''),
                          );
                        }
                        return ListTile(
                          title: Text(games[i - 1],
                              style: const TextStyle(color: Colors.white)),
                          onTap: () => Navigator.pop(sheet, games[i - 1]),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
    if (picked != null && mounted) {
      setState(() => _cfg.gameTag = picked.isEmpty ? null : picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
        title: const Text('Live settings',
            style: TextStyle(color: Colors.white, fontSize: 17)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(_cfg),
            child: const Text('Save',
                style: TextStyle(
                    color: Colors.white, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 40),
        children: [
          _section('STREAM'),
          _tile(
            label: 'Title',
            subtitle: _cfg.title.isEmpty ? 'Add a title' : _cfg.title,
            onTap: _editTitle,
          ),
          _tile(
            label: 'Game tag',
            subtitle: _cfg.gameTag ?? 'None',
            onTap: _pickGame,
          ),
          _section('AUDIENCE'),
          _choiceTile('Public', 'Anyone on V', _cfg.audience == 'public',
              () => setState(() => _cfg.audience = 'public')),
          _choiceTile('Connected', 'Only your connections',
              _cfg.audience == 'connected',
              () => setState(() => _cfg.audience = 'connected')),
          _choiceTile('Community', 'Your community members',
              _cfg.audience == 'community',
              () => setState(() => _cfg.audience = 'community')),
          _section('INTERACTION'),
          _switchTile('Allow comments', _cfg.allowComments,
              (v) => setState(() => _cfg.allowComments = v)),
          if (_cfg.allowComments) ...[
            _choiceTile('Everyone can comment', '',
                _cfg.commentPermission == 'everyone',
                () => setState(() => _cfg.commentPermission = 'everyone')),
            _choiceTile('Connected only', '',
                _cfg.commentPermission == 'connected',
                () => setState(() => _cfg.commentPermission = 'connected')),
          ],
          _switchTile('Allow reactions', _cfg.allowReactions,
              (v) => setState(() => _cfg.allowReactions = v)),
          _switchTile('Allow viewer join requests', _cfg.allowViewerRequests,
              (v) => setState(() => _cfg.allowViewerRequests = v)),
          _section('SQUAD SLOTS'),
          _slotsTile(),
          _section('EXTRAS'),
          _switchTile('Live polls', _cfg.allowPolls,
              (v) => setState(() => _cfg.allowPolls = v)),
          _switchTile('5s Clips', _cfg.allowClips,
              (v) => setState(() => _cfg.allowClips = v)),
          _section('NOTIFICATIONS'),
          _switchTile('Notify connections when live', _cfg.notifyConnections,
              (v) => setState(() => _cfg.notifyConnections = v)),
          _section('SAFETY'),
          _switchTile('Mature content (18+)', _cfg.matureContent,
              (v) => setState(() => _cfg.matureContent = v)),
          _section('AFTER STREAM'),
          _switchTile('Save replay as post', _cfg.saveReplay,
              (v) => setState(() => _cfg.saveReplay = v)),
        ],
      ),
    );
  }
}