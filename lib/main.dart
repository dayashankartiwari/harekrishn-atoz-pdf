import 'package:flutter/material.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'library_page.dart';
import 'lock.dart';
import 'store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  pdfrxFlutterInitialize();
  await Store.init();
  runApp(HarekrishnApp(prefs: await SharedPreferences.getInstance()));
}

class HarekrishnApp extends StatelessWidget {
  const HarekrishnApp({super.key, required this.prefs});

  final SharedPreferences prefs;

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: appTitle,
        theme: ThemeData(colorSchemeSeed: Colors.indigo, useMaterial3: true),
        home: LockGate(prefs: prefs, child: const LibraryPage()),
      );
}
