import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _grey = Color(0xFF8A8A8A);

/// Hold 0.8s = bounce + action. Short swipe right = reply, then snaps back.
class VHold extends StatefulWidget {
  const VHold({
    super.key,
    required this.child,
    required this.onHold,
    this.onSwipe,
  });
  final Widget child;
  final VoidCallback onHold;
  final VoidCallback? onSwipe;

  @override
  State<VHold> createState() => _VHoldState();
}

class _VHoldState extends State<VHold> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 260));
  late final _scale = TweenSequence<double>([
    TweenSequenceItem(tween: Tween(begin: 1, end: 0.94), weight: 35),
    TweenSequenceItem(
        tween: Tween(begin: 0.94, end: 1.0)
            .chain(CurveTween(curve: Curves.easeOutBack)),
        weight: 65),
  ]).animate(_c);
  double _dx = 0;
  bool _dragging = false;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Future<void> _hold() async {
    HapticFeedback.mediumImpact();
    await _c.forward(from: 0);
    if (mounted) widget.onHold();
  }

  void _end() {
    if (_dx > 40) widget.onSwipe?.call();
    setState(() {
      _dx = 0;
      _dragging = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final swipe = widget.onSwipe != null;
    return RawGestureDetector(
      behavior: HitTestBehavior.translucent,
      gestures: {
        LongPressGestureRecognizer:
            GestureRecognizerFactoryWithHandlers<LongPressGestureRecognizer>(
          () => LongPressGestureRecognizer(
              duration: const Duration(milliseconds: 800)),
          (r) => r.onLongPress = _hold,
        ),
      },
      child: GestureDetector(
        onHorizontalDragUpdate: swipe
            ? (d) => setState(() {
                  _dragging = true;
                  _dx = (_dx + d.delta.dx).clamp(0.0, 56.0).toDouble();
                })
            : null,
        onHorizontalDragEnd: swipe ? (_) => _end() : null,
        onHorizontalDragCancel: swipe ? _end : null,
        child: AnimatedContainer(
          duration: Duration(milliseconds: _dragging ? 0 : 180),
          curve: Curves.easeOut,
          transform: Matrix4.translationValues(_dx, 0, 0),
          child: ScaleTransition(scale: _scale, child: widget.child),
        ),
      ),
    );
  }
}

BoxDecoration vBubbleDecoration(bool mine) => BoxDecoration(
      gradient: mine
          ? const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF3C3C3F), Color(0xFF2E2E31)])
          : null,
      color: mine ? null : const Color(0xFF15171C),
      borderRadius: BorderRadius.only(
        topLeft: const Radius.circular(18),
        topRight: const Radius.circular(18),
        bottomLeft: Radius.circular(mine ? 18 : 5),
        bottomRight: Radius.circular(mine ? 5 : 18),
      ),
    );

/// Custom online/read indicator at bottom right of message bubble.
/// - offline: 1 white circle
/// - online unread: 2 white circles (dot inside ring)
/// - viewed + in chat: blue
/// - viewed but left chat: black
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
    const blue = Color(0xFF4DA3FF);
    const white = Colors.white;

    if (!online) {
      return Container(
        width: 9,
        height: 9,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: white,
          border: Border.all(color: Colors.white70, width: 0.8),
        ),
      );
    }

    final Color innerColor;
    if (!viewed) {
      innerColor = white;
    } else if (inChat) {
      innerColor = blue;
    } else {
      innerColor = Colors.black;
    }

    final outerColor = viewed ? blue : white;

    return Container(
      width: 11,
      height: 11,
      padding: const EdgeInsets.all(1.8),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: outerColor, width: 1.2),
        color: Colors.transparent,
      ),
      child: Container(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: innerColor,
          border: innerColor == Colors.black
              ? Border.all(color: Colors.white70, width: 0.8)
              : null,
        ),
      ),
    );
  }
}

/// Clean reaction pills row.
Widget vReactionPills(
  Map<String, int> counts,
  Set<String> mine,
  ValueChanged<String> onTap, {
  Color accent = const Color(0xFF4F8FE8),
}) {
  if (counts.isEmpty) return const SizedBox.shrink();
  return Padding(
    padding: const EdgeInsets.only(top: 6),
    child: Wrap(
      spacing: 5,
      runSpacing: 5,
      children: [
        for (final e in counts.entries)
          GestureDetector(
            onTap: () => onTap(e.key),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
              decoration: BoxDecoration(
                color: mine.contains(e.key)
                    ? accent.withAlpha(50)
                    : const Color(0xFF1E2026),
                borderRadius: BorderRadius.circular(11),
                border: Border.all(
                  color: mine.contains(e.key)
                      ? accent
                      : const Color(0xFF2B2E36),
                  width: 0.8,
                ),
              ),
              child: Text(
                '${e.key} ${e.value}',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

/// WhatsApp-channel style quote box.
Widget vQuoteBox({
  required String name,
  required String text,
  Color accent = const Color(0xFF7FA6F0),
}) {
  return Container(
    margin: const EdgeInsets.only(bottom: 6),
    padding: const EdgeInsets.fromLTRB(9, 6, 9, 6),
    decoration: BoxDecoration(
      color: const Color(0x1AFFFFFF),
      borderRadius: BorderRadius.circular(8),
      border: Border(
        left: BorderSide(color: accent, width: 3),
      ),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          name,
          style: TextStyle(
            color: accent,
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 1),
        Text(
          text,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(color: Colors.white70, fontSize: 12.5),
        ),
      ],
    ),
  );
}

Future<void> vShowAttachMenu(BuildContext context, ValueChanged<String> onPick,
    {bool tally = false}) {
  Widget tile(BuildContext sheet, IconData icon, String label) =>
      GestureDetector(
        onTap: () {
          Navigator.pop(sheet);
          onPick(label);
        },
        child: SizedBox(
          width: 72,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 56,
              height: 56,
              decoration: const BoxDecoration(
                  shape: BoxShape.circle, color: Color(0xFF1C1C1F)),
              child: Icon(icon, color: Colors.white, size: 26),
            ),
            const SizedBox(height: 8),
            Text(label,
                style: const TextStyle(color: Colors.white, fontSize: 13)),
          ]),
        ),
      );

  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: const Color(0xFF111111),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (sheet) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 22),
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
          tile(sheet, Icons.photo_outlined, 'Photos'),
          tile(sheet, Icons.photo_camera_outlined, 'Camera'),
          tile(sheet, Icons.insert_drive_file_outlined, 'Files'),
          if (tally) tile(sheet, Icons.bar_chart_rounded, 'Tally'),
        ]),
      ),
    ),
  );
}

const vEmojis = ['❤️', '😂', '👍', '🔥', '😮', '😢'];

final vAllEmojis = [
  '❤️', '🧡', '💛', '💚', '💙', '💜', '🖤', '🤍',
  '😂', '🤣', '😭', '🥺', '😍', '🥰', '😘', '😎',
  '🔥', '👍', '👎', '👏', '🙌', '🤝', '💪', '🙏',
  '😮', '😱', '🤔', '😅', '😁', '😉', '😴', '🤯',
  '🎮', '🕹️', '🏆', '⚡', '💀', '👀', '🎯', '🚀',
  '💯', '✨', '🎉', '💔', '❤️‍🔥', '👑', '🤡', '🥶',
];

Future<List<String>> vPrefList(String key) async =>
    (await SharedPreferences.getInstance()).getStringList(key) ?? [];

Future<void> vSaveList(String key, Iterable<String> v) async =>
    (await SharedPreferences.getInstance()).setStringList(key, v.toList());

Widget vEmojiRow(List<String> favs, ValueChanged<String> onPick,
        VoidCallback onAdd) =>
    Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          for (final e in <String>{...favs, ...vEmojis}.take(5))
            GestureDetector(
              onTap: () => onPick(e),
              child: Container(
                padding: const EdgeInsets.all(6),
                child: Text(e, style: const TextStyle(fontSize: 25)),
              ),
            ),
          GestureDetector(
            onTap: onAdd,
            child: Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFF1F2228),
                border: Border.all(color: const Color(0xFF323640)),
              ),
              child: const Icon(Icons.add_rounded, color: Colors.white, size: 20),
            ),
          ),
        ],
      ),
    );

/// Opens a real emoji grid sheet instead of asking to type. Returns picked emoji.
Future<String?> vAskEmoji(BuildContext context) async {
  final picked = await showModalBottomSheet<String>(
    context: context,
    backgroundColor: const Color(0xFF14171B),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (sheet) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: const Color(0xFF3A3A3A),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'Pick an emoji',
              style: TextStyle(
                color: Colors.white,
                fontSize: 15.5,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 12),
            Flexible(
              child: GridView.builder(
                shrinkWrap: true,
                itemCount: vAllEmojis.length,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 8,
                  mainAxisSpacing: 6,
                  crossAxisSpacing: 6,
                ),
                itemBuilder: (_, i) => GestureDetector(
                  onTap: () => Navigator.of(sheet).pop(vAllEmojis[i]),
                  child: Center(
                    child: Text(
                      vAllEmojis[i],
                      style: const TextStyle(fontSize: 24),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  if (picked == null || picked.isEmpty) return null;
  final e = picked.characters.first;
  final old = await vPrefList('fav_emojis');
  await vSaveList('fav_emojis', [e, ...old.where((x) => x != e)].take(4));
  return e;
}