import 'package:flutter/material.dart';

import '../style.dart';
import '../widgets/v_logo.dart';

/// Main shell: the feed plus the bottom navigation.
/// Content is placeholder for now; real posts come from Supabase later.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  // 0 = Home, 1 = Comms, 2 = Search, 3 = Trade. Plus is an action, not a tab.
  int _index = 0;

  void _onPlus() {
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      const SnackBar(
        content: Text('Creating posts is coming soon'),
        duration: Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _index,
        children: const [
          _HomeFeed(),
          _ComingSoon(title: 'Comms', icon: Icons.chat_bubble_outline),
          _ComingSoon(title: 'Search', icon: Icons.search),
          _ComingSoon(title: 'Trade', icon: Icons.storefront_outlined),
        ],
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: VColors.background,
          border: Border(top: BorderSide(color: Colors.white.withAlpha(20))),
        ),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 60,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _NavButton(
                  icon: Icons.home_outlined,
                  tooltip: 'Home',
                  selected: _index == 0,
                  onTap: () => setState(() => _index = 0),
                ),
                _NavButton(
                  icon: Icons.chat_bubble_outline,
                  tooltip: 'Comms',
                  selected: _index == 1,
                  onTap: () => setState(() => _index = 1),
                ),
                _NavButton(
                  icon: Icons.search,
                  tooltip: 'Search',
                  selected: _index == 2,
                  onTap: () => setState(() => _index = 2),
                ),
                _NavButton(
                  icon: Icons.add,
                  tooltip: 'Create post',
                  size: 36,
                  onTap: _onPlus,
                ),
                _NavButton(
                  icon: Icons.storefront_outlined,
                  tooltip: 'Trade',
                  selected: _index == 3,
                  onTap: () => setState(() => _index = 3),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NavButton extends StatelessWidget {
  const _NavButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.selected = false,
    this.size = 28,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool selected;
  final double size;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      onPressed: onTap,
      tooltip: tooltip,
      iconSize: size,
      color: selected ? VColors.accent : Colors.white,
      icon: Icon(icon),
    );
  }
}

class _HomeFeed extends StatelessWidget {
  const _HomeFeed();

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          const _TopBar(),
          const _StoriesRow(),
          const SizedBox(height: 12),
          const _SkeletonPost(),
          const _SkeletonPost(),
        ],
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
      child: Row(
        children: [
          const SizedBox(width: 44),
          const Expanded(child: Center(child: VLogo(width: 40))),
          _ProfileAvatar(size: 44),
        ],
      ),
    );
  }
}

/// Placeholder avatar with the green "online" dot.
/// Later this shows the signed-in user's real profile picture.
class _ProfileAvatar extends StatelessWidget {
  const _ProfileAvatar({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white.withAlpha(25),
            ),
            child: Icon(Icons.person, color: Colors.white54, size: size * 0.55),
          ),
          Positioned(
            right: 0,
            bottom: 0,
            child: Container(
              width: size * 0.28,
              height: size * 0.28,
              decoration: BoxDecoration(
                color: const Color(0xFF22C55E),
                shape: BoxShape.circle,
                border: Border.all(color: VColors.background, width: 2),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StoriesRow extends StatelessWidget {
  const _StoriesRow();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
      child: Row(
        children: [
          Column(
            children: [
              Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white.withAlpha(200), width: 1.5),
                ),
                child: _ProfileAvatar(size: 72),
              ),
              const SizedBox(height: 8),
              const Text('Your story', style: TextStyle(fontSize: 13)),
            ],
          ),
        ],
      ),
    );
  }
}

class _Bar extends StatelessWidget {
  const _Bar({required this.width});

  final double width;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: 12,
      decoration: BoxDecoration(
        color: Colors.white.withAlpha(22),
        borderRadius: BorderRadius.circular(6),
      ),
    );
  }
}

/// Grey placeholder shown while posts load.
class _SkeletonPost extends StatelessWidget {
  const _SkeletonPost();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withAlpha(22),
                ),
              ),
              const SizedBox(width: 12),
              const _Bar(width: 160),
            ],
          ),
        ),
        AspectRatio(
          aspectRatio: 1,
          child: Container(color: Colors.white.withAlpha(14)),
        ),
        const Padding(
          padding: EdgeInsets.fromLTRB(20, 16, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Bar(width: 260),
              SizedBox(height: 8),
              _Bar(width: 180),
            ],
          ),
        ),
      ],
    );
  }
}

class _ComingSoon extends StatelessWidget {
  const _ComingSoon({required this.title, required this.icon});

  final String title;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 48, color: VColors.textSecondary),
          const SizedBox(height: 16),
          Text(title, style: const TextStyle(fontSize: 20)),
          const SizedBox(height: 6),
          const Text(
            'Coming soon',
            style: TextStyle(color: VColors.textSecondary),
          ),
        ],
      ),
    );
  }
}
