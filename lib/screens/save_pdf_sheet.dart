import 'package:material_ui/material_ui.dart';

import '../design/document_row.dart' show formatPagesCount;
import '../design/tokens.dart';
import '../l10n.dart';
import '../pdf_builder.dart';

enum PdfQualityMode { original, compressed }

class SavePdfOptions {
  const SavePdfOptions({
    required this.name,
    required this.pageSize,
    required this.marginMode,
    required this.quality,
    required this.password,
    required this.runOcr,
  });

  final String name;
  final PdfPageSizeMode pageSize;
  final PdfMarginMode marginMode;
  final PdfQualityMode quality;
  final String password;
  final bool runOcr;
}

/// Compact Revision 04.1 Save PDF bottom sheet.
/// Keeps the document visible above the sheet, keeps the keyboard closed until
/// the filename is tapped, keeps PDF options collapsed by default, and returns
/// [SavePdfOptions] only when the user taps Save.
Future<SavePdfOptions?> showSavePdfSheet(
  BuildContext context, {
  required String initialName,
  required int pageCount,
  String? folderLabel,
  bool defaultOcr = false,
}) async {
  final cleanInitial = initialName.replaceFirst(RegExp(r'\.pdf$', caseSensitive: false), '');
  final nameCtrl = TextEditingController(text: cleanInitial);
  final pwCtrl = TextEditingController();
  var pageSize = PdfPageSizeMode.fit;
  var marginMode = PdfMarginMode.none;
  var quality = PdfQualityMode.original;
  var protect = false;
  var runOcr = defaultOcr;
  var expanded = false;

  final result = await showModalBottomSheet<SavePdfOptions>(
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
          final qualityLabel =
              quality == PdfQualityMode.original ? t('originalQuality') : t('compressedQuality');
          final sizeLabel = pageSize == PdfPageSizeMode.fit ? t('fitPage') : 'A4';
          final summary = '$qualityLabel · $sizeLabel';
          final targetFolder = (folderLabel == null || folderLabel.isEmpty)
              ? t('myFiles')
              : folderLabel;

          return SafeArea(
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                AppSpace.s20,
                0,
                AppSpace.s20,
                AppSpace.s20 + MediaQuery.viewInsetsOf(ctx).bottom,
              ),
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
                        onPressed: () => Navigator.pop(ctx),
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
                      onExpansionChanged: (v) => set(() => expanded = v),
                      title: Text(t('pdfOptions'), style: AppType.body(ctx)),
                      subtitle: Text(summary, style: AppType.metadata(ctx)),
                      children: [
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
                            onSelectionChanged: (v) => set(() => pageSize = v.first),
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
                            onSelectionChanged: (v) => set(() => marginMode = v.first),
                          ),
                        ),
                        const SizedBox(height: AppSpace.s12),
                        Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: Text(t('qualityLabel'), style: AppType.metadata(ctx)),
                        ),
                        const SizedBox(height: 6),
                        SizedBox(
                          width: double.infinity,
                          child: SegmentedButton<PdfQualityMode>(
                            showSelectedIcon: false,
                            segments: [
                              ButtonSegment(
                                value: PdfQualityMode.original,
                                label: Text(t('originalQuality')),
                              ),
                              ButtonSegment(
                                value: PdfQualityMode.compressed,
                                label: Text(t('compressedQuality')),
                              ),
                            ],
                            selected: {quality},
                            onSelectionChanged: (v) => set(() => quality = v.first),
                          ),
                        ),
                        const SizedBox(height: AppSpace.s8),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          secondary: Icon(Icons.lock_outline_rounded, color: tk.protect),
                          title: Text(t('protectWithPassword'), style: AppType.body(ctx)),
                          value: protect,
                          onChanged: (v) => set(() {
                            protect = v;
                            if (!v) pwCtrl.clear();
                          }),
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
                          onChanged: (v) => set(() => runOcr = v),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpace.s12),
                  FilledButton(
                    onPressed: () {
                      final trimmed = nameCtrl.text
                          .trim()
                          .replaceFirst(RegExp(r'\.pdf$', caseSensitive: false), '');
                      final finalName = trimmed.isEmpty ? cleanInitial : trimmed;
                      Navigator.pop(
                        ctx,
                        SavePdfOptions(
                          name: finalName,
                          pageSize: pageSize,
                          marginMode: marginMode,
                          quality: quality,
                          password: protect ? pwCtrl.text : '',
                          runOcr: runOcr,
                        ),
                      );
                    },
                    child: Text(t('save')),
                  ),
                ],
              ),
            ),
          );
        },
      );
    },
  );

  nameCtrl.dispose();
  pwCtrl.dispose();
  return result;
}
