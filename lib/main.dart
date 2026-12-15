import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_localizations/flutter_localizations.dart';

import 'l10n.dart';
import 'library_page.dart';
import 'lock.dart';
import 'onboarding.dart';
import 'ui.dart';
import 'store.dart';

/// Set when the previous start never reached the first screen. Shown once by the library.
String? lastStartStoppedAt;

const _bootKey = 'boot_step';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    final prefs = await SharedPreferences.getInstance();
    lastStartStoppedAt = prefs.getString(_bootKey);
    await prefs.setString(_bootKey, 'opening storage');
    await Store.init();
    appLang.value = prefs.getString(langKey) ?? 'en';
    freshLook.value = prefs.getBool(lookKey) ?? true;
    appTheme.value = ThemeMode.values.asNameMap()[prefs.getString(themeKey)] ?? ThemeMode.dark;
    await prefs.setString(_bootKey, 'drawing first screen');
    runApp(HarekrishnApp(prefs: prefs));
    WidgetsBinding.instance.addPostFrameCallback((_) => prefs.remove(_bootKey));
  } catch (e, s) {
    runApp(StartupError('$e\n\n$s'));
  }
}

/// Shown instead of a blank screen when the app cannot start.
class StartupError extends StatelessWidget {
  const StartupError(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => MaterialApp(
        home: Scaffold(
          appBar: AppBar(title: const Text('Could not start')),
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: SelectableText('Please send a screenshot of this to the developer.\n\n$text'),
          ),
        ),
      );
}

class HarekrishnApp extends StatefulWidget {
  const HarekrishnApp({super.key, required this.prefs});

  final SharedPreferences prefs;

  @override
  State<HarekrishnApp> createState() => _HarekrishnAppState();
}

class _HarekrishnAppState extends State<HarekrishnApp> {
  late bool _welcomed = widget.prefs.getBool(welcomedKey) ?? false;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<String>(
        valueListenable: appLang,
        builder: (_, lang, _) => ValueListenableBuilder<ThemeMode>(
         valueListenable: appTheme,
         builder: (_, mode, _) => MaterialApp(
          title: appTitle,
          locale: Locale(lang),
          supportedLocales: [for (final c in langs.keys) Locale(c)],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          theme: _theme(Brightness.light),
          darkTheme: _theme(Brightness.dark),
          themeMode: mode,
          // Keeps every screen clear of the phone's back/home bar at the bottom.
          builder: (context, child) => GlassBackground(child: SafeArea(top: false, child: child!)),
          home: _welcomed
              ? LockGate(prefs: widget.prefs, child: const LibraryPage())
              : Onboarding(onDone: () => setState(() => _welcomed = true)),
        ),
        ),
      );
}

// Deep navy with an electric blue accent; dark is the default look.
const _blue = Color(0xFF2C9BFF);
const _saffron = Color(0xFFFFA62B);

ThemeData _theme(Brightness b) {
  final dark = b == Brightness.dark;
  const bg = Colors.transparent; // the glass background is drawn behind every screen
  final card = dark ? const Color(0xFF1B2340) : Colors.white;
  final scheme = ColorScheme.fromSeed(seedColor: _blue, secondary: _saffron, brightness: b)
      .copyWith(primary: _blue, surface: card);
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: bg,
    appBarTheme: AppBarTheme(
      backgroundColor: bg,
      foregroundColor: dark ? Colors.white : const Color(0xFF0E1424),
      elevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
          fontSize: 22, fontWeight: FontWeight.w800, color: dark ? Colors.white : const Color(0xFF0E1424)),
    ),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      backgroundColor: _blue,
      foregroundColor: Colors.white,
      elevation: 6,
    ),
    bottomAppBarTheme: BottomAppBarThemeData(color: card.withValues(alpha: 0.92), elevation: 0),
    cardTheme: CardThemeData(
      color: card.withValues(alpha: 0.6),
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: card,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
          backgroundColor: _blue,
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
    ),
    chipTheme: ChipThemeData(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20))),
    dialogTheme: DialogThemeData(
        backgroundColor: card, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20))),
  );
}
