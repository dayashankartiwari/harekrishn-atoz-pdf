import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'design/brand_mark.dart';
import 'design/tokens.dart';
import 'l10n.dart';
import 'library_page.dart';
import 'onboarding.dart' show LanguageList, welcomedKey;
import 'design/glass_surface.dart' show showGlassSheet;

const _green = Color(0xFF22C55E);

/// Shows the welcome tour on the first start, then the app.
class FirstRunGate extends StatefulWidget {
  const FirstRunGate({super.key, required this.prefs, this.initialAction});

  final SharedPreferences prefs;
  final String? initialAction;

  @override
  State<FirstRunGate> createState() => _FirstRunGateState();
}

class _FirstRunGateState extends State<FirstRunGate> {
  late bool _tour = widget.prefs.getBool(welcomedKey) != true;

  @override
  Widget build(BuildContext context) {
    if (!_tour) return LibraryPage(initialAction: widget.initialAction);
    return WelcomeTour(
      onDone: () async {
        await widget.prefs.setBool(welcomedKey, true);
        if (mounted) setState(() => _tour = false);
      },
    );
  }
}

/// Four slides, each with a small animated demo: welcome, scan, edit, export.
class WelcomeTour extends StatefulWidget {
  const WelcomeTour({super.key, required this.onDone});

  final VoidCallback onDone;

  @override
  State<WelcomeTour> createState() => _WelcomeTourState();
}

class _WelcomeTourState extends State<WelcomeTour> {
  final _pages = PageController();
  int _index = 0;
  static const _count = 4;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _next() {
    if (_index == _count - 1) {
      widget.onDone();
    } else {
      _pages.nextPage(
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOut,
      );
    }
  }

  void _pickLanguage() {
    showGlassSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) =>
          SafeArea(child: LanguageList(onPicked: () => Navigator.pop(ctx))),
    );
  }

  @override
  Widget build(BuildContext context) {
    final titles = [
      t('welcomeHeadline'),
      t('tour2Title'),
      t('tour3Title'),
      t('tour4Title'),
    ];
    final subs = [t('w1s'), t('tour2Sub'), t('tour3Sub'), t('tour4Sub')];
    const icons = [
      Icons.document_scanner_outlined,
      Icons.auto_fix_high_outlined,
      Icons.draw_outlined,
      Icons.ios_share_outlined,
    ];
    final chips = [
      <String>[],
      ['Auto crop', 'Straighten', 'Clean up'],
      ['Type', 'Sign', 'Highlight'],
      ['PDF', 'JPG', 'TXT'],
    ];
    final tk = AppTokens.of(context);
    return Scaffold(
      backgroundColor: tk.canvas,
      body: SafeArea(
        child: Column(
          children: [
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
                child: TextButton.icon(
                  onPressed: _pickLanguage,
                  icon: Icon(
                    Icons.translate_rounded,
                    size: 18,
                    color: tk.textSupporting,
                  ),
                  label: Text(
                    langs[appLang.value] ?? 'English',
                    style: TextStyle(color: tk.textSupporting),
                  ),
                ),
              ),
            ),
            Expanded(
              child: PageView.builder(
                controller: _pages,
                itemCount: _count,
                onPageChanged: (i) => setState(() => _index = i),
                itemBuilder: (_, i) => Center(
                  child: i == 0
                      ? const BrandMark(size: 260, framed: true)
                      : Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 190,
                              height: 190,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(48),
                                border: Border.all(
                                  color: tk.textPrimary,
                                  width: 3,
                                ),
                              ),
                              child: Icon(
                                icons[i],
                                size: 96,
                                color: tk.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 26),
                            Wrap(
                              spacing: 8,
                              children: [
                                for (final c in chips[i])
                                  Chip(
                                    label: Text(
                                      c,
                                      style: TextStyle(
                                        color: tk.textPrimary,
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    backgroundColor: tk.panel,
                                    side: BorderSide(color: tk.divider),
                                    avatar: const Icon(
                                      Icons.check_rounded,
                                      size: 16,
                                      color: _green,
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    titles[_index],
                    style: TextStyle(
                      color: tk.textPrimary,
                      fontSize: 28,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.5,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    subs[_index],
                    style: TextStyle(
                      color: tk.textSupporting,
                      fontSize: 15,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 24),
                  Row(
                    children: [
                      for (var i = 0; i < _count; i++)
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          margin: const EdgeInsets.only(right: 6),
                          width: i == _index ? 26 : 8,
                          height: 8,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(4),
                            color: i == _index ? tk.primary : tk.divider,
                          ),
                        ),
                      const Spacer(),
                      FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: tk.primary,
                          foregroundColor: tk.onPrimary,
                          minimumSize: const Size(140, 52),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        onPressed: _next,
                        child: Text(
                          _index == _count - 1
                              ? t('tourStart')
                              : t('tourContinue'),
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
