import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../design/tokens.dart';

enum ToolCategory {
  scan,
  edit,
  organise,
  convert,
  text,
  protect,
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

/// Single source of truth for every tool across Home, Tools, Search, and Quick Tools.
@immutable
class ToolSpec {
  const ToolSpec({
    required this.id,
    required this.titleKey,
    required this.subtitleKey,
    required this.category,
    required this.icon,
    required this.roleColor,
    this.sourceType = ToolSourceType.none,
    this.requiresAuth = false,
    this.aliases = const [],
  });

  final String id;
  final String titleKey;
  final String subtitleKey;
  final ToolCategory category;
  final IconData icon;
  final ToolRoleColor roleColor;
  final ToolSourceType sourceType;
  final bool requiresAuth;
  final List<String> aliases;

  Color resolveColor(AppTokens tk) => switch (roleColor) {
        ToolRoleColor.primary => tk.primary,
        ToolRoleColor.capture => tk.capture,
        ToolRoleColor.ocr => tk.ocr,
        ToolRoleColor.edit => tk.edit,
        ToolRoleColor.protect => tk.protect,
      };
}

const quickToolsPrefsKey = 'quick_tools_ids';
const defaultQuickToolIds = <String>[
  'extract_text',
  'compress_pdf',
  'sign_pdf',
  'merge_pdfs',
];

Future<List<String>> loadQuickToolIds() async {
  final prefs = await SharedPreferences.getInstance();
  final saved = prefs.getStringList(quickToolsPrefsKey);
  if (saved == null || saved.length != 4) return List.of(defaultQuickToolIds);
  final validIds = allTools.map((t) => t.id).toSet();
  if (saved.any((id) => !validIds.contains(id))) return List.of(defaultQuickToolIds);
  return saved;
}

Future<void> saveQuickToolIds(List<String> ids) async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.setStringList(quickToolsPrefsKey, ids);
}

ToolSpec? findToolById(String id) {
  for (final tool in allTools) {
    if (tool.id == id) return tool;
  }
  return null;
}

const List<ToolSpec> allTools = [
  // Scan
  ToolSpec(
    id: 'scan_doc',
    titleKey: 'scanner',
    subtitleKey: 'toolSubScanDoc',
    category: ToolCategory.scan,
    icon: Icons.document_scanner_outlined,
    roleColor: ToolRoleColor.capture,
    aliases: ['scan', 'camera', 'document', 'auto crop'],
  ),
  ToolSpec(
    id: 'take_photo',
    titleKey: 'camera',
    subtitleKey: 'toolSubTakePhoto',
    category: ToolCategory.scan,
    icon: Icons.photo_camera_outlined,
    roleColor: ToolRoleColor.capture,
    aliases: ['photo', 'camera', 'capture', 'shoot'],
  ),
  ToolSpec(
    id: 'id_card',
    titleKey: 'idCard',
    subtitleKey: 'toolSubIdCard',
    category: ToolCategory.scan,
    icon: Icons.badge_outlined,
    roleColor: ToolRoleColor.capture,
    aliases: ['id', 'passport', 'license', 'aadhaar', 'card', 'both sides'],
  ),
  ToolSpec(
    id: 'import_photos',
    titleKey: 'photos',
    subtitleKey: 'toolSubImportPhotos',
    category: ToolCategory.scan,
    icon: Icons.photo_library_outlined,
    roleColor: ToolRoleColor.capture,
    aliases: ['gallery', 'images', 'pictures', 'photos'],
  ),
  ToolSpec(
    id: 'open_file',
    titleKey: 'openFileTitle',
    subtitleKey: 'openFileSub',
    category: ToolCategory.scan,
    icon: Icons.folder_open_outlined,
    roleColor: ToolRoleColor.primary,
    aliases: ['import', 'open', 'pdf', 'drive', 'icloud', 'browse'],
  ),
  ToolSpec(
    id: 'scan_qr',
    titleKey: 'qr',
    subtitleKey: 'toolSubQr',
    category: ToolCategory.scan,
    icon: Icons.qr_code_scanner_rounded,
    roleColor: ToolRoleColor.capture,
    aliases: ['qr', 'barcode', 'code'],
  ),

  // Edit
  ToolSpec(
    id: 'edit_pages',
    titleKey: 'editPages',
    subtitleKey: 'toolSubEditPages',
    category: ToolCategory.edit,
    icon: Icons.edit_document,
    roleColor: ToolRoleColor.edit,
    sourceType: ToolSourceType.document,
    aliases: ['edit', 'pages', 'modify'],
  ),
  ToolSpec(
    id: 'crop',
    titleKey: 'crop',
    subtitleKey: 'toolSubCrop',
    category: ToolCategory.edit,
    icon: Icons.crop_rounded,
    roleColor: ToolRoleColor.edit,
    sourceType: ToolSourceType.document,
    aliases: ['crop', 'trim', 'edges', 'corners'],
  ),
  ToolSpec(
    id: 'rotate',
    titleKey: 'rotatePages',
    subtitleKey: 'toolSubRotate',
    category: ToolCategory.edit,
    icon: Icons.rotate_right_rounded,
    roleColor: ToolRoleColor.edit,
    sourceType: ToolSourceType.document,
    aliases: ['rotate', 'turn', 'orientation'],
  ),
  ToolSpec(
    id: 'enhance',
    titleKey: 'enhanceTitle',
    subtitleKey: 'toolSubEnhance',
    category: ToolCategory.edit,
    icon: Icons.auto_fix_high_outlined,
    roleColor: ToolRoleColor.edit,
    sourceType: ToolSourceType.document,
    aliases: ['filter', 'clean', 'grayscale', 'bw', 'enhance', 'brighten'],
  ),
  ToolSpec(
    id: 'add_text',
    titleKey: 'addText',
    subtitleKey: 'toolSubAddText',
    category: ToolCategory.edit,
    icon: Icons.text_fields_rounded,
    roleColor: ToolRoleColor.edit,
    sourceType: ToolSourceType.document,
    aliases: ['type', 'label', 'annotate', 'text'],
  ),
  ToolSpec(
    id: 'edit_text',
    titleKey: 'editText',
    subtitleKey: 'toolSubEditText',
    category: ToolCategory.edit,
    icon: Icons.edit_note_rounded,
    roleColor: ToolRoleColor.edit,
    sourceType: ToolSourceType.document,
    aliases: ['replace text', 'fix ocr', 'edit recognised'],
  ),
  ToolSpec(
    id: 'highlight',
    titleKey: 'highlight',
    subtitleKey: 'toolSubHighlight',
    category: ToolCategory.edit,
    icon: Icons.highlight_outlined,
    roleColor: ToolRoleColor.edit,
    sourceType: ToolSourceType.document,
    aliases: ['marker', 'highlight', 'underline'],
  ),
  ToolSpec(
    id: 'sign_pdf',
    titleKey: 'signPdfTitle',
    subtitleKey: 'signPdfSub',
    category: ToolCategory.edit,
    icon: Icons.draw_outlined,
    roleColor: ToolRoleColor.edit,
    sourceType: ToolSourceType.document,
    aliases: ['sign', 'signature', 'autograph', 'initials'],
  ),
  ToolSpec(
    id: 'watermark',
    titleKey: 'watermark',
    subtitleKey: 'toolSubWatermark',
    category: ToolCategory.edit,
    icon: Icons.branding_watermark_outlined,
    roleColor: ToolRoleColor.edit,
    sourceType: ToolSourceType.document,
    aliases: ['stamp', 'watermark', 'confidential'],
  ),

  // Organise
  ToolSpec(
    id: 'merge_pdfs',
    titleKey: 'mergePdfTitle',
    subtitleKey: 'mergePdfSub',
    category: ToolCategory.organise,
    icon: Icons.library_add_outlined,
    roleColor: ToolRoleColor.primary,
    sourceType: ToolSourceType.multiDocument,
    aliases: ['merge', 'combine', 'join', 'stitch'],
  ),
  ToolSpec(
    id: 'extract_pages',
    titleKey: 'extractPagesTitle',
    subtitleKey: 'extractPagesSub',
    category: ToolCategory.organise,
    icon: Icons.content_cut_rounded,
    roleColor: ToolRoleColor.primary,
    sourceType: ToolSourceType.document,
    aliases: ['split', 'extract', 'pages', 'separate'],
  ),
  ToolSpec(
    id: 'reorder_pages',
    titleKey: 'reorderPagesTitle',
    subtitleKey: 'toolSubReorder',
    category: ToolCategory.organise,
    icon: Icons.reorder_rounded,
    roleColor: ToolRoleColor.primary,
    sourceType: ToolSourceType.document,
    aliases: ['reorder', 'arrange', 'sort pages', 'move page'],
  ),
  ToolSpec(
    id: 'compress_pdf',
    titleKey: 'compressPdfTitle',
    subtitleKey: 'compressPdfSub',
    category: ToolCategory.organise,
    icon: Icons.compress_rounded,
    roleColor: ToolRoleColor.primary,
    sourceType: ToolSourceType.document,
    aliases: ['compress', 'shrink', 'reduce size', 'kb', 'mb', 'portal'],
  ),

  // Convert
  ToolSpec(
    id: 'images_to_pdf',
    titleKey: 'imagesToPdfTitle',
    subtitleKey: 'toolSubImagesToPdf',
    category: ToolCategory.convert,
    icon: Icons.picture_as_pdf_outlined,
    roleColor: ToolRoleColor.primary,
    aliases: ['jpg to pdf', 'png to pdf', 'images to pdf', 'create pdf'],
  ),
  ToolSpec(
    id: 'export_jpg',
    titleKey: 'toJpg',
    subtitleKey: 'toolSubExportJpg',
    category: ToolCategory.convert,
    icon: Icons.image_outlined,
    roleColor: ToolRoleColor.primary,
    sourceType: ToolSourceType.document,
    aliases: ['jpg', 'jpeg', 'export image'],
  ),
  ToolSpec(
    id: 'export_png',
    titleKey: 'toPng',
    subtitleKey: 'toolSubExportPng',
    category: ToolCategory.convert,
    icon: Icons.broken_image_outlined,
    roleColor: ToolRoleColor.primary,
    sourceType: ToolSourceType.document,
    aliases: ['png', 'lossless image'],
  ),
  ToolSpec(
    id: 'save_text',
    titleKey: 'toTxt',
    subtitleKey: 'toolSubSaveTxt',
    category: ToolCategory.convert,
    icon: Icons.text_snippet_outlined,
    roleColor: ToolRoleColor.primary,
    sourceType: ToolSourceType.document,
    aliases: ['txt', 'plain text', 'export text'],
  ),

  // Text
  ToolSpec(
    id: 'extract_text',
    titleKey: 'extractTextTitle',
    subtitleKey: 'extractTextSub',
    category: ToolCategory.text,
    icon: Icons.description_outlined,
    roleColor: ToolRoleColor.ocr,
    aliases: ['ocr', 'read image', 'extract text', 'copy text', 'hindi', 'devanagari'],
  ),
  ToolSpec(
    id: 'translate',
    titleKey: 'translate',
    subtitleKey: 'toolSubTranslate',
    category: ToolCategory.text,
    icon: Icons.translate_rounded,
    roleColor: ToolRoleColor.ocr,
    sourceType: ToolSourceType.document,
    aliases: ['translate', 'language'],
  ),
  ToolSpec(
    id: 'rebuild_doc',
    titleKey: 'wordEditor',
    subtitleKey: 'toolSubRebuild',
    category: ToolCategory.text,
    icon: Icons.article_outlined,
    roleColor: ToolRoleColor.ocr,
    sourceType: ToolSourceType.document,
    aliases: ['rebuild', 'editable', 'document'],
  ),
  ToolSpec(
    id: 'write_hand',
    titleKey: 'writeByHandTitle',
    subtitleKey: 'writeByHandSub',
    category: ToolCategory.text,
    icon: Icons.gesture_rounded,
    roleColor: ToolRoleColor.ocr,
    aliases: ['handwriting', 'ink', 'stylus', 'draw text'],
  ),
  ToolSpec(
    id: 'solve_math',
    titleKey: 'math',
    subtitleKey: 'toolSubMath',
    category: ToolCategory.text,
    icon: Icons.calculate_outlined,
    roleColor: ToolRoleColor.ocr,
    aliases: ['math', 'equation', 'solve', 'calculator'],
  ),

  // Protect
  ToolSpec(
    id: 'protect_pdf',
    titleKey: 'pdfPassword',
    subtitleKey: 'toolSubProtectPdf',
    category: ToolCategory.protect,
    icon: Icons.shield_outlined,
    roleColor: ToolRoleColor.protect,
    sourceType: ToolSourceType.document,
    aliases: ['password', 'encrypt', 'protect pdf'],
  ),
  ToolSpec(
    id: 'mask_details',
    titleKey: 'maskDetailsTitle',
    subtitleKey: 'maskDetailsSub',
    category: ToolCategory.protect,
    icon: Icons.visibility_off_outlined,
    roleColor: ToolRoleColor.protect,
    sourceType: ToolSourceType.document,
    aliases: ['mask', 'hide', 'cover', 'blur'],
  ),
  ToolSpec(
    id: 'find_sensitive',
    titleKey: 'smartMask',
    subtitleKey: 'toolSubFindSensitive',
    category: ToolCategory.protect,
    icon: Icons.manage_search_rounded,
    roleColor: ToolRoleColor.protect,
    sourceType: ToolSourceType.document,
    aliases: ['sensitive', 'pii', 'phone', 'email', 'pan', 'aadhaar'],
  ),
  ToolSpec(
    id: 'open_safe',
    titleKey: 'safe',
    subtitleKey: 'toolSubSafe',
    category: ToolCategory.protect,
    icon: Icons.lock_outline_rounded,
    roleColor: ToolRoleColor.protect,
    requiresAuth: true,
    aliases: ['safe', 'vault', 'private'],
  ),
  ToolSpec(
    id: 'app_lock',
    titleKey: 'appLock',
    subtitleKey: 'toolSubAppLock',
    category: ToolCategory.protect,
    icon: Icons.fingerprint_rounded,
    roleColor: ToolRoleColor.protect,
    aliases: ['biometric', 'face id', 'fingerprint', 'pin', 'app lock'],
  ),
];
