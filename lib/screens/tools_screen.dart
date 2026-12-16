import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../design/tokens.dart';
import '../l10n.dart';
import '../tools/tool_registry.dart';

class ToolsScreen extends StatefulWidget {
  const ToolsScreen({
    super.key,
    required this.quickToolIds,
    required this.bottomClearance,
    required this.onRunTool,
    required this.onTogglePin,
    this.onShowGuide,
  });

  final List<String> quickToolIds;
  final double bottomClearance;
  final ValueChanged<ToolSpec> onRunTool;
  final ValueChanged<ToolSpec> onTogglePin;
  final ValueChanged<ToolSpec>? onShowGuide;

  @override
  State<ToolsScreen> createState() => _ToolsScreenState();
}

class _ToolsScreenState extends State<ToolsScreen> {
  final Map<ToolCategory, GlobalKey> _sectionKeys = {
    for (final c in ToolCategory.values) c: GlobalKey(),
  };

  /// Order matching Revision 02: Create, Organise, Edit, Read and convert, Protect.
  static const _orderedCategories = [
    ToolCategory.scan,
    ToolCategory.organise,
    ToolCategory.edit,
    ToolCategory.text,
    ToolCategory.convert,
    ToolCategory.protect,
  ];

  String _categoryLabel(ToolCategory cat) => switch (cat) {
        ToolCategory.scan => t('secCreate'),
        ToolCategory.organise => t('catOrganise'),
        ToolCategory.edit => t('edit'),
        ToolCategory.text => t('secReadAndConvert'),
        ToolCategory.convert => t('convert'),
        ToolCategory.protect => t('catProtect'),
      };

  void _jumpTo(ToolCategory cat) {
    final ctx = _sectionKeys[cat]?.currentContext;
    if (ctx != null) {
      Scrollable.ensureVisible(
        ctx,
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
      );
    }
  }

  void _showToolOptions(ToolSpec tool) {
    final pinned = widget.quickToolIds.contains(tool.id);
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: Icon(pinned ? Icons.star_rounded : Icons.star_outline_rounded),
              title: Text(pinned ? t('unpinFromHome') : t('pinToHome')),
              onTap: () {
                Navigator.pop(ctx);
                widget.onTogglePin(tool);
              },
            ),
            if (widget.onShowGuide != null)
              ListTile(
                leading: const Icon(Icons.help_outline_rounded),
                title: Text(t('howToUse')),
                onTap: () {
                  Navigator.pop(ctx);
                  widget.onShowGuide!(tool);
                },
              ),
            const SizedBox(height: AppSpace.s8),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    final w = MediaQuery.sizeOf(context).width;
    final margin = pageHorizontalMargin(w);
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final cols = w >= 760
        ? 4
        : (w < 340 || textScale >= 1.5)
            ? 2
            : 3;

    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(margin, AppSpace.s12, margin, AppSpace.s8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    t('toolsTab'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.pageTitle(context),
                  ),
                ),
                PopupMenuButton<ToolCategory>(
                  onSelected: _jumpTo,
                  itemBuilder: (_) => [
                    for (final cat in _orderedCategories)
                      PopupMenuItem(value: cat, child: Text(_categoryLabel(cat))),
                  ],
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          t('jumpTo'),
                          style: AppType.body(context).copyWith(color: tk.primary, fontWeight: FontWeight.w500),
                        ),
                        const SizedBox(width: 4),
                        Icon(Icons.expand_more_rounded, size: 18, color: tk.primary),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              padding: EdgeInsets.fromLTRB(margin, AppSpace.s8, margin, widget.bottomClearance),
              children: [
                for (var sIdx = 0; sIdx < _orderedCategories.length; sIdx++) ...[
                  () {
                    final cat = _orderedCategories[sIdx];
                    final tools = allTools.where((tool) => tool.category == cat).toList();
                    return Column(
                      key: _sectionKeys[cat],
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(_categoryLabel(cat), style: AppType.section(context)),
                        const SizedBox(height: AppSpace.s12),
                        _OpenIconGrid(
                          tools: tools,
                          columns: cols,
                          onTap: (tool) {
                            HapticFeedback.selectionClick();
                            widget.onRunTool(tool);
                          },
                          onLongPress: (tool) {
                            HapticFeedback.mediumImpact();
                            _showToolOptions(tool);
                          },
                        ),
                      ],
                    );
                  }(),
                  if (sIdx + 1 < _orderedCategories.length)
                    const SizedBox(height: AppSpace.s24),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _OpenIconGrid extends StatelessWidget {
  const _OpenIconGrid({
    required this.tools,
    required this.columns,
    required this.onTap,
    required this.onLongPress,
  });

  final List<ToolSpec> tools;
  final int columns;
  final ValueChanged<ToolSpec> onTap;
  final ValueChanged<ToolSpec> onLongPress;

  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    final rows = <Widget>[];
    for (var i = 0; i < tools.length; i += columns) {
      final rowChildren = <Widget>[];
      for (var c = 0; c < columns; c++) {
        final idx = i + c;
        rowChildren.add(
          Expanded(
            child: idx < tools.length
                ? _ToolGridCell(
                    tool: tools[idx],
                    color: tools[idx].resolveColor(tk),
                    onTap: () => onTap(tools[idx]),
                    onLongPress: () => onLongPress(tools[idx]),
                  )
                : const SizedBox.shrink(),
          ),
        );
      }
      rows.add(
        Padding(
          padding: EdgeInsets.only(bottom: i + columns < tools.length ? AppSpace.s16 : 0),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: rowChildren,
          ),
        ),
      );
    }
    return Column(children: rows);
  }
}

class _ToolGridCell extends StatelessWidget {
  const _ToolGridCell({
    required this.tool,
    required this.color,
    required this.onTap,
    required this.onLongPress,
  });

  final ToolSpec tool;
  final Color color;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    return InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      borderRadius: BorderRadius.circular(14),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 84),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(tool.icon, size: 24, color: color),
              ),
              const SizedBox(height: 8),
              Text(
                t(tool.titleKey),
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppType.metadata(context).copyWith(
                  color: tk.textPrimary,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
