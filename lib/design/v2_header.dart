import 'package:material_ui/material_ui.dart';

import '../l10n.dart';
import 'brand_mark.dart';
import 'tokens.dart';

/// Shared V2 top header: Brand mark + wordmark on the left,
/// outlined Search and Settings icon buttons on the right.
class V2AppHeader extends StatelessWidget {
  const V2AppHeader({
    super.key,
    required this.onOpenSearch,
    required this.onOpenSettings,
    this.brandTitle = appBrandWorkingName,
  });

  final VoidCallback onOpenSearch;
  final VoidCallback onOpenSettings;
  final String brandTitle;

  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    final w = MediaQuery.sizeOf(context).width;
    final margin = pageHorizontalMargin(w);

    return SafeArea(
      bottom: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(margin, 10, margin, 6),
        child: Row(
          children: [
            const BrandMark(size: 32, framed: true),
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
            _HeaderIconBtn(
              tooltip: t('search'),
              icon: Icons.search_outlined,
              onTap: onOpenSearch,
            ),
            const SizedBox(width: 8),
            _HeaderIconBtn(
              tooltip: t('settings'),
              icon: Icons.settings_outlined,
              onTap: onOpenSettings,
            ),
          ],
        ),
      ),
    );
  }
}

class _HeaderIconBtn extends StatelessWidget {
  const _HeaderIconBtn({
    required this.tooltip,
    required this.icon,
    required this.onTap,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        label: tooltip,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            child: Center(
              child: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: tk.panel,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: tk.glassBorder),
                ),
                child: Icon(icon, size: 21, color: tk.textPrimary),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
