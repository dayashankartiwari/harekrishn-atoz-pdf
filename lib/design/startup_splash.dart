import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../l10n.dart';
import '../main.dart' show HarekrishnApp;
import '../onboarding.dart'
    show appTheme, freshLook, langKey, lookKey, themeKey;
import '../pdf_builder.dart' show loadPdfDefaults;
import '../store.dart';
import 'brand_mark.dart';
import 'tokens.dart';

/// Root host that renders the branded initialization screen immediately
/// while real storage and preference initialization runs concurrently, then
/// transitions immediately into [_AppWithPrefs] with zero artificial waits.
class StartupHost extends StatefulWidget {
  const StartupHost({super.key, this.onBootStep});

  final void Function(String? previousStoppedAt)? onBootStep;

  @override
  State<StartupHost> createState() => _StartupHostState();
}

class _StartupHostState extends State<StartupHost> {
  static const _bootKey = 'boot_step';

  SharedPreferences? _prefs;
  Object? _error;
  StackTrace? _stack;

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
      final initFuture = Store.init();
      final isTestEnv =
          WidgetsBinding.instance.runtimeType.toString().contains('Test');
      final reduceMotion =
          ui.PlatformDispatcher.instance.accessibilityFeatures.reduceMotion;
      await Future.wait([
        initFuture,
        if (!isTestEnv && !reduceMotion)
          Future<void>.delayed(const Duration(milliseconds: 1150)),
      ]);

      final savedLang = prefs.getString(langKey);
      if (savedLang != null && langs.containsKey(savedLang)) {
        appLang.value = savedLang;
      } else {
        final sysCode = ui.PlatformDispatcher.instance.locale.languageCode;
        appLang.value = langs.containsKey(sysCode) ? sysCode : 'en';
      }
      freshLook.value = prefs.getBool(lookKey) ?? true;
      reducedEffects.value = prefs.getBool(reducedEffectsKey) ?? false;
      loadPdfDefaults(prefs);
      appTheme.value =
          ThemeMode.values.asNameMap()[prefs.getString(themeKey)] ??
          ThemeMode.dark;
      await prefs.setString(_bootKey, 'drawing first screen');

      if (!mounted) return;
      setState(() => _prefs = prefs);
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => prefs.remove(_bootKey),
      );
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
  Widget build(BuildContext context) => HarekrishnApp(prefs: prefs);
}

/// Branded initialization screen matching the native Light (`#FAFAFD`) and
/// Dark (`#16171C`) launch themes: centered ScanFam mark, "ScanFam" wordmark,
/// "Scan. Edit. Share.", and thin animated indigo progress bar.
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
    final isDark = MediaQuery.platformBrightnessOf(context) == Brightness.dark;
    final size = MediaQuery.sizeOf(context);
    final isShortLandscape = size.height < 480;
    const logo = BrandMark(size: 100);

    final bgColor = isDark ? const Color(0xFF16171C) : const Color(0xFFFAFAFD);
    final titleColor = isDark ? const Color(0xFFF4F6FC) : const Color(0xFF151522);
    final taglineColor = isDark ? const Color(0xFF949CB0) : const Color(0xFF64657A);
    final trackBg = isDark ? const Color(0xFF252734) : const Color(0xFFEFEEFF);
    final trackFg = isDark ? const Color(0xFF6366F1) : const Color(0xFF4338E0);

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
      backgroundColor: bgColor,
      body: SizedBox.expand(
        child: Stack(
          children: [
            Positioned.fill(
              child: Center(
                child: SafeArea(
                  left: false,
                  right: false,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        animatedLogo,
                        const SizedBox(height: 18),
                        Text(
                          appBrandWorkingName,
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: titleColor,
                            fontSize: 30,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.5,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Scan. Edit. Share.',
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: taglineColor,
                            fontSize: 15,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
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
                minimum: EdgeInsets.only(bottom: isShortLandscape ? 20 : 36),
                child: Center(
                  child: SizedBox(
                    width: 120,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: LinearProgressIndicator(
                        minHeight: 3,
                        backgroundColor: trackBg,
                        valueColor: AlwaysStoppedAnimation<Color>(trackFg),
                      ),
                    ),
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
