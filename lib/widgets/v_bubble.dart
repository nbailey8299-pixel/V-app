import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Hold 0.8s = bounce + action. Short swipe right = reply, then snaps back.
class VHold extends StatefulWidget {
  const VHold({super.key, required this.child, required this.onHold, this.onSwipe});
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

/// The plus menu: round buttons for Photos, Camera, Files (and Tally in groups).
/// [onPick] gets the label of the button that was tapped.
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

Future<List<String>> vPrefList(String key) async =>
    (await SharedPreferences.getInstance()).getStringList(key) ?? [];

Future<void> vSaveList(String key, Iterable<String> v) async =>
    (await SharedPreferences.getInstance()).setStringList(key, v.toList());

Widget vEmojiRow(List<String> favs, ValueChanged<String> onPick,
        VoidCallback onAdd) =>
    Padding(
      padding: const EdgeInsets.all(8),
      child: Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
        for (final e in <String>{...favs, ...vEmojis}.take(6))
          InkWell(
            onTap: () => onPick(e),
            child: Padding(
              padding: const EdgeInsets.all(5),
              child: Text(e, style: const TextStyle(fontSize: 27)),
            ),
          ),
        IconButton(
            onPressed: onAdd, icon: const Icon(Icons.add, color: Colors.white)),
      ]),
    );

/// Type an emoji from the keyboard; it is saved as a favourite.
Future<String?> vAskEmoji(BuildContext context) async {
  final c = TextEditingController();
  final text = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: const Color(0xFF14171B),
      content: TextField(
        controller: c,
        autofocus: true,
        style: const TextStyle(color: Colors.white, fontSize: 28),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(ctx, c.text.trim()),
            child: const Text('Add')),
      ],
    ),
  );
  if (text == null || text.isEmpty) return null;
  final e = text.characters.first;
  final old = await vPrefList('fav_emojis');
  await vSaveList('fav_emojis', [e, ...old.where((x) => x != e)].take(4));
  return e;
}
