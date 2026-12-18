import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

/// Shared illustrated SVG icon mapper keyed by stable tool ID.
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

  static const Map<String, String> assetById = {
    'scan_doc': 'assets/icons/scan_doc.svg',
    'take_photo': 'assets/icons/take_photo.svg',
    'id_card': 'assets/icons/id_card.svg',
    'import_photos': 'assets/icons/import_photos.svg',
    'images_to_pdf': 'assets/icons/import_photos.svg',
    'pdf_to_images': 'assets/icons/export_jpg.svg',
    'open_file': 'assets/icons/open_file.svg',
    'scan_qr': 'assets/icons/scan_qr.svg',
    'merge_pdfs': 'assets/icons/merge_pdfs.svg',
    'extract_pages': 'assets/icons/extract_pages.svg',
    'reorder_pages': 'assets/icons/reorder_pages.svg',
    'compress_pdf': 'assets/icons/compress_pdf.svg',
    'edit_pages': 'assets/icons/edit_pages.svg',
    'crop': 'assets/icons/crop.svg',
    'rotate': 'assets/icons/rotate.svg',
    'enhance': 'assets/icons/enhance.svg',
    'add_text': 'assets/icons/add_text.svg',
    'edit_text': 'assets/icons/edit_text.svg',
    'highlight': 'assets/icons/highlight.svg',
    'sign_pdf': 'assets/icons/sign_pdf.svg',
    'watermark': 'assets/icons/watermark.svg',
    'extract_text': 'assets/icons/extract_text.svg',
    'translate': 'assets/icons/translate.svg',
    'rebuild_doc': 'assets/icons/rebuild_doc.svg',
    'write_hand': 'assets/icons/write_hand.svg',
    'solve_math': 'assets/icons/solve_math.svg',
    'export_jpg': 'assets/icons/export_jpg.svg',
    'export_png': 'assets/icons/export_png.svg',
    'save_text': 'assets/icons/save_text.svg',
    'protect_pdf': 'assets/icons/protect_pdf.svg',
    'unlock_pdf': 'assets/icons/unlock_pdf.svg',
    'mask_details': 'assets/icons/mask_details.svg',
    'unmask_pdf': 'assets/icons/unmask_pdf.svg',
    'find_sensitive': 'assets/icons/find_sensitive.svg',
    'open_safe': 'assets/icons/open_safe.svg',
    'app_lock': 'assets/icons/app_lock.svg',
    'print_pdf': 'assets/icons/print_pdf.svg',
    'all_tools': 'assets/icons/all_tools.svg',
  };

  @override
  Widget build(BuildContext context) {
    final path = assetById[toolId] ?? 'assets/icons/all_tools.svg';
    return SvgPicture.asset(
      path,
      width: size,
      height: size,
      semanticsLabel: semanticLabel,
      excludeFromSemantics: semanticLabel == null,
    );
  }
}
