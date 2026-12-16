import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';

/// The dark "deep water" tokens (documented in CLAUDE.md). Everything drawn on
/// or over the video uses these in both themes, so that monitoring keeps its
/// contrast. Ordinary screens use [AppPalette] through `context.palette`.
abstract final class AppColors {
  /// Scaffold background, deep slate navy.
  static const Color background = Color(0xFF0B1622);

  /// Elevated cards, sheets and bars.
  static const Color surface = Color(0xFF12212F);

  /// Inputs and other controls resting on a [surface].
  static const Color surfaceHigh = Color(0xFF1A2E3F);

  /// The subtle 1 px outline of cards.
  static const Color border = Color(0xFF27404F);

  /// Soft ocean teal: active, selected.
  static const Color accent = Color(0xFF35C6CC);
  static const Color onAccent = Color(0xFF00272A);

  /// Monitoring a pool, nobody in danger. Greener than the [accent] of
  /// controls.
  static const Color safe = Color(0xFF3DDC97);
  static const Color warning = Color(0xFFFFB547);

  /// Level 2 emergencies, coral red.
  static const Color alarm = Color(0xFFF2484F);

  /// Neutral states: out of water, offline, not monitored.
  static const Color neutral = Color(0xFF6B8196);

  /// Standby text: the same slate, light enough to read over video.
  static const Color standby = Color(0xFFB0C2D2);

  /// Backdrop of a latched alarm, dark enough for white text.
  static const Color alarmSurface = Color(0xFF4C1219);

  static const Color textPrimary = Color(0xFFE8F1F6);
  static const Color textSecondary = Color(0xFF9CB1C2);

  /// Translucent backing of anything drawn over video.
  static const Color scrim = Color(0xB80B1622);

  /// Fill of the frosted glass panels floating over the video.
  static const Color glass = Color(0x9912212F);

  /// Their hairline edge.
  static const Color glassBorder = Color(0x33FFFFFF);

  /// The tinted container behind a selected control.
  static const Color accentContainer = Color(0xFF0F4148);
  static const Color onAccentContainer = Color(0xFFC9F3F4);
}

/// The colors of the current theme, light or dark: `context.palette`.
@immutable
class AppPalette extends ThemeExtension<AppPalette> {
  const AppPalette({
    required this.background,
    required this.surface,
    required this.surfaceHigh,
    required this.border,
    required this.accent,
    required this.onAccent,
    required this.accentContainer,
    required this.onAccentContainer,
    required this.safe,
    required this.warning,
    required this.alarm,
    required this.neutral,
    required this.textPrimary,
    required this.textSecondary,
  });

  final Color background;
  final Color surface;
  final Color surfaceHigh;
  final Color border;
  final Color accent;
  final Color onAccent;
  final Color accentContainer;
  final Color onAccentContainer;
  final Color safe;
  final Color warning;
  final Color alarm;
  final Color neutral;
  final Color textPrimary;
  final Color textSecondary;

  static const AppPalette dark = AppPalette(
    background: AppColors.background,
    surface: AppColors.surface,
    surfaceHigh: AppColors.surfaceHigh,
    border: AppColors.border,
    accent: AppColors.accent,
    onAccent: AppColors.onAccent,
    accentContainer: AppColors.accentContainer,
    onAccentContainer: AppColors.onAccentContainer,
    safe: AppColors.safe,
    warning: AppColors.warning,
    alarm: AppColors.alarm,
    neutral: AppColors.neutral,
    textPrimary: AppColors.textPrimary,
    textSecondary: AppColors.textSecondary,
  );

  /// The same hues, darkened until they read on white.
  static const AppPalette light = AppPalette(
    background: Color(0xFFF2F7F9),
    surface: Color(0xFFFFFFFF),
    surfaceHigh: Color(0xFFE8F1F4),
    border: Color(0xFFD3E1E7),
    accent: Color(0xFF0B7A84),
    onAccent: Color(0xFFFFFFFF),
    accentContainer: Color(0xFFCBEAED),
    onAccentContainer: Color(0xFF06424A),
    safe: Color(0xFF147A55),
    warning: Color(0xFF9A5B00),
    alarm: Color(0xFFC62F39),
    neutral: Color(0xFF5F7486),
    textPrimary: Color(0xFF10222F),
    textSecondary: Color(0xFF4E6474),
  );

  @override
  AppPalette copyWith() => this;

  @override
  AppPalette lerp(AppPalette? other, double t) {
    if (other == null) return this;
    Color mix(Color a, Color b) => Color.lerp(a, b, t)!;
    return AppPalette(
      background: mix(background, other.background),
      surface: mix(surface, other.surface),
      surfaceHigh: mix(surfaceHigh, other.surfaceHigh),
      border: mix(border, other.border),
      accent: mix(accent, other.accent),
      onAccent: mix(onAccent, other.onAccent),
      accentContainer: mix(accentContainer, other.accentContainer),
      onAccentContainer: mix(onAccentContainer, other.onAccentContainer),
      safe: mix(safe, other.safe),
      warning: mix(warning, other.warning),
      alarm: mix(alarm, other.alarm),
      neutral: mix(neutral, other.neutral),
      textPrimary: mix(textPrimary, other.textPrimary),
      textSecondary: mix(textSecondary, other.textSecondary),
    );
  }
}

extension PaletteContext on BuildContext {
  AppPalette get palette =>
      Theme.of(this).extension<AppPalette>() ?? AppPalette.dark;
}

abstract final class AppSpacing {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
}

/// Standard animation timings.
abstract final class AppMotion {
  static const Duration fast = Duration(milliseconds: 150);
  static const Duration medium = Duration(milliseconds: 250);
  static const Curve curve = Curves.easeOutCubic;
}

abstract final class AppRadius {
  static const double card = 16;
  static const double control = 12;
  static const double sheet = 24;
  static const double pill = 999;
}

/// Without arguments, the dark theme, which the video screens always use.
/// [arabic] removes letter spacing, which would pull joined letters apart.
ThemeData buildAppTheme({
  Brightness brightness = Brightness.dark,
  bool arabic = false,
}) {
  final palette = brightness == Brightness.dark
      ? AppPalette.dark
      : AppPalette.light;
  final base = ThemeData(useMaterial3: true, brightness: brightness);
  final scheme = ColorScheme(
    brightness: brightness,
    primary: palette.accent,
    onPrimary: palette.onAccent,
    primaryContainer: palette.accentContainer,
    onPrimaryContainer: palette.onAccentContainer,
    secondary: palette.accent,
    onSecondary: palette.onAccent,
    secondaryContainer: palette.accentContainer,
    onSecondaryContainer: palette.onAccentContainer,
    error: palette.alarm,
    onError: Colors.white,
    surface: palette.surface,
    onSurface: palette.textPrimary,
    onSurfaceVariant: palette.textSecondary,
    surfaceContainerLowest: palette.background,
    surfaceContainerLow: palette.surface,
    surfaceContainer: palette.surface,
    surfaceContainerHigh: palette.surfaceHigh,
    surfaceContainerHighest: palette.surfaceHigh,
    outline: palette.neutral,
    outlineVariant: palette.border,
  );
  const controlShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(Radius.circular(AppRadius.control)),
  );
  const buttonText = TextStyle(
    fontSize: 15,
    fontWeight: FontWeight.w700,
    letterSpacing: 0,
  );
  OutlineInputBorder inputBorder(Color color, [double width = 1]) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.control),
        borderSide: BorderSide(color: color, width: width),
      );

  return base.copyWith(
    colorScheme: scheme,
    scaffoldBackgroundColor: palette.background,
    extensions: [palette],
    textTheme: _textTheme(base.textTheme, palette, arabic: arabic),
    appBarTheme: AppBarTheme(
      backgroundColor: palette.background,
      foregroundColor: palette.textPrimary,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      centerTitle: false,
    ),
    cardTheme: CardThemeData(
      color: palette.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: palette.border),
        borderRadius: const BorderRadius.all(Radius.circular(AppRadius.card)),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: palette.surface,
      surfaceTintColor: Colors.transparent,
      indicatorColor: palette.accentContainer,
      height: 68,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => TextStyle(
          fontSize: 12,
          letterSpacing: 0,
          fontWeight: states.contains(WidgetState.selected)
              ? FontWeight.w700
              : FontWeight.w500,
          color: states.contains(WidgetState.selected)
              ? palette.textPrimary
              : palette.textSecondary,
        ),
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: palette.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: palette.border),
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(AppRadius.sheet),
        ),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: palette.surface,
      surfaceTintColor: Colors.transparent,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: palette.surfaceHigh,
      border: inputBorder(palette.border),
      enabledBorder: inputBorder(palette.border),
      focusedBorder: inputBorder(palette.accent, 1.5),
      errorBorder: inputBorder(palette.alarm),
      focusedErrorBorder: inputBorder(palette.alarm, 1.5),
      errorMaxLines: 3,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 48),
        shape: controlShape,
        textStyle: buttonText,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(64, 48),
        side: BorderSide(color: palette.border),
        shape: controlShape,
        textStyle: buttonText,
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        minimumSize: const Size(0, 44),
        side: BorderSide(color: palette.border),
        shape: controlShape,
        textStyle: buttonText.copyWith(fontSize: 14),
      ),
    ),
    chipTheme: base.chipTheme.copyWith(
      backgroundColor: palette.surface,
      side: BorderSide(color: palette.border),
      selectedColor: palette.accentContainer,
      shape: const StadiumBorder(),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: palette.surfaceHigh,
      contentTextStyle: TextStyle(color: palette.textPrimary),
      behavior: SnackBarBehavior.floating,
    ),
    dividerTheme: DividerThemeData(color: palette.border, space: 1),
    listTileTheme: ListTileThemeData(iconColor: palette.accent),
    sliderTheme: SliderThemeData(
      activeTrackColor: palette.accent,
      inactiveTrackColor: palette.border,
      thumbColor: palette.accent,
      overlayColor: palette.accent.withValues(alpha: 0.13),
      valueIndicatorColor: palette.surfaceHigh,
      valueIndicatorTextStyle: TextStyle(color: palette.textPrimary),
      trackHeight: 4,
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? palette.onAccent
            : palette.textSecondary,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? palette.accent
            : palette.surfaceHigh,
      ),
      trackOutlineColor: WidgetStatePropertyAll(palette.border),
    ),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
      },
    ),
  );
}

TextTheme _textTheme(
  TextTheme base,
  AppPalette palette, {
  required bool arabic,
}) {
  final text = base.apply(
    bodyColor: palette.textPrimary,
    displayColor: palette.textPrimary,
  );
  final tuned = text.copyWith(
    titleLarge: text.titleLarge?.copyWith(
      fontSize: 20,
      fontWeight: FontWeight.w700,
    ),
    titleMedium: text.titleMedium?.copyWith(fontWeight: FontWeight.w600),
    labelSmall: text.labelSmall?.copyWith(
      letterSpacing: 1.1,
      fontWeight: FontWeight.w700,
      color: palette.textSecondary,
    ),
    bodyMedium: text.bodyMedium?.copyWith(height: 1.4),
    bodySmall: text.bodySmall?.copyWith(
      color: palette.textSecondary,
      height: 1.4,
    ),
  );
  if (!arabic) return tuned;
  // Material's own sizes carry letter spacing too, so every style is reset.
  TextStyle? joined(TextStyle? style) => style?.copyWith(letterSpacing: 0);
  return tuned.copyWith(
    displayLarge: joined(tuned.displayLarge),
    displayMedium: joined(tuned.displayMedium),
    displaySmall: joined(tuned.displaySmall),
    headlineLarge: joined(tuned.headlineLarge),
    headlineMedium: joined(tuned.headlineMedium),
    headlineSmall: joined(tuned.headlineSmall),
    titleLarge: joined(tuned.titleLarge),
    titleMedium: joined(tuned.titleMedium),
    titleSmall: joined(tuned.titleSmall),
    bodyLarge: joined(tuned.bodyLarge),
    bodyMedium: joined(tuned.bodyMedium),
    bodySmall: joined(tuned.bodySmall),
    labelLarge: joined(tuned.labelLarge),
    labelMedium: joined(tuned.labelMedium),
    labelSmall: joined(tuned.labelSmall),
  );
}
