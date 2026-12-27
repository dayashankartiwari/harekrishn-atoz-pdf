import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../design/tokens.dart';
import '../design/platform_icons.dart';

/// Groups follow docs/TOOL-PLACEMENT.md. Declared in the order the Tools screen shows them.
enum ToolCategory {
  scanAndRead,
  convert,
  pdfTools,
  markup,
  protect,
  output,
}

enum ToolRoleColor {
  primary,
  capture,
  ocr,
  edit,
  protect,
}

enum ToolSourceType {
  none,
  document,
  multiDocument,
  cameraOrPicker,
}

/// Single source of truth for ScanFam V2 tools across My Files, Tools, Search, and Doc Actions.
@immutable
class ToolSpec {
  const ToolSpec({
    required this.id,
    required this.titleKey,
    required this.subtitleKey,
    required this.category,
    required this.icon,
    required this.iconName,
    required this.roleColor,
    this.sourceType = ToolSourceType.none,
    this.requiresAuth = false,
    this.inToolsGrid = true,
    this.aliases = const [],
  });

  final String id;
  final String titleKey;
  final String subtitleKey;
  final ToolCategory category;
  final IconData icon;

  /// Name of the canvas icon (see design/sf_icons.dart) drawn for this tool.
  final String iconName;

  /// The icon to draw. Where the tool reads from Photos or Gallery, it follows the phone.
  IconData get displayIcon => id == 'import_photos' ? photosIcon : icon;
  final ToolRoleColor roleColor;
  final ToolSourceType sourceType;
  final bool requiresAuth;
  final bool inToolsGrid;
  final List<String> aliases;

  Color resolveColor(AppTokens tk) => switch (roleColor) {
        ToolRoleColor.primary => tk.primary,
        ToolRoleColor.capture => tk.capture,
        ToolRoleColor.ocr => tk.ocr,
        ToolRoleColor.edit => tk.edit,
        ToolRoleColor.protect => tk.protect,
      };
}

const maxHomeShortcuts = 8;
const quickToolsPrefsKey = 'quick_tools_ids_v7';
const _legacyQuickToolsKeys = [
  'quick_tools_ids_v6',
  'quick_tools_ids_v5',
  'quick_tools_ids_v4_1',
  'quick_tools_ids_v4',
  'quick_tools_ids',
];

/// Default 8-slot Home 4×2 shortcuts:
/// Camera | Photos/Gallery | Files | Sign | Merge | Text | Split | Compress.
const defaultQuickToolIds = <String>[
  'scan_doc',
  'import_photos',
  'import_files',
  'sign_pdf',
  'merge_pdfs',
  'add_text',
  'split_pdf',
  'compress_pdf',
];

String _canonicalToolId(String id) => switch (id) {
      'images_to_pdf' => 'import_photos',
      'export_jpg' || 'export_png' => 'pdf_to_images',
      'import' => 'import_files',
      'merge' => 'merge_pdfs',
      'compress' => 'compress_pdf',
      _ => id,
    };

/// Loads the customizable Home shortcut IDs (up to [maxHomeShortcuts]),
/// migrating legacy 4- or 6-slot lists safely without duplicates and filling
/// remaining slots with unused defaults.
Future<List<String>> loadQuickToolIds() async {
  final prefs = await SharedPreferences.getInstance();
  List<String>? raw = prefs.getStringList(quickToolsPrefsKey);

  if (raw == null) {
    for (final legacyKey in _legacyQuickToolsKeys) {
      final legacy = prefs.getStringList(legacyKey);
      if (legacy != null && legacy.isNotEmpty) {
        raw = legacy;
        break;
      }
    }
  }

  if (raw == null) return List.of(defaultQuickToolIds);

  final validIds = allTools.map((t) => t.id).toSet();
  final deduped = <String>[];
  for (final item in raw) {
    final id = _canonicalToolId(item);
    if (validIds.contains(id) && !deduped.contains(id)) {
      deduped.add(id);
    }
    if (deduped.length == maxHomeShortcuts) break;
  }

  for (final fallback in defaultQuickToolIds) {
    if (deduped.length >= maxHomeShortcuts) break;
    if (!deduped.contains(fallback)) deduped.add(fallback);
  }
  return deduped;
}

Future<void> saveQuickToolIds(List<String> ids) async {
  final prefs = await SharedPreferences.getInstance();
  final clean = <String>[];
  final validIds = allTools.map((t) => t.id).toSet();
  for (final item in ids) {
    final id = _canonicalToolId(item);
    if (validIds.contains(id) && !clean.contains(id)) clean.add(id);
    if (clean.length == maxHomeShortcuts) break;
  }
  await prefs.setStringList(quickToolsPrefsKey, clean);
}

Future<List<String>> resetQuickToolIds() async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.remove(quickToolsPrefsKey);
  for (final k in _legacyQuickToolsKeys) {
    await prefs.remove(k);
  }
  return List.of(defaultQuickToolIds);
}

ToolSpec? findToolById(String id) {
  final canonical = _canonicalToolId(id);
  for (final tool in allTools) {
    if (tool.id == canonical) return tool;
  }
  for (final tool in utilityTools) {
    if (tool.id == canonical) return tool;
  }
  return null;
}

/// Curated Milestone 2 tools across Organise, PDF tools, Watermarks, Convert, Mark up, Protect, Popular.
/// Crop, Rotate, Filters, and Adjust remain editor-only (never standalone global tools).
const List<ToolSpec> allTools = [
  // Shortcut-only Import action (also searchable)
  ToolSpec(
    id: 'import_files',
    titleKey: 'importAction',
    subtitleKey: 'importFileSub',
    category: ToolCategory.convert,
    icon: Icons.download_outlined,
    iconName: 'imp',
    roleColor: ToolRoleColor.primary,
    inToolsGrid: false,
    aliases: ['import', 'photos', 'files', 'open file', 'open pdf'],
  ),

  // Organise (Merge, Split PDF, Reorder PDF)
  ToolSpec(
    id: 'merge_pdfs',
    titleKey: 'mergePdfTitle',
    subtitleKey: 'mergePdfSub',
    category: ToolCategory.pdfTools,
    icon: Icons.layers_outlined,
    iconName: 'merge',
    roleColor: ToolRoleColor.primary,
    sourceType: ToolSourceType.multiDocument,
    aliases: ['merge', 'combine', 'join', 'stitch'],
  ),
  ToolSpec(
    id: 'split_pdf',
    titleKey: 'splitPdfTitle',
    subtitleKey: 'splitPdfSub',
    category: ToolCategory.pdfTools,
    icon: Icons.content_cut_outlined,
    iconName: 'split',
    roleColor: ToolRoleColor.primary,
    sourceType: ToolSourceType.document,
    aliases: ['split', 'extract pages', 'separate', 'divide'],
  ),
  ToolSpec(
    id: 'reorder_pdf',
    titleKey: 'reorderPdfTitle',
    subtitleKey: 'reorderPdfSub',
    category: ToolCategory.pdfTools,
    icon: Icons.swap_vert_rounded,
    iconName: 'reorder',
    roleColor: ToolRoleColor.primary,
    sourceType: ToolSourceType.document,
    aliases: ['reorder', 'rearrange', 'move pages', 'sort pages'],
  ),

  // PDF tools (Edit PDF, Compress PDF, Sign PDF)
  ToolSpec(
    id: 'edit_pdf',
    titleKey: 'editPdfTitle',
    subtitleKey: 'editPdfSub',
    category: ToolCategory.pdfTools,
    icon: Icons.edit_document,
    iconName: 'edit',
    roleColor: ToolRoleColor.edit,
    sourceType: ToolSourceType.document,
    aliases: ['edit', 'edit pdf', 'modify', 'crop', 'rotate', 'filter'],
  ),
  ToolSpec(
    id: 'compress_pdf',
    titleKey: 'compressPdfTitle',
    subtitleKey: 'compressPdfSub',
    category: ToolCategory.pdfTools,
    icon: Icons.compress_rounded,
    iconName: 'compress',
    roleColor: ToolRoleColor.primary,
    sourceType: ToolSourceType.document,
    aliases: ['compress', 'shrink', 'reduce size', 'kb', 'mb'],
  ),
  ToolSpec(
    id: 'sign_pdf',
    titleKey: 'signPdfTitle',
    subtitleKey: 'signPdfSub',
    category: ToolCategory.markup,
    icon: Icons.history_edu_outlined,
    iconName: 'sign',
    roleColor: ToolRoleColor.edit,
    sourceType: ToolSourceType.document,
    aliases: ['sign', 'signature', 'initials'],
  ),

  // Watermarks (Add Watermark, Remove Watermark)
  ToolSpec(
    id: 'add_watermark',
    titleKey: 'addWatermarkTitle',
    subtitleKey: 'addWatermarkSub',
    category: ToolCategory.pdfTools,
    icon: Icons.branding_watermark_outlined,
    iconName: 'wm',
    roleColor: ToolRoleColor.edit,
    sourceType: ToolSourceType.document,
    aliases: ['watermark', 'stamp', 'logo', 'confidential'],
  ),
  ToolSpec(
    id: 'remove_watermark',
    titleKey: 'removeWatermarkTitle',
    subtitleKey: 'removeWatermarkSub',
    category: ToolCategory.pdfTools,
    icon: Icons.layers_clear_outlined,
    iconName: 'nowm',
    roleColor: ToolRoleColor.edit,
    sourceType: ToolSourceType.document,
    aliases: ['remove watermark', 'clear watermark', 'strip watermark'],
  ),

  // Convert (Photos to PDF, PDF to JPG, PDF to Text)
  ToolSpec(
    id: 'import_photos',
    titleKey: 'photosToPdf',
    subtitleKey: 'toolSubImagesToPdf',
    category: ToolCategory.convert,
    icon: Icons.photo_library_outlined,
    iconName: 'gallery',
    roleColor: ToolRoleColor.capture,
    aliases: ['gallery', 'images', 'pictures', 'photos', 'image to pdf', 'jpg to pdf', 'png to pdf'],
  ),
  ToolSpec(
    id: 'pdf_to_images',
    titleKey: 'pdfToJpg',
    subtitleKey: 'toolSubPdfToImages',
    category: ToolCategory.convert,
    icon: Icons.image_outlined,
    iconName: 'p2img',
    roleColor: ToolRoleColor.primary,
    sourceType: ToolSourceType.document,
    aliases: ['jpg', 'jpeg', 'png', 'pdf to jpg', 'pdf to images', 'export image'],
  ),
  ToolSpec(
    id: 'extract_text',
    titleKey: 'pdfToText',
    subtitleKey: 'extractTextSub',
    category: ToolCategory.convert,
    icon: Icons.text_snippet_outlined,
    iconName: 'etext',
    roleColor: ToolRoleColor.ocr,
    aliases: ['ocr', 'pdf to text', 'extract text', 'copy text', 'translate'],
  ),
  ToolSpec(
    id: 'image_to_docx',
    titleKey: 'imageToDocsTitle',
    subtitleKey: 'imageToDocsSub',
    category: ToolCategory.convert,
    icon: Icons.feed_outlined,
    iconName: 'i2doc',
    roleColor: ToolRoleColor.primary,
    aliases: ['image to word','image to docx','picture to word','photo to word'],
  ),
  ToolSpec(
    id: 'pdf_to_docx',
    titleKey: 'pdfToDocsTitle',
    subtitleKey: 'pdfToDocsSub',
    category: ToolCategory.convert,
    icon: Icons.file_present_outlined,
    iconName: 'p2doc',
    roleColor: ToolRoleColor.primary,
    aliases: ['pdf to word','pdf to docx','pdf to doc','pdf to document'],
  ),
  ToolSpec(
    id: 'docx_to_pdf',
    titleKey: 'docsToPdfTitle',
    subtitleKey: 'docsToPdfSub',
    category: ToolCategory.convert,
    icon: Icons.picture_as_pdf_outlined,
    iconName: 'd2pdf',
    roleColor: ToolRoleColor.primary,
    aliases: ['word to pdf','docx to pdf','doc to pdf'],
  ),
  ToolSpec(
    id: 'text_to_pdf',
    titleKey: 'textToPdfTitle',
    subtitleKey: 'textToPdfTitle',
    category: ToolCategory.convert,
    icon: Icons.text_fields,
    iconName: 'etext',
    roleColor: ToolRoleColor.primary,
    inToolsGrid: false,
  ),
  ToolSpec(
    id: 'text_to_docx',
    titleKey: 'textToWordTitle',
    subtitleKey: 'textToWordTitle',
    category: ToolCategory.convert,
    icon: Icons.text_fields,
    iconName: 'etext',
    roleColor: ToolRoleColor.primary,
    inToolsGrid: false,
  ),
  ToolSpec(
    id: 'text_to_images',
    titleKey: 'textToImageTitle',
    subtitleKey: 'textToImageTitle',
    category: ToolCategory.convert,
    icon: Icons.text_fields,
    iconName: 'etext',
    roleColor: ToolRoleColor.primary,
    inToolsGrid: false,
  ),
  ToolSpec(
    id: 'docx_to_text',
    titleKey: 'docxToTextTitle',
    subtitleKey: 'docxToTextTitle',
    category: ToolCategory.convert,
    icon: Icons.text_fields,
    iconName: 'etext',
    roleColor: ToolRoleColor.primary,
    inToolsGrid: false,
  ),
  ToolSpec(
    id: 'docx_to_images',
    titleKey: 'docsToImagesTitle',
    subtitleKey: 'docsToImagesSub',
    category: ToolCategory.convert,
    icon: Icons.collections_outlined,
    iconName: 'd2img',
    roleColor: ToolRoleColor.primary,
    aliases: ['word to image','docx to jpg','docx to png','doc to image'],
  ),

  // Mark up (Add text, Doodle, Highlight)
  ToolSpec(
    id: 'add_text',
    titleKey: 'addText',
    subtitleKey: 'toolSubAddText',
    category: ToolCategory.markup,
    icon: Icons.text_fields_rounded,
    iconName: 'atext',
    roleColor: ToolRoleColor.edit,
    sourceType: ToolSourceType.document,
    aliases: ['text', 'type', 'note', 'annotate'],
  ),
  ToolSpec(
    id: 'stamp',
    titleKey: 'stampTool',
    subtitleKey: 'toolSubStamp',
    category: ToolCategory.markup,
    icon: Icons.approval_rounded,
    iconName: 'stamp',
    roleColor: ToolRoleColor.edit,
    sourceType: ToolSourceType.document,
    aliases: ['stamp', 'paid', 'approved', 'draft', 'confidential'],
  ),
  ToolSpec(
    id: 'doodle',
    titleKey: 'doodle',
    subtitleKey: 'toolSubDoodle',
    category: ToolCategory.markup,
    icon: Icons.gesture_rounded,
    iconName: 'doodle',
    roleColor: ToolRoleColor.edit,
    sourceType: ToolSourceType.document,
    aliases: ['draw', 'pen', 'sketch', 'doodle'],
  ),
  ToolSpec(
    id: 'highlight',
    titleKey: 'highlightTitle',
    subtitleKey: 'toolSubDoodle',
    category: ToolCategory.markup,
    icon: Icons.highlight_outlined,
    iconName: 'hl',
    roleColor: ToolRoleColor.edit,
    sourceType: ToolSourceType.document,
    aliases: ['highlight', 'marker', 'underline'],
  ),

  // Protect (Mask PDF, Unmask PDF, Unlock PDF, Lock PDF)
  ToolSpec(
    id: 'lock_pdf',
    titleKey: 'lockPdf',
    subtitleKey: 'lockPdfSub',
    category: ToolCategory.protect,
    icon: Icons.lock_outline_rounded,
    iconName: 'lock',
    roleColor: ToolRoleColor.protect,
    sourceType: ToolSourceType.document,
    aliases: ['lock', 'password', 'protect', 'encrypt'],
  ),

  // Popular (Smart Scan, ID card, QR/Barcode, Print PDF)
  ToolSpec(
    id: 'unlock_pdf',
    titleKey: 'unlockPdf',
    subtitleKey: 'unlockPdfSub',
    category: ToolCategory.protect,
    icon: Icons.lock_open_outlined,
    iconName: 'unlock',
    roleColor: ToolRoleColor.protect,
    sourceType: ToolSourceType.document,
    requiresAuth: true,
    aliases: ['unlock', 'remove password', 'decrypt'],
  ),
  ToolSpec(
    id: 'mask_details',
    titleKey: 'maskPdf',
    subtitleKey: 'maskDetailsSub',
    category: ToolCategory.protect,
    icon: Icons.visibility_off_outlined,
    iconName: 'mask',
    roleColor: ToolRoleColor.protect,
    sourceType: ToolSourceType.document,
    aliases: ['mask', 'hide', 'cover', 'blur'],
  ),
  ToolSpec(
    id: 'unmask_pdf',
    titleKey: 'unmaskPdf',
    subtitleKey: 'unmaskPdfSub',
    category: ToolCategory.protect,
    icon: Icons.visibility_outlined,
    iconName: 'unmask',
    roleColor: ToolRoleColor.protect,
    sourceType: ToolSourceType.document,
    aliases: ['unmask', 'reveal', 'remove mask'],
  ),
  ToolSpec(
    id: 'scan_doc',
    titleKey: 'smartScan',
    subtitleKey: 'scanDocSub',
    category: ToolCategory.scanAndRead,
    icon: Icons.document_scanner_outlined,
    iconName: 'scan',
    roleColor: ToolRoleColor.capture,
    sourceType: ToolSourceType.cameraOrPicker,
    aliases: ['camera', 'scan', 'document', 'auto scan'],
  ),
  ToolSpec(
    id: 'id_card',
    titleKey: 'idCard',
    subtitleKey: 'idCardSub',
    category: ToolCategory.scanAndRead,
    icon: Icons.badge_outlined,
    iconName: 'idc',
    roleColor: ToolRoleColor.capture,
    sourceType: ToolSourceType.cameraOrPicker,
    aliases: ['id', 'aadhaar', 'passport', 'license', 'two sides'],
  ),
  ToolSpec(
    id: 'qr_scan',
    titleKey: 'qrTitle',
    subtitleKey: 'qrSub',
    category: ToolCategory.scanAndRead,
    icon: Icons.qr_code_scanner_rounded,
    iconName: 'qr',
    roleColor: ToolRoleColor.ocr,
    aliases: ['qr', 'barcode', 'code'],
  ),
  ToolSpec(
    id: 'print_pdf',
    titleKey: 'printPdf',
    subtitleKey: 'printPdfSub',
    category: ToolCategory.output,
    icon: Icons.print_outlined,
    iconName: 'print',
    roleColor: ToolRoleColor.primary,
    sourceType: ToolSourceType.document,
    aliases: ['print', 'printer'],
  ),
];

/// Optional utilities kept accessible from Settings so they never clutter Tools.
const List<ToolSpec> utilityTools = [
  ToolSpec(
    id: 'write_hand',
    titleKey: 'writeByHand',
    subtitleKey: 'writeByHandSub',
    category: ToolCategory.markup,
    icon: Icons.draw_outlined,
    iconName: 'sign',
    roleColor: ToolRoleColor.edit,
    inToolsGrid: false,
    aliases: ['handwriting', 'stylus'],
  ),
  ToolSpec(
    id: 'solve_math',
    titleKey: 'solveMath',
    subtitleKey: 'solveMathSub',
    category: ToolCategory.scanAndRead,
    icon: Icons.calculate_outlined,
    iconName: 'math',
    roleColor: ToolRoleColor.ocr,
    inToolsGrid: false,
    aliases: ['math', 'equation'],
  ),
];

List<ToolSpec> searchTools(String query) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return const [];
  return [
    for (final tool in allTools)
      if (tool.aliases.any((a) => a.contains(q)) || tool.id.contains(q)) tool,
  ];
}
