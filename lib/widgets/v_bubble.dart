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
      ? (customMine ?? const Color(0xFF1F3A5F))
      : (customOther ?? const Color(0xFF1B1D22));
  final bg = base.withOpacity(opacity.clamp(0.0, 1.0));
  return BoxDecoration(
    color: bg,
    borderRadius: BorderRadius.only(
      topLeft: const Radius.circular(18),
      topRight: const Radius.circular(18),
      bottomLeft: Radius.circular(mine ? 18 : 4),
      bottomRight: Radius.circular(mine ? 4 : 18),
    ),
    border: Border.all(
      color: Colors.white.withOpacity(0.06),
      width: 1,
    ),
  );
}

Widget vQuoteBox({required String name, required String text}) {
  final one = text.replaceAll('\n', ' ').trim();
  final short = one.length > 80 ? '${one.substring(0, 80)}...' : one;
  return Container(
    margin: const EdgeInsets.only(bottom: 6),
    padding: const EdgeInsets.fromLTRB(8, 5, 8, 5),
    decoration: const BoxDecoration(
      color: Color(0xFF101114),
      borderRadius: BorderRadius.all(Radius.circular(10)),
      border: Border(left: BorderSide(color: _soft, width: 3)),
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
  );
}

class VHold extends StatelessWidget {
  const VHold({
    super.key,
    required this.child,
    this.onHold,
    this.onSwipe,
  });

  final Widget child;
  final VoidCallback? onHold;
  final VoidCallback? onSwipe;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onLongPress: onHold,
      onHorizontalDragEnd: onSwipe == null
          ? null
          : (d) {
              final v = d.primaryVelocity ?? 0;
              if (v.abs() > 250) onSwipe!();
            },
      child: child,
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
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: const Color(0xFF1A1A1E),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF2C2C33)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final e in entries.take(3)) ...[
            GestureDetector(
              onTap: () => onTap?.call(e.key),
              child: Text(
                e.key,
                style: TextStyle(
                  fontSize: 12,
                  color: mine.contains(e.key) ? Colors.white : Colors.white70,
                ),
              ),
            ),
            if (e.value > 1)
              Padding(
                padding: const EdgeInsets.only(left: 2),
                child: Text(
                  '${e.value}',
                  style: const TextStyle(color: _grey, fontSize: 10),
                ),
              ),
            const SizedBox(width: 2),
          ],
        ],
      ),
    );
  }
}