import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'design/brand_mark.dart';
import 'design/tokens.dart';
import 'l10n.dart';
import 'library_page.dart';
import 'onboarding.dart' show LanguageList, welcomedKey;
import 'tools/tool_icon.dart';
import 'tools/tool_registry.dart';
import 'design/glass_surface.dart' show showGlassSheet;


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
  static const _count = 5;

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
      t('tourScanT'),
      t('tourConvT'),
      t('tourToolsT'),
      t('tourSafeT'),
    ];
    final subs = [
      t('w1s'),
      t('tourScanS'),
      t('tourConvS'),
      t('tourToolsS'),
      t('tourSafeS'),
    ];
    const groups = [
      <String>[],
      ['scan_doc', 'import_photos', 'import_files', 'id_card', 'qr_scan', 'extract_text'],
      ['import_photos', 'pdf_to_images', 'image_to_docx', 'pdf_to_docx', 'docx_to_pdf', 'docx_to_images'],
      ['merge_pdfs', 'split_pdf', 'reorder_pdf', 'compress_pdf', 'add_watermark', 'edit_pdf'],
      ['lock_pdf', 'unlock_pdf', 'mask_details', 'sign_pdf', 'highlight', 'print_pdf'],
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
                      : _FeatureGrid(ids: groups[i]),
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

/// Six tools of one group as soft rounded tiles, each with its own icon and name.
class _FeatureGrid extends StatelessWidget {
  const _FeatureGrid({required this.ids});

  final List<String> ids;

  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    final tints = [tk.primary, tk.edit, tk.protect, tk.ocr];
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: GridView.count(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        crossAxisCount: 3,
        mainAxisSpacing: 14,
        crossAxisSpacing: 14,
        childAspectRatio: 0.86,
        children: [
          for (var n = 0; n < ids.length; n++)
            () {
              final spec = findToolById(ids[n])!;
              final tint = tints[n % tints.length];
              return Column(
                children: [
                  Container(
                    width: 72,
                    height: 72,
                    decoration: BoxDecoration(
                      color: tint.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: tint.withValues(alpha: 0.35)),
                    ),
                    child: Icon(ToolIcon.iconById[spec.id] ?? spec.icon, size: 34, color: tint),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    t(spec.titleKey),
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: tk.textPrimary,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      height: 1.2,
                    ),
                  ),
                ],
              );
            }(),
        ],
      ),
    );
  }
}
