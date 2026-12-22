import 'package:material_ui/material_ui.dart';

import '../l10n.dart';
import '../store.dart';
import 'glass_surface.dart';
import 'tokens.dart';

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
  final sameDay = dt.year == now.year && dt.month == now.month && dt.day == now.day;
  final hh = dt.hour.toString().padLeft(2, '0');
  final mm = dt.minute.toString().padLeft(2, '0');
  if (sameDay) return '$hh:$mm';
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
    final sizeText = formatBytes(doc.pdfSizeBytes);
    final dateText = formatDocDate(doc.created);
    final pageCountText = formatPagesCount(doc.pages);
    final metaParts = [
      pageCountText,
      if (sizeText.isNotEmpty) sizeText,
      dateText,
    ];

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
                  style: AppType.toolTitle(context),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 3),
                Text(
                  metaParts.join(' · '),
                  style: AppType.metadata(context),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (doc.tags.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      for (final tag in doc.tags.take(3))
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: tk.raised,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(tag, style: AppType.metadata(context).copyWith(fontSize: 11)),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          if (!selecting && onToggleFavourite != null)
            IconButton(
              onPressed: onToggleFavourite,
              icon: AnimatedSwitcher(
                duration: shouldReduceMotion(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 180),
                child: Icon(
                  doc.favourite ? Icons.star_rounded : Icons.star_outline_rounded,
                  key: ValueKey(doc.favourite),
                  color: doc.favourite ? tk.protect : tk.textSupporting,
                  size: 22,
                ),
              ),
            ),
          if (!selecting && trailing != null) trailing!,
        ],
      );

    if (flat) {
      return InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
          child: rowContent,
        ),
      );
    }

    return GlassSurface(
      onTap: onTap,
      onLongPress: onLongPress,
      fillColor: selected ? tk.primary.withValues(alpha: 0.16) : null,
      borderColor: selected ? tk.primary : null,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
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
    return Stack(
      alignment: Alignment.center,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: Container(
            width: 46,
            height: 60,
            color: tk.primary.withValues(alpha: 0.10),
            child: doc.locked
                ? Icon(Icons.lock_outline_rounded, color: tk.protect, size: 22)
                : (doc.thumb.existsSync()
                    ? Image.file(
                        doc.thumb,
                        width: 46,
                        height: 60,
                        fit: BoxFit.cover,
                        cacheWidth: 120,
                        errorBuilder: (_, _, _) => Icon(Icons.description_outlined, color: tk.textSupporting),
                      )
                    : Icon(Icons.description_outlined, color: tk.textSupporting)),
          ),
        ),
        if (selecting)
          Positioned(
            right: 2,
            bottom: 2,
            child: Container(
              width: 20,
              height: 20,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: selected ? tk.primary : tk.panel.withValues(alpha: 0.9),
                border: Border.all(color: selected ? tk.primary : tk.divider, width: 1.5),
              ),
              child: selected ? Icon(Icons.check_rounded, size: 14, color: tk.onPrimary) : null,
            ),
          ),
      ],
    );
  }
}
