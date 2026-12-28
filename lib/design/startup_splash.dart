import 'dart:async';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../l10n.dart';
import '../main.dart' show HarekrishnApp;
import '../onboarding.dart'
    show appTheme, freshLook, langKey, lookKey, themeKey;
import '../pdf_builder.dart' show loadPdfDefaults;
import '../search_index.dart';
import '../security/safe_vault.dart';
import '../security/temp_cleanup.dart';
import '../store.dart';
import 'printer_splash.dart';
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
  final Completer<void> _splashDone = Completer<void>();

  @override
  void initState() {
    super.initState();
    debugPrint('[SPLASH] host_init t=${DateTime.now().millisecondsSinceEpoch}');
    _init();
  }

  void _onSplashComplete() {
    if (!_splashDone.isCompleted) {
      _splashDone.complete();
    }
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
      final initFuture = Store.init().then((_) {
        debugPrint('[SPLASH] storage_ready t=${DateTime.now().millisecondsSinceEpoch}');
      });
      final isTestEnv =
          WidgetsBinding.instance.runtimeType.toString().contains('Test');
      final reduceMotion =
          ui.PlatformDispatcher.instance.accessibilityFeatures.reduceMotion;
      final savedReduced = prefs.getBool(reducedEffectsKey) ?? false;
      final savedTheme = prefs.getString(themeKey) ?? 'default(light)';
      final savedLang = prefs.getString(langKey) ?? 'system';
      debugPrint(
        '[SPLASH] prefs_ready t=${DateTime.now().millisecondsSinceEpoch} '
        'isTestEnv=$isTestEnv reduceMotion=$reduceMotion '
        'savedReduced=$savedReduced theme=$savedTheme lang=$savedLang '
        'prevBootStep=${prev ?? "none"}',
      );
      // Only automated tests skip waiting. Real cold launches ALWAYS wait for
      // PrinterSplash (full printer animation, or static brand hold when
      // reduced motion / Reduced Effects is enabled).
      final skipWait = isTestEnv;
      if (!skipWait) {
        debugPrint('[SPLASH] waiting_for_splash t=${DateTime.now().millisecondsSinceEpoch}');
      }
      await Future.wait([
        initFuture,
        if (!skipWait)
          _splashDone.future.timeout(
            const Duration(milliseconds: 6500),
            onTimeout: () {
              debugPrint('[SPLASH] safety_timeout t=${DateTime.now().millisecondsSinceEpoch}');
            },
          ),
      ]);

      SearchIndex.start();
      if (!isTestEnv) {
        unawaited(TempCleanup.cleanStaleTempFiles());
        try {
          SafeVault.recoverInterruptedMigration(Store.root);
        } catch (_) {}
      }

      final resolvedLang = prefs.getString(langKey);
      if (resolvedLang != null && langs.containsKey(resolvedLang)) {
        appLang.value = resolvedLang;
      } else {
        final sysCode = ui.PlatformDispatcher.instance.locale.languageCode;
        appLang.value = langs.containsKey(sysCode) ? sysCode : 'en';
      }
      freshLook.value = prefs.getBool(lookKey) ?? true;
      reducedEffects.value = prefs.getBool(reducedEffectsKey) ?? false;
      loadPdfDefaults(prefs);
      appTheme.value =
          ThemeMode.values.asNameMap()[prefs.getString(themeKey)] ??
          ThemeMode.light;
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
          backgroundColor: const Color(0xFF0A1226),
          appBar: AppBar(
            backgroundColor: const Color(0xFF0A1226),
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
      return MaterialApp(
        debugShowCheckedModeBanner: false,
        home: StartupSplashScreen(onComplete: _onSplashComplete),
      );
    }

    debugPrint('[SPLASH] transition_to_home t=${DateTime.now().millisecondsSinceEpoch}');
    return _AppWithPrefs(prefs: prefs);
  }
}

class _AppWithPrefs extends StatelessWidget {
  const _AppWithPrefs({required this.prefs});

  final SharedPreferences prefs;

  @override
  Widget build(BuildContext context) => HarekrishnApp(prefs: prefs);
}

/// Start screen shown while the app opens: the logo page comes out of a printer.
class StartupSplashScreen extends StatelessWidget {
  const StartupSplashScreen({super.key, this.onComplete});

  final VoidCallback? onComplete;

  @override
  Widget build(BuildContext context) => PrinterSplash(onComplete: onComplete);
}
