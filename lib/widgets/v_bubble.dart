// v_bubble.dart
import 'package:flutter/material.dart';

const _grey = Color(0xFF8A8A8A);
const _soft = Color(0xFFD5DAE3);

BoxDecoration vBubbleDecoration(
  bool mine, {
  Color? customMine,
  Color? customOther,
  double opacity = 1,
}) {
  final base = mine
      ? (customMine ?? const Color(0xFF2C2C2E))
      : (customOther ?? const Color(0xFF18181B));
  final bg = base.withOpacity(opacity.clamp(0.25, 1.0));
  return BoxDecoration(
    color: bg,
    borderRadius: BorderRadius.only(
      topLeft: const Radius.circular(18),
      topRight: const Radius.circular(18),
      bottomLeft: Radius.circular(mine ? 18 : 4),
      bottomRight: Radius.circular(mine ? 4 : 18),
    ),
    border: Border.all(
      color: Colors.white.withOpacity(0.07),
      width: 1,
    ),
  );
}

Widget vQuoteBox({
  required String name,
  required String text,
  VoidCallback? onTap,
}) {
  final one = text.replaceAll('\n', ' ').trim();
  final short = one.length > 100 ? '${one.substring(0, 100)}...' : one;
  return GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: onTap,
    child: Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.fromLTRB(10, 7, 10, 7),
      decoration: BoxDecoration(
        color: const Color(0x99101318),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(name,
              style: const TextStyle(
                  color: _soft, fontSize: 11.5, fontWeight: FontWeight.w700)),
          const SizedBox(height: 2),
          Text(short,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white70, fontSize: 12.5)),
        ],
      ),
    ),
  );
}

class VHold extends StatefulWidget {
  const VHold({
    super.key,
    required this.child,
    this.onHold,
    this.onSwipe,
    this.fullWidth = false,
  });

  final Widget child;
  final VoidCallback? onHold;
  final VoidCallback? onSwipe;
  final bool fullWidth;

  @override
  State<VHold> createState() => _VHoldState();
}

class _VHoldState extends State<VHold> with SingleTickerProviderStateMixin {
  double _dx = 0;
  bool _dragging = false;
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 160),
  );

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _onDragStart(DragStartDetails d) {
    if (widget.onSwipe == null) return;
    _dragging = true;
    _ctrl.stop();
  }

  void _onDragUpdate(DragUpdateDetails d) {
    if (!_dragging || widget.onSwipe == null) return;
    final next = (_dx + d.delta.dx).clamp(-90.0, 90.0);
    setState(() => _dx = next);
  }

  void _onDragEnd(DragEndDetails d) {
    if (!_dragging) return;
    _dragging = false;
    final v = d.primaryVelocity ?? 0;
    final triggered = _dx.abs() > 48 || v.abs() > 420;
    if (triggered && widget.onSwipe != null) {
      widget.onSwipe!();
    }
    _ctrl.forward(from: 0).then((_) {
      if (mounted) setState(() => _dx = 0);
    });
  }

  @override
  Widget build(BuildContext context) {
    final content = Transform.translate(
      offset: Offset(_dx, 0),
      child: widget.child,
    );

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onLongPress: widget.onHold,
      onHorizontalDragStart: _onDragStart,
      onHorizontalDragUpdate: _onDragUpdate,
      onHorizontalDragEnd: _onDragEnd,
      onHorizontalDragCancel: () {
        _dragging = false;
        setState(() => _dx = 0);
      },
      child: widget.fullWidth
          ? SizedBox(width: double.infinity, child: content)
          : content,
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
    if (inChat && online) {
      return const Icon(Icons.done_all_rounded,
          size: 13, color: Color(0xFF4DA3FF));
    }
    if (viewed) {
      return const Icon(Icons.done_all_rounded, size: 13, color: _grey);
    }
    return const Icon(Icons.done_rounded, size: 13, color: _grey);
  }
}

class VWhatsAppReactionBadge extends StatelessWidget {
  const VWhatsAppReactionBadge({
    super.key,
    required this.counts,
    required this.mine,
    this.onTap,
  });

  final Map<String, int> counts;
  final Set<String> mine;
  final void Function(String emoji)? onTap;

  @override
  Widget build(BuildContext context) {
    if (counts.isEmpty) return const SizedBox.shrink();
    final entries = counts.entries.toList();
    final primary = entries.firstWhere(
      (e) => mine.contains(e.key),
      orElse: () => entries.first,
    );
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => onTap?.call(primary.key),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            primary.key,
            style: const TextStyle(
              fontSize: 18,
              shadows: [
                Shadow(blurRadius: 6, color: Colors.black87),
                Shadow(blurRadius: 2, color: Colors.black),
              ],
            ),
          ),
          if (primary.value > 1)
            Padding(
              padding: const EdgeInsets.only(left: 2),
              child: Text(
                '${primary.value}',
                style: const TextStyle(
                  color: _soft,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  shadows: [Shadow(blurRadius: 4, color: Colors.black)],
                ),
              ),
            ),
        ],
      ),
    );
  }
}