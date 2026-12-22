import 'dart:math' as math;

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

class _WelcomeTourState extends State<WelcomeTour> with SingleTickerProviderStateMixin {
  late final AnimationController _bg =
      AnimationController(vsync: this, duration: const Duration(seconds: 9))..repeat();
  final _pages = PageController();
  int _index = 0;
  static const _count = 5;

  @override
  void dispose() {
    _pages.dispose();
    _bg.dispose();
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
      body: Stack(children: [
        Positioned.fill(child: _Blobs(ctl: _bg)),
        SafeArea(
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
                      ? _Hero(ctl: _bg)
                      : _FeatureGrid(ids: groups[i], active: i == _index, scan: i == 1),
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
      ]),
    );
  }
}

/// Two soft colour clouds that drift behind the pages.
class _Blobs extends StatelessWidget {
  const _Blobs({required this.ctl});

  final Animation<double> ctl;

  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: ctl,
        builder: (_, __) {
          final a = ctl.value * 2 * math.pi;
          Widget blob(Color c, Alignment al, double size) => Align(
                alignment: al,
                child: Container(
                  width: size,
                  height: size,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(colors: [c.withValues(alpha: 0.30), c.withValues(alpha: 0)]),
                  ),
                ),
              );
          return Stack(children: [
            blob(tk.primary, Alignment(-0.9 + 0.25 * math.sin(a), -0.8 + 0.2 * math.cos(a)), 380),
            blob(tk.protect, Alignment(0.95 - 0.25 * math.cos(a), 0.55 + 0.25 * math.sin(a)), 420),
          ]);
        },
      ),
    );
  }
}

/// The logo with a pulsing ring and three tool icons floating around it.
class _Hero extends StatelessWidget {
  const _Hero({required this.ctl});

  final Animation<double> ctl;

  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    const floats = [
      (Icons.document_scanner_outlined, -1.0, -0.8, 0.0),
      (Icons.picture_as_pdf_outlined, 1.0, -0.2, 2.1),
      (Icons.lock_outline_rounded, -0.85, 0.85, 4.2),
    ];
    return SizedBox(
      width: 300,
      height: 300,
      child: AnimatedBuilder(
        animation: ctl,
        builder: (_, __) {
          final a = ctl.value * 2 * math.pi;
          final pulse = 0.5 + 0.5 * math.sin(a * 2);
          return Stack(alignment: Alignment.center, children: [
            Container(
              width: 250 + 24 * pulse,
              height: 250 + 24 * pulse,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: tk.primary.withValues(alpha: 0.35 - 0.25 * pulse), width: 2),
              ),
            ),
            const BrandMark(size: 220, framed: true),
            for (final (icon, x, y, ph) in floats)
              Align(
                alignment: Alignment(x * 0.92, y * 0.92 + 0.07 * math.sin(a * 3 + ph)),
                child: Container(
                  width: 54,
                  height: 54,
                  decoration: BoxDecoration(
                    color: tk.panel,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: tk.glassBorder),
                  ),
                  child: Icon(icon, color: tk.primary, size: 26),
                ),
              ),
          ]);
        },
      ),
    );
  }
}

/// Six tools of one group as soft rounded tiles. They pop in one by one each time the page opens,
/// and on the scan page a light bar sweeps over them.
class _FeatureGrid extends StatefulWidget {
  const _FeatureGrid({required this.ids, required this.active, required this.scan});

  final List<String> ids;
  final bool active;
  final bool scan;

  @override
  State<_FeatureGrid> createState() => _FeatureGridState();
}

class _FeatureGridState extends State<_FeatureGrid> with TickerProviderStateMixin {
  late final AnimationController _in =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1100));
  late final AnimationController _sweep =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1800));

  @override
  void initState() {
    super.initState();
    if (widget.active) _play();
  }

  @override
  void didUpdateWidget(_FeatureGrid old) {
    super.didUpdateWidget(old);
    if (widget.active && !old.active) _play();
    if (!widget.active) _sweep.stop();
  }

  void _play() {
    _in.forward(from: 0);
    if (widget.scan) _sweep.repeat();
  }

  @override
  void dispose() {
    _in.dispose();
    _sweep.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    final ids = widget.ids;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Stack(children: [
        GridView.count(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisCount: 3,
          mainAxisSpacing: 14,
          crossAxisSpacing: 14,
          childAspectRatio: 0.86,
          children: [
            for (var n = 0; n < ids.length; n++)
              AnimatedBuilder(
                animation: _in,
                builder: (_, child) {
                  final v = Curves.easeOutBack.transform(
                    Interval(n * 0.1, n * 0.1 + 0.5, curve: Curves.linear).transform(_in.value),
                  );
                  return Opacity(
                    opacity: v.clamp(0.0, 1.0),
                    child: Transform.scale(scale: 0.5 + 0.5 * v, child: child),
                  );
                },
                child: Column(children: [
                  ToolIcon(toolId: ids[n], size: 72),
                  const SizedBox(height: 8),
                  Text(
                    t(findToolById(ids[n])!.titleKey),
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: tk.textPrimary, fontSize: 12.5, fontWeight: FontWeight.w600, height: 1.2),
                  ),
                ]),
              ),
          ],
        ),
        if (widget.scan)
          Positioned.fill(
            child: IgnorePointer(
              child: AnimatedBuilder(
                animation: _sweep,
                builder: (_, __) => Align(
                  alignment: Alignment(0, -1 + 2 * _sweep.value),
                  child: Container(
                    height: 3,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(2),
                      gradient: LinearGradient(colors: [
                        tk.primary.withValues(alpha: 0),
                        tk.primary,
                        tk.primary.withValues(alpha: 0),
                      ]),
                      boxShadow: [BoxShadow(color: tk.primary.withValues(alpha: 0.6), blurRadius: 12)],
                    ),
                  ),
                ),
              ),
            ),
          ),
      ]),
    );
  }
}
