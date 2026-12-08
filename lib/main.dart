import 'package:flutter/material.dart';

import 'screens/juego/torre_screen.dart';

void main() {
  runApp(const MdsdApp());
}

class MdsdApp extends StatelessWidget {
  const MdsdApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Torre MDSD',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF0288D1), brightness: Brightness.dark),
        useMaterial3: true,
      ),
      home: const TorreScreen(),
    );
  }
}
