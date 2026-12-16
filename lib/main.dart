import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'design/tokens.dart';
import 'l10n.dart';
import 'library_page.dart';
import 'lock.dart';
import 'onboarding.dart' show appTheme, freshLook, lookKey, themeKey, langKey;
import 'store.dart';
import 'ui.dart';

/// Set when the previous start never reached the first screen. Shown once by the library.
String? lastStartStoppedAt;

const _bootKey = 'boot_step';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await _bootApp();
}

Future<void> _bootApp() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    lastStartStoppedAt = prefs.getString(_bootKey);
    await prefs.setString(_bootKey, 'opening storage');
    await Store.init();
    final savedLang = prefs.getString(langKey);
    if (savedLang != null && langs.containsKey(savedLang)) {
      appLang.value = savedLang;
    } else {
      final sysCode = ui.PlatformDispatcher.instance.locale.languageCode;
      appLang.value = langs.containsKey(sysCode) ? sysCode : 'en';
    }
    freshLook.value = prefs.getBool(lookKey) ?? true;
    reducedEffects.value = prefs.getBool(reducedEffectsKey) ?? false;
    appTheme.value = ThemeMode.values.asNameMap()[prefs.getString(themeKey)] ?? ThemeMode.dark;
    await prefs.setString(_bootKey, 'drawing first screen');
    runApp(HarekrishnApp(prefs: prefs));
    WidgetsBinding.instance.addPostFrameCallback((_) => prefs.remove(_bootKey));
  } catch (e, s) {
    runApp(StartupError('$e\n\n$s', onRetry: _bootApp));
  }
}

/// Shown instead of a blank screen when the app cannot start.
class StartupError extends StatelessWidget {
  const StartupError(this.text, {super.key, this.onRetry});

  final String text;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => MaterialApp(
        debugShowCheckedModeBanner: false,
        home: Scaffold(
          backgroundColor: const Color(0xFF151924),
          appBar: AppBar(
            backgroundColor: const Color(0xFF151924),
            foregroundColor: const Color(0xFFF4F6FC),
            title: const Text('Could not start'),
          ),
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (onRetry != null) ...[
                  FilledButton(onPressed: onRetry, child: const Text('Retry')),
                  const SizedBox(height: 16),
                ],
                SelectableText(
                  text,
                  style: const TextStyle(color: Color(0xFFB4BED1)),
                ),
              ],
            ),
          ),
        ),
      );
}

class HarekrishnApp extends StatelessWidget {
  const HarekrishnApp({super.key, required this.prefs});

  final SharedPreferences prefs;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<String>(
        valueListenable: appLang,
        builder: (_, lang, _) => ValueListenableBuilder<ThemeMode>(
          valueListenable: appTheme,
          builder: (_, mode, _) => ValueListenableBuilder<bool>(
            valueListenable: reducedEffects,
            builder: (_, _, _) => MaterialApp(
              debugShowCheckedModeBanner: false,
              title: appTitle,
              locale: Locale(lang),
              supportedLocales: [for (final c in langs.keys) Locale(c)],
              localizationsDelegates: GlobalMaterialLocalizations.delegates,
              theme: _theme(Brightness.light),
              darkTheme: _theme(Brightness.dark),
              themeMode: mode,
              // Keeps every screen clear of the phone's back/home bar at the bottom once.
              builder: (context, child) => GlassBackground(child: SafeArea(top: false, child: child!)),
              home: LockGate(prefs: prefs, child: const LibraryPage()),
            ),
          ),
        ),
      );
}

ThemeData _theme(Brightness b) {
  final dark = b == Brightness.dark;
  final tk = dark ? AppTokens.dark : AppTokens.light;
  const bg = Colors.transparent; // GlassBackground draws the canvas behind every screen
  final scheme = ColorScheme(
    brightness: b,
    primary: tk.primary,
    onPrimary: tk.onPrimary,
    secondary: tk.capture,
    onSecondary: tk.onPrimary,
    error: tk.destructive,
    onError: tk.onPrimary,
    surface: tk.panel,
    onSurface: tk.textPrimary,
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    extensions: [tk],
    scaffoldBackgroundColor: bg,
    dividerColor: tk.divider,
    appBarTheme: AppBarTheme(
      backgroundColor: bg,
      foregroundColor: tk.textPrimary,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        fontSize: 20,
        height: 26 / 20,
        fontWeight: FontWeight.w700,
        color: tk.textPrimary,
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: tk.primary,
      foregroundColor: tk.onPrimary,
      elevation: 6,
    ),
    bottomAppBarTheme: BottomAppBarThemeData(color: tk.panel.withValues(alpha: 0.92), elevation: 0),
    cardTheme: CardThemeData(
      color: tk.panel.withValues(alpha: 0.8),
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.card)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: tk.panel,
      hintStyle: TextStyle(color: tk.textSupporting, fontSize: 15),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: tk.glassBorder),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: tk.glassBorder),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: tk.primary, width: 1.5),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: tk.primary,
        foregroundColor: tk.onPrimary,
        minimumSize: const Size(48, 48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: tk.textPrimary,
        side: BorderSide(color: tk.divider),
        minimumSize: const Size(48, 48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
    chipTheme: ChipThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      side: BorderSide(color: tk.glassBorder),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: tk.panel,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.sheet)),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: tk.raised,
      contentTextStyle: TextStyle(color: tk.textPrimary),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
  );
}
