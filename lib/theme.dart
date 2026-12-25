import 'package:flutter/material.dart';

/// Colours with a meaning in this app. Quick and slow are only used for marks
/// (stones, bars, dots); text always uses ink or soft.
class Tones extends ThemeExtension<Tones> {
  const Tones({
    required this.page,
    required this.hero,
    required this.card,
    required this.ink,
    required this.soft,
    required this.line,
    required this.quick,
    required this.slow,
  });

  final Color page, hero, card, ink, soft, line, quick, slow;

  static const light = Tones(
    page: Color(0xFFE6EDF1),
    hero: Color(0xFFC1D2DA),
    card: Color(0xFFFFFFFF),
    ink: Color(0xFF14283C),
    soft: Color(0xFF415466),
    line: Color(0xFFDCE4E9),
    quick: Color(0xFFD9562B),
    slow: Color(0xFF00866F),
  );
  static const dark = Tones(
    page: Color(0xFF0D1B2A),
    hero: Color(0xFF1B3147),
    card: Color(0xFF15263A),
    ink: Color(0xFFE8F0F4),
    soft: Color(0xFFA6B7C5),
    line: Color(0xFF29405A),
    quick: Color(0xFFE8704A),
    slow: Color(0xFF1F9E8B),
  );

  Color of(bool isQuick) => isQuick ? quick : slow;

  @override
  Tones copyWith() => this;
  @override
  Tones lerp(Tones? other, double t) => t < 0.5 || other == null ? this : other;
}

extension ToneContext on BuildContext {
  Tones get tones => Theme.of(this).extension<Tones>()!;
  TextTheme get text => Theme.of(this).textTheme;
}

ThemeData buildTheme(Brightness brightness) {
  final t = brightness == Brightness.light ? Tones.light : Tones.dark;
  final scheme = ColorScheme.fromSeed(seedColor: const Color(0xFF14283C), brightness: brightness).copyWith(
    primary: t.ink,
    onPrimary: t.page,
    secondary: t.ink,
    onSecondary: t.page,
    secondaryContainer: t.hero,
    onSecondaryContainer: t.ink,
    surface: t.page,
    onSurface: t.ink,
    onSurfaceVariant: t.soft,
    surfaceContainerLowest: t.card,
    surfaceContainerLow: t.card,
    surfaceContainer: t.card,
    surfaceContainerHigh: t.card,
    surfaceContainerHighest: t.line,
    outline: t.soft,
    outlineVariant: t.line,
    surfaceTint: Colors.transparent,
  );
  TextStyle head(double size) =>
      TextStyle(fontFamily: 'Nunito', fontWeight: FontWeight.w900, fontSize: size, height: 1.2, color: t.ink);
  TextStyle body(double size, [FontWeight w = FontWeight.w400, Color? c]) =>
      TextStyle(fontFamily: 'DMSans', fontWeight: w, fontSize: size, height: 1.4, color: c ?? t.ink);
  const pill = StadiumBorder();
  const tall = Size(64, 48);
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: t.page,
    extensions: [t],
    fontFamily: 'DMSans',
    textTheme: TextTheme(
      displayLarge: head(56),
      headlineMedium: head(28),
      titleLarge: head(20),
      titleMedium: body(16, FontWeight.w700),
      bodyLarge: body(16),
      bodyMedium: body(14, FontWeight.w400, t.soft),
      bodySmall: body(13, FontWeight.w400, t.soft),
      labelLarge: body(15, FontWeight.w700),
      labelMedium: body(13, FontWeight.w500),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: t.page,
      foregroundColor: t.ink,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: head(22),
    ),
    filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(minimumSize: tall, shape: pill, textStyle: body(15, FontWeight.w700))),
    outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
            minimumSize: tall, shape: pill, side: BorderSide(color: t.soft), textStyle: body(15, FontWeight.w700))),
    textButtonTheme:
        TextButtonThemeData(style: TextButton.styleFrom(minimumSize: tall, textStyle: body(15, FontWeight.w700))),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: t.page,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
      focusedBorder:
          OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: t.ink, width: 2)),
      hintStyle: body(15, FontWeight.w400, t.soft),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: t.card,
      selectedColor: t.ink,
      side: BorderSide(color: t.line),
      shape: pill,
      showCheckmark: false,
      labelStyle: body(14, FontWeight.w500,
          WidgetStateColor.resolveWith((s) => s.contains(WidgetState.selected) ? t.page : t.ink)),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: t.card,
      indicatorColor: t.hero,
      height: 68,
      labelTextStyle: WidgetStatePropertyAll(body(12, FontWeight.w500)),
    ),
    bottomSheetTheme: BottomSheetThemeData(backgroundColor: t.card, showDragHandle: true, dragHandleColor: t.line),
    dialogTheme: DialogThemeData(backgroundColor: t.card, titleTextStyle: head(20), contentTextStyle: body(15)),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: t.ink,
      contentTextStyle: body(14, FontWeight.w500, t.page),
      actionTextColor: t.page,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    dividerTheme: DividerThemeData(color: t.line, space: 1, thickness: 1),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? t.card : t.soft),
      trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? t.slow : t.line),
    ),
  );
}
