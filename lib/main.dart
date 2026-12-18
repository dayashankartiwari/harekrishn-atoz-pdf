import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'design/startup_splash.dart';
import 'design/tokens.dart';
import 'l10n.dart';
import 'welcome_tour.dart';
import 'lock.dart';
import 'onboarding.dart' show appTheme;
import 'ui.dart';

/// Set when the previous start never reached the first screen. Shown once by the library.
String? lastStartStoppedAt;

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(StartupHost(onBootStep: (prev) => lastStartStoppedAt = prev));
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
          title: appBrandWorkingName,
          locale: Locale(lang),
          supportedLocales: [for (final c in langs.keys) Locale(c)],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          theme: buildAppTheme(Brightness.light),
          darkTheme: buildAppTheme(Brightness.dark),
          themeMode: mode,
          builder: (context, child) =>
              GlassBackground(child: SafeArea(top: false, child: child!)),
          home: LockGate(prefs: prefs, child: FirstRunGate(prefs: prefs)),
        ),
      ),
    ),
  );
}

ThemeData buildAppTheme(Brightness b) {
  final dark = b == Brightness.dark;
  final tk = dark ? AppTokens.dark : AppTokens.light;
  final bg = tk.canvas;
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
    fontFamily: 'NotoSans',
    colorScheme: scheme,
    extensions: [tk],
    scaffoldBackgroundColor: bg,
    dividerColor: tk.divider,
    appBarTheme: AppBarTheme(
      backgroundColor: bg,
      foregroundColor: tk.textPrimary,
      elevation: 0,
      centerTitle: false,
      systemOverlayStyle: dark
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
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
    bottomAppBarTheme: BottomAppBarThemeData(
      color: tk.panel.withValues(alpha: 0.92),
      elevation: 0,
    ),
    cardTheme: CardThemeData(
      color: tk.panel.withValues(alpha: 0.8),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.card),
      ),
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
      selectedColor: tk.primary,
      checkmarkColor: tk.onPrimary,
      labelStyle: TextStyle(color: tk.textPrimary),
      secondaryLabelStyle: TextStyle(
        color: tk.onPrimary,
        fontWeight: FontWeight.w600,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      side: BorderSide(color: tk.glassBorder),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return tk.primary;
          return Colors.transparent;
        }),
        foregroundColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return tk.onPrimary;
          return tk.textPrimary;
        }),
        side: WidgetStatePropertyAll(BorderSide(color: tk.glassBorder)),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: tk.panel,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.sheet),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: tk.raised,
      contentTextStyle: TextStyle(color: tk.textPrimary),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
  );
}
