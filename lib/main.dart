import 'package:flutter/material.dart';
import 'app.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Se lee antes del primer cuadro para no mostrar un destello del otro modo.
  await UTTheme.load();
  runApp(ValueListenableBuilder<bool>(
    valueListenable: UTTheme.dark,
    builder: (context, dark, _) => MaterialApp(
      title: 'UTH Móvil',
      theme: uthTheme(dark),
      themeAnimationDuration: const Duration(milliseconds: 220),
      debugShowCheckedModeBanner: false,
      home: const UTHApp(),
    ),
  ));
}
