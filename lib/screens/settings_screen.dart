import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';

import '../design/glass_surface.dart';
import '../design/n_widgets.dart';
import '../design/tokens.dart';
import '../l10n.dart';
import '../lock.dart';
import '../ocr.dart';
import '../onboarding.dart';
import '../pdf_builder.dart';
import '../tools/tool_guide.dart';
import '../welcome_tour.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    required this.onNewFolder,
    required this.bottomClearance,
    this.onEditQuickTools,
    this.onOpenWriteHand,
    this.onOpenSolveMath,
  });

  final VoidCallback onNewFolder;
  final double bottomClearance;
  final VoidCallback? onEditQuickTools;
  final VoidCallback? onOpenWriteHand;
  final VoidCallback? onOpenSolveMath;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  OcrScript _ocrScript = OcrScript.latin;

  void _editPdfDefaults() {
    showGlassSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpace.s16,
            0,
            AppSpace.s16,
            AppSpace.s16,
          ),
          child: ValueListenableBuilder<PdfPageSizeMode>(
            valueListenable: defaultPageSize,
            builder: (_, size, _) => ValueListenableBuilder<PdfMarginMode>(
              valueListenable: defaultMargin,
              builder: (_, margin, _) => Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(t('pdfDefaultsLabel'), style: AppType.section(ctx)),
                  const SizedBox(height: AppSpace.s12),
                  SizedBox(
                    width: double.infinity,
                    child: SegmentedButton<PdfPageSizeMode>(
                      segments: [
                        ButtonSegment(
                          value: PdfPageSizeMode.fit,
                          label: Text(t('fitPage')),
                        ),
                        const ButtonSegment(
                          value: PdfPageSizeMode.a4,
                          label: Text('A4'),
                        ),
                      ],
                      selected: {size},
                      onSelectionChanged: (v) => savePdfDefaults(v.first, margin),
                    ),
                  ),
                  const SizedBox(height: AppSpace.s12),
                  SizedBox(
                    width: double.infinity,
                    child: SegmentedButton<PdfMarginMode>(
                      segments: [
                        ButtonSegment(
                          value: PdfMarginMode.none,
                          label: Text(t('noMargins')),
                        ),
                        ButtonSegment(
                          value: PdfMarginMode.standard,
                          label: Text(t('standardMargins')),
                        ),
                      ],
                      selected: {margin},
                      onSelectionChanged: (v) => savePdfDefaults(size, v.first),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    loadOcrScript().then((s) {
      if (mounted) setState(() => _ocrScript = s);
    });
  }

  void _pickLanguage() => showDialog<void>(
        context: context,
        builder: (ctx) => Dialog(
          child: SizedBox(
            height: 480,
            child: LanguageList(onPicked: () => Navigator.pop(ctx)),
          ),
        ),
      );

  void _pickOcrScript() {
    final tk = AppTokens.of(context);
    showGlassSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final s in OcrScript.values)
              ListTile(
                title: Text(s.label),
                trailing: _ocrScript == s ? Icon(Icons.check_rounded, color: tk.primary) : null,
                onTap: () async {
                  await saveOcrScript(s);
                  if (mounted) setState(() => _ocrScript = s);
                  if (ctx.mounted) Navigator.pop(ctx);
                },
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final margin = pageHorizontalMargin(MediaQuery.sizeOf(context).width);
    final tk = AppTokens.of(context);

    Widget pdfRow() => ValueListenableBuilder<PdfPageSizeMode>(
          valueListenable: defaultPageSize,
          builder: (_, size, _) => ValueListenableBuilder<PdfMarginMode>(
            valueListenable: defaultMargin,
            builder: (_, m, _) => _Row(
              sf: 'd2pdf',
              hue: NHue.blue,
              title: t('recommendedQuality'),
              subtitle: '${size == PdfPageSizeMode.fit ? t('fitPage') : 'A4'} · '
                  '${m == PdfMarginMode.none ? t('noMargins') : t('standardMargins')}',
              onTap: _editPdfDefaults,
            ),
          ),
        );

    return SafeArea(
      bottom: false,
      child: ListView(
        // Embedded in the tab bar: leave room for the floating bar and the raised centre button so the
        // version line at the end is never covered.
        padding: EdgeInsets.fromLTRB(
          margin,
          AppSpace.s8,
          margin,
          math.max(widget.bottomClearance, floatingDockClearance(context) + 44),
        ),
        children: [
          NHeader(label: appBrandWorkingName, title: t('settings')),
          const SizedBox(height: 16),
          _Card(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 6),
              child: Row(children: [
                const NIconTile(sf: 'sun', hue: NHue.blue, size: 38),
                const SizedBox(width: 14),
                Text(t('theme'), style: _rowTitle(tk)),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 6, 14, 14),
              child: ValueListenableBuilder<ThemeMode>(
                valueListenable: appTheme,
                builder: (_, mode, _) => Row(children: [
                  for (final (m, label) in [
                    (ThemeMode.light, t('light')),
                    (ThemeMode.dark, t('dark')),
                    (ThemeMode.system, t('system')),
                  ])
                    Expanded(
                      child: Padding(
                        padding: EdgeInsets.only(right: m == ThemeMode.system ? 0 : 6),
                        child: _Segment(label: label, selected: mode == m, onTap: () => setTheme(m)),
                      ),
                    ),
                ]),
              ),
            ),
            const _Divider(),
            ValueListenableBuilder<bool>(
              valueListenable: reducedEffects,
              builder: (_, reduced, _) => _Row(
                sf: 'tune',
                hue: NHue.orange,
                title: t('reducedEffects'),
                subtitle: t('reducedEffectsSub'),
                trailing: Switch(value: reduced, onChanged: setReducedEffects),
              ),
            ),
            if (widget.onEditQuickTools != null) ...[
              const _Divider(),
              _Row(
                sf: 'grid',
                hue: NHue.blue,
                title: t('myFilesShortcuts'),
                subtitle: t('myFilesShortcutsSub'),
                onTap: widget.onEditQuickTools,
              ),
            ],
          ]),
          const SizedBox(height: 16),
          _Card(children: [
            _Row(
              sf: 'globe',
              hue: NHue.pink,
              title: t('language'),
              trailing: _Value(langs[appLang.value] ?? 'English'),
              onTap: _pickLanguage,
            ),
            const _Divider(),
            _Row(
              sf: 'scan',
              hue: NHue.green,
              title: t('ocrScriptTitle'),
              subtitle: _ocrScript.label,
              onTap: _pickOcrScript,
            ),
            const _Divider(),
            pdfRow(),
            const _Divider(),
            _Row(
              sf: 'folderplus',
              hue: NHue.yellow,
              title: t('newFolder'),
              onTap: widget.onNewFolder,
            ),
          ]),
          const SizedBox(height: 16),
          _Card(children: [
            _Row(
              sf: 'lock',
              hue: NHue.violet,
              title: t('appLock'),
              trailing: const AppLockSwitch(),
              chevron: false,
            ),
            if (widget.onOpenWriteHand != null) ...[
              const _Divider(),
              _Row(
                sf: 'sign',
                hue: NHue.orange,
                title: t('writeByHandTitle'),
                subtitle: t('writeByHandSub'),
                onTap: widget.onOpenWriteHand,
              ),
            ],
            if (widget.onOpenSolveMath != null) ...[
              const _Divider(),
              _Row(
                sf: 'math',
                hue: NHue.green,
                title: t('math'),
                subtitle: t('toolSubMath'),
                onTap: widget.onOpenSolveMath,
              ),
            ],
          ]),
          const SizedBox(height: 16),
          _Card(children: [
            _Row(
              sf: 'help',
              hue: NHue.yellow,
              title: t('showTipsAgain'),
              onTap: () async {
                await resetAllToolGuides();
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t('tipsResetMsg'))));
                }
              },
            ),
            const _Divider(),
            _Row(
              sf: 'play',
              hue: NHue.violet,
              title: t('showTour'),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (ctx) => WelcomeTour(onDone: () => Navigator.pop(ctx))),
              ),
            ),
            const _Divider(),
            _Row(
              sf: 'info',
              hue: NHue.yellow,
              title: t('aboutLabel'),
              trailing: const _Value('v1.2.48'),
              chevron: false,
            ),
            const _Divider(),
            _Row(
              sf: 'doc',
              hue: NHue.blue,
              title: t('openSourceLicences'),
              onTap: () => showLicensePage(
                context: context,
                applicationName: 'ScanFam',
                applicationVersion: '1.2.48',
                applicationLegalese: '© 2026 HK Tech (Harekrishn Tech)',
              ),
            ),
          ]),
          const SizedBox(height: 18),
          Center(
            child: Text(
              'v1.2.48 · Offline PDF & Scanner\n© 2026 HK Tech (Harekrishn Tech)',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: tk.textSupporting),
            ),
          ),
        ],
      ),
    );
  }
}

TextStyle _rowTitle(AppTokens tk) =>
    TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: tk.textPrimary);

/// A glass card holding rows, 26 px corners.
class _Card extends StatelessWidget {
  const _Card({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => NGlass(
        radius: 26,
        child: Column(mainAxisSize: MainAxisSize.min, children: children),
      );
}

class _Divider extends StatelessWidget {
  const _Divider();

  @override
  Widget build(BuildContext context) => Container(
        height: 1,
        margin: const EdgeInsets.symmetric(horizontal: 14),
        color: const Color(0x2E788CBE),
      );
}

class _Value extends StatelessWidget {
  const _Value(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Flexible(
        child: Text(
          text,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 13.5, color: AppTokens.of(context).textSupporting),
        ),
      );
}

/// One setting: pastel icon tile, bold title, optional value or switch, chevron.
class _Row extends StatelessWidget {
  const _Row({
    this.sf,
    required this.hue,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
    this.chevron = true,
  });

  final String? sf;
  final NHue hue;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool chevron;

  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(26),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 60),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Row(children: [
            NIconTile(sf: sf, hue: hue, size: 38),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(title, style: _rowTitle(tk)),
                  if (subtitle != null)
                    Text(subtitle!, style: TextStyle(fontSize: 12.5, color: tk.textSupporting, height: 1.25)),
                ],
              ),
            ),
            if (trailing != null) ...[const SizedBox(width: 8), trailing!],
            if (chevron && onTap != null) ...[
              const SizedBox(width: 4),
              Icon(Icons.chevron_right_rounded, size: 20, color: tk.textSupporting),
            ],
          ]),
        ),
      ),
    );
  }
}

/// One choice of the Light / Dark / System control.
class _Segment extends StatelessWidget {
  const _Segment({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final bg = dark ? const Color(0xFFEAF0FF) : const Color(0xFF1B2A4E);
    final fg = dark ? const Color(0xFF0A1226) : Colors.white;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        height: 40,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? bg : Colors.transparent,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w800,
            color: selected ? fg : tk.textSupporting,
          ),
        ),
      ),
    );
  }
}
