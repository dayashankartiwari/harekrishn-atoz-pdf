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
        ToolCategory.organise => t('pdfTools'),
        ToolCategory.convert => t('catConvert'),
        ToolCategory.scan => t('scanAndProtect'),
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
    final w = MediaQuery.sizeOf(context).width;
    final margin = pageHorizontalMargin(w);
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final cols = w < 340 || textScale >= 1.5 ? 2 : 3;

    const sections = [
      ToolCategory.organise,
      ToolCategory.convert,
      ToolCategory.scan,
    ];

    return Scaffold(
      appBar: AppBar(title: Text(t('toolsTab'))),
      body: ListView(
        padding: EdgeInsets.fromLTRB(margin, 8, margin, widget.bottomClearance),
        children: [
          for (var sIdx = 0; sIdx < sections.length; sIdx++) ...[
            Text(
              _sectionLabel(sections[sIdx]),
              style: AppType.section(context).copyWith(
                fontSize: 17,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 10),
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
            if (sIdx + 1 < sections.length) const SizedBox(height: 20),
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
          padding: EdgeInsets.only(bottom: i + columns < tools.length ? 10 : 0),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var c = 0; c < columns; c++) ...[
                if (c > 0) const SizedBox(width: 10),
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

    Widget tile = Container(
      constraints: const BoxConstraints(minHeight: 104),
      decoration: BoxDecoration(
        color: tk.panel,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: tk.glassBorder),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          ToolIcon(toolId: widget.tool.id, size: 38),
          const SizedBox(height: 8),
          Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: tk.textPrimary,
              fontSize: 12.5,
              height: 1.22,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );

    if (!reduce) {
      tile = AnimatedScale(
        scale: _pressed ? 0.96 : 1.0,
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
        borderRadius: BorderRadius.circular(16),
        child: tile,
      ),
    );
  }
}
