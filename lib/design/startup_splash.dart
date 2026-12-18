import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../l10n.dart';
import '../library_page.dart';
import '../lock.dart';
import '../main.dart' show buildAppTheme;
import '../onboarding.dart' show appTheme, freshLook, langKey, lookKey, themeKey;
import '../store.dart';
import '../ui.dart' show GlassBackground;
import 'brand_mark.dart';
import 'tokens.dart';

/// Root host that renders the branded initialization screen immediately
/// while real storage and preference initialization runs concurrently, then
/// transitions once into [_AppWithPrefs] after at least one painted frame
/// and a brief branded entrance (650 ms total on fast cold starts).
class StartupHost extends StatefulWidget {
  const StartupHost({super.key, this.onBootStep});

  final void Function(String? previousStoppedAt)? onBootStep;

  @override
  State<StartupHost> createState() => _StartupHostState();
}

class _StartupHostState extends State<StartupHost> {
  static const _bootKey = 'boot_step';
  static const _minBrandMs = 650;

  SharedPreferences? _prefs;
  Object? _error;
  StackTrace? _stack;
  final DateTime _bootStart = DateTime.now();

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    setState(() {
      _error = null;
      _stack = null;
    });
    try {
      final prefs = await SharedPreferences.getInstance();
      final prev = prefs.getString(_bootKey);
      widget.onBootStep?.call(prev);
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

      // Ensure at least one Flutter splash frame has been painted and allow
      // a brief branded entrance (~650 ms total from cold launch) unless
      // reduced motion is active or initialization already took longer.
      final reduce = reducedEffects.value ||
          ui.PlatformDispatcher.instance.accessibilityFeatures.disableAnimations;
      if (!reduce) {
        final elapsed = DateTime.now().difference(_bootStart).inMilliseconds;
        final remaining = _minBrandMs - elapsed;
        if (remaining > 0) {
          await Future<void>.delayed(Duration(milliseconds: remaining));
        }
      }

      if (!mounted) return;
      setState(() => _prefs = prefs);
      WidgetsBinding.instance.addPostFrameCallback((_) => prefs.remove(_bootKey));
    } catch (e, s) {
      if (mounted) {
        setState(() {
          _error = e;
          _stack = s;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return MaterialApp(
        debugShowCheckedModeBanner: false,
        home: Scaffold(
          backgroundColor: const Color(0xFF101319),
          appBar: AppBar(
            backgroundColor: const Color(0xFF101319),
            foregroundColor: const Color(0xFFF4F6FC),
            title: const Text('Could not start'),
          ),
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                FilledButton(onPressed: _init, child: const Text('Retry')),
                const SizedBox(height: 16),
                SelectableText(
                  '$_error\n\n$_stack',
                  style: const TextStyle(color: Color(0xFFB4BED1)),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final prefs = _prefs;
    if (prefs == null) {
      return const MaterialApp(
        debugShowCheckedModeBanner: false,
        home: StartupSplashScreen(),
      );
    }

    return _AppWithPrefs(prefs: prefs);
  }
}

class _AppWithPrefs extends StatelessWidget {
  const _AppWithPrefs({required this.prefs});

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
              title: 'Harekrishn AtoZ PDF',
              locale: Locale(lang),
              supportedLocales: [for (final c in langs.keys) Locale(c)],
              localizationsDelegates: GlobalMaterialLocalizations.delegates,
              theme: buildAppTheme(Brightness.light),
              darkTheme: buildAppTheme(Brightness.dark),
              themeMode: mode,
              builder: (context, child) => GlassBackground(child: SafeArea(top: false, child: child!)),
              home: LockGate(prefs: prefs, child: const LibraryPage()),
            ),
          ),
        ),
      );
}

/// Branded initialization screen matching the native `#101319` launch theme
/// and approved reference layout: centered logo, thin blue progress bar,
/// "Harekrishn AtoZ PDF", and "Scan. Edit. Share.".
class StartupSplashScreen extends StatefulWidget {
  const StartupSplashScreen({super.key});

  @override
  State<StartupSplashScreen> createState() => _StartupSplashScreenState();
}

class _StartupSplashScreenState extends State<StartupSplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 380),
  );

  @override
  void initState() {
    super.initState();
    _ctrl.forward();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final size = MediaQuery.sizeOf(context);
    final isShortLandscape = size.height < 480;
    const logo = BrandMark(size: 112);

    final animatedLogo = reduce
        ? logo
        : FadeTransition(
            opacity: CurvedAnimation(parent: _ctrl, curve: Curves.easeOut),
            child: ScaleTransition(
              scale: Tween<double>(begin: 0.94, end: 1.0).animate(
                CurvedAnimation(parent: _ctrl, curve: Curves.easeOutCubic),
              ),
              child: logo,
            ),
          );

    return Scaffold(
      backgroundColor: const Color(0xFF101319),
      body: SizedBox.expand(
        child: Stack(
          children: [
            Positioned.fill(
              child: Align(
                alignment: isShortLandscape
                    ? const Alignment(0, -0.25)
                    : const Alignment(0, -0.06),
                child: animatedLogo,
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: SafeArea(
                top: false,
                left: false,
                right: false,
                minimum: EdgeInsets.only(bottom: isShortLandscape ? 20 : 40),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      SizedBox(
                        width: 164,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(999),
                          child: const LinearProgressIndicator(
                            minHeight: 3.5,
                            backgroundColor: Color(0xFF232938),
                            valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF2D7FF9)),
                          ),
                        ),
                      ),
                      SizedBox(height: isShortLandscape ? 14 : 22),
                      const Text(
                        'Harekrishn AtoZ PDF',
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Color(0xFFF4F6FC),
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.2,
                        ),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Scan. Edit. Share.',
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Color(0xFF98A3B8),
                          fontSize: 13.5,
                          fontWeight: FontWeight.w500,
                          letterSpacing: 0.2,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
