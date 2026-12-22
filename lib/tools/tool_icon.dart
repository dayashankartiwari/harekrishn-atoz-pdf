import 'package:material_ui/material_ui.dart';

import '../design/platform_icons.dart';
import '../design/tokens.dart';
import 'tool_registry.dart';

/// Icon of a tool: a frosted glass tile with a symbol that matches what the tool does.
/// One table for the whole app, so a tool looks the same in search, the guide and the sheets.
class ToolIcon extends StatelessWidget {
  const ToolIcon({
    super.key,
    required this.toolId,
    this.size = 32,
    this.semanticLabel,
  });

  final String toolId;
  final double size;
  final String? semanticLabel;

  static Map<String, IconData> get iconById => {
    // Get a document in
    'scan_doc': Icons.document_scanner_outlined,
    'take_photo': Icons.photo_camera_outlined,
    'id_card': Icons.badge_outlined,
    'import_photos': photosIcon,
    'images_to_pdf': photosIcon,
    'import_files': Icons.download_outlined,
    'open_file': filesIcon,
    'qr_scan': Icons.qr_code_scanner_rounded,
    'scan_qr': Icons.qr_code_scanner_rounded,
    // Organise pages
    'merge_pdfs': Icons.layers_outlined,
    'split_pdf': Icons.content_cut_outlined,
    'extract_pages': Icons.content_cut_outlined,
    'reorder_pdf': Icons.swap_vert_rounded,
    'reorder_pages': Icons.swap_vert_rounded,
    'compress_pdf': Icons.compress_rounded,
    'edit_pdf': Icons.edit_document,
    'edit_pages': Icons.edit_document,
    'crop': Icons.crop_rounded,
    'rotate': Icons.rotate_right_rounded,
    'enhance': Icons.auto_awesome_outlined,
    // Change the page
    'add_text': Icons.text_fields_rounded,
    'edit_text': Icons.edit_note_rounded,
    'highlight': Icons.highlight_outlined,
    'doodle': Icons.gesture_rounded,
    'sign_pdf': Icons.history_edu_outlined,
    'write_hand': Icons.draw_outlined,
    'add_watermark': Icons.branding_watermark_outlined,
    'watermark': Icons.branding_watermark_outlined,
    'remove_watermark': Icons.layers_clear_outlined,
    // Text and maths
    'extract_text': Icons.text_snippet_outlined,
    'translate': Icons.translate_rounded,
    'rebuild_doc': Icons.dashboard_customize_outlined,
    'solve_math': Icons.calculate_outlined,
    // Save as
    'pdf_to_images': Icons.image_outlined,
    'image_to_docx': Icons.feed_outlined,
    'pdf_to_docx': Icons.file_present_outlined,
    'docx_to_pdf': Icons.picture_as_pdf_outlined,
    'docx_to_images': Icons.collections_outlined,
    'export_jpg': Icons.image_outlined,
    'export_png': Icons.image_outlined,
    'save_text': Icons.text_snippet_outlined,
    'print_pdf': Icons.print_outlined,
    // Privacy
    'lock_pdf': Icons.lock_outline_rounded,
    'protect_pdf': Icons.lock_outline_rounded,
    'unlock_pdf': Icons.lock_open_outlined,
    'mask_details': Icons.visibility_off_outlined,
    'unmask_pdf': Icons.visibility_outlined,
    'find_sensitive': Icons.manage_search_rounded,
    'open_safe': Icons.shield_outlined,
    'app_lock': Icons.fingerprint_rounded,
    'all_tools': Icons.grid_view_outlined,
  };

  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    final icon = iconById[toolId];
    final tint = groupTint(findToolById(toolId)?.category, Theme.of(context).brightness == Brightness.dark, tk.primary);
    assert(icon != null, 'No icon for tool "$toolId"');
    return Semantics(
      label: semanticLabel,
      excludeSemantics: semanticLabel == null,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(size * 0.3),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              tint.withValues(alpha: 0.28),
              tint.withValues(alpha: 0.07),
            ],
          ),
          border: Border.all(color: tint.withValues(alpha: 0.32)),
        ),
        child: Icon(icon ?? Icons.help_outline_rounded, size: size * 0.56, color: tint),
      ),
    );
  }
}

/// One soft colour per tool group, so a group reads at a glance (style N pastel tiles).
Color groupTint(ToolCategory? c, bool dark, Color fallback) => switch (c) {
      ToolCategory.scanAndRead => dark ? const Color(0xFF8EB4FF) : const Color(0xFF3F6BF0),
      ToolCategory.convert => dark ? const Color(0xFFB59CFF) : const Color(0xFF7A56F0),
      ToolCategory.pdfTools => dark ? const Color(0xFF6FD8E8) : const Color(0xFF0E8FA8),
      ToolCategory.markup => dark ? const Color(0xFFFF9CC4) : const Color(0xFFD6347F),
      ToolCategory.protect => dark ? const Color(0xFF7CE0A8) : const Color(0xFF168A55),
      ToolCategory.output => dark ? const Color(0xFFFFC27A) : const Color(0xFFC46A0A),
      _ => fallback,
    };
