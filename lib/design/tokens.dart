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

/// Carries the Reduced effects switch down the tree so every surface rebuilds when it is toggled.
class ReducedEffectsScope extends InheritedWidget {
  const ReducedEffectsScope({super.key, required this.reduced, required super.child});

  final bool reduced;

  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ReducedEffectsScope>()?.reduced ??
      reducedEffects.value;

  @override
  bool updateShouldNotify(ReducedEffectsScope old) => old.reduced != reduced;
}

/// True when reduced effects are enabled or the OS requests reduced motion.
bool shouldReduceMotion(BuildContext context) =>
    ReducedEffectsScope.of(context) || MediaQuery.disableAnimationsOf(context);

/// True when live blurs should fall back to opaque surfaces.
bool shouldUseOpaqueFallback(BuildContext context) =>
    ReducedEffectsScope.of(context) || MediaQuery.highContrastOf(context);

/// Fully solid card colour used when effects are reduced (and for dialogs).
Color solidPanelColor(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark ? const Color(0xFF17203F) : const Color(0xFFFFFFFF);

/// Thin edge for solid cards.
Color solidBorderColor(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark ? const Color(0xFF2A3558) : const Color(0xFFD5E0F5);

/// Flat page colour used instead of the gradient when effects are reduced.
Color flatBackgroundColor(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark ? const Color(0xFF0F1A35) : const Color(0xFFF4F7FD);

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
  static const double iconTile = 17;
  static const double card = 26;
  static const double sheet = 32;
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

  // Style N, from the design canvas. Dark: Main_dark. Light: Main.
  static const dark = AppTokens(
    canvas: Color(0xFF0A1226),
    panel: Color(0xB8141E3C),
    raised: Color(0xFF17203F),
    textPrimary: Color(0xFFF4F7FF),
    textSupporting: Color(0xFFA9B6D6),
    divider: Color(0x1FFFFFFF),
    primary: Color(0xFF9DB8FF),
    onPrimary: Color(0xFF0A1226),
    capture: Color(0xFF9DB8FF),
    ocr: Color(0xFF6FE3BA),
    edit: Color(0xFFC0AAFF),
    protect: Color(0xFFFFB871),
    destructive: Color(0xFFFF9DBF),
    glassFill: Color(0xB8141E3C),
    glassBorder: Color(0x29FFFFFF),
    dockFill: Color(0xD1141E3C),
    dockBorder: Color(0x29FFFFFF),
  );

  static const light = AppTokens(
    canvas: Color(0xFFEDF3FF),
    panel: Color(0xC8FFFFFF),
    raised: Color(0xFFEEF1FF),
    textPrimary: Color(0xFF1B2A4E),
    textSupporting: Color(0xFF4A5A80),
    divider: Color(0xFFD5E0F5),
    primary: Color(0xFF4F6BEA),
    onPrimary: Color(0xFFFFFFFF),
    capture: Color(0xFF2F5BD8),
    ocr: Color(0xFF12906A),
    edit: Color(0xFF6B46D8),
    protect: Color(0xFFB85A00),
    destructive: Color(0xFFD6336C),
    glassFill: Color(0x9EFFFFFF),
    glassBorder: Color(0xFFFFFFFF),
    dockFill: Color(0xC7FFFFFF),
    dockBorder: Color(0xFFFFFFFF),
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
