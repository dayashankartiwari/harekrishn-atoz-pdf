import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'design/brand_mark.dart';
import 'design/n_widgets.dart';
import 'design/sf_icons.dart';
import 'design/tokens.dart';
import 'l10n.dart';
import 'design/glass_surface.dart' show showGlassSheet;
import 'design/platform_icons.dart';

const langKey = 'lang';
const welcomedKey = 'welcomed';
const themeKey = 'theme_n';

/// Light is the default.
final ValueNotifier<ThemeMode> appTheme = ValueNotifier(ThemeMode.light);

Future<void> setTheme(ThemeMode m) async {
  appTheme.value = m;
  (await SharedPreferences.getInstance()).setString(themeKey, m.name);
}

const lookKey = 'fresh_look';

/// New scans start with the Clean (fresh paper) filter when true. Chosen in Settings.
final ValueNotifier<bool> freshLook = ValueNotifier(true);

Future<void> setFreshLook(bool v) async {
  freshLook.value = v;
  (await SharedPreferences.getInstance()).setBool(lookKey, v);
}

Future<void> setLanguage(String code) async {
  appLang.value = code;
  (await SharedPreferences.getInstance()).setString(langKey, code);
}

/// A list of languages to choose from. Used in Settings and first-run selector.
class LanguageList extends StatelessWidget {
  const LanguageList({super.key, this.onPicked});

  final VoidCallback? onPicked;

  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      children: [
        for (final e in langs.entries)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: NGlass(
              radius: 20,
              height: 54,
              padding: const EdgeInsets.symmetric(horizontal: 18),
              fill: appLang.value == e.key ? tk.primary.withValues(alpha: 0.14) : null,
              onTap: () async {
                await setLanguage(e.key);
                onPicked?.call();
              },
              child: Row(children: [
                Expanded(child: Text(e.value, style: AppType.body(context))),
                if (appLang.value == e.key) SfIcon('check', size: 22, color: tk.primary),
              ]),
            ),
          ),
      ],
    );
  }
}

/// Concise first-use panel: pick a language and start scanning, importing, or exploring tools.
class Onboarding extends StatelessWidget {
  const Onboarding({super.key, required this.onDone, this.onStartAction});

  final VoidCallback onDone;
  final void Function(String action)? onStartAction;

  Future<void> _complete([String? action]) async {
    (await SharedPreferences.getInstance()).setBool(welcomedKey, true);
    onDone();
    if (action != null) onStartAction?.call(action);
  }

  void _pickLanguage(BuildContext context) {
    showGlassSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpace.s20, vertical: AppSpace.s8),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: Text(t('chooseLang'), style: AppType.section(context)),
              ),
            ),
            Flexible(
              child: LanguageList(onPicked: () => Navigator.pop(ctx)),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(AppSpace.s24),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: OutlinedButton.icon(
                      onPressed: () => _pickLanguage(context),
                      icon: SfIcon('globe', size: 18, color: AppTokens.of(context).primary),
                      label: Text(langs[appLang.value] ?? 'English'),
                    ),
                  ),
                  const SizedBox(height: AppSpace.s32),
                  const Center(child: BrandMark(size: 88)),
                  const SizedBox(height: AppSpace.s24),
                  Text(
                    t('scanFirstPageTitle'),
                    textAlign: TextAlign.center,
                    style: AppType.pageTitle(context),
                  ),
                  const SizedBox(height: AppSpace.s12),
                  Text(
                    t('w1s'),
                    textAlign: TextAlign.center,
                    style: AppType.body(context).copyWith(color: tk.textSupporting),
                  ),
                  const SizedBox(height: AppSpace.s32),
                  NCtaCard(
                    title: t('scanDocCta'),
                    subtitle: t('w1s'),
                    icon: Icons.document_scanner_rounded,
                    onTap: () => _complete('scan'),
                  ),
                  const SizedBox(height: AppSpace.s12),
                  OutlinedButton.icon(
                    onPressed: () => _complete('import'),
                    icon: Icon(filesIcon),
                    label: Text(t('importFileCta')),
                  ),
                  const SizedBox(height: AppSpace.s8),
                  TextButton(
                    onPressed: () => _complete('tools'),
                    child: Text(t('exploreToolsCta')),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
