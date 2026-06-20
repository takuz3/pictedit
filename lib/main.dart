import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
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
      // Pin the locale to Japanese so the CJK font fallback renders Han
      // characters with Japanese glyph forms instead of Chinese ones
      // (Han unification). Without this, Android may show e.g. 編集/直 in
      // a Simplified-Chinese style.
      locale: const Locale('ja'),
      supportedLocales: const [Locale('ja'), Locale('en')],
      // Required so Material/Cupertino widgets resolve their localizations for
      // the Japanese locale; without these delegates the default set only
      // covers English and the app throws "No MaterialLocalizations found".
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF007AFF)),
        useMaterial3: true,
      ),
      home: const EditorScreen(),
    );
  }
}
