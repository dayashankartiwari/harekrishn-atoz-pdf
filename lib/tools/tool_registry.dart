import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../design/tokens.dart';

enum ToolCategory {
  organise,
  convert,
  scan,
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

/// Single source of truth for curated standalone tools across Home, Tools, and Search.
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

const quickToolsPrefsKey = 'quick_tools_ids_v4_1';
const _legacyQuickToolsKeys = ['quick_tools_ids_v4', 'quick_tools_ids'];
const legacyFourthPinPrefsKey = 'quick_tools_legacy_4th_pin';

/// First three Home shortcut positions (4th slot is always fixed "More").
const defaultQuickToolIds = <String>[
  'scan_doc',
  'import_photos',
  'merge_pdfs',
];

String _canonicalToolId(String id) => switch (id) {
      'images_to_pdf' => 'import_photos',
      'export_jpg' || 'export_png' => 'pdf_to_images',
      _ => id,
    };

/// Loads the 3 customizable Home shortcut IDs, migrating legacy 4-pin lists
/// without ever displacing the fixed 4th "More" button or defaulting Mask details.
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
    if (deduped.length == 3) break;
  }

  for (final fallback in defaultQuickToolIds) {
    if (deduped.length >= 3) break;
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
    if (clean.length == 3) break;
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

/// Curated 9-tool grid + Scan (which lives on Home/Create) for Tools & Search.
const List<ToolSpec> allTools = [
  // Row 1: PDF tools (Compress, Merge, Sign)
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
    id: 'sign_pdf',
    titleKey: 'signPdfTitle',
    subtitleKey: 'signPdfSub',
    category: ToolCategory.organise,
    icon: Icons.draw_outlined,
    roleColor: ToolRoleColor.edit,
    sourceType: ToolSourceType.document,
    aliases: ['sign', 'signature', 'autograph', 'initials'],
  ),

  // Row 2: Convert (Photos to PDF, PDF to images, Extract text)
  ToolSpec(
    id: 'import_photos',
    titleKey: 'photosToPdf',
    subtitleKey: 'toolSubImagesToPdf',
    category: ToolCategory.convert,
    icon: Icons.photo_library_outlined,
    roleColor: ToolRoleColor.capture,
    aliases: ['gallery', 'images', 'pictures', 'photos', 'jpg to pdf', 'png to pdf', 'create pdf'],
  ),
  ToolSpec(
    id: 'pdf_to_images',
    titleKey: 'pdfToImages',
    subtitleKey: 'toolSubPdfToImages',
    category: ToolCategory.convert,
    icon: Icons.image_outlined,
    roleColor: ToolRoleColor.primary,
    sourceType: ToolSourceType.document,
    aliases: ['jpg', 'jpeg', 'png', 'export image', 'pdf to jpg', 'pdf to png'],
  ),
  ToolSpec(
    id: 'extract_text',
    titleKey: 'extractTextTitle',
    subtitleKey: 'extractTextSub',
    category: ToolCategory.convert,
    icon: Icons.description_outlined,
    roleColor: ToolRoleColor.ocr,
    aliases: ['ocr', 'read image', 'extract text', 'copy text', 'hindi', 'devanagari'],
  ),

  // Row 3: Scan & protect (Scan ID, Scan QR, Protect PDF)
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
    id: 'scan_qr',
    titleKey: 'qr',
    subtitleKey: 'toolSubQr',
    category: ToolCategory.scan,
    icon: Icons.qr_code_scanner_rounded,
    roleColor: ToolRoleColor.capture,
    aliases: ['qr', 'barcode', 'code'],
  ),
  ToolSpec(
    id: 'protect_pdf',
    titleKey: 'pdfPassword',
    subtitleKey: 'toolSubProtectPdf',
    category: ToolCategory.scan,
    icon: Icons.shield_outlined,
    roleColor: ToolRoleColor.protect,
    sourceType: ToolSourceType.document,
    aliases: ['password', 'encrypt', 'protect pdf'],
  ),

  // Home/Create scanner entry (hidden from the 3x3 ToolsScreen grid)
  ToolSpec(
    id: 'scan_doc',
    titleKey: 'scanner',
    subtitleKey: 'toolSubScanDoc',
    category: ToolCategory.scan,
    icon: Icons.document_scanner_outlined,
    roleColor: ToolRoleColor.capture,
    inToolsGrid: false,
    aliases: ['scan', 'camera', 'document', 'auto crop'],
  ),
];

/// Optional utilities kept accessible via Settings / contextual flows,
/// excluded from the primary ToolsScreen grid and Home pins.
const List<ToolSpec> utilityTools = [
  ToolSpec(
    id: 'write_hand',
    titleKey: 'writeByHandTitle',
    subtitleKey: 'writeByHandSub',
    category: ToolCategory.convert,
    icon: Icons.gesture_rounded,
    roleColor: ToolRoleColor.ocr,
    inToolsGrid: false,
  ),
  ToolSpec(
    id: 'solve_math',
    titleKey: 'math',
    subtitleKey: 'toolSubMath',
    category: ToolCategory.convert,
    icon: Icons.calculate_outlined,
    roleColor: ToolRoleColor.ocr,
    inToolsGrid: false,
  ),
];
