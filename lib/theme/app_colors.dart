import 'dart:ui';

/// Brand palette, taken from Reference.png.
abstract final class AppColors {
  static const mist = Color(0xFFEAF9E7);
  static const leaf = Color(0xFFC0E6BA);
  static const green = Color(0xFF4CA771);
  static const ink = Color(0xFF013237);

  static const white = Color(0xFFFFFFFF);

  /// Secondary text: ink, softened but still easy to read on white and leaf.
  static const inkSoft = Color(0xFF3B5F62);

  /// Not in the reference. Only for errors and abnormal readings.
  static const alert = Color(0xFFB3402E);
}
