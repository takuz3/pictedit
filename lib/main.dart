import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'src/ui/editor_screen.dart';

void main() {
  runApp(const ProviderScope(child: PicteditApp()));
}

class PicteditApp extends StatelessWidget {
  const PicteditApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'pictedit',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF007AFF)),
        useMaterial3: true,
      ),
      home: const EditorScreen(),
    );
  }
}
