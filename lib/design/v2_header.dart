import 'package:material_ui/material_ui.dart';

import '../l10n.dart';
import 'brand_mark.dart';
import 'tokens.dart';

/// Shared top header: brand mark and name, then a full-width search bar.
class V2AppHeader extends StatelessWidget {
  const V2AppHeader({
    super.key,
    required this.onOpenSearch,
    this.brandTitle = appBrandWorkingName,
  });

  final VoidCallback onOpenSearch;
  final String brandTitle;

  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    final w = MediaQuery.sizeOf(context).width;
    final margin = pageHorizontalMargin(w);

    return SafeArea(
      bottom: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(margin, 10, margin, 8),
        child: Column(
          children: [
            Row(
              children: [
                const BrandMark(size: 36, framed: true),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    brandTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: tk.textPrimary,
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.3,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Semantics(
              button: true,
              label: t('search'),
              child: InkWell(
                onTap: onOpenSearch,
                borderRadius: BorderRadius.circular(26),
                child: Container(
                  height: 50,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  decoration: BoxDecoration(
                    color: tk.panel,
                    borderRadius: BorderRadius.circular(26),
                    border: Border.all(color: tk.glassBorder),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.search_rounded,
                        size: 24,
                        color: tk.textPrimary,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          t('search'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: tk.textSupporting,
                            fontSize: 16,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
