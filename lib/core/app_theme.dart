import 'package:flutter/material.dart';

/// Define la paleta de colores utilizada por la interfaz.
/// Agrupa tonos para estados, fondos, bordes y elementos de navegación.
/// Mantiene una apariencia visual consistente en las pantallas.
class AppPalette {
  static const Color primary = Color(0xFF08766F);
  static const Color primaryDark = Color(0xFF075C59);
  static const Color primarySoft = Color(0xFFE5F3F1);
  static const Color secondary = Color(0xFF2D8790);
  static const Color ink = Color(0xFF173D4E);
  static const Color text = Color(0xFF294653);
  static const Color muted = Color(0xFF6B7F89);
  static const Color background = Color(0xFFF4F7F9);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color surfaceAlt = Color(0xFFF7FAFB);
  static const Color border = Color(0xFFDFE7EA);
  static const Color success = Color(0xFF287A58);
  static const Color successSoft = Color(0xFFE6F3EA);
  static const Color warning = Color(0xFF92671B);
  static const Color warningSoft = Color(0xFFFFF4D8);
  static const Color danger = Color(0xFFB34B45);
  static const Color dangerSoft = Color(0xFFFBEAE8);
  static const Color info = Color(0xFF3E6D94);
  static const Color infoSoft = Color(0xFFE8F0F7);
  static const Color neutral = Color(0xFF667983);
  static const Color neutralSoft = Color(0xFFEEF2F4);
  static const Color scheduleFree = Color(0xFFCDEBDD);
  static const Color scheduleFreeText = Color(0xFF155F43);
  static const Color scheduleDeclared = Color(0xFF83C5E8);
  static const Color scheduleDeclaredText = Color(0xFF123B56);
  static const Color schedulePending = Color(0xFFFFE0A6);
  static const Color schedulePendingText = Color(0xFF774A00);
  static const Color scheduleReserved = Color(0xFF73B9E3);
  static const Color scheduleReservedText = Color(0xFF103752);
  static const Color scheduleBreak = Color(0xFFD5E0E5);
  static const Color scheduleBreakText = Color(0xFF4D626B);
}

/// Construye el tema visual de DeclaraHorario.
/// Configura colores, componentes y estilos globales de Material.
/// Permite mantener una presentación uniforme en toda la aplicación.
class AppTheme {
  /// Construye el tema claro que utiliza la aplicación.
  /// Configura colores y estilos de los componentes de Material.
  /// Devuelve el ThemeData que aplica a las pantallas.
  static ThemeData get light {
    final scheme = ColorScheme.fromSeed(
      seedColor: AppPalette.primary,
      brightness: Brightness.light,
    ).copyWith(
      primary: AppPalette.primary,
      onPrimary: Colors.white,
      secondary: AppPalette.secondary,
      surface: AppPalette.surface,
      error: AppPalette.danger,
      outline: AppPalette.border,
      onSurface: AppPalette.text,
    );

    final roundedBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(11),
      borderSide: const BorderSide(color: AppPalette.border),
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: AppPalette.background,
      dividerColor: AppPalette.border,
      visualDensity: VisualDensity.standard,
      textTheme: const TextTheme(
        headlineLarge: TextStyle(color: AppPalette.ink, fontSize: 28, fontWeight: FontWeight.w700, height: 1.2),
        headlineMedium: TextStyle(color: AppPalette.ink, fontSize: 24, fontWeight: FontWeight.w700, height: 1.25),
        titleLarge: TextStyle(color: AppPalette.ink, fontSize: 19, fontWeight: FontWeight.w700),
        titleMedium: TextStyle(color: AppPalette.ink, fontSize: 15, fontWeight: FontWeight.w600),
        bodyLarge: TextStyle(color: AppPalette.text, fontSize: 14, height: 1.45),
        bodyMedium: TextStyle(color: AppPalette.text, fontSize: 13, height: 1.45),
        bodySmall: TextStyle(color: AppPalette.muted, fontSize: 12, height: 1.4),
        labelLarge: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: AppPalette.surface,
        foregroundColor: AppPalette.ink,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
        toolbarHeight: 66,
      ),
      cardTheme: CardThemeData(
        color: AppPalette.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(15),
          side: const BorderSide(color: AppPalette.border),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: AppPalette.surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        titleTextStyle: const TextStyle(
          color: AppPalette.ink,
          fontSize: 20,
          fontWeight: FontWeight.w700,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppPalette.surface,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
        border: roundedBorder,
        enabledBorder: roundedBorder,
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(11),
          borderSide: const BorderSide(color: AppPalette.primary, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(11),
          borderSide: const BorderSide(color: AppPalette.danger),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(11),
          borderSide: const BorderSide(color: AppPalette.danger, width: 1.5),
        ),
        labelStyle: const TextStyle(color: AppPalette.muted, fontSize: 13),
        hintStyle: const TextStyle(color: AppPalette.muted, fontSize: 13),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppPalette.primary,
          foregroundColor: Colors.white,
          disabledBackgroundColor: AppPalette.border,
          disabledForegroundColor: AppPalette.muted,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppPalette.primary,
          side: const BorderSide(color: AppPalette.border),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppPalette.primary,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
          textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
        ),
      ),
      iconTheme: const IconThemeData(color: AppPalette.muted, size: 20),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: AppPalette.ink,
          borderRadius: BorderRadius.circular(8),
        ),
        textStyle: const TextStyle(color: Colors.white, fontSize: 12),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppPalette.ink,
        contentTextStyle: const TextStyle(color: Colors.white, fontSize: 13),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      dataTableTheme: const DataTableThemeData(
        headingTextStyle: TextStyle(
          color: AppPalette.ink,
          fontWeight: FontWeight.w700,
          fontSize: 12,
        ),
        dataTextStyle: TextStyle(color: AppPalette.text, fontSize: 12),
        dividerThickness: 0.6,
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: AppPalette.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 4,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: AppPalette.border),
        ),
        textStyle: const TextStyle(color: AppPalette.text, fontSize: 13),
      ),
      tabBarTheme: const TabBarThemeData(
        labelColor: AppPalette.primary,
        unselectedLabelColor: AppPalette.muted,
        labelStyle: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
        unselectedLabelStyle: TextStyle(fontWeight: FontWeight.w500, fontSize: 13),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: AppPalette.primary,
        linearTrackColor: AppPalette.primarySoft,
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: AppPalette.surface,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
      ),
    );
  }
}
