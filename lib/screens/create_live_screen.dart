import 'package:flutter/material.dart';

import '../live_config.dart';
import 'live_settings_screen.dart';

const _bg = Color(0xFF000000);
const _grey = Color(0xFF8A8A8A);

class CreateLiveScreen extends StatefulWidget {
  const CreateLiveScreen({super.key});

  @override
  State<CreateLiveScreen> createState() => _CreateLiveScreenState();
}

class _CreateLiveScreenState extends State<CreateLiveScreen> {
  bool _micOn = true;
  bool _cameraOn = false;
  bool _frontCamera = true;
  LiveConfig _config = LiveConfig();
  bool _goingLive = false;

  Future<void> _openSettings() async {
    final res = await Navigator.of(context).push<LiveConfig>(
      MaterialPageRoute(
        builder: (_) => LiveSettingsScreen(config: _config),
      ),
    );
    if (res != null && mounted) {
      setState(() => _config = res);
    }
  }

  Future<void> _goLive() async {
    if (_goingLive) return;
    setState(() => _goingLive = true);
    await Future.delayed(const Duration(milliseconds: 400));
    if (!mounted) return;
    setState(() => _goingLive = false);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(
        content: Text('Live streaming is coming soon.'),
        backgroundColor: Color(0xFF1A1A1A),
      ));
  }

  String get _audienceLabel {
    switch (_config.audience) {
      case 'connected':
        return 'Broadcasting to Connected';
      case 'community':
        return 'Broadcasting to Community';
      default:
        return 'Broadcasting to Public';
    }
  }

  Widget _pill({
    required IconData icon,
    required String label,
    required bool active,
    required VoidCallback onTap,
    Color color = const Color(0xFF22C55E),
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: BoxDecoration(
          color: active ? color.withOpacity(0.15) : const Color(0xFF111111),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            color: active ? color.withOpacity(0.6) : const Color(0xFF262626),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: active ? color : Colors.white70),
            const SizedBox(width: 7),
            Text(
              label,
              style: TextStyle(
                color: active ? color : Colors.white70,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 4),
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.close, color: Colors.white, size: 22),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                  Expanded(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: const [
                        Icon(Icons.sensors_rounded,
                            color: Colors.white, size: 18),
                        SizedBox(width: 6),
                        Text(
                          'Create Live',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.settings_outlined,
                        color: Colors.white, size: 22),
                    onPressed: _openSettings,
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _pill(
                    icon: _micOn ? Icons.mic_rounded : Icons.mic_off_rounded,
                    label: _micOn ? 'Mic On' : 'Mic Off',
                    active: _micOn,
                    onTap: () => setState(() => _micOn = !_micOn),
                  ),
                  const SizedBox(width: 10),
                  _pill(
                    icon: _cameraOn
                        ? Icons.videocam_rounded
                        : Icons.videocam_off_rounded,
                    label: _cameraOn ? 'Camera On' : 'Camera Off',
                    active: _cameraOn,
                    color: const Color(0xFF4DA3FF),
                    onTap: () => setState(() => _cameraOn = !_cameraOn),
                  ),
                  const SizedBox(width: 10),
                  _pill(
                    icon: Icons.cameraswitch_rounded,
                    label: 'Flip',
                    active: true,
                    color: Colors.white70,
                    onTap: () => setState(() => _frontCamera = !_frontCamera),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Container(
                width: double.infinity,
                color: const Color(0xFF050505),
                child: Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        _cameraOn
                            ? Icons.videocam_rounded
                            : Icons.videocam_off_rounded,
                        color: const Color(0xFF333333),
                        size: 56,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        _cameraOn ? 'Camera preview' : 'Camera is off',
                        style: const TextStyle(
                            color: Color(0xFF444444), fontSize: 13),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 20),
              child: Column(
                children: [
                  GestureDetector(
                    onTap: _goingLive ? null : _goLive,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 32, vertical: 15),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(30),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _goingLive
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                      strokeWidth: 2, color: Colors.black),
                                )
                              : const Icon(Icons.sensors_rounded,
                                  color: Colors.black, size: 18),
                          const SizedBox(width: 8),
                          const Text(
                            'GO LIVE',
                            style: TextStyle(
                              color: Colors.black,
                              fontSize: 14.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.6,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    _audienceLabel,
                    style: const TextStyle(color: _grey, fontSize: 12.5),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}