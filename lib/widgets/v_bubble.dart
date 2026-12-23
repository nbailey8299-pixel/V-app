import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

const Color kBubbleMine = Color(0xFF232748);
const Color kBubbleOther = Color(0xFF161923);
const Color kAccentPurple = Color(0xFF6D5DF6);

BoxDecoration vBubbleDecoration(bool mine, {Color? mineColor}) {
  final baseMine = mineColor ?? kBubbleMine;
  return BoxDecoration(
    color: mine ? baseMine : kBubbleOther,
    borderRadius: BorderRadius.only(
      topLeft: const Radius.circular(20),
      topRight: const Radius.circular(20),
      bottomLeft: Radius.circular(mine ? 20 : 6),
      bottomRight: Radius.circular(mine ? 6 : 20),
    ),
    border: Border.all(
      color: mine
          ? Color.lerp(baseMine, Colors.white, 0.18)!
          : const Color(0xFF232738),
      width: 0.9,
    ),
  );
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

/// WhatsApp-style reaction pill: sits half-overlapping at bottom edge,
/// compact, dark with border, emoji + count.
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
    final total = counts.values.fold<int>(0, (a, b) => a + b);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
      decoration: BoxDecoration(
        color: const Color(0xFF1D2029),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF2C303D), width: 0.8),
        boxShadow: const [
          BoxShadow(color: Color(0x55000000), blurRadius: 4, offset: Offset(0, 1)),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final e in entries.take(3))
            GestureDetector(
              onTap: () => onTap(e.key),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 1.5),
                child: Text(
                  e.key,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: mine.contains(e.key) ? Colors.white : Colors.white70,
                  ),
                ),
              ),
            ),
          if (total > 1)
            Padding(
              padding: const EdgeInsets.only(left: 4),
              child: Text(
                '$total',
                style: const TextStyle(
                  color: Colors.white70,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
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

/// Full emoji picker with categories, grid, search, and optional system keyboard button.
Future<String?> vShowEmojiPicker(BuildContext context) async {
  const categories = <String, List<String>>{
    'Recent': ['❤️', '🔥', '😂', '👍', '🎮', '💀', '😭', '🥶', '👑', '💯'],
    'Smileys': [
      '😀', '😃', '😄', '😁', '😆', '😅', '😂', '🤣', '😊', '😇',
      '🙂', '🙃', '😉', '😌', '😍', '🥰', '😘', '😗', '😙', '😚',
      '😋', '😛', '😝', '😜', '🤪', '🤨', '🧐', '🤓', '😎', '🤩',
      '🥳', '😏', '😒', '😞', '😔', '😟', '😕', '🙁', '😣', '😖',
      '😫', '😩', '🥺', '😢', '😭', '😤', '😠', '😡', '🤬', '🤯',
      '😳', '🥵', '🥶', '😱', '😨', '😰', '😥', '😓', '🤗', '🤔',
      '🤭', '🤫', '🤥', '😶', '😐', '😑', '😬', '🙄', '😯', '😦',
    ],
    'Gestures': [
      '👍', '👎', '👌', '✌️', '🤞', '🤟', '🤘', '🤙', '👈', '👉',
      '👆', '👇', '☝️', '✋', '🤚', '🖐', '🖖', '👋', '🤝', '🙏',
      '💪', '🦾', '🖕', '✍️', '💅', '🤳', '👏', '🙌', '👐', '🤲',
    ],
    'Gaming': [
      '🎮', '🕹', '🎲', '🎯', '🎳', '🏆', '🥇', '🥈', '🥉', '🔥',
      '💀', '👾', '🤖', '👑', '💎', '⚡', '💣', '🔫', '🏹', '🛡',
      '⚔️', '🗡', '🚀', '🛸', '🎉', '🎊', '✨', '💯', '💥', '💢',
    ],
    'Hearts': [
      '❤️', '🧡', '💛', '💚', '💙', '💜', '🖤', '🤍', '🤎', '💔',
      '❣️', '💕', '💞', '💓', '💗', '💖', '💘', '💝', '💟', '💌',
    ],
  };

  final searchCtrl = TextEditingController();
  String query = '';
  String activeCat = 'Recent';

  final result = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    backgroundColor: const Color(0xFF14171F),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (sheet) => StatefulBuilder(
      builder: (ctx, setLocal) {
        final q = query.trim().toLowerCase();
        final items = q.isNotEmpty
            ? categories.values.expand((e) => e).where((e) => e.contains(q)).toList()
            : categories[activeCat] ?? [];

        return SafeArea(
          child: Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.of(ctx).viewInsets.bottom,
            ),
            child: SizedBox(
              height: MediaQuery.of(ctx).size.height * 0.62,
              child: Column(
                children: [
                  const SizedBox(height: 10),
                  Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: const Color(0xFF3A3F4B),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
                    child: Row(
                      children: [
                        Expanded(
                          child: Container(
                            height: 38,
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            decoration: BoxDecoration(
                              color: const Color(0xFF1C1F28),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: const Color(0xFF2A2F3A)),
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.search, color: Color(0xFF8A8A8A), size: 18),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: TextField(
                                    controller: searchCtrl,
                                    onChanged: (v) => setLocal(() => query = v),
                                    style: const TextStyle(color: Colors.white, fontSize: 14),
                                    decoration: const InputDecoration(
                                      hintText: 'Search emoji...',
                                      hintStyle: TextStyle(color: Color(0xFF8A8A8A), fontSize: 13),
                                      border: InputBorder.none,
                                      isDense: true,
                                    ),
                                  ),
                                ),
                                if (query.isNotEmpty)
                                  GestureDetector(
                                    onTap: () {
                                      searchCtrl.clear();
                                      setLocal(() => query = '');
                                    },
                                    child: const Icon(Icons.close, color: Color(0xFF8A8A8A), size: 17),
                                  ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        // Use system keyboard option
                        GestureDetector(
                          onTap: () async {
                            final ctrl = TextEditingController();
                            final sys = await showDialog<String>(
                              context: ctx,
                              builder: (d) => AlertDialog(
                                backgroundColor: const Color(0xFF14171F),
                                title: const Text('Type an emoji', style: TextStyle(color: Colors.white, fontSize: 16)),
                                content: TextField(
                                  controller: ctrl,
                                  autofocus: true,
                                  maxLength: 4,
                                  style: const TextStyle(color: Colors.white, fontSize: 26),
                                  textAlign: TextAlign.center,
                                  decoration: const InputDecoration(
                                    counterText: '',
                                    hintText: '😀',
                                    hintStyle: TextStyle(fontSize: 26),
                                    border: InputBorder.none,
                                  ),
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () => Navigator.pop(d, ctrl.text.trim()),
                                    child: const Text('Use', style: TextStyle(color: Color(0xFF8AB4F8))),
                                  ),
                                ],
                              ),
                            );
                            ctrl.dispose();
                            if (sys != null && sys.isNotEmpty && ctx.mounted) {
                              Navigator.pop(sheet, sys);
                            }
                          },
                          child: Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              color: const Color(0xFF1C1F28),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: const Color(0xFF2A2F3A)),
                            ),
                            child: const Icon(Icons.keyboard_outlined, color: Colors.white70, size: 20),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (query.isEmpty)
                    SizedBox(
                      height: 34,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        children: [
                          for (final cat in categories.keys)
                            Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: ChoiceChip(
                                label: Text(cat),
                                selected: activeCat == cat,
                                selectedColor: const Color(0xFF8AB4F8),
                                backgroundColor: const Color(0xFF1A1D24),
                                labelStyle: TextStyle(
                                  color: activeCat == cat ? Colors.black : Colors.white70,
                                  fontSize: 11.5,
                                ),
                                onSelected: (_) => setLocal(() => activeCat = cat),
                              ),
                            ),
                        ],
                      ),
                    ),
                  Expanded(
                    child: GridView.builder(
                      padding: const EdgeInsets.all(12),
                      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 7,
                        mainAxisSpacing: 8,
                        crossAxisSpacing: 8,
                      ),
                      itemCount: items.length,
                      itemBuilder: (_, i) {
                        final e = items[i];
                        return GestureDetector(
                          onTap: () => Navigator.pop(sheet, e),
                          child: Center(
                            child: Text(e, style: const TextStyle(fontSize: 26)),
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
      },
    ),
  );
  searchCtrl.dispose();
  return result;
}

Future<String?> vAskEmoji(BuildContext context) => vShowEmojiPicker(context);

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