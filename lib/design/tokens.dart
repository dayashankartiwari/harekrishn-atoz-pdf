import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

const reducedEffectsKey = 'reduced_effects';
const appBrandWorkingName = 'ScanFam';

/// User preference to disable live blurs and non-essential motion.
final ValueNotifier<bool> reducedEffects = ValueNotifier(false);

Future<void> setReducedEffects(bool value) async {
  reducedEffects.value = value;
  (await SharedPreferences.getInstance()).setBool(reducedEffectsKey, value);
}

/// True when reduced effects are enabled or the OS requests reduced motion.
bool shouldReduceMotion(BuildContext context) =>
    reducedEffects.value || MediaQuery.disableAnimationsOf(context);

/// True when live blurs should fall back to opaque surfaces.
bool shouldUseOpaqueFallback(BuildContext context) =>
    reducedEffects.value || MediaQuery.highContrastOf(context);

/// Responsive horizontal margin: 16 below 360dp, 20 on standard phones.
double pageHorizontalMargin(double width) => width < 360 ? 16.0 : 20.0;

/// Bottom clearance needed so scrollable content never hides behind the floating dock.
double floatingDockClearance(BuildContext context) =>
    FloatingDockMetrics.bodyHeight +
    16.0 +
    MediaQuery.paddingOf(context).bottom;

abstract final class FloatingDockMetrics {
  static const double horizontalInset = 0.0;
  static const double bottomGap = 0.0;
  static const double bodyHeight = 68.0;
  static const double scanButtonSize = 54.0;
  static const double rise = 0.0;
}

abstract final class AppSpace {
  static const double s4 = 4;
  static const double s8 = 8;
  static const double s12 = 12;
  static const double s16 = 16;
  static const double s20 = 20;
  static const double s24 = 24;
  static const double s32 = 32;
}

abstract final class AppRadius {
  static const double iconTile = 12;
  static const double card = 18;
  static const double sheet = 24;
}

/// Semantic colour & surface tokens for dark ink and light paper themes.
@immutable
class AppTokens extends ThemeExtension<AppTokens> {
  const AppTokens({
    required this.canvas,
    required this.panel,
    required this.raised,
    required this.textPrimary,
    required this.textSupporting,
    required this.divider,
    required this.primary,
    required this.onPrimary,
    required this.capture,
    required this.ocr,
    required this.edit,
    required this.protect,
    required this.destructive,
    required this.glassFill,
    required this.glassBorder,
    required this.dockFill,
    required this.dockBorder,
  });

  final Color canvas;
  final Color panel;
  final Color raised;
  final Color textPrimary;
  final Color textSupporting;
  final Color divider;
  final Color primary;
  final Color onPrimary;
  final Color capture;
  final Color ocr;
  final Color edit;
  final Color protect;
  final Color destructive;
  final Color glassFill;
  final Color glassBorder;
  final Color dockFill;
  final Color dockBorder;

  static const dark = AppTokens(
    canvas: Color(0xFF0A1330),
    panel: Color(0xFF14204A),
    raised: Color(0xFF1B2A5E),
    textPrimary: Color(0xFFF5F1E6),
    textSupporting: Color(0xFF9AA6CC),
    divider: Color(0xFF24336E),
    primary: Color(0xFFE6C887),
    onPrimary: Color(0xFF0A1330),
    capture: Color(0xFFE6C887),
    ocr: Color(0xFF5EEAD4),
    edit: Color(0xFFB8C4FF),
    protect: Color(0xFFE6C887),
    destructive: Color(0xFFFF7A85),
    glassFill: Color(0xEB14204A),
    glassBorder: Color(0x22FFFFFF),
    dockFill: Color(0xF50F1938),
    dockBorder: Color(0x1EFFFFFF),
  );

  static const light = AppTokens(
    canvas: Color(0xFFFBF8F1),
    panel: Color(0xFFFFFFFF),
    raised: Color(0xFFEEE8D8),
    textPrimary: Color(0xFF0A1330),
    textSupporting: Color(0xFF6B7390),
    divider: Color(0xFFE3DDCB),
    primary: Color(0xFF1B2A6B),
    onPrimary: Color(0xFFFFFFFF),
    capture: Color(0xFF1B2A6B),
    ocr: Color(0xFF0F766E),
    edit: Color(0xFF3B4FA8),
    protect: Color(0xFF8A6A1F),
    destructive: Color(0xFFC82333),
    glassFill: Color(0xF5FFFFFF),
    glassBorder: Color(0xFFE3DDCB),
    dockFill: Color(0xFAFFFFFF),
    dockBorder: Color(0xFFE3DDCB),
  );

  static AppTokens of(BuildContext context) =>
      Theme.of(context).extension<AppTokens>() ??
      (Theme.of(context).brightness == Brightness.dark ? dark : light);

  @override
  AppTokens copyWith({
    Color? canvas,
    Color? panel,
    Color? raised,
    Color? textPrimary,
    Color? textSupporting,
    Color? divider,
    Color? primary,
    Color? onPrimary,
    Color? capture,
    Color? ocr,
    Color? edit,
    Color? protect,
    Color? destructive,
    Color? glassFill,
    Color? glassBorder,
    Color? dockFill,
    Color? dockBorder,
  }) =>
      AppTokens(
        canvas: canvas ?? this.canvas,
        panel: panel ?? this.panel,
        raised: raised ?? this.raised,
        textPrimary: textPrimary ?? this.textPrimary,
        textSupporting: textSupporting ?? this.textSupporting,
        divider: divider ?? this.divider,
        primary: primary ?? this.primary,
        onPrimary: onPrimary ?? this.onPrimary,
        capture: capture ?? this.capture,
        ocr: ocr ?? this.ocr,
        edit: edit ?? this.edit,
        protect: protect ?? this.protect,
        destructive: destructive ?? this.destructive,
        glassFill: glassFill ?? this.glassFill,
        glassBorder: glassBorder ?? this.glassBorder,
        dockFill: dockFill ?? this.dockFill,
        dockBorder: dockBorder ?? this.dockBorder,
      );

  @override
  AppTokens lerp(ThemeExtension<AppTokens>? other, double t) {
    if (other is! AppTokens) return this;
    return AppTokens(
      canvas: Color.lerp(canvas, other.canvas, t)!,
      panel: Color.lerp(panel, other.panel, t)!,
      raised: Color.lerp(raised, other.raised, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSupporting: Color.lerp(textSupporting, other.textSupporting, t)!,
      divider: Color.lerp(divider, other.divider, t)!,
      primary: Color.lerp(primary, other.primary, t)!,
      onPrimary: Color.lerp(onPrimary, other.onPrimary, t)!,
      capture: Color.lerp(capture, other.capture, t)!,
      ocr: Color.lerp(ocr, other.ocr, t)!,
      edit: Color.lerp(edit, other.edit, t)!,
      protect: Color.lerp(protect, other.protect, t)!,
      destructive: Color.lerp(destructive, other.destructive, t)!,
      glassFill: Color.lerp(glassFill, other.glassFill, t)!,
      glassBorder: Color.lerp(glassBorder, other.glassBorder, t)!,
      dockFill: Color.lerp(dockFill, other.dockFill, t)!,
      dockBorder: Color.lerp(dockBorder, other.dockBorder, t)!,
    );
  }
}

/// Type scale tokens matching the design spec (respects system text scaling).
abstract final class AppType {
  static TextStyle pageTitle(BuildContext context) => TextStyle(
        fontSize: 29,
        height: 35 / 29,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.4,
        color: AppTokens.of(context).textPrimary,
      );

  static TextStyle section(BuildContext context) => TextStyle(
        fontSize: 20,
        height: 26 / 20,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.2,
        color: AppTokens.of(context).textPrimary,
      );

  static TextStyle toolTitle(BuildContext context) => TextStyle(
        fontSize: 16,
        height: 22 / 16,
        fontWeight: FontWeight.w600,
        color: AppTokens.of(context).textPrimary,
      );

  static TextStyle body(BuildContext context) => TextStyle(
        fontSize: 16,
        height: 22 / 16,
        fontWeight: FontWeight.w400,
        color: AppTokens.of(context).textPrimary,
      );

  static TextStyle metadata(BuildContext context) => TextStyle(
        fontSize: 13.5,
        height: 18 / 13.5,
        fontWeight: FontWeight.w400,
        color: AppTokens.of(context).textSupporting,
      );

  static TextStyle nav(BuildContext context, {bool active = false}) {
    final tk = AppTokens.of(context);
    return TextStyle(
      fontSize: 12,
      height: 16 / 12,
      fontWeight: active ? FontWeight.w600 : FontWeight.w500,
      color: active ? tk.primary : tk.textSupporting,
    );
  }
}
