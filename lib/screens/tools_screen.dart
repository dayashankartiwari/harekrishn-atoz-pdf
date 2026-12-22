import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../design/tokens.dart';
import '../design/v2_header.dart';
import '../l10n.dart';
import '../tools/tool_icon.dart';
import '../tools/tool_registry.dart';
import '../design/glass_surface.dart' show showGlassSheet;

class ToolsScreen extends StatefulWidget {
  const ToolsScreen({
    super.key,
    required this.quickToolIds,
    required this.bottomClearance,
    required this.onRunTool,
    required this.onTogglePin,
    this.onShowGuide,
    this.embedded = false,
    this.onOpenSearch,
    this.onOpenSettings,
  });

  final List<String> quickToolIds;
  final double bottomClearance;
  final ValueChanged<ToolSpec> onRunTool;
  final ValueChanged<ToolSpec> onTogglePin;
  final ValueChanged<ToolSpec>? onShowGuide;
  final bool embedded;
  final VoidCallback? onOpenSearch;
  final VoidCallback? onOpenSettings;

  @override
  State<ToolsScreen> createState() => _ToolsScreenState();
}

class _ToolsScreenState extends State<ToolsScreen> {
  String _sectionLabel(ToolCategory cat) => switch (cat) {
        ToolCategory.scanAndRead => t('catScanRead'),
        ToolCategory.convert => t('catConvert'),
        ToolCategory.pdfTools => t('pdfTools'),
        ToolCategory.markup => t('catMarkup'),
        ToolCategory.protect => t('catProtect'),
        ToolCategory.output => t('catOutput'),
      };

  List<ToolSpec> _toolsFor(ToolCategory cat) =>
      allTools
          .where(
            (tool) => tool.inToolsGrid && tool.category == cat,
          )
          .toList();

  void _showToolOptions(ToolSpec tool) {
    final pinned = widget.quickToolIds.contains(tool.id);
    showGlassSheet<void>(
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
    final cols = w < 340 || textScale >= 1.8 ? 2 : 3;

    const sections = ToolCategory.values;

    final content = ListView(
      padding: EdgeInsets.fromLTRB(margin, widget.embedded ? 4 : 12, margin, widget.bottomClearance),
      children: [
        if (widget.embedded) ...[
          Text(t('tools'), style: AppType.pageTitle(context)),
          const SizedBox(height: AppSpace.s16),
        ],
        for (var sIdx = 0; sIdx < sections.length; sIdx++) ...[
          Row(children: [
            Container(
              width: 5,
              height: 18,
              decoration: BoxDecoration(
                color: groupTint(sections[sIdx], Theme.of(context).brightness == Brightness.dark, tk.primary),
                borderRadius: BorderRadius.circular(3),
              ),
            ),
            const SizedBox(width: 10),
            Text(_sectionLabel(sections[sIdx]), style: AppType.section(context)),
          ]),
          const SizedBox(height: AppSpace.s12),
          _V2ToolGrid(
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
          if (sIdx + 1 < sections.length) const SizedBox(height: AppSpace.s24),
        ],
      ],
    );

    if (widget.embedded) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          V2AppHeader(
            onOpenSearch: widget.onOpenSearch ?? () {},
          ),
          Expanded(child: content),
        ],
      );
    }

    return Scaffold(
      backgroundColor: tk.canvas,
      appBar: AppBar(
        backgroundColor: tk.canvas,
        foregroundColor: tk.textPrimary,
        title: Text(t('allToolsTitle'), style: AppType.section(context)),
      ),
      body: content,
    );
  }
}

class _V2ToolGrid extends StatelessWidget {
  const _V2ToolGrid({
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
          padding: EdgeInsets.only(bottom: i + columns < tools.length ? AppSpace.s12 : 0),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var c = 0; c < columns; c++) ...[
                  if (c > 0) const SizedBox(width: AppSpace.s12),
                  Expanded(
                    child: i + c < tools.length
                        ? _V2ToolTile(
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
        ),
      );
    }
    return Column(children: rows);
  }
}

class _V2ToolTile extends StatefulWidget {
  const _V2ToolTile({
    required this.tool,
    required this.onTap,
    required this.onLongPress,
  });

  final ToolSpec tool;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  State<_V2ToolTile> createState() => _V2ToolTileState();
}

class _V2ToolTileState extends State<_V2ToolTile> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    final reduce = shouldReduceMotion(context);
    final label = t(widget.tool.titleKey);

    Widget tile = Container(
      constraints: const BoxConstraints(minHeight: 104),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
      decoration: BoxDecoration(
        color: tk.panel,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: tk.glassBorder),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          ToolIcon(toolId: widget.tool.id, size: 46),
          const SizedBox(height: 8),
          Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: tk.textPrimary,
              fontSize: 13,
              height: 1.2,
              fontWeight: FontWeight.w600,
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

    final btn = Semantics(
      button: true,
      label: label,
      child: InkWell(
        onTap: widget.onTap,
        onLongPress: widget.onLongPress,
        onHighlightChanged: (v) {
          if (_pressed != v && mounted) setState(() => _pressed = v);
        },
        borderRadius: BorderRadius.circular(22),
        child: tile,
      ),
    );
    if (reduce) return btn;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeOutCubic,
      builder: (_, v, child) => Opacity(
        opacity: v,
        child: Transform.translate(offset: Offset(0, 14 * (1 - v)), child: child),
      ),
      child: btn,
    );
  }
}
