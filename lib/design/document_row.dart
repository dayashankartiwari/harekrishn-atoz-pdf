import 'package:material_ui/material_ui.dart';

import '../l10n.dart';
import '../store.dart';
import 'n_widgets.dart';
import 'tokens.dart';
import 'sf_icons.dart';

String formatPagesCount(int count) =>
    count == 1 ? '1 ${t('pageSingular')}' : '$count ${t('pagesWord')}';

String formatBytes(int? bytes) {
  if (bytes == null || bytes <= 0) return '';
  if (bytes < 1000) return '$bytes B';
  if (bytes < 1000 * 1000) return '${(bytes / 1000).toStringAsFixed(0)} KB';
  return '${(bytes / (1000 * 1000)).toStringAsFixed(1)} MB';
}

String formatDocDate(DateTime dt) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(dt.year, dt.month, dt.day);
  final diff = today.difference(day).inDays;
  if (diff == 0) return t('dateToday');
  if (diff == 1) return t('dateYesterday');
  final mo = dt.month.toString().padLeft(2, '0');
  final dd = dt.day.toString().padLeft(2, '0');
  return '${dt.year}-$mo-$dd';
}

/// Consistent document row with portrait preview (or neutral lock tile),
/// metadata line, optional selection state, and overflow action button.
class DocumentRow extends StatelessWidget {
  const DocumentRow({
    super.key,
    required this.doc,
    required this.pagesLabel,
    required this.onTap,
    this.onLongPress,
    this.selected = false,
    this.selecting = false,
    this.flat = false,
    this.onToggleFavourite,
    this.trailing,
  });

  final ScanDoc doc;
  final String pagesLabel;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final bool selected;
  final bool selecting;
  final bool flat;
  final VoidCallback? onToggleFavourite;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    final dateText = formatDocDate(doc.created);
    final metaParts = [doc.isFile ? (doc.ext ?? '').toUpperCase() : formatPagesCount(doc.pages), dateText];

    final rowContent = Row(
      children: [
        _DocThumb(doc: doc, selected: selected, selecting: selecting),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                doc.name,
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: tk.textPrimary),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 1),
              Text(
                metaParts.join(' · '),
                style: TextStyle(fontSize: 12.5, color: tk.textSupporting),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
        if (!selecting && onToggleFavourite != null && doc.favourite)
          GestureDetector(
            onTap: onToggleFavourite,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: SfIcon('star', color: tk.protect, size: 20),
            ),
          ),
        if (!selecting && trailing != null) trailing!,
      ],
    );

    final fresh = Store.lastSavedId.value == doc.id;
    return NGlass(
      radius: 22,
      height: 64,
      fill: selected
          ? tk.primary.withValues(alpha: 0.18)
          : (fresh ? const Color(0xFF2E9E78).withValues(alpha: 0.16) : null),
      border: fresh ? const Color(0xFF2E9E78) : null,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      onTap: onTap,
      onLongPress: onLongPress,
      child: rowContent,
    );
  }
}

class _DocThumb extends StatelessWidget {
  const _DocThumb({required this.doc, required this.selected, required this.selecting});

  final ScanDoc doc;
  final bool selected;
  final bool selecting;

  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    Widget placeholder() => Container(color: Colors.white);
    return Stack(
      alignment: Alignment.center,
      children: [
        Container(
          width: 36,
          height: 44,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(11),
            border: Border.all(color: dark ? const Color(0x29FFFFFF) : const Color(0xFFD5E0F5)),
          ),
          clipBehavior: Clip.antiAlias,
          child: doc.locked
              ? SfIcon('lock', color: tk.protect, size: 20)
              : doc.isFile
              ? _extBadge(doc.ext ?? '')
              : (doc.thumb.existsSync()
                  ? Image.file(
                      doc.thumb,
                      width: 36,
                      height: 44,
                      fit: BoxFit.cover,
                      cacheWidth: 100,
                      errorBuilder: (_, _, _) => placeholder(),
                    )
                  : placeholder()),
        ),
        if (selecting)
          Positioned(
            right: -2,
            bottom: -2,
            child: Container(
              width: 20,
              height: 20,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: selected ? tk.primary : tk.panel,
                border: Border.all(color: selected ? tk.primary : tk.divider, width: 1.5),
              ),
              child: selected ? Icon(Icons.check_rounded, size: 14, color: tk.onPrimary) : null,
            ),
          ),
      ],
    );
  }
}

/// Small coloured tile with the file type, for items that are not scans.
Widget _extBadge(String ext) {
  final e = ext.toLowerCase();
  final color = switch (e) {
    'docx' || 'doc' => const Color(0xFF4C7FD5),
    'xlsx' || 'xls' => const Color(0xFF2E9E78),
    'pptx' || 'ppt' => const Color(0xFFD9822B),
    'txt' => const Color(0xFF7A4CD5),
    'jpg' || 'jpeg' || 'png' => const Color(0xFFC9A21B),
    _ => const Color(0xFF6B7794),
  };
  return Container(
    color: color,
    alignment: Alignment.center,
    child: Text(e.toUpperCase(), style: const TextStyle(color: Colors.white, fontSize: 9.5, fontWeight: FontWeight.w800)),
  );
}
