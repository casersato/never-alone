import 'package:flutter/material.dart';

/// Палитра NEVER ALONE: чёрный фон, серебро, ледяной белый, тёмно-синий,
/// немного фиолетового.
class AppColors {
  AppColors._();

  static const Color bg = Color(0xFF05070D);
  static const Color bgElevated = Color(0xFF0A0F1C);
  static const Color surface = Color(0xFF0E1526);
  static const Color surface2 = Color(0xFF141D35);
  static const Color navy = Color(0xFF1B3260);
  static const Color navyBright = Color(0xFF2B4C8C);
  static const Color silver = Color(0xFFC3CCD9);
  static const Color silverDim = Color(0xFF8D99AD);
  static const Color ice = Color(0xFFEAF2FF);
  static const Color textPrimary = Color(0xFFEFF4FB);
  static const Color textSecondary = Color(0xFF94A3B8);
  static const Color purple = Color(0xFF8B5CF6);
  static const Color purpleSoft = Color(0xFFB79CFF);
  static const Color gold = Color(0xFFE9C46A);
  static const Color bronze = Color(0xFFD08C60);
  static const Color success = Color(0xFF34D399);
  static const Color danger = Color(0xFFF87171);
  static const Color warning = Color(0xFFFBBF24);
  static const Color border = Color(0x26C3CCD9);
  static const Color borderStrong = Color(0x4DC3CCD9);

  static const LinearGradient cardGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF111A30), Color(0xFF0A0F1D)],
  );

  static const LinearGradient heroGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF16284D), Color(0xFF0B1224), Color(0xFF1E1538)],
  );

  static const LinearGradient accentGradient = LinearGradient(
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
    colors: [Color(0xFF2B4C8C), Color(0xFF8B5CF6)],
  );

  static const LinearGradient silverGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFFF4F7FB), Color(0xFF9AA6B8)],
  );

  static Color placeColor(int place) {
    switch (place) {
      case 1:
        return gold;
      case 2:
        return silver;
      case 3:
        return bronze;
      default:
        return silverDim;
    }
  }
}

extension ColorFade on Color {
  /// Цвет с прозрачностью 0..1.
  Color fade(double opacity) => withValues(alpha: opacity);
}
