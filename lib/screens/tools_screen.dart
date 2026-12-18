import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../design/tokens.dart';
import '../l10n.dart';
import '../tools/tool_icon.dart';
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
  String _sectionLabel(ToolCategory cat) => switch (cat) {
        ToolCategory.convert => t('catConvert'),
        ToolCategory.edit => t('edit'),
        ToolCategory.protect => t('catProtect'),
        ToolCategory.popular => t('catPopular'),
      };

  List<ToolSpec> _toolsFor(ToolCategory cat) =>
      allTools.where((tool) => tool.inToolsGrid && tool.category == cat).toList();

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
    final cols = w < 340 || textScale >= 1.5 ? 2 : 4;

    const sections = [
      ToolCategory.convert,
      ToolCategory.edit,
      ToolCategory.protect,
      ToolCategory.popular,
    ];

    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF081A38),
        foregroundColor: const Color(0xFFF5F7FF),
        title: Text(
          t('allToolsTitle'),
          style: const TextStyle(color: Color(0xFFF5F7FF), fontSize: 19, fontWeight: FontWeight.w700),
        ),
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(margin, 12, margin, widget.bottomClearance),
        children: [
          for (var sIdx = 0; sIdx < sections.length; sIdx++) ...[
            Container(
              decoration: BoxDecoration(
                color: tk.panel,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: tk.glassBorder),
              ),
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _sectionLabel(sections[sIdx]),
                    style: AppType.section(context).copyWith(
                      fontSize: 16.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 12),
                  _RoundedToolGrid(
                    tools: _toolsFor(sections[sIdx]),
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
              ),
            ),
            if (sIdx + 1 < sections.length) const SizedBox(height: 14),
          ],
        ],
      ),
    );
  }
}

class _RoundedToolGrid extends StatelessWidget {
  const _RoundedToolGrid({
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
    final rows = <Widget>[];
    for (var i = 0; i < tools.length; i += columns) {
      rows.add(
        Padding(
          padding: EdgeInsets.only(bottom: i + columns < tools.length ? 12 : 0),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var c = 0; c < columns; c++) ...[
                if (c > 0) const SizedBox(width: 8),
                Expanded(
                  child: i + c < tools.length
                      ? _ToolGridTile(
                          tool: tools[i + c],
                          onTap: () => onTap(tools[i + c]),
                          onLongPress: () => onLongPress(tools[i + c]),
                        )
                      : const SizedBox.shrink(),
                ),
              ],
            ],
          ),
        ),
      );
    }
    return Column(children: rows);
  }
}

class _ToolGridTile extends StatefulWidget {
  const _ToolGridTile({
    required this.tool,
    required this.onTap,
    required this.onLongPress,
  });

  final ToolSpec tool;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  State<_ToolGridTile> createState() => _ToolGridTileState();
}

class _ToolGridTileState extends State<_ToolGridTile> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    final reduce = shouldReduceMotion(context);
    final label = t(widget.tool.titleKey);

    Widget tile = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ToolIcon(toolId: widget.tool.id, size: 54),
        const SizedBox(height: 7),
        Text(
          label,
          textAlign: TextAlign.center,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: tk.textPrimary,
            fontSize: 12,
            height: 1.2,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );

    if (!reduce) {
      tile = AnimatedScale(
        scale: _pressed ? 0.95 : 1.0,
        duration: const Duration(milliseconds: 90),
        child: tile,
      );
    }

    return Semantics(
      button: true,
      label: label,
      child: InkWell(
        onTap: widget.onTap,
        onLongPress: widget.onLongPress,
        onHighlightChanged: (v) {
          if (_pressed != v && mounted) setState(() => _pressed = v);
        },
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: tile,
        ),
      ),
    );
  }
}
