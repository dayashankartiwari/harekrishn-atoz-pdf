import 'package:material_ui/material_ui.dart';

import '../design/document_row.dart' show formatPagesCount;
import '../design/tokens.dart';
import '../l10n.dart';
import '../pdf_builder.dart';
import '../design/glass_surface.dart' show showGlassSheet;

enum PdfQualityMode { original, recommended, small, custom }

class SavePdfOptions {
  const SavePdfOptions({
    required this.name,
    required this.pageSize,
    required this.marginMode,
    required this.quality,
    required this.customMaxBytes,
    required this.password,
    required this.runOcr,
  });

  final String name;
  final PdfPageSizeMode pageSize;
  final PdfMarginMode marginMode;
  final PdfQualityMode quality;
  final int? customMaxBytes;
  final String password;
  final bool runOcr;
}

/// Compact Revision 05 Save PDF bottom sheet.
/// Defaults to Recommended quality (balanced readability & size) for new exports,
/// keeps Original, Small, and Custom (100/200/500 KB, 1/2/5 MB or typed) selectable,
/// keeps the keyboard closed until tapped, and keeps PDF options collapsed by default.
Future<SavePdfOptions?> showSavePdfSheet(
  BuildContext context, {
  required String initialName,
  required int pageCount,
  String? folderLabel,
  bool defaultOcr = false,
  PdfQualityMode defaultQuality = PdfQualityMode.recommended,
}) async {
  final cleanInitial = initialName.replaceFirst(RegExp(r'\.pdf$', caseSensitive: false), '');
  final nameCtrl = TextEditingController(text: cleanInitial);
  final pwCtrl = TextEditingController();
  final customCtrl = TextEditingController(text: '500');
  var customIsMb = false;
  var pageSize = PdfPageSizeMode.fit;
  var marginMode = PdfMarginMode.none;
  var quality = defaultQuality;
  var protect = false;
  var runOcr = defaultOcr;
  var expanded = false;

  final result = await showGlassSheet<SavePdfOptions>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: AppTokens.of(context).panel,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.sheet)),
    ),
    builder: (ctx) {
      final tk = AppTokens.of(ctx);
      return StatefulBuilder(
        builder: (ctx, set) {
          void dismissKeyboard() => FocusManager.instance.primaryFocus?.unfocus();
          final qualityLabel = switch (quality) {
            PdfQualityMode.original => t('originalQuality'),
            PdfQualityMode.recommended => t('recommendedQuality'),
            PdfQualityMode.small => t('smallQuality'),
            PdfQualityMode.custom => '${customCtrl.text.trim()} ${customIsMb ? 'MB' : 'KB'}',
          };
          final sizeLabel = pageSize == PdfPageSizeMode.fit ? t('fitPage') : 'A4';
          final summary = '$qualityLabel · $sizeLabel';
          final targetFolder = (folderLabel == null || folderLabel.isEmpty)
              ? t('myFiles')
              : folderLabel;

          return GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTap: dismissKeyboard,
            child: SafeArea(
              child: Padding(
                padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Flexible(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(AppSpace.s20, 0, AppSpace.s20, AppSpace.s12),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Expanded(child: Text(t('savePdf'), style: AppType.section(ctx))),
                                IconButton(
                                  tooltip: t('close'),
                                  icon: const Icon(Icons.close_rounded),
                                  onPressed: () {
                                    dismissKeyboard();
                                    Navigator.pop(ctx);
                                  },
                                ),
                              ],
                            ),
                            const SizedBox(height: AppSpace.s8),
                  TextField(
                    controller: nameCtrl,
                    autofocus: false,
                    textInputAction: TextInputAction.done,
                    style: AppType.body(ctx),
                    decoration: InputDecoration(
                      labelText: t('name'),
                      suffixText: '.pdf',
                      suffixStyle: AppType.metadata(ctx),
                    ),
                  ),
                  const SizedBox(height: AppSpace.s8),
                  Text(
                    '${formatPagesCount(pageCount)} · $targetFolder',
                    style: AppType.metadata(ctx),
                  ),
                  const SizedBox(height: AppSpace.s8),
                  Theme(
                    data: Theme.of(ctx).copyWith(dividerColor: Colors.transparent),
                    child: ExpansionTile(
                      tilePadding: EdgeInsets.zero,
                      childrenPadding: const EdgeInsets.only(bottom: AppSpace.s8),
                      initiallyExpanded: expanded,
                      onExpansionChanged: (v) {
                        dismissKeyboard();
                        set(() => expanded = v);
                      },
                      title: Text(t('pdfOptions'), style: AppType.body(ctx)),
                      subtitle: Text(summary, style: AppType.metadata(ctx)),
                      children: [
                        Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: Text(t('qualityLabel'), style: AppType.metadata(ctx)),
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            for (final q in [
                              (PdfQualityMode.original, t('originalQuality')),
                              (PdfQualityMode.recommended, t('recommendedQuality')),
                              (PdfQualityMode.small, t('smallQuality')),
                              (PdfQualityMode.custom, t('customSize')),
                            ])
                              ChoiceChip(
                                label: Text(q.$2),
                                selected: quality == q.$1,
                                onSelected: (_) {
                                  dismissKeyboard();
                                  set(() => quality = q.$1);
                                },
                              ),
                          ],
                        ),
                        if (quality == PdfQualityMode.custom) ...[
                          const SizedBox(height: AppSpace.s8),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              for (final p in [
                                (100, false, '100 KB'),
                                (200, false, '200 KB'),
                                (500, false, '500 KB'),
                                (1, true, '1 MB'),
                                (2, true, '2 MB'),
                                (5, true, '5 MB'),
                              ])
                                ActionChip(
                                  label: Text(p.$3),
                                  onPressed: () {
                                    dismissKeyboard();
                                    set(() {
                                      customCtrl.text = '${p.$1}';
                                      customIsMb = p.$2;
                                    });
                                  },
                                ),
                            ],
                          ),
                          const SizedBox(height: AppSpace.s8),
                          Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: customCtrl,
                                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                  decoration: InputDecoration(
                                    labelText: '${t('customSize')} (${customIsMb ? 'MB' : 'KB'})',
                                  ),
                                ),
                              ),
                              const SizedBox(width: AppSpace.s8),
                              SegmentedButton<bool>(
                                showSelectedIcon: false,
                                segments: const [
                                  ButtonSegment(value: false, label: Text('KB')),
                                  ButtonSegment(value: true, label: Text('MB')),
                                ],
                                selected: {customIsMb},
                                onSelectionChanged: (v) {
                                  dismissKeyboard();
                                  set(() => customIsMb = v.first);
                                },
                              ),
                            ],
                          ),
                        ],
                        const SizedBox(height: AppSpace.s12),
                        Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: Text(t('pageSize'), style: AppType.metadata(ctx)),
                        ),
                        const SizedBox(height: 6),
                        SizedBox(
                          width: double.infinity,
                          child: SegmentedButton<PdfPageSizeMode>(
                            showSelectedIcon: false,
                            segments: [
                              ButtonSegment(value: PdfPageSizeMode.fit, label: Text(t('fitPage'))),
                              const ButtonSegment(value: PdfPageSizeMode.a4, label: Text('A4')),
                            ],
                            selected: {pageSize},
                            onSelectionChanged: (v) {
                              dismissKeyboard();
                              set(() => pageSize = v.first);
                            },
                          ),
                        ),
                        const SizedBox(height: AppSpace.s12),
                        Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: Text(t('margins'), style: AppType.metadata(ctx)),
                        ),
                        const SizedBox(height: 6),
                        SizedBox(
                          width: double.infinity,
                          child: SegmentedButton<PdfMarginMode>(
                            showSelectedIcon: false,
                            segments: [
                              ButtonSegment(value: PdfMarginMode.none, label: Text(t('noMargins'))),
                              ButtonSegment(
                                value: PdfMarginMode.standard,
                                label: Text(t('standardMargins')),
                              ),
                            ],
                            selected: {marginMode},
                            onSelectionChanged: (v) {
                              dismissKeyboard();
                              set(() => marginMode = v.first);
                            },
                          ),
                        ),
                        const SizedBox(height: AppSpace.s8),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          secondary: Icon(Icons.lock_outline_rounded, color: tk.protect),
                          title: Text(t('protectWithPassword'), style: AppType.body(ctx)),
                          value: protect,
                          onChanged: (v) {
                            dismissKeyboard();
                            set(() {
                              protect = v;
                              if (!v) pwCtrl.clear();
                            });
                          },
                        ),
                        if (protect) ...[
                          const SizedBox(height: AppSpace.s4),
                          TextField(
                            controller: pwCtrl,
                            obscureText: true,
                            decoration: InputDecoration(labelText: t('password')),
                          ),
                        ],
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          secondary: Icon(Icons.text_snippet_outlined, color: tk.ocr),
                          title: Text(t('makeSearchableTitle'), style: AppType.body(ctx)),
                          subtitle: Text(t('makeSearchableSub'), style: AppType.metadata(ctx)),
                          value: runOcr,
                          onChanged: (v) {
                            dismissKeyboard();
                            set(() => runOcr = v);
                          },
                        ),
                      ],
                    ),
                  ),
                          ],
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(AppSpace.s20, AppSpace.s8, AppSpace.s20, AppSpace.s16),
                      child: FilledButton(
                        onPressed: () {
                          dismissKeyboard();
                          final trimmed = nameCtrl.text
                              .trim()
                              .replaceFirst(RegExp(r'\.pdf$', caseSensitive: false), '');
                          final finalName = trimmed.isEmpty ? cleanInitial : trimmed;
                          final parsedCustom = double.tryParse(customCtrl.text.trim()) ?? 500;
                          final customBytes = quality == PdfQualityMode.custom
                              ? (parsedCustom * (customIsMb ? 1000 * 1000 : 1000)).round()
                              : null;
                          Navigator.pop(
                            ctx,
                            SavePdfOptions(
                              name: finalName,
                              pageSize: pageSize,
                              marginMode: marginMode,
                              quality: quality,
                              customMaxBytes: customBytes,
                              password: protect ? pwCtrl.text : '',
                              runOcr: runOcr,
                            ),
                          );
                        },
                        child: Text(t('save')),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      );
    },
  );

  nameCtrl.dispose();
  pwCtrl.dispose();
  customCtrl.dispose();
  return result;
}
