import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class TournamentCreateSheet extends StatefulWidget {
  const TournamentCreateSheet({
    super.key,
    required this.ownerType,
    required this.ownerId,
    this.onCreated,
  });

  final String ownerType; // 'community' or 'group'
  final String ownerId;
  final ValueChanged<String>? onCreated;

  @override
  State<TournamentCreateSheet> createState() => _TournamentCreateSheetState();
}

class _TournamentCreateSheetState extends State<TournamentCreateSheet> {
  final _sb = Supabase.instance.client;
  final _title = TextEditingController();
  final _gameTag = TextEditingController();

  String _teamSize = 'squad';
  int _slots = 16;
  bool _saving = false;

  @override
  void dispose() {
    _title.dispose();
    _gameTag.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final title = _title.text.trim();
    if (title.isEmpty) return;
    setState(() => _saving = true);
    try {
      final res = await _sb.rpc('create_v_tournament', params: {
        'p_owner_type': widget.ownerType,
        'p_owner_id': widget.ownerId,
        'p_title': title,
        'p_team_size': _teamSize,
        'p_slots': _slots,
        'p_game_tag':
            _gameTag.text.trim().isEmpty ? null : _gameTag.text.trim(),
      });
      final id = res.toString();
      widget.onCreated?.call(id);
      if (mounted) Navigator.pop(context, id);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Could not create: $e'),
          backgroundColor: const Color(0xFF1A1A1A),
        ),
      );
    }
  }

  Widget _chip(String label, bool selected, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFF8AB4F8) : const Color(0xFF1C1F24),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: selected ? const Color(0xFF8AB4F8) : const Color(0xFF2A2F3A),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? Colors.black : Colors.white,
            fontSize: 13,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 18,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Create Tournament',
            style: TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _title,
            style: const TextStyle(color: Colors.white),
            decoration: InputDecoration(
              hintText: 'Tournament title',
              hintStyle: const TextStyle(color: Colors.white38),
              filled: true,
              fillColor: const Color(0xFF1C1F24),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _gameTag,
            style: const TextStyle(color: Colors.white),
            decoration: InputDecoration(
              hintText: 'Game tag (optional, e.g. CODM)',
              hintStyle: const TextStyle(color: Colors.white38),
              filled: true,
              fillColor: const Color(0xFF1C1F24),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          const SizedBox(height: 16),
          const Text('Mode',
              style: TextStyle(color: Colors.white54, fontSize: 12.5)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final m in ['solo', 'duo', 'trio', 'squad'])
                _chip(
                  m[0].toUpperCase() + m.substring(1),
                  _teamSize == m,
                  () => setState(() => _teamSize = m),
                ),
            ],
          ),
          const SizedBox(height: 16),
          const Text('Teams / Slots',
              style: TextStyle(color: Colors.white54, fontSize: 12.5)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final s in [5, 10, 14, 16])
                _chip(
                  '$s',
                  _slots == s,
                  () => setState(() => _slots = s),
                ),
            ],
          ),
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF8AB4F8),
                foregroundColor: Colors.black,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              onPressed: _saving ? null : _submit,
              child: _saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.black,
                      ),
                    )
                  : const Text(
                      'Generate Bracket',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}