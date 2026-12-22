import 'package:material_ui/material_ui.dart';

import '../design/glass_surface.dart';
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

  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    final margin = pageHorizontalMargin(MediaQuery.sizeOf(context).width);

    return Scaffold(
      appBar: AppBar(title: Text(t('settings'))),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          margin,
          AppSpace.s8,
          margin,
          widget.bottomClearance,
        ),
        children: [
          _SectionLabel(t('appearance')),
          GlassSurface(
            padding: const EdgeInsets.all(AppSpace.s16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    _IconSquare(Icons.palette_outlined, tk.primary),
                    const SizedBox(width: AppSpace.s12),
                    Text(t('theme'), style: AppType.toolTitle(context)),
                  ],
                ),
                const SizedBox(height: AppSpace.s12),
                ValueListenableBuilder<ThemeMode>(
                  valueListenable: appTheme,
                  builder: (_, mode, _) => SizedBox(
                    width: double.infinity,
                    child: SegmentedButton<ThemeMode>(
                      showSelectedIcon: false,
                      segments: [
                        ButtonSegment(
                          value: ThemeMode.system,
                          label: Text(t('system')),
                        ),
                        ButtonSegment(
                          value: ThemeMode.light,
                          label: Text(t('light')),
                        ),
                        ButtonSegment(
                          value: ThemeMode.dark,
                          label: Text(t('dark')),
                        ),
                      ],
                      selected: {mode},
                      onSelectionChanged: (v) => setTheme(v.first),
                    ),
                  ),
                ),
                const SizedBox(height: AppSpace.s12),
                Divider(color: tk.divider.withValues(alpha: 0.55)),
                ValueListenableBuilder<bool>(
                  valueListenable: reducedEffects,
                  builder: (_, reduced, _) => SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      t('reducedEffects'),
                      style: AppType.body(context),
                    ),
                    subtitle: Text(
                      t('reducedEffectsSub'),
                      style: AppType.metadata(context),
                    ),
                    value: reduced,
                    onChanged: setReducedEffects,
                  ),
                ),
                if (widget.onEditQuickTools != null) ...[
                  Divider(color: tk.divider.withValues(alpha: 0.55)),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      Icons.dashboard_customize_outlined,
                      color: tk.primary,
                    ),
                    title: Text(
                      t('myFilesShortcuts'),
                      style: AppType.body(context),
                    ),
                    subtitle: Text(
                      t('myFilesShortcutsSub'),
                      style: AppType.metadata(context),
                    ),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: widget.onEditQuickTools,
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: AppSpace.s20),

          _SectionLabel(t('language')),
          GlassSurface(
            child: ListTile(
              leading: _IconSquare(Icons.translate_rounded, tk.ocr),
              title: Text(t('language'), style: AppType.toolTitle(context)),
              subtitle: Text(
                langs[appLang.value] ?? 'English',
                style: AppType.metadata(context),
              ),
              trailing: Icon(
                Icons.chevron_right_rounded,
                color: tk.textSupporting,
              ),
              onTap: () => showDialog<void>(
                context: context,
                builder: (ctx) => Dialog(
                  child: SizedBox(
                    height: 480,
                    child: LanguageList(onPicked: () => Navigator.pop(ctx)),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: AppSpace.s20),

          _SectionLabel(t('scannerLabel')),
          GlassSurface(
            child: ListTile(
              leading: _IconSquare(Icons.document_scanner_outlined, tk.ocr),
              title: Text(
                t('ocrScriptTitle'),
                style: AppType.toolTitle(context),
              ),
              subtitle: Text(
                _ocrScript.label,
                style: AppType.metadata(context),
              ),
              trailing: Icon(
                Icons.chevron_right_rounded,
                color: tk.textSupporting,
              ),
              onTap: () => showGlassSheet<void>(
                context: context,
                showDragHandle: true,
                builder: (ctx) => SafeArea(
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      for (final s in OcrScript.values)
                        ListTile(
                          title: Text(s.label),
                          trailing: _ocrScript == s
                              ? Icon(Icons.check_rounded, color: tk.primary)
                              : null,
                          onTap: () async {
                            await saveOcrScript(s);
                            if (mounted) setState(() => _ocrScript = s);
                            if (ctx.mounted) Navigator.pop(ctx);
                          },
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: AppSpace.s20),

          _SectionLabel(t('pdfDefaultsLabel')),
          GlassSurface(
            child: ListTile(
              leading: _IconSquare(Icons.picture_as_pdf_outlined, tk.primary),
              title: Text(
                t('recommendedQuality'),
                style: AppType.toolTitle(context),
              ),
              subtitle: ValueListenableBuilder<PdfPageSizeMode>(
                valueListenable: defaultPageSize,
                builder: (_, size, _) => ValueListenableBuilder<PdfMarginMode>(
                  valueListenable: defaultMargin,
                  builder: (_, margin, _) => Text(
                    '${size == PdfPageSizeMode.fit ? t('fitPage') : 'A4'} · '
                    '${margin == PdfMarginMode.none ? t('noMargins') : t('standardMargins')}',
                    style: AppType.metadata(context),
                  ),
                ),
              ),
              trailing: Icon(
                Icons.chevron_right_rounded,
                color: tk.textSupporting,
              ),
              onTap: _editPdfDefaults,
            ),
          ),
          const SizedBox(height: AppSpace.s20),

          _SectionLabel(t('storageFoldersLabel')),
          GlassSurface(
            child: ListTile(
              leading: Icon(
                Icons.create_new_folder_outlined,
                color: tk.primary,
              ),
              title: Text(t('newFolder'), style: AppType.toolTitle(context)),
              trailing: Icon(
                Icons.chevron_right_rounded,
                color: tk.textSupporting,
              ),
              onTap: widget.onNewFolder,
            ),
          ),
          const SizedBox(height: AppSpace.s20),

          _SectionLabel(t('privacy')),
          GlassSurface(
            child: ListTile(
              leading: _IconSquare(Icons.lock_outline_rounded, tk.protect),
              title: Text(t('appLock'), style: AppType.toolTitle(context)),
              trailing: const AppLockSwitch(),
            ),
          ),
          const SizedBox(height: AppSpace.s20),

          if (widget.onOpenWriteHand != null ||
              widget.onOpenSolveMath != null) ...[
            _SectionLabel(t('optionalUtilities')),
            GlassSurface(
              child: Column(
                children: [
                  if (widget.onOpenWriteHand != null)
                    ListTile(
                      leading: _IconSquare(Icons.gesture_rounded, tk.ocr),
                      title: Text(
                        t('writeByHandTitle'),
                        style: AppType.toolTitle(context),
                      ),
                      subtitle: Text(
                        t('writeByHandSub'),
                        style: AppType.metadata(context),
                      ),
                      trailing: Icon(
                        Icons.chevron_right_rounded,
                        color: tk.textSupporting,
                      ),
                      onTap: widget.onOpenWriteHand,
                    ),
                  if (widget.onOpenWriteHand != null &&
                      widget.onOpenSolveMath != null)
                    Divider(
                      height: 1,
                      color: tk.divider.withValues(alpha: 0.55),
                    ),
                  if (widget.onOpenSolveMath != null)
                    ListTile(
                      leading: _IconSquare(Icons.calculate_outlined, tk.ocr),
                      title: Text(t('math'), style: AppType.toolTitle(context)),
                      subtitle: Text(
                        t('toolSubMath'),
                        style: AppType.metadata(context),
                      ),
                      trailing: Icon(
                        Icons.chevron_right_rounded,
                        color: tk.textSupporting,
                      ),
                      onTap: widget.onOpenSolveMath,
                    ),
                ],
              ),
            ),
            const SizedBox(height: AppSpace.s20),
          ],

          _SectionLabel(t('helpSection')),
          GlassSurface(
            child: ListTile(
              leading: _IconSquare(Icons.help_outline_rounded, tk.primary),
              title: Text(
                t('showTipsAgain'),
                style: AppType.toolTitle(context),
              ),
              onTap: () async {
                await resetAllToolGuides();
                if (context.mounted) {
                  ScaffoldMessenger.of(context)
                      .showSnackBar(SnackBar(content: Text(t('tipsResetMsg'))));
                }
              },
            ),
          ),
          const SizedBox(height: AppSpace.s20),

          GlassSurface(
            child: ListTile(
              leading: _IconSquare(Icons.slideshow_rounded, tk.primary),
              title: Text(t('showTour'), style: AppType.toolTitle(context)),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (ctx) => WelcomeTour(onDone: () => Navigator.pop(ctx)),
                ),
              ),
            ),
          ),
          const SizedBox(height: AppSpace.s20),

          _SectionLabel(t('aboutLabel')),
          GlassSurface(
            child: ListTile(
              leading: Icon(
                Icons.info_outline_rounded,
                color: tk.textSupporting,
              ),
              title: const Text(appBrandWorkingName),
              subtitle: Text(
                'v1.2.25 · Offline PDF & Scanner',
                style: AppType.metadata(context),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Icon in a soft rounded tile, as on the tool tiles.
class _IconSquare extends StatelessWidget {
  const _IconSquare(this.icon, this.color);

  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(13),
          border: Border.all(color: color.withValues(alpha: 0.3)),
        ),
        child: Icon(icon, size: 22, color: color),
      );
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpace.s8),
    child: Text(text, style: AppType.section(context)),
  );
}
