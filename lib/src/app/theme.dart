import 'package:flutter/material.dart';

import 'tokens.dart';

/// App theming: the MS Engineering Labs light theme over Material 3, the look
/// FlowMap ships (DESIGN.md §7.1).
///
/// **Every colour is written, none is derived.** The scheme used to be
/// generated from one teal seed, which tinted every surface towards it. The
/// brand is neutral, so the only hues left on a screen are the ones that mean
/// something: a category, a pace, or an error.
///
/// **Layers are told apart by a step in the surface and a hairline**, never by a
/// shadow. Material's own elevation is switched off below, component by
/// component, because each one brings its own default back.
///
/// Light only: a dark theme is not designed yet, and a dark one left on the old
/// seed would bring the teal back on any PC set to dark mode.
class ChronusTheme {
  const ChronusTheme._();

  static ThemeData light() => _build();

  static const _control = RoundedRectangleBorder(borderRadius: Radii.all);

  /// The palette in Material's roles.
  static const _scheme = ColorScheme(
    brightness: Brightness.light,
    primary: Palette.ink,
    onPrimary: Palette.surface1,
    primaryContainer: Palette.surface2,
    onPrimaryContainer: Palette.ink,
    secondary: Palette.ink,
    onSecondary: Palette.surface1,
    secondaryContainer: Palette.surface2,
    onSecondaryContainer: Palette.ink,
    tertiary: Palette.signal,
    onTertiary: Palette.surface1,
    tertiaryContainer: Palette.surface2,
    onTertiaryContainer: Palette.ink,
    error: Palette.danger,
    onError: Palette.surface1,
    errorContainer: Palette.surface2,
    onErrorContainer: Palette.danger,
    surface: Palette.ground,
    onSurface: Palette.ink,
    surfaceDim: Palette.ground,
    surfaceBright: Palette.surface1,
    surfaceContainerLowest: Palette.surface1,
    surfaceContainerLow: Palette.surface1,
    surfaceContainer: Palette.surface1,
    surfaceContainerHigh: Palette.surface1,
    surfaceContainerHighest: Palette.surface2,
    onSurfaceVariant: Palette.inkMuted,
    // Written in as often as it is drawn with, so it has to be the grey that is
    // legible rather than the hairline.
    outline: Palette.inkMuted,
    outlineVariant: Palette.line,
    inverseSurface: Palette.ink,
    onInverseSurface: Palette.ground,
    inversePrimary: Palette.ground,
    shadow: Colors.transparent,
    surfaceTint: Colors.transparent,
  );

  /// The design system's type scale in Material's roles. Every role a figure
  /// can land in has tabular figures, so a column of times lines up without
  /// each table asking.
  static final TextTheme _text = () {
    TextStyle step(
      double size,
      double line,
      FontWeight weight, {
      double tracking = 0,
    }) => TextStyle(
      fontFamily: appFontFamily,
      fontSize: size,
      height: line / size,
      fontWeight: weight,
      letterSpacing: tracking * size,
      fontFeatures: const [FontFeature.tabularFigures()],
    );

    final h1 = step(40, 44, FontWeight.w600, tracking: -0.015);
    final h2 = step(28, 34, FontWeight.w600, tracking: -0.01);
    final h3 = step(20, 28, FontWeight.w600);
    final label = step(12, 16, FontWeight.w500);
    final control = step(14, 20, FontWeight.w500);
    return TextTheme(
      displayLarge: step(64, 64, FontWeight.w600, tracking: -0.02),
      displayMedium: h1,
      displaySmall: h1,
      headlineLarge: h2,
      headlineMedium: h2,
      headlineSmall: h3,
      titleLarge: h3,
      titleMedium: step(16, 24, FontWeight.w500),
      titleSmall: control,
      bodyLarge: step(16, 24, FontWeight.w400),
      bodyMedium: step(14, 20, FontWeight.w400),
      bodySmall: step(12, 16, FontWeight.w400),
      labelLarge: control,
      labelMedium: label,
      labelSmall: label,
    ).apply(bodyColor: Palette.ink, displayColor: Palette.ink);
  }();

  static ThemeData _build() {
    const hairline = BorderSide(color: Palette.line);
    const floating = RoundedRectangleBorder(
      borderRadius: Radii.all,
      side: hairline,
    );

    // The focus ring is 2 px wide and stands 2 px clear of the control:
    // `strokeAlign` 1 is a stroke that touches the edge from outside, and each
    // further 2 moves it out by its own width.
    WidgetStateProperty<BorderSide?> ring([BorderSide? rest]) =>
        WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.focused)
              ? const BorderSide(color: Palette.ink, width: 2, strokeAlign: 3)
              : rest,
        );

    return ThemeData(
      useMaterial3: true,
      colorScheme: _scheme,
      fontFamily: appFontFamily,
      textTheme: _text,
      scaffoldBackgroundColor: Palette.ground,
      // What a dropdown's list is filled with. It can have no border, so it is
      // the raised step: on surface-1 it would vanish into the dialog under it.
      canvasColor: Palette.surface2,
      // Material's ripple spreads for over half a second. A press still darkens
      // what is pressed.
      splashFactory: NoSplash.splashFactory,

      appBarTheme: const AppBarThemeData(
        backgroundColor: Palette.ground,
        foregroundColor: Palette.ink,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        shape: Border(bottom: hairline),
      ),
      cardTheme: const CardThemeData(
        color: Palette.surface1,
        shadowColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: floating,
      ),
      dialogTheme: const DialogThemeData(
        backgroundColor: Palette.surface1,
        shadowColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: floating,
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: Palette.surface1,
        modalBackgroundColor: Palette.surface1,
        shadowColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        modalElevation: 0,
        shape: floating,
      ),
      datePickerTheme: const DatePickerThemeData(
        backgroundColor: Palette.surface1,
        shadowColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: floating,
        dayShape: WidgetStatePropertyAll(_control),
      ),
      popupMenuTheme: const PopupMenuThemeData(
        color: Palette.surface1,
        shadowColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: floating,
      ),
      menuTheme: const MenuThemeData(
        style: MenuStyle(
          backgroundColor: WidgetStatePropertyAll(Palette.surface1),
          shadowColor: WidgetStatePropertyAll(Colors.transparent),
          surfaceTintColor: WidgetStatePropertyAll(Colors.transparent),
          elevation: WidgetStatePropertyAll(0),
          shape: WidgetStatePropertyAll(_control),
          side: WidgetStatePropertyAll(hairline),
        ),
      ),
      snackBarTheme: const SnackBarThemeData(
        elevation: 0,
        shape: _control,
        backgroundColor: Palette.ink,
      ),
      bannerTheme: const MaterialBannerThemeData(elevation: 0),
      tooltipTheme: TooltipThemeData(
        decoration: const ShapeDecoration(color: Palette.ink, shape: _control),
        textStyle: _text.bodySmall?.copyWith(color: Palette.ground),
      ),

      // The one main action of a view: filled ink.
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          elevation: 0,
          shape: _control,
        ).copyWith(side: ring()),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: Palette.surface1,
          foregroundColor: Palette.ink,
          elevation: 0,
          shape: _control,
        ).copyWith(side: ring(hairline)),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          backgroundColor: Palette.surface1,
          foregroundColor: Palette.ink,
          elevation: 0,
          shape: _control,
        ).copyWith(side: ring(hairline)),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: Palette.ink,
          elevation: 0,
          shape: _control,
        ).copyWith(side: ring()),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: ButtonStyle(
          shape: const WidgetStatePropertyAll(_control),
          side: ring(),
        ),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: Palette.ink,
        foregroundColor: Palette.surface1,
        elevation: 0,
        focusElevation: 0,
        hoverElevation: 0,
        highlightElevation: 0,
        shape: _control,
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          backgroundColor: Palette.surface1,
          foregroundColor: Palette.inkMuted,
          selectedBackgroundColor: Palette.surface2,
          selectedForegroundColor: Palette.ink,
          side: hairline,
          elevation: 0,
          shape: _control,
        ),
      ),
      chipTheme: const ChipThemeData(
        elevation: 0,
        pressElevation: 0,
        backgroundColor: Palette.surface1,
        selectedColor: Palette.surface2,
        side: hairline,
        shape: _control,
      ),
      inputDecorationTheme: InputDecorationThemeData(
        filled: true,
        // A field nobody can type into is not an input, so it is not filled
        // like one.
        fillColor: WidgetStateColor.resolveWith(
          (states) => states.contains(WidgetState.disabled)
              ? Colors.transparent
              : Palette.surface1,
        ),
        // One border for every state, so a field asking for no border at all
        // still gets none: a theme's `enabledBorder` would win over it.
        border: WidgetStateInputBorder.resolveWith(
          (states) => OutlineInputBorder(
            borderRadius: Radii.all,
            borderSide: BorderSide(
              color: states.contains(WidgetState.error)
                  ? Palette.danger
                  : states.contains(WidgetState.focused)
                  ? Palette.ink
                  : Palette.line,
              width: states.contains(WidgetState.focused) ? 2 : 1,
            ),
          ),
        ),
      ),
      dropdownMenuTheme: const DropdownMenuThemeData(
        menuStyle: MenuStyle(
          backgroundColor: WidgetStatePropertyAll(Palette.surface1),
          elevation: WidgetStatePropertyAll(0),
          shape: WidgetStatePropertyAll(_control),
          side: WidgetStatePropertyAll(hairline),
        ),
      ),

      dividerColor: Palette.line,
      dividerTheme: const DividerThemeData(
        color: Palette.line,
        thickness: 1,
        space: 1,
      ),
      // There is no accent, so a chosen row is filled rather than tinted.
      listTileTheme: const ListTileThemeData(
        iconColor: Palette.inkMuted,
        selectedColor: Palette.ink,
        selectedTileColor: Palette.surface2,
        shape: _control,
      ),
      dataTableTheme: DataTableThemeData(
        headingTextStyle: _text.labelMedium?.copyWith(color: Palette.inkMuted),
        dataTextStyle: _text.bodyMedium,
        dividerThickness: 1,
        headingRowColor: const WidgetStatePropertyAll(Colors.transparent),
      ),
      tabBarTheme: const TabBarThemeData(
        labelColor: Palette.ink,
        unselectedLabelColor: Palette.inkMuted,
        dividerColor: Palette.line,
        // Material's underline is rounded and stretches as it travels.
        indicator: UnderlineTabIndicator(
          borderSide: BorderSide(color: Palette.ink, width: 2),
        ),
        indicatorAnimation: TabIndicatorAnimation.linear,
      ),
      navigationRailTheme: const NavigationRailThemeData(
        backgroundColor: Palette.ground,
        indicatorColor: Palette.surface2,
        indicatorShape: _control,
        selectedIconTheme: IconThemeData(color: Palette.ink),
        unselectedIconTheme: IconThemeData(color: Palette.inkMuted),
      ),
      navigationBarTheme: const NavigationBarThemeData(
        backgroundColor: Palette.ground,
        indicatorColor: Palette.surface2,
        indicatorShape: _control,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        shadowColor: Colors.transparent,
      ),
      switchTheme: SwitchThemeData(
        trackOutlineColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? Palette.ink
              : Palette.line,
        ),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: Palette.ink,
        linearTrackColor: Palette.surface2,
        circularTrackColor: Colors.transparent,
      ),
      scrollbarTheme: const ScrollbarThemeData(radius: Radius.zero),
    );
  }
}
