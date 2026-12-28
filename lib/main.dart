import 'camera_page.dart' show CameraWarmup;
import 'package:flutter/foundation.dart' show LicenseEntryWithLineBreaks, LicenseRegistry;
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
  CameraWarmup.start();
  LicenseRegistry.addLicense(() async* {
    yield const LicenseEntryWithLineBreaks(
      ['Liberation, Noto, Carlito and Caladea fonts'],
      'These fonts are included in ScanFam. They are licensed under the SIL Open Font License, Version 1.1.\n'
      'The full text is at https://openfontlicense.org',
    );
  });
  debugPrint('[SPLASH] main_entry t=${DateTime.now().millisecondsSinceEpoch}');
  debugPrint('[SPLASH] run_app t=${DateTime.now().millisecondsSinceEpoch}');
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
          builder: (context, child) => ReducedEffectsScope(
            reduced: reducedEffects.value,
            child: MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.15),
              ),
              child: GlassBackground(child: SafeArea(top: false, child: child!)),
            ),
          ),
          home: LockGate(prefs: prefs, child: FirstRunGate(prefs: prefs)),
        ),
      ),
    ),
  );
}

ThemeData buildAppTheme(Brightness b) {
  final dark = b == Brightness.dark;
  final tk = dark ? AppTokens.dark : AppTokens.light;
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
    scaffoldBackgroundColor: Colors.transparent,
    dividerColor: tk.divider,
    actionIconTheme: ActionIconThemeData(
      backButtonIconBuilder: (context) => Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: tk.panel.withValues(alpha: 0.8),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: tk.glassBorder),
        ),
        child: Icon(Icons.arrow_back_ios_new_rounded, size: 18, color: tk.textPrimary),
      ),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      foregroundColor: tk.textPrimary,
      elevation: 0,
      centerTitle: false,
      systemOverlayStyle: dark
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
      titleTextStyle: TextStyle(
        fontSize: 20,
        height: 26 / 20,
        fontWeight: FontWeight.w800,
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
    listTileTheme: ListTileThemeData(
      iconColor: tk.textSupporting,
      textColor: tk.textPrimary,
      titleTextStyle: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: tk.textPrimary),
      subtitleTextStyle: TextStyle(fontSize: 13, color: tk.textSupporting),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    ),
    tabBarTheme: TabBarThemeData(
      labelColor: tk.primary,
      unselectedLabelColor: tk.textSupporting,
      indicatorColor: tk.primary,
      dividerColor: Colors.transparent,
      labelStyle: const TextStyle(fontWeight: FontWeight.w800),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: dark ? const Color(0xF217203F) : const Color(0xF2FFFFFF),
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: tk.glassBorder),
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
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: tk.textPrimary,
        side: BorderSide(color: tk.divider),
        minimumSize: const Size(48, 48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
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
      shape: const StadiumBorder(),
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
      backgroundColor: dark ? const Color(0xF217203F) : const Color(0xF2FFFFFF),
      surfaceTintColor: Colors.transparent,
      elevation: 8,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(28),
        side: BorderSide(color: tk.glassBorder),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: dark ? const Color(0xF2141E3C) : const Color(0xF2FFFFFF),
      contentTextStyle: TextStyle(color: tk.textPrimary),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: tk.glassBorder),
      ),
    ),
  );
}
