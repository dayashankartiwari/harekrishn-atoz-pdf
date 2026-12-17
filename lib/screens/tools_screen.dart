import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../design/tokens.dart';
import '../l10n.dart';
import '../tools/tool_icon.dart';
import '../tools/tool_registry.dart';

enum _ToolsSection {
  create,
  organise,
  edit,
  readAndConvert,
  protect,
}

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
  final Map<_ToolsSection, GlobalKey> _sectionKeys = {
    for (final s in _ToolsSection.values) s: GlobalKey(),
  };

  String _sectionLabel(_ToolsSection sec) => switch (sec) {
        _ToolsSection.create => t('secCreate'),
        _ToolsSection.organise => t('catOrganise'),
        _ToolsSection.edit => t('edit'),
        _ToolsSection.readAndConvert => t('secReadAndConvert'),
        _ToolsSection.protect => t('catProtect'),
      };

  List<ToolSpec> _toolsFor(_ToolsSection sec) => switch (sec) {
        _ToolsSection.create =>
          allTools.where((t) => t.category == ToolCategory.scan).toList(),
        _ToolsSection.organise =>
          allTools.where((t) => t.category == ToolCategory.organise).toList(),
        _ToolsSection.edit =>
          allTools.where((t) => t.category == ToolCategory.edit).toList(),
        _ToolsSection.readAndConvert => allTools
            .where((t) => t.category == ToolCategory.text || t.category == ToolCategory.convert)
            .toList(),
        _ToolsSection.protect =>
          allTools.where((t) => t.category == ToolCategory.protect).toList(),
      };

  void _jumpTo(_ToolsSection sec) {
    final ctx = _sectionKeys[sec]?.currentContext;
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
    final margin = w < 360 ? 14.0 : 16.0;
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final cols = w >= 760
        ? 4
        : (w < 340 || textScale >= 1.5)
            ? 2
            : 3;

    final nonEmptySections = [
      for (final sec in _ToolsSection.values)
        if (_toolsFor(sec).isNotEmpty) sec,
    ];

    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(margin, 12, margin, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    t('toolsTab'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.pageTitle(context).copyWith(
                      fontSize: 26,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                PopupMenuButton<_ToolsSection>(
                  onSelected: _jumpTo,
                  itemBuilder: (_) => [
                    for (final sec in nonEmptySections)
                      PopupMenuItem(value: sec, child: Text(_sectionLabel(sec))),
                  ],
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          t('jumpTo'),
                          style: AppType.body(context).copyWith(
                            color: tk.primary,
                            fontWeight: FontWeight.w500,
                          ),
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
              padding: EdgeInsets.fromLTRB(margin, 6, margin, widget.bottomClearance),
              children: [
                for (var sIdx = 0; sIdx < nonEmptySections.length; sIdx++) ...[
                  () {
                    final sec = nonEmptySections[sIdx];
                    final tools = _toolsFor(sec);
                    return Column(
                      key: _sectionKeys[sec],
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _sectionLabel(sec),
                          style: AppType.section(context).copyWith(
                            fontSize: 19,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 12),
                        _RoundedToolGrid(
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
                  if (sIdx + 1 < nonEmptySections.length) const SizedBox(height: 22),
                ],
              ],
            ),
          ),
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
    const gutter = 11.0;
    final rows = <Widget>[];
    for (var i = 0; i < tools.length; i += columns) {
      rows.add(
        Padding(
          padding: EdgeInsets.only(bottom: i + columns < tools.length ? gutter : 0),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var c = 0; c < columns; c++) ...[
                  Expanded(
                    child: i + c < tools.length
                        ? _RoundedToolTile(
                            tool: tools[i + c],
                            onTap: () => onTap(tools[i + c]),
                            onLongPress: () => onLongPress(tools[i + c]),
                          )
                        : const SizedBox.shrink(),
                  ),
                  if (c + 1 < columns) const SizedBox(width: gutter),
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

class _RoundedToolTile extends StatefulWidget {
  const _RoundedToolTile({
    required this.tool,
    required this.onTap,
    required this.onLongPress,
  });

  final ToolSpec tool;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  State<_RoundedToolTile> createState() => _RoundedToolTileState();
}

class _RoundedToolTileState extends State<_RoundedToolTile> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    final reduce = shouldReduceMotion(context);
    final label = t(widget.tool.titleKey);

    Widget card = Container(
      decoration: BoxDecoration(
        color: tk.panel,
        borderRadius: BorderRadius.circular(17),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: widget.onTap,
          onLongPress: widget.onLongPress,
          onHighlightChanged: (v) {
            if (_pressed != v && mounted) setState(() => _pressed = v);
          },
          borderRadius: BorderRadius.circular(17),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                ToolIcon(toolId: widget.tool.id, size: 38),
                const SizedBox(height: 10),
                Text(
                  label,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: tk.textPrimary,
                    fontSize: 13,
                    height: 1.25,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    if (!reduce) {
      card = AnimatedScale(
        scale: _pressed ? 0.96 : 1.0,
        duration: const Duration(milliseconds: 90),
        child: card,
      );
    }

    return Semantics(
      button: true,
      label: label,
      child: card,
    );
  }
}
