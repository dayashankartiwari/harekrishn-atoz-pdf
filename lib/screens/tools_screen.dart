import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../design/tokens.dart';
import '../design/sf_icons.dart';
import '../design/n_sheet.dart';
import '../design/n_widgets.dart';
import '../design/scanfam_action_tile.dart';
import '../l10n.dart';
import '../tools/tool_registry.dart';
import '../design/glass_surface.dart' show showGlassSheet;

/// One tile of the Tools grid: a real tool, or one of the four Convert tiles that ask for the source.
class _Tile {
  const _Tile({required this.key, required this.title, required this.icon, this.tool, this.sources = const []});

  final String key;
  final String title;
  final String icon;
  final ToolSpec? tool;
  final List<(String toolId, String labelKey, String icon)> sources;
}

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

  List<_Tile> _tilesFor(ToolCategory cat) {
    if (cat == ToolCategory.convert) {
      return [
        _Tile(key: 'to_pdf', title: t('toPdf'), icon: 'd2pdf', sources: const [
          ('import_photos', 'fromPhotos', 'photos'),
          ('docx_to_pdf', 'fromWord', 'd2pdf'),
          ('text_to_pdf', 'fromText', 'etext'),
        ]),
        _Tile(key: 'to_word', title: t('toWord'), icon: 'i2doc', sources: const [
          ('image_to_docx', 'fromPhotos', 'photos'),
          ('pdf_to_docx', 'fromPdf', 'p2doc'),
          ('text_to_docx', 'fromText', 'etext'),
        ]),
        _Tile(key: 'to_image', title: t('toImage'), icon: 'p2img', sources: const [
          ('pdf_to_images', 'fromPdf', 'p2doc'),
          ('docx_to_images', 'fromWord', 'd2pdf'),
          ('text_to_images', 'fromText', 'etext'),
        ]),
        _Tile(key: 'to_text', title: t('toText'), icon: 'p2doc', sources: const [
          ('extract_text', 'fromPdf', 'p2doc'),
          ('extract_text', 'fromPhotos', 'photos'),
          ('docx_to_text', 'fromWord', 'd2pdf'),
        ]),
      ];
    }
    return [
      for (final tool in allTools)
        if (tool.inToolsGrid && tool.category == cat)
          _Tile(key: tool.id, title: t(tool.titleKey), icon: tool.iconName, tool: tool),
    ];
  }

  void _showSources(_Tile tile) {
    showGlassSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            NSheetTitle(tile.title),
            for (final (toolId, labelKey, icon) in tile.sources)
              NSheetRow(
                sf: icon,
                hue: hueOfTool(tile.key),
                title: t(labelKey),
                onTap: () {
                  Navigator.pop(ctx);
                  final tool = findToolById(toolId);
                  if (tool != null) widget.onRunTool(tool);
                },
              ),
            const SizedBox(height: AppSpace.s8),
          ],
        ),
      ),
    );
  }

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
              leading: SfIcon('star', filled: pinned),
              title: Text(pinned ? t('unpinFromHome') : t('pinToHome')),
              onTap: () {
                Navigator.pop(ctx);
                widget.onTogglePin(tool);
              },
            ),
            if (widget.onShowGuide != null)
              ListTile(
                leading: const SfIcon('help'),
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

    const sections = ToolCategory.values;

    final content = ListView(
      padding: EdgeInsets.fromLTRB(margin, 8, margin, widget.bottomClearance),
      children: [
        if (!widget.embedded)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: IconButton(
              icon: const Icon(Icons.arrow_back_rounded),
              onPressed: () => Navigator.maybePop(context),
            ),
          ),
        NHeader(label: t('toolsLead'), title: t('tools')),
        const SizedBox(height: 16),
        NSearchPill(
          hint: t('findToolHint'),
          onTap: widget.onOpenSearch,
        ),
        for (final cat in sections) ...[
          const SizedBox(height: 16),
          Text(
            _sectionLabel(cat),
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800).copyWith(
              color: AppTokens.of(context).textPrimary,
            ),
          ),
          const SizedBox(height: 10),
          _NToolGrid(
            tiles: _tilesFor(cat),
            textScale: textScale,
            onTap: (tile) {
              HapticFeedback.selectionClick();
              if (tile.tool != null) {
                widget.onRunTool(tile.tool!);
              } else {
                _showSources(tile);
              }
            },
            onLongPress: (tile) {
              if (tile.tool == null) return;
              HapticFeedback.mediumImpact();
              _showToolOptions(tile.tool!);
            },
          ),
        ],
      ],
    );

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(bottom: false, child: content),
    );
  }
}

/// Tools of one group as small glass tiles: four across in every group, same size everywhere.
class _NToolGrid extends StatelessWidget {
  const _NToolGrid({
    required this.tiles,
    required this.textScale,
    required this.onTap,
    required this.onLongPress,
  });

  final List<_Tile> tiles;
  final double textScale;
  final ValueChanged<_Tile> onTap;
  final ValueChanged<_Tile> onLongPress;

  @override
  Widget build(BuildContext context) {
    final tk = AppTokens.of(context);
    return LayoutBuilder(builder: (context, c) {
      if (kScanFamOptionC) {
        final metrics = ScanFamActionGridMetrics.tools(
          maxWidth: c.maxWidth,
          textScale: textScale,
        );
        return Wrap(
          spacing: metrics.horizontalSpacing,
          runSpacing: metrics.verticalSpacing,
          alignment: WrapAlignment.start,
          children: [
            for (final tile in tiles)
              SizedBox(
                width: metrics.tileWidth,
                child: ScanFamActionTile(
                  sfIcon: tile.icon,
                  hue: hueOfTool(tile.key),
                  label: tile.title,
                  metrics: metrics,
                  onTap: () => onTap(tile),
                  onLongPress: () => onLongPress(tile),
                ),
              ),
          ],
        );
      }
      final cols = textScale >= 1.5 ? 3 : 4;
      const gap = 10.0;
      final tileW = (c.maxWidth - gap * (cols - 1)) / cols;
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        alignment: WrapAlignment.start,
        children: [
          for (final tile in tiles)
            SizedBox(
              width: tileW,
              child: Semantics(
                button: true,
                label: tile.title,
                child: NGlass(
                  radius: 24,
                  height: 96,
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  onTap: () => onTap(tile),
                  onLongPress: () => onLongPress(tile),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      NIconTile(sf: tile.icon, hue: hueOfTool(tile.key), size: 36),
                      const SizedBox(height: 6),
                      Text(
                        tile.title,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: tk.textPrimary,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          height: 1.15,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      );
    });
  }
}
