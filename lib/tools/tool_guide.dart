import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../design/tokens.dart';
import '../l10n.dart';
import 'tool_icon.dart';

const _seenKey = 'tool_guides_seen_v1';
const _disabledKey = 'tool_guides_disabled';

class ToolGuideSpec {
  const ToolGuideSpec({
    required this.id,
    required this.titleKey,
    required this.summaryKey,
    required this.stepsKeys,
    required this.ctaKey,
    this.version = 1,
  });

  final String id;
  final String titleKey;
  final String summaryKey;
  final List<String> stepsKeys;
  final String ctaKey;
  final int version;

  String get storageToken => '$id:$version';
}

const Map<String, ToolGuideSpec> toolGuides = {
  'extract_text': ToolGuideSpec(
    id: 'extract_text',
    titleKey: 'extractTextTitle',
    summaryKey: 'guideExtractSummary',
    stepsKeys: ['guideExtractStep1', 'guideExtractStep2'],
    ctaKey: 'guideExtractCta',
  ),
  'merge_pdfs': ToolGuideSpec(
    id: 'merge_pdfs',
    titleKey: 'mergePdfTitle',
    summaryKey: 'guideMergeSummary',
    stepsKeys: ['guideMergeStep1', 'guideMergeStep2'],
    ctaKey: 'guideMergeCta',
  ),
  'compress_pdf': ToolGuideSpec(
    id: 'compress_pdf',
    titleKey: 'compressPdfTitle',
    summaryKey: 'guideCompressSummary',
    stepsKeys: ['guideCompressStep1', 'guideCompressStep2'],
    ctaKey: 'guideCompressCta',
  ),
  'sign_pdf': ToolGuideSpec(
    id: 'sign_pdf',
    titleKey: 'signPdfTitle',
    summaryKey: 'guideSignSummary',
    stepsKeys: ['guideSignStep1', 'guideSignStep2'],
    ctaKey: 'guideSignCta',
  ),
  'mask_details': ToolGuideSpec(
    id: 'mask_details',
    titleKey: 'maskDetailsTitle',
    summaryKey: 'guideMaskSummary',
    stepsKeys: ['guideMaskStep1', 'guideMaskStep2'],
    ctaKey: 'guideMaskCta',
  ),
  'crop': ToolGuideSpec(
    id: 'crop',
    titleKey: 'crop',
    summaryKey: 'guideCropSummary',
    stepsKeys: ['guideCropStep1'],
    ctaKey: 'gotIt',
  ),
  'filters': ToolGuideSpec(
    id: 'filters',
    titleKey: 'filters',
    summaryKey: 'guideFiltersSummary',
    stepsKeys: ['guideFiltersStep1'],
    ctaKey: 'guideFiltersCta',
  ),
};

Future<void> resetAllToolGuides() async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.remove(_seenKey);
  await prefs.setBool(_disabledKey, false);
}

Future<bool> areToolGuidesDisabled() async {
  final prefs = await SharedPreferences.getInstance();
  return prefs.getBool(_disabledKey) ?? false;
}

Future<void> setToolGuidesDisabled(bool disabled) async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.setBool(_disabledKey, disabled);
}

bool _guideSheetOpen = false;

/// Shows a contextual first-use guide once per tool (unless skipped/disabled).
/// Returns true when the caller should proceed with the tool, false if cancelled/dismissed.
Future<bool> maybeShowToolGuide(
  BuildContext context, {
  required String toolId,
  required String fallbackTitle,
  required String fallbackSummary,
  required IconData icon,
  required Color accentColor,
  bool force = false,
}) async {
  if (_guideSheetOpen) return false;
  final prefs = await SharedPreferences.getInstance();
  if (!force && (prefs.getBool(_disabledKey) ?? false)) return true;

  final spec = toolGuides[toolId];
  final token = spec?.storageToken ?? '$toolId:1';
  final seen = prefs.getStringList(_seenKey) ?? const <String>[];
  if (!force && seen.contains(token)) return true;
  if (!context.mounted) return false;

  _guideSheetOpen = true;
  var disableAll = false;
  try {
    final result = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) {
          final tk = AppTokens.of(ctx);
          final title = spec != null ? t(spec.titleKey) : fallbackTitle;
          final summary = spec != null ? t(spec.summaryKey) : fallbackSummary;
          final cta = spec != null ? t(spec.ctaKey) : t('gotIt');
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(AppSpace.s20, 0, AppSpace.s20, AppSpace.s20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: tk.raised,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Center(child: ToolIcon(toolId: toolId, size: 28)),
                      ),
                      const SizedBox(width: AppSpace.s12),
                      Expanded(child: Text(title, style: AppType.section(ctx))),
                    ],
                  ),
                  const SizedBox(height: AppSpace.s12),
                  Text(summary, style: AppType.body(ctx)),
                  if (spec != null && spec.stepsKeys.isNotEmpty) ...[
                    const SizedBox(height: AppSpace.s12),
                    for (var i = 0; i < spec.stepsKeys.length; i++)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${i + 1}. ',
                              style: AppType.metadata(ctx).copyWith(
                                color: accentColor,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Expanded(
                              child: Text(t(spec.stepsKeys[i]), style: AppType.metadata(ctx)),
                            ),
                          ],
                        ),
                      ),
                  ],
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    value: disableAll,
                    title: Text(t('dontShowTips'), style: AppType.metadata(ctx)),
                    onChanged: (v) => setSheet(() => disableAll = v ?? false),
                  ),
                  const SizedBox(height: AppSpace.s8),
                  Row(
                    children: [
                      TextButton(
                        onPressed: () => Navigator.pop(ctx, 'skip'),
                        child: Text(t('skip')),
                      ),
                      const Spacer(),
                      FilledButton(
                        onPressed: () => Navigator.pop(ctx, 'go'),
                        style: FilledButton.styleFrom(
                          backgroundColor: tk.primary,
                          foregroundColor: tk.onPrimary,
                        ),
                        child: Text(cta),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );

    if (result == 'go' || result == 'skip') {
      if (disableAll) {
        await prefs.setBool(_disabledKey, true);
      } else if (!seen.contains(token)) {
        await prefs.setStringList(_seenKey, [...seen, token]);
      }
      return true;
    }
    return false;
  } finally {
    _guideSheetOpen = false;
  }
}
