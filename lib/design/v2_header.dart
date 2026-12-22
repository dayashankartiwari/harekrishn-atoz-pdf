import 'package:material_ui/material_ui.dart';

import '../l10n.dart';
import 'brand_mark.dart';
import 'n_widgets.dart';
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
                const BrandMark(size: 38),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    brandTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: tk.textPrimary,
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.3,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            NSearchPill(hint: t('search'), onTap: onOpenSearch),
          ],
        ),
      ),
    );
  }
}
