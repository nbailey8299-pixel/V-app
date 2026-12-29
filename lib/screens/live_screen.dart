import 'package:flutter/material.dart';

import 'create_live_screen.dart';

class LiveScreen extends StatelessWidget {
  const LiveScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Column(
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 14, 16, 8),
              child: Row(
                children: [
                  Icon(Icons.sensors_rounded, color: Colors.white, size: 22),
                  SizedBox(width: 8),
                  Text('Live',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 20,
                          fontWeight: FontWeight.w700)),
                ],
              ),
            ),
            Expanded(
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.sensors_rounded,
                        color: Color(0xFF2A2A2A), size: 64),
                    const SizedBox(height: 14),
                    const Text('No one is live right now',
                        style:
                            TextStyle(color: Color(0xFF8A8A8A), fontSize: 14)),
                    const SizedBox(height: 6),
                    const Text('Be the first to go live',
                        style:
                            TextStyle(color: Color(0xFF5A5A5A), fontSize: 12.5)),
                    const SizedBox(height: 22),
                    GestureDetector(
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(
                            builder: (_) => const CreateLiveScreen()),
                      ),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 24, vertical: 12),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(22),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.sensors_rounded,
                                color: Colors.black, size: 16),
                            SizedBox(width: 8),
                            Text('GO LIVE',
                                style: TextStyle(
                                    color: Colors.black,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 0.4)),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}