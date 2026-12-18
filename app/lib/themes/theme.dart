import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:my_platform/themes/tokens.dart';

/// Tema "Grafite azul" (Material 3). O escuro é o principal; o claro acompanha
/// o tema do sistema. Os valores vêm de `tokens.dart`.
class CustomTheme {
  static ThemeData darkThemeData() => _build(_darkScheme, HhubColors.dark);

  static ThemeData lightThemeData() => _build(_lightScheme, HhubColors.light);

  /// No celular os títulos e números grandes encolhem (ver `MaterialApp.builder`).
  static TextTheme compactTextTheme(TextTheme t) {
    return t.copyWith(
      displaySmall: t.displaySmall?.copyWith(fontSize: 32, height: 40 / 32),
      headlineMedium: t.headlineMedium?.copyWith(fontSize: 26, height: 32 / 26),
      headlineSmall: t.headlineSmall?.copyWith(fontSize: 24, height: 32 / 24),
    );
  }

  static const _darkScheme = ColorScheme(
    brightness: Brightness.dark,
    primary: HhubPalette.darkPrimary,
    onPrimary: HhubPalette.darkOnPrimary,
    primaryContainer: HhubPalette.darkPrimaryContainer,
    onPrimaryContainer: HhubPalette.darkOnPrimaryContainer,
    secondary: HhubPalette.darkSecondary,
    onSecondary: HhubPalette.darkOnSecondary,
    secondaryContainer: HhubPalette.darkSecondaryContainer,
    onSecondaryContainer: HhubPalette.darkOnSecondaryContainer,
    error: HhubPalette.darkError,
    onError: HhubPalette.darkOnError,
    errorContainer: HhubPalette.darkErrorContainer,
    onErrorContainer: HhubPalette.darkOnErrorContainer,
    surface: HhubPalette.darkSurface,
    onSurface: HhubPalette.darkOnSurface,
    onSurfaceVariant: HhubPalette.darkOnSurfaceVariant,
    surfaceContainerLowest: Color(0xFF0A0C0D),
    surfaceContainerLow: HhubPalette.darkSurfaceContainerLow,
    surfaceContainer: HhubPalette.darkSurfaceContainer,
    surfaceContainerHigh: HhubPalette.darkSurfaceContainerHigh,
    surfaceContainerHighest: HhubPalette.darkSurfaceContainerHighest,
    outline: HhubPalette.darkOutline,
    outlineVariant: HhubPalette.darkOutlineVariant,
    inverseSurface: HhubPalette.darkInverseSurface,
    onInverseSurface: HhubPalette.darkOnInverseSurface,
    inversePrimary: HhubPalette.darkInversePrimary,
    scrim: HhubPalette.darkScrim,
    shadow: Colors.black,
    surfaceTint: Colors.transparent,
  );

  static const _lightScheme = ColorScheme(
    brightness: Brightness.light,
    primary: HhubPalette.lightPrimary,
    onPrimary: HhubPalette.lightOnPrimary,
    primaryContainer: HhubPalette.lightPrimaryContainer,
    onPrimaryContainer: HhubPalette.lightOnPrimaryContainer,
    secondary: HhubPalette.lightSecondary,
    onSecondary: HhubPalette.lightOnSecondary,
    secondaryContainer: HhubPalette.lightSecondaryContainer,
    onSecondaryContainer: HhubPalette.lightOnSecondaryContainer,
    error: HhubPalette.lightError,
    onError: HhubPalette.lightOnError,
    errorContainer: HhubPalette.lightErrorContainer,
    onErrorContainer: HhubPalette.lightOnErrorContainer,
    surface: HhubPalette.lightSurface,
    onSurface: HhubPalette.lightOnSurface,
    onSurfaceVariant: HhubPalette.lightOnSurfaceVariant,
    surfaceContainerLowest: Color(0xFFFFFFFF),
    surfaceContainerLow: HhubPalette.lightSurfaceContainerLow,
    surfaceContainer: HhubPalette.lightSurfaceContainer,
    surfaceContainerHigh: HhubPalette.lightSurfaceContainerHigh,
    surfaceContainerHighest: HhubPalette.lightSurfaceContainerHighest,
    outline: HhubPalette.lightOutline,
    outlineVariant: HhubPalette.lightOutlineVariant,
    inverseSurface: HhubPalette.lightInverseSurface,
    onInverseSurface: HhubPalette.lightOnInverseSurface,
    inversePrimary: HhubPalette.lightInversePrimary,
    scrim: HhubPalette.lightScrim,
    shadow: Colors.black,
    surfaceTint: Colors.transparent,
  );

  static TextStyle _style(double size, double lineHeight, FontWeight weight,
      {double letterSpacing = 0, bool tabular = false}) {
    return TextStyle(
      fontSize: size,
      height: lineHeight / size,
      fontWeight: weight,
      letterSpacing: letterSpacing,
      fontFeatures: tabular ? const [FontFeature.tabularFigures()] : null,
    );
  }

  /// Escala tipográfica (tamanhos de desktop). Números de dinheiro usam
  /// displaySmall (grande) e headlineSmall (médio), com algarismos tabulares.
  static TextTheme _textTheme(ColorScheme cs) {
    final base = TextTheme(
      displaySmall: _style(44, 52, FontWeight.w600, letterSpacing: -0.88, tabular: true),
      headlineMedium: _style(32, 40, FontWeight.w600, letterSpacing: -0.64),
      headlineSmall: _style(28, 36, FontWeight.w600, letterSpacing: -0.56, tabular: true),
      titleLarge: _style(20, 28, FontWeight.w600),
      titleMedium: _style(16, 24, FontWeight.w600),
      titleSmall: _style(14, 20, FontWeight.w600),
      bodyLarge: _style(15, 22, FontWeight.w400),
      bodyMedium: _style(14, 20, FontWeight.w400),
      bodySmall: _style(13, 18, FontWeight.w400),
      labelLarge: _style(14, 20, FontWeight.w600),
      labelMedium: _style(13, 16, FontWeight.w500),
      labelSmall: _style(11, 16, FontWeight.w600, letterSpacing: 0.88),
    ).apply(bodyColor: cs.onSurface, displayColor: cs.onSurface);

    // Legendas e textos de ajuda ficam no tom secundário.
    return GoogleFonts.interTextTheme(
      base.copyWith(bodySmall: base.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
    );
  }

  static ThemeData _build(ColorScheme cs, HhubColors x) {
    final text = _textTheme(cs);
    final controlShape = RoundedRectangleBorder(borderRadius: Radii.all(Radii.control));
    const buttonSize = Size(64, 44);
    const buttonPadding = EdgeInsets.symmetric(horizontal: 20);

    OutlineInputBorder inputBorder(Color color, [double width = 1]) => OutlineInputBorder(
          borderRadius: Radii.all(Radii.control),
          borderSide: BorderSide(color: color, width: width),
        );

    return ThemeData(
      useMaterial3: true,
      brightness: cs.brightness,
      colorScheme: cs,
      textTheme: text,
      extensions: [x],
      scaffoldBackgroundColor: cs.surface,
      canvasColor: cs.surface,
      cardColor: cs.surfaceContainer,
      dividerColor: cs.outlineVariant,
      splashFactory: InkRipple.splashFactory,
      iconTheme: IconThemeData(color: cs.onSurface, size: 20),
      appBarTheme: AppBarTheme(
        backgroundColor: cs.surface,
        foregroundColor: cs.onSurface,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        centerTitle: false,
        titleTextStyle: text.titleLarge,
      ),
      bottomAppBarTheme: BottomAppBarThemeData(
        color: cs.surfaceContainerLow,
        height: 80,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
      ),
      cardTheme: CardThemeData(
        color: cs.surfaceContainer,
        elevation: 0,
        margin: EdgeInsets.zero,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: Radii.all(Radii.card),
          side: BorderSide(color: cs.outlineVariant),
        ),
      ),
      dividerTheme: DividerThemeData(color: cs.outlineVariant, thickness: 1, space: 1),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: buttonSize,
          padding: buttonPadding,
          shape: controlShape,
          textStyle: text.labelLarge,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: cs.primary,
          foregroundColor: cs.onPrimary,
          elevation: 0,
          minimumSize: buttonSize,
          padding: buttonPadding,
          shape: controlShape,
          textStyle: text.labelLarge,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: cs.onSurface,
          side: BorderSide(color: cs.outline),
          minimumSize: buttonSize,
          padding: buttonPadding,
          shape: controlShape,
          textStyle: text.labelLarge,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: buttonSize,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          shape: controlShape,
          textStyle: text.labelLarge,
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          foregroundColor: cs.onSurfaceVariant,
          shape: RoundedRectangleBorder(borderRadius: Radii.all(Radii.control)),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: cs.primary,
        foregroundColor: cs.onPrimary,
        elevation: 0,
        focusElevation: 0,
        hoverElevation: 0,
        highlightElevation: 0,
        shape: RoundedRectangleBorder(borderRadius: Radii.all(Radii.card)),
      ),
      inputDecorationTheme: InputDecorationThemeData(
        filled: true,
        fillColor: cs.surfaceContainer,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
        border: inputBorder(cs.outline),
        enabledBorder: inputBorder(cs.outline),
        disabledBorder: inputBorder(cs.outlineVariant),
        focusedBorder: inputBorder(cs.primary, 2),
        errorBorder: inputBorder(cs.error),
        focusedErrorBorder: inputBorder(cs.error, 2),
        labelStyle: text.bodyLarge?.copyWith(color: cs.onSurfaceVariant),
        floatingLabelStyle: text.labelMedium?.copyWith(color: cs.primary),
        hintStyle: text.bodyLarge?.copyWith(color: x.textMuted),
        helperStyle: text.bodySmall?.copyWith(color: cs.onSurfaceVariant),
        errorStyle: text.bodySmall?.copyWith(color: cs.error),
        prefixStyle: text.bodyLarge?.copyWith(color: x.textMuted),
        suffixStyle: text.bodyLarge?.copyWith(color: x.textMuted),
        prefixIconColor: cs.onSurfaceVariant,
        suffixIconColor: cs.onSurfaceVariant,
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? cs.primary : Colors.transparent,
        ),
        checkColor: WidgetStatePropertyAll(cs.onPrimary),
        side: BorderSide(color: cs.onSurfaceVariant, width: 2),
        shape: RoundedRectangleBorder(borderRadius: Radii.all(4)),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: Colors.transparent,
        selectedColor: cs.primaryContainer,
        side: BorderSide(color: cs.outlineVariant),
        shape: const StadiumBorder(),
        labelStyle: text.labelMedium,
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          backgroundColor: cs.surfaceContainer,
          foregroundColor: cs.onSurfaceVariant,
          selectedBackgroundColor: cs.primaryContainer,
          selectedForegroundColor: cs.primary,
          side: BorderSide(color: cs.outlineVariant),
          shape: RoundedRectangleBorder(borderRadius: Radii.all(Radii.tab)),
          textStyle: text.labelLarge,
        ),
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: cs.primary,
        unselectedLabelColor: cs.onSurfaceVariant,
        indicatorColor: cs.primary,
        dividerColor: cs.outlineVariant,
        labelStyle: text.labelLarge,
        unselectedLabelStyle: text.labelLarge?.copyWith(fontWeight: FontWeight.w500),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: cs.surfaceContainerLow,
        indicatorColor: cs.primaryContainer,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        height: 80,
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            color: states.contains(WidgetState.selected) ? cs.primary : cs.onSurfaceVariant,
          ),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? text.labelMedium?.copyWith(color: cs.onSurface, fontWeight: FontWeight.w600)
              : text.labelMedium?.copyWith(color: cs.onSurfaceVariant),
        ),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: cs.surfaceContainerLow,
        indicatorColor: cs.primaryContainer,
        selectedIconTheme: IconThemeData(color: cs.primary),
        unselectedIconTheme: IconThemeData(color: cs.onSurfaceVariant),
        selectedLabelTextStyle: text.labelMedium?.copyWith(color: cs.onSurface, fontWeight: FontWeight.w600),
        unselectedLabelTextStyle: text.labelMedium?.copyWith(color: cs.onSurfaceVariant),
      ),
      navigationDrawerTheme: NavigationDrawerThemeData(
        backgroundColor: cs.surfaceContainerLow,
        surfaceTintColor: Colors.transparent,
        indicatorColor: cs.primaryContainer,
        indicatorShape: RoundedRectangleBorder(borderRadius: Radii.all(Radii.control)),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: cs.onSurfaceVariant,
        shape: RoundedRectangleBorder(borderRadius: Radii.all(Radii.control)),
        titleTextStyle: text.bodyLarge,
        subtitleTextStyle: text.bodySmall,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: cs.surfaceContainerHigh,
        surfaceTintColor: Colors.transparent,
        elevation: 6,
        shadowColor: Colors.black,
        barrierColor: cs.scrim,
        shape: RoundedRectangleBorder(borderRadius: Radii.all(Radii.dialog)),
        titleTextStyle: text.titleLarge,
        contentTextStyle: text.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: cs.surfaceContainer,
        modalBackgroundColor: cs.surfaceContainer,
        surfaceTintColor: Colors.transparent,
        modalBarrierColor: cs.scrim,
        showDragHandle: true,
        dragHandleColor: cs.outline,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.sheet)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: cs.inverseSurface,
        contentTextStyle: text.bodyMedium?.copyWith(color: cs.onInverseSurface),
        actionTextColor: cs.inversePrimary,
        elevation: 6,
        shape: RoundedRectangleBorder(borderRadius: Radii.all(Radii.control)),
      ),
      datePickerTheme: DatePickerThemeData(
        backgroundColor: cs.surfaceContainerHigh,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: Radii.all(Radii.card)),
        headerForegroundColor: cs.onSurface,
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: cs.primary,
        linearTrackColor: cs.surfaceContainerHighest,
        circularTrackColor: Colors.transparent,
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(color: cs.inverseSurface, borderRadius: Radii.all(Radii.iconButton)),
        textStyle: text.bodySmall?.copyWith(color: cs.onInverseSurface),
      ),
    );
  }
}
