import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Exact WEA Pharma ERP Design System tokens (Light-only, Arabic RTL, EGP).
class AppColors {
  AppColors._();

  // Brand Teal Palette
  static const Color brand50 = Color(0xFFF0FDFD);
  static const Color brand100 = Color(0xFFCCFBFB);
  static const Color brand200 = Color(0xFF99F6F6);
  static const Color brand300 = Color(0xFF5EEAD4);
  static const Color brand400 = Color(0xFF2DD4BF);
  static const Color brand500 = Color(0xFF27BEBE); // Primary
  static const Color brand600 = Color(0xFF1FA8A8); // Pressed/Hover
  static const Color brand700 = Color(0xFF1A8B8B); // Dark Text / Codes
  static const Color brand800 = Color(0xFF196E6E);
  static const Color brand900 = Color(0xFF185A5A);

  // Neutral Surfaces & Text (Tailwind Slate)
  static const Color scaffoldBg = Color(0xFFF8FAFC); // slate-50
  static const Color surface = Color(0xFFFFFFFF);
  static const Color slate50 = Color(0xFFF8FAFC);
  static const Color slate100 = Color(0xFFF1F5F9);
  static const Color slate200 = Color(0xFFE2E8F0);
  static const Color slate300 = Color(0xFFCBD5E1);
  static const Color slate400 = Color(0xFF94A3B8);
  static const Color slate500 = Color(0xFF64748B);
  static const Color slate600 = Color(0xFF475569);
  static const Color slate700 = Color(0xFF334155);
  static const Color slate800 = Color(0xFF1E293B);
  static const Color slate900 = Color(0xFF0F172A);

  // Semantic Status Tokens
  static const Color successBg = Color(0xFFECFDF5);
  static const Color successText = Color(0xFF047857);
  static const Color successBorder = Color(0xFFA7F3D0);

  static const Color warningBg = Color(0xFFFFFBEB);
  static const Color warningText = Color(0xFFB45309);
  static const Color warningBorder = Color(0xFFFDE68A);

  static const Color dangerBg = Color(0xFFFFF1F2);
  static const Color dangerText = Color(0xFFBE123C);
  static const Color dangerBorder = Color(0xFFFECDD3);
  static const Color deleteRed = Color(0xFFDC2626);

  static const Color infoBg = Color(0xFFF0F9FF);
  static const Color infoText = Color(0xFF075985);
  static const Color infoBorder = Color(0xFFBAE6FD);

  static const Color neutralBg = Color(0xFFF1F5F9);
  static const Color neutralText = Color(0xFF334155);
  static const Color neutralBorder = Color(0xFFCBD5E1);

  static const Color purpleBg = Color(0xFFFAF5FF);
  static const Color purpleText = Color(0xFF7E22CE);
  static const Color purpleBorder = Color(0xFFE9D5FF);
}

class AppTheme {
  AppTheme._();

  static TextStyle monoStyle({
    double fontSize = 13,
    FontWeight fontWeight = FontWeight.w600,
    Color color = AppColors.slate900,
  }) {
    return TextStyle(
      fontFamily: 'monospace',
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
  }

  static ThemeData buildLightTheme() {
    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      scaffoldBackgroundColor: AppColors.scaffoldBg,
      colorScheme: const ColorScheme.light(
        primary: AppColors.brand500,
        onPrimary: Colors.white,
        primaryContainer: AppColors.brand50,
        onPrimaryContainer: AppColors.brand700,
        secondary: AppColors.brand600,
        onSecondary: Colors.white,
        surface: AppColors.surface,
        onSurface: AppColors.slate900,
        error: AppColors.deleteRed,
        onError: Colors.white,
        outline: AppColors.slate200,
      ),
    );

    TextTheme cairoTextTheme;
    try {
      cairoTextTheme = GoogleFonts.cairoTextTheme(base.textTheme).apply(
        bodyColor: AppColors.slate800,
        displayColor: AppColors.slate900,
      );
    } catch (_) {
      cairoTextTheme = base.textTheme.apply(
        bodyColor: AppColors.slate800,
        displayColor: AppColors.slate900,
      );
    }

    return base.copyWith(
      textTheme: cairoTextTheme,
      appBarTheme: AppBarTheme(
        backgroundColor: AppColors.surface,
        foregroundColor: AppColors.slate900,
        elevation: 0,
        scrolledUnderElevation: 0,
        toolbarHeight: 64,
        centerTitle: false,
        titleTextStyle: cairoTextTheme.titleMedium?.copyWith(
          fontSize: 16,
          fontWeight: FontWeight.w800,
          color: AppColors.slate900,
        ),
        shape: const Border(
          bottom: BorderSide(color: AppColors.slate200, width: 1),
        ),
      ),
      cardTheme: CardThemeData(
        color: AppColors.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: AppColors.slate200, width: 1),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.brand500,
          foregroundColor: Colors.white,
          disabledBackgroundColor: AppColors.slate300,
          elevation: 0,
          minimumSize: const Size(44, 44),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: cairoTextTheme.labelLarge?.copyWith(
            fontWeight: FontWeight.w700,
            fontSize: 13,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.slate700,
          backgroundColor: AppColors.surface,
          minimumSize: const Size(44, 44),
          side: const BorderSide(color: AppColors.slate200),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: cairoTextTheme.labelLarge?.copyWith(
            fontWeight: FontWeight.w600,
            fontSize: 13,
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.slate50,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        hintStyle: const TextStyle(color: AppColors.slate400, fontSize: 13),
        labelStyle: const TextStyle(color: AppColors.slate600, fontSize: 13),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: AppColors.slate200),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: AppColors.slate200),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: AppColors.brand500, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: AppColors.deleteRed),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: AppColors.slate100,
        thickness: 1,
        space: 1,
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: AppColors.brand500,
        foregroundColor: Colors.white,
        shape: CircleBorder(),
        elevation: 6,
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
      ),
    );
  }
}
