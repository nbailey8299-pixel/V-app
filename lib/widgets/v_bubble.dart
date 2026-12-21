import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

const Color kBubbleMine = Color(0xFF232748);
const Color kBubbleOther = Color(0xFF161923);
const Color kAccentPurple = Color(0xFF6D5DF6);

BoxDecoration vBubbleDecoration(bool mine) => BoxDecoration(
      color: mine ? kBubbleMine : kBubbleOther,
      borderRadius: BorderRadius.only(
        topLeft: const Radius.circular(20),
        topRight: const Radius.circular(20),
        bottomLeft: Radius.circular(mine ? 20 : 6),
        bottomRight: Radius.circular(mine ? 6 : 20),
      ),
      border: Border.all(
        color: mine ? const Color(0xFF323862) : const Color(0xFF232738),
        width: 0.9,
      ),
    );

class VHold extends StatefulWidget {
  const VHold({super.key, required this.child, this.onHold, this.onSwipe});

  final Widget child;
  final VoidCallback? onHold;
  final VoidCallback? onSwipe;

  @override
  State<VHold> createState() => _VHoldState();
}

class _VHoldState extends State<VHold> {
  double _dx = 0;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onLongPress: widget.onHold,
      onHorizontalDragUpdate: (d) {
        if (widget.onSwipe == null) return;
        _dx += d.delta.dx;
      },
      onHorizontalDragEnd: (_) {
        if (_dx > 42) widget.onSwipe?.call();
        _dx = 0;
      },
      child: widget.child,
    );
  }
}

class VReceipt extends StatelessWidget {
  const VReceipt({
    super.key,
    required this.online,
    required this.viewed,
    required this.inChat,
  });

  final bool online;
  final bool viewed;
  final bool inChat;

  @override
  Widget build(BuildContext context) {
    final color = (viewed || inChat)
        ? const Color(0xFF4FA3FF)
        : const Color(0xFF80869A);
    return Container(
      width: 8.5,
      height: 8.5,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: color, width: 1.2),
        color: online ? color.withAlpha(60) : Colors.transparent,
      ),
    );
  }
}

class VWhatsAppReactionBadge extends StatelessWidget {
  const VWhatsAppReactionBadge({
    super.key,
    required this.counts,
    required this.mine,
    required this.onTap,
  });

  final Map<String, int> counts;
  final Set<String> mine;
  final void Function(String emoji) onTap;

  @override
  Widget build(BuildContext context) {
    final entries = counts.entries.toList();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: const Color(0xFF141722),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF2A2F42)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final e in entries.take(3))
            GestureDetector(
              onTap: () => onTap(e.key),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Text(
                  '${e.key}${e.value > 1 ? e.value : ''}',
                  style: TextStyle(
                    fontSize: 12,
                    color: mine.contains(e.key) ? Colors.white : Colors.white70,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

Widget vQuoteBox({required String name, required String text}) {
  return Container(
    margin: const EdgeInsets.only(bottom: 5),
    padding: const EdgeInsets.fromLTRB(8, 5, 8, 5),
    decoration: BoxDecoration(
      color: const Color(0xFF10131D),
      borderRadius: BorderRadius.circular(10),
      border: const Border(
        left: BorderSide(color: Color(0xFF5B8DEF), width: 3),
      ),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          name,
          style: const TextStyle(
            color: Color(0xFF7FA6F0),
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          text.replaceAll('\n', ' '),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(color: Color(0xFFB7BDD0), fontSize: 12.5),
        ),
      ],
    ),
  );
}

Widget vEmojiRow(List<String> favs, void Function(String) onPick, VoidCallback onAdd) {
  const defaults = ['❤️', '🔥', '😂', '👍', '🎮'];
  final list = <String>{...favs, ...defaults}.take(5).toList();
  return Row(
    mainAxisAlignment: MainAxisAlignment.spaceAround,
    children: [
      for (final e in list)
        InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () => onPick(e),
          child: Padding(
            padding: const EdgeInsets.all(7),
            child: Text(e, style: const TextStyle(fontSize: 25)),
          ),
        ),
      IconButton(
        onPressed: onAdd,
        icon: const Icon(Icons.add, color: Colors.white),
      ),
    ],
  );
}

Future<String?> vAskEmoji(BuildContext context) async {
  const emojis = ['❤️', '🔥', '😂', '👍', '🎮', '😮', '😢', '👏', '💀', '🥶'];
  return showModalBottomSheet<String>(
    context: context,
    backgroundColor: const Color(0xFF14171F),
    builder: (_) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            for (final e in emojis)
              GestureDetector(
                onTap: () => Navigator.pop(context, e),
                child: Text(e, style: const TextStyle(fontSize: 28)),
              ),
          ],
        ),
      ),
    ),
  );
}

Future<void> vShowAttachMenu(
  BuildContext context,
  void Function(String what) onPick, {
  bool tally = false,
}) async {
  const items = ['Photos', 'Camera', 'Video', 'Files', 'Voice note'];
  await showModalBottomSheet<void>(
    context: context,
    backgroundColor: const Color(0xFF14171F),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (sheet) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 10),
          for (final it in items)
            ListTile(
              leading: const Icon(Icons.attach_file_rounded, color: Colors.white),
              title: Text(it, style: const TextStyle(color: Colors.white)),
              onTap: () {
                Navigator.pop(sheet);
                onPick(it);
              },
            ),
          const SizedBox(height: 6),
        ],
      ),
    ),
  );
}

Future<List<String>> vPrefList(String key) async {
  final prefs = await SharedPreferences.getInstance();
  return prefs.getStringList(key) ?? const [];
}

Future<void> vSaveList(String key, Set<String> values) async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.setStringList(key, values.toList());
}