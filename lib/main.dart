import 'package:flutter/material.dart';

void main() => runApp(const VApp());

class VApp extends StatelessWidget {
  const VApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'V',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF0F0F14),
      ),
      home: const Scaffold(
        body: Center(
          child: Text(
            'V',
            style: TextStyle(
              fontSize: 64,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
        ),
      ),
    );
  }
}