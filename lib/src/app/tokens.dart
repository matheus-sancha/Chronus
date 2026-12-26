import 'package:flutter/material.dart';

/// The values every widget draws from: the MS Engineering Labs light theme,
/// the look FlowMap ships (DESIGN.md §7.1).
///
/// **If a colour or a radius is not here, it is wrong or the scale is missing a
/// step.** Fix the scale, not the widget: a one-off `Color(0xFF…)` in a screen
/// is what this file exists to prevent.
///
/// Every colour is written, none is derived. The old scheme was generated from
/// one teal seed, which tinted every surface and let Material invent a
/// `secondary` and a `tertiary` nobody chose. The brand is neutral, so the only
/// hues left on a screen are the ones that mean something: a category, a pace
/// and an error.
abstract final class Palette {
  /// The page.
  static const ground = Color(0xFFF6F7F8);

  /// Cards, dialogs and menus, which sit on [ground].
  static const surface1 = Color(0xFFFFFFFF);

  /// Inputs, the chosen one of a set, and what is raised over [surface1].
  static const surface2 = Color(0xFFECEEF0);

  /// Hairlines.
  static const line = Color(0xFFD6DADE);

  /// Text, and the fill of a view's one main button.
  static const ink = Color(0xFF0F1113);

  /// Secondary text.
  static const inkMuted = Color(0xFF58616B);

  /// Errors, destructive actions, waste, and a time past its standard.
  static const danger = Color(0xFFB3261E);

  /// Value-added work, and a figure that improved.
  static const gain = Color(0xFF167346);

  /// Setup, and a time approaching its standard.
  static const signal = Color(0xFFA07F00);
}

/// Radius: 2 px, for everything that has a corner.
///
/// One step on purpose. The old screens had 3, 4, 6, 8 and 12, each chosen
/// where it was written.
abstract final class Radii {
  static const sm = 2.0;

  static const all = BorderRadius.all(Radius.circular(sm));
}

/// The typeface of every word and number on screen, bundled with the app.
///
/// Named here as well as in the theme because a `TextPainter` in a
/// `CustomPainter` inherits no theme, and one that names no family draws in
/// the platform's.
const appFontFamily = 'Inter';
