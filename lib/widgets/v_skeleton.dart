import 'package:flutter/material.dart';

class VSkeletonBox extends StatefulWidget {
  const VSkeletonBox({
    super.key,
    this.width = double.infinity,
    required this.height,
    this.radius = 8,
  });

  final double width;
  final double height;
  final double radius;

  @override
  State<VSkeletonBox> createState() => _VSkeletonBoxState();
}

class _VSkeletonBoxState extends State<VSkeletonBox>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (_, __) => Container(
        width: widget.width,
        height: widget.height,
        decoration: BoxDecoration(
          color: Color.lerp(
            const Color(0xFF111111),
            const Color(0xFF1E1E1E),
            _c.value,
          ),
          borderRadius: BorderRadius.circular(widget.radius),
        ),
      ),
    );
  }
}

class VSkeletonRow extends StatelessWidget {
  const VSkeletonRow({super.key, this.avatar = 46});

  final double avatar;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          VSkeletonBox(width: avatar, height: avatar, radius: avatar / 2),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: const [
                VSkeletonBox(width: 130, height: 12),
                SizedBox(height: 8),
                VSkeletonBox(width: 200, height: 10),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class VSkeletonPost extends StatelessWidget {
  const VSkeletonPost({super.key});

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.fromLTRB(16, 12, 16, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              VSkeletonBox(width: 40, height: 40, radius: 20),
              SizedBox(width: 11),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  VSkeletonBox(width: 110, height: 12),
                  SizedBox(height: 6),
                  VSkeletonBox(width: 60, height: 9),
                ],
              ),
            ],
          ),
          SizedBox(height: 12),
          VSkeletonBox(height: 12),
          SizedBox(height: 7),
          VSkeletonBox(width: 180, height: 12),
          SizedBox(height: 14),
          VSkeletonBox(height: 240, radius: 10),
        ],
      ),
    );
  }
}