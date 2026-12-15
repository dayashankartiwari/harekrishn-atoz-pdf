import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'l10n.dart';

const langKey = 'lang';
const welcomedKey = 'welcomed';

const themeKey = 'theme';

/// Dark is the default.
final ValueNotifier<ThemeMode> appTheme = ValueNotifier(ThemeMode.dark);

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

/// A list of languages to choose from. Used at first start and in Settings.
class LanguageList extends StatelessWidget {
  const LanguageList({super.key, this.onPicked});

  final VoidCallback? onPicked;

  @override
  Widget build(BuildContext context) => ListView(children: [
        for (final e in langs.entries)
          ListTile(
            title: Text(e.value),
            trailing: appLang.value == e.key ? Icon(Icons.check_circle, color: Theme.of(context).colorScheme.primary) : null,
            onTap: () async {
              await setLanguage(e.key);
              onPicked?.call();
            },
          ),
      ]);
}

/// First start: pick a language, then four short welcome screens.
class Onboarding extends StatefulWidget {
  const Onboarding({super.key, required this.onDone});

  final VoidCallback onDone;

  @override
  State<Onboarding> createState() => _OnboardingState();
}

class _OnboardingState extends State<Onboarding> {
  bool _langChosen = false;
  final _pc = PageController();
  int _page = 0;

  static const _slides = [
    (Icons.document_scanner_rounded, 'w1t', 'w1s'),
    (Icons.crop_rounded, 'w2t', 'w2s'),
    (Icons.shield_rounded, 'w3t', 'w3s'),
    (Icons.ios_share_rounded, 'w4t', 'w4s'),
  ];

  @override
  void dispose() {
    _pc.dispose();
    super.dispose();
  }

  Future<void> _finish() async {
    (await SharedPreferences.getInstance()).setBool(welcomedKey, true);
    widget.onDone();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    if (!_langChosen) {
      return Scaffold(
        body: SafeArea(
          child: Column(children: [
            const SizedBox(height: 28),
            Icon(Icons.translate_rounded, size: 48, color: cs.primary),
            const SizedBox(height: 12),
            Text(t('chooseLang'), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            Expanded(child: LanguageList(onPicked: () => setState(() {}))),
            Padding(
              padding: const EdgeInsets.all(16),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(
                    onPressed: () => setState(() => _langChosen = true), child: Text(t('cont'))),
              ),
            ),
          ]),
        ),
      );
    }
    final last = _page == _slides.length - 1;
    return Scaffold(
      body: SafeArea(
        child: Column(children: [
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: TextButton(onPressed: _finish, child: Text(t('skip'))),
          ),
          Expanded(
            child: PageView(
              controller: _pc,
              onPageChanged: (i) => setState(() => _page = i),
              children: [
                for (final (icon, title, sub) in _slides)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 32),
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Container(
                        padding: const EdgeInsets.all(36),
                        decoration: BoxDecoration(color: cs.primary.withValues(alpha: 0.15), shape: BoxShape.circle),
                        child: Icon(icon, size: 90, color: cs.primary),
                      ),
                      const SizedBox(height: 36),
                      Text(t(title),
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 12),
                      Text(t(sub), textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, color: Colors.grey)),
                    ]),
                  ),
              ],
            ),
          ),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (var i = 0; i < _slides.length; i++)
              Container(
                width: i == _page ? 22 : 8,
                height: 8,
                margin: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                    color: i == _page ? cs.primary : Colors.grey, borderRadius: BorderRadius.circular(4)),
              ),
          ]),
          Padding(
            padding: const EdgeInsets.all(16),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () => last
                    ? _finish()
                    : _pc.nextPage(duration: const Duration(milliseconds: 250), curve: Curves.easeOut),
                child: Text(last ? t('getStarted') : t('cont')),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}
