import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

export 'v_emoji_picker.dart';

const Color kBubbleMine = Color(0xFF232748);
const Color kBubbleOther = Color(0xFF161923);
const Color kAccentPurple = Color(0xFF6D5DF6);

BoxDecoration vBubbleDecoration(
  bool mine, {
  Color? customMine,
  Color? customOther,
}) {
  final color = mine
      ? (customMine ?? kBubbleMine)
      : (customOther ?? kBubbleOther);
  final border = mine
      ? (customMine != null
          ? _lighter(customMine, 0.14)
          : const Color(0xFF323862))
      : (customOther != null
          ? _lighter(customOther, 0.14)
          : const Color(0xFF232738));

  return BoxDecoration(
    color: color,
    borderRadius: BorderRadius.only(
      topLeft: const Radius.circular(20),
      topRight: const Radius.circular(20),
      bottomLeft: Radius.circular(mine ? 20 : 6),
      bottomRight: Radius.circular(mine ? 6 : 20),
    ),
    border: Border.all(color: border, width: 0.9),
  );
}

Color _lighter(Color c, double amount) {
  final hsl = HSLColor.fromColor(c);
  return hsl
      .withLightness((hsl.lightness + amount).clamp(0.0, 1.0))
      .toColor();
}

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
      behavior: HitTestBehavior.translucent,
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
    if (entries.isEmpty) return const SizedBox.shrink();

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        decoration: BoxDecoration(
          color: const Color(0xFF171B26),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFF30364A), width: 0.9),
          boxShadow: const [
            BoxShadow(
              color: Color(0x66000000),
              blurRadius: 6,
              offset: Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < entries.length && i < 3; i++) ...[
              if (i > 0) const SizedBox(width: 5),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onTap(entries[i].key),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      entries[i].key,
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.0,
                        color: mine.contains(entries[i].key)
                            ? Colors.white
                            : Colors.white70,
                      ),
                    ),
                    if (entries[i].value > 1) ...[
                      const SizedBox(width: 2),
                      Text(
                        '${entries[i].value}',
                        style: const TextStyle(
                          fontSize: 10.5,
                          height: 1.0,
                          color: Color(0xFFC8CEDD),
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
            if (entries.length > 3) ...[
              const SizedBox(width: 4),
              Text(
                '+${entries.length - 3}',
                style: const TextStyle(
                  fontSize: 9.5,
                  color: Color(0xFF8A90A0),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

Widget vQuoteBox({required String name, required String text}) {
  return Container(
    margin: const EdgeInsets.only(bottom: 5),
    padding: const EdgeInsets.fromLTRB(8, 5, 8, 5),
    decoration: BoxDecoration(
      color: const Color(0xFF101114),
      borderRadius: BorderRadius.circular(10),
      border: const Border(
        left: BorderSide(color: Color(0xFFD5DAE3), width: 3),
      ),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          name,
          style: const TextStyle(
            color: Color(0xFFD5DAE3),
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          text.replaceAll('\n', ' '),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(color: Color(0xFFB7BDC8), fontSize: 12.5),
        ),
      ],
    ),
  );
}

Widget vEmojiRow(
  List<String> favs,
  void Function(String) onPick,
  VoidCallback onAdd,
) {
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

Future<void> vShowAttachMenu(
  BuildContext context,
  void Function(String what) onPick, {
  bool tally = false,
}) async {
  const items = ['Photos', 'Camera', 'Video', 'Files', 'Voice note'];
  await showModalBottomSheet<void>(
    context: context,
    backgroundColor: const Color(0xFF14151A),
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