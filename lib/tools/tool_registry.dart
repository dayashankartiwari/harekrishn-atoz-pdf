import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../design/tokens.dart';

enum ToolCategory {
  convert,
  edit,
  protect,
  popular,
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

/// Single source of truth for Revision 05 curated tools across Home, All tools, and Search.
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
    this.inToolsGrid = true,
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

const quickToolsPrefsKey = 'quick_tools_ids_v5';
const _legacyQuickToolsKeys = ['quick_tools_ids_v4_1', 'quick_tools_ids_v4', 'quick_tools_ids'];
const legacyFourthPinPrefsKey = 'quick_tools_legacy_4th_pin';

/// Revision 05 Home 2x4 shortcuts (7 customizable slots + fixed 8th "More").
/// Slot 5 uses Extract Text because offline DOCX-to-PDF conversion is unavailable.
const defaultQuickToolIds = <String>[
  'scan_doc',
  'import_photos',
  'merge_pdfs',
  'compress_pdf',
  'extract_text',
  'pdf_to_images',
  'id_card',
];

String _canonicalToolId(String id) => switch (id) {
      'images_to_pdf' => 'import_photos',
      'export_jpg' || 'export_png' => 'pdf_to_images',
      _ => id,
    };

/// Loads the 7 customizable Home shortcut IDs, migrating legacy lists
/// without ever displacing the fixed 8th "More" button.
Future<List<String>> loadQuickToolIds() async {
  final prefs = await SharedPreferences.getInstance();
  List<String>? raw = prefs.getStringList(quickToolsPrefsKey);

  if (raw == null) {
    for (final legacyKey in _legacyQuickToolsKeys) {
      final legacy = prefs.getStringList(legacyKey);
      if (legacy != null && legacy.isNotEmpty) {
        if (legacy.length >= 4) {
          await prefs.setString(legacyFourthPinPrefsKey, legacy[3]);
        }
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
    if (id == 'mask_details' && !prefs.containsKey(quickToolsPrefsKey)) continue;
    if (validIds.contains(id) && !deduped.contains(id)) {
      deduped.add(id);
    }
    if (deduped.length == 7) break;
  }

  for (final fallback in defaultQuickToolIds) {
    if (deduped.length >= 7) break;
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
    if (clean.length == 7) break;
  }
  await prefs.setStringList(quickToolsPrefsKey, clean);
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

/// 15 locally supported Revision 05 tools across Convert, Edit, Protect, and Popular.
/// (4 Office conversions—DOCX/PPT to PDF & PDF to Word/PPT—are omitted offline.)
const List<ToolSpec> allTools = [
  // Convert (3 supported)
  ToolSpec(
    id: 'import_photos',
    titleKey: 'photosToPdf',
    subtitleKey: 'toolSubImagesToPdf',
    category: ToolCategory.convert,
    icon: Icons.photo_library_outlined,
    roleColor: ToolRoleColor.capture,
    aliases: ['gallery', 'images', 'pictures', 'photos', 'image to pdf', 'jpg to pdf', 'png to pdf'],
  ),
  ToolSpec(
    id: 'pdf_to_images',
    titleKey: 'pdfToJpg',
    subtitleKey: 'toolSubPdfToImages',
    category: ToolCategory.convert,
    icon: Icons.image_outlined,
    roleColor: ToolRoleColor.primary,
    sourceType: ToolSourceType.document,
    aliases: ['jpg', 'jpeg', 'png', 'pdf to jpg', 'pdf to images', 'export image'],
  ),
  ToolSpec(
    id: 'extract_text',
    titleKey: 'pdfToText',
    subtitleKey: 'extractTextSub',
    category: ToolCategory.convert,
    icon: Icons.description_outlined,
    roleColor: ToolRoleColor.ocr,
    aliases: ['ocr', 'pdf to text', 'extract text', 'copy text', 'translate'],
  ),

  // Edit (5 supported)
  ToolSpec(
    id: 'merge_pdfs',
    titleKey: 'mergePdfTitle',
    subtitleKey: 'mergePdfSub',
    category: ToolCategory.edit,
    icon: Icons.library_add_outlined,
    roleColor: ToolRoleColor.primary,
    sourceType: ToolSourceType.multiDocument,
    aliases: ['merge', 'combine', 'join', 'stitch'],
  ),
  ToolSpec(
    id: 'compress_pdf',
    titleKey: 'compressPdfTitle',
    subtitleKey: 'compressPdfSub',
    category: ToolCategory.edit,
    icon: Icons.compress_rounded,
    roleColor: ToolRoleColor.primary,
    sourceType: ToolSourceType.document,
    aliases: ['compress', 'shrink', 'reduce size', 'kb', 'mb'],
  ),
  ToolSpec(
    id: 'sign_pdf',
    titleKey: 'addSignature',
    subtitleKey: 'signPdfSub',
    category: ToolCategory.edit,
    icon: Icons.draw_outlined,
    roleColor: ToolRoleColor.edit,
    sourceType: ToolSourceType.document,
    aliases: ['sign', 'signature', 'add signature', 'autograph'],
  ),
  ToolSpec(
    id: 'add_text',
    titleKey: 'addText',
    subtitleKey: 'toolSubAddText',
    category: ToolCategory.edit,
    icon: Icons.text_fields_rounded,
    roleColor: ToolRoleColor.primary,
    sourceType: ToolSourceType.document,
    aliases: ['add text', 'type', 'annotate', 'text'],
  ),
  ToolSpec(
    id: 'write_hand',
    titleKey: 'doodle',
    subtitleKey: 'writeByHandSub',
    category: ToolCategory.edit,
    icon: Icons.gesture_rounded,
    roleColor: ToolRoleColor.edit,
    aliases: ['doodle', 'handwriting', 'ink', 'stylus', 'draw'],
  ),

  // Protect (4 supported)
  ToolSpec(
    id: 'mask_details',
    titleKey: 'maskPdf',
    subtitleKey: 'maskDetailsSub',
    category: ToolCategory.protect,
    icon: Icons.visibility_off_outlined,
    roleColor: ToolRoleColor.protect,
    sourceType: ToolSourceType.document,
    aliases: ['mask', 'mask pdf', 'hide', 'cover', 'redact'],
  ),
  ToolSpec(
    id: 'unmask_pdf',
    titleKey: 'unmaskPdf',
    subtitleKey: 'unmaskPdfSub',
    category: ToolCategory.protect,
    icon: Icons.visibility_outlined,
    roleColor: ToolRoleColor.ocr,
    sourceType: ToolSourceType.document,
    aliases: ['unmask', 'unmask pdf', 'reveal', 'draft'],
  ),
  ToolSpec(
    id: 'unlock_pdf',
    titleKey: 'unlockPdf',
    subtitleKey: 'unlockPdfSub',
    category: ToolCategory.protect,
    icon: Icons.lock_open_rounded,
    roleColor: ToolRoleColor.primary,
    sourceType: ToolSourceType.document,
    aliases: ['unlock', 'unlock pdf', 'decrypt', 'remove password'],
  ),
  ToolSpec(
    id: 'protect_pdf',
    titleKey: 'lockPdf',
    subtitleKey: 'toolSubProtectPdf',
    category: ToolCategory.protect,
    icon: Icons.lock_outline_rounded,
    roleColor: ToolRoleColor.protect,
    sourceType: ToolSourceType.document,
    aliases: ['lock', 'lock pdf', 'password', 'encrypt', 'protect pdf'],
  ),

  // Popular (3 supported)
  ToolSpec(
    id: 'scan_doc',
    titleKey: 'smartScan',
    subtitleKey: 'toolSubScanDoc',
    category: ToolCategory.popular,
    icon: Icons.document_scanner_outlined,
    roleColor: ToolRoleColor.capture,
    aliases: ['scan', 'smart scan', 'camera', 'document'],
  ),
  ToolSpec(
    id: 'id_card',
    titleKey: 'idCard',
    subtitleKey: 'toolSubIdCard',
    category: ToolCategory.popular,
    icon: Icons.badge_outlined,
    roleColor: ToolRoleColor.capture,
    aliases: ['id', 'scan id', 'passport', 'license', 'aadhaar'],
  ),
  ToolSpec(
    id: 'print_pdf',
    titleKey: 'printPdf',
    subtitleKey: 'printPdfSub',
    category: ToolCategory.popular,
    icon: Icons.print_outlined,
    roleColor: ToolRoleColor.edit,
    sourceType: ToolSourceType.document,
    aliases: ['print', 'print pdf', 'printer'],
  ),
];

/// Optional utilities kept accessible via Settings, excluded from primary grids.
const List<ToolSpec> utilityTools = [
  ToolSpec(
    id: 'solve_math',
    titleKey: 'math',
    subtitleKey: 'toolSubMath',
    category: ToolCategory.convert,
    icon: Icons.calculate_outlined,
    roleColor: ToolRoleColor.ocr,
    inToolsGrid: false,
  ),
  ToolSpec(
    id: 'open_file',
    titleKey: 'openFileTitle',
    subtitleKey: 'openFileSub',
    category: ToolCategory.convert,
    icon: Icons.folder_open_outlined,
    roleColor: ToolRoleColor.primary,
    inToolsGrid: false,
  ),
  ToolSpec(
    id: 'scan_qr',
    titleKey: 'qr',
    subtitleKey: 'toolSubQr',
    category: ToolCategory.popular,
    icon: Icons.qr_code_scanner_rounded,
    roleColor: ToolRoleColor.capture,
    inToolsGrid: false,
  ),
];
