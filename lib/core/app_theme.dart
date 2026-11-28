import 'package:flutter/material.dart';

/// Define la paleta institucional utilizada por DeclaraHorario.
/// Prioriza el azul, el celeste y el blanco de la identidad UCR.
/// Reserva el amarillo y el verde para acentos y estados puntuales.
class AppPalette {
  static const Color primary = Color(0xFF005DA4);
  static const Color primaryDark = Color(0xFF003B66);
  static const Color primarySoft = Color(0xFFD8EAF8);
  static const Color secondary = Color(0xFF00C0F3);
  static const Color accent = Color(0xFFFFE06A);
  static const Color ink = Color(0xFF07385E);
  static const Color text = Color(0xFF29465E);
  static const Color muted = Color(0xFF657D90);
  static const Color background = Color(0xFFDCEAF5);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color surfaceAlt = Color(0xFFEAF3F9);
  static const Color surfaceBlue = Color(0xFFE3EFFB);
  static const Color border = Color(0xFFAFC9DC);
  static const Color success = Color(0xFF287A55);
  static const Color successSoft = Color(0xFFE7F4EC);
  static const Color warning = Color(0xFF8B6500);
  static const Color warningSoft = Color(0xFFFFF5D9);
  static const Color danger = Color(0xFFB44745);
  static const Color dangerSoft = Color(0xFFFCEDEC);
  static const Color info = Color(0xFF276E9D);
  static const Color infoSoft = Color(0xFFEAF3F9);
  static const Color neutral = Color(0xFF667985);
  static const Color neutralSoft = Color(0xFFEEF2F5);
  static const Color scheduleFree = Color(0xFFDDEFE5);
  static const Color scheduleFreeText = Color(0xFF155F43);
  static const Color scheduleDeclared = Color(0xFFD7ECF8);
  static const Color scheduleDeclaredText = Color(0xFF124D70);
  static const Color schedulePending = Color(0xFFF6D1D1);
  static const Color schedulePendingText = Color(0xFF963E3E);
  static const Color scheduleReserved = Color(0xFFBFE3CA);
  static const Color scheduleReservedText = Color(0xFF28633D);
  static const Color scheduleBreak = Color(0xFFDCE6ED);
  static const Color scheduleBreakText = Color(0xFF4D626B);
  static const Color scheduleReleased = Color(0xFFE8E1F5);
  static const Color scheduleReleasedText = Color(0xFF5B4382);
  static const Color scheduleBlocked = Color(0xFFFFE9E5);
  static const Color scheduleBlockedText = Color(0xFF9D3E36);
}

/// Construye el tema visual de DeclaraHorario.
/// Configura colores, tipografía y estilos de los componentes de Material.
/// Mantiene una presentación institucional y consistente en todas las vistas.
class AppTheme {
  /// Construye el tema claro que utiliza la aplicación.
  /// Configura los componentes compartidos y los estados visuales.
  /// Devuelve el ThemeData que aplican las pantallas de DeclaraHorario.
  static ThemeData get light {
    final scheme = ColorScheme.fromSeed(
      seedColor: AppPalette.primary,
      brightness: Brightness.light,
    ).copyWith(
      primary: AppPalette.primary,
      onPrimary: Colors.white,
      secondary: AppPalette.secondary,
      onSecondary: AppPalette.ink,
      surface: AppPalette.surface,
      error: AppPalette.danger,
      outline: AppPalette.border,
      onSurface: AppPalette.text,
    );

    final roundedBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(13),
      borderSide: const BorderSide(color: AppPalette.border),
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      fontFamily: 'Arial',
      scaffoldBackgroundColor: AppPalette.background,
      dividerColor: AppPalette.border,
      visualDensity: VisualDensity.standard,
      textTheme: const TextTheme(
        headlineLarge: TextStyle(
          color: AppPalette.ink,
          fontSize: 29,
          fontWeight: FontWeight.w700,
          height: 1.2,
        ),
        headlineMedium: TextStyle(
          color: AppPalette.ink,
          fontSize: 25,
          fontWeight: FontWeight.w700,
          height: 1.25,
        ),
        titleLarge: TextStyle(
          color: AppPalette.ink,
          fontSize: 19,
          fontWeight: FontWeight.w700,
        ),
        titleMedium: TextStyle(
          color: AppPalette.ink,
          fontSize: 15,
          fontWeight: FontWeight.w700,
        ),
        bodyLarge: TextStyle(
          color: AppPalette.text,
          fontSize: 14,
          height: 1.5,
        ),
        bodyMedium: TextStyle(
          color: AppPalette.text,
          fontSize: 13,
          height: 1.5,
        ),
        bodySmall: TextStyle(
          color: AppPalette.muted,
          fontSize: 12,
          height: 1.45,
        ),
        labelLarge: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w700,
        ),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: AppPalette.primary,
        foregroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
        toolbarHeight: 76,
        titleTextStyle: TextStyle(
          color: AppPalette.ink,
          fontSize: 16,
          fontWeight: FontWeight.w700,
        ),
      ),
      cardTheme: CardThemeData(
        color: AppPalette.surface,
        elevation: 2,
        margin: EdgeInsets.zero,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: AppPalette.border, width: 1.1),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: AppPalette.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 16,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
        ),
        titleTextStyle: const TextStyle(
          color: AppPalette.ink,
          fontSize: 20,
          fontWeight: FontWeight.w700,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppPalette.surface,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 15,
          vertical: 16,
        ),
        border: roundedBorder,
        enabledBorder: roundedBorder,
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(13),
          borderSide: const BorderSide(
            color: AppPalette.primary,
            width: 1.7,
          ),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(13),
          borderSide: const BorderSide(color: AppPalette.danger),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(13),
          borderSide: const BorderSide(
            color: AppPalette.danger,
            width: 1.5,
          ),
        ),
        labelStyle: const TextStyle(
          color: AppPalette.muted,
          fontSize: 13,
        ),
        hintStyle: const TextStyle(
          color: AppPalette.muted,
          fontSize: 13,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppPalette.primary,
          foregroundColor: Colors.white,
          disabledBackgroundColor: AppPalette.border,
          disabledForegroundColor: AppPalette.muted,
          padding: const EdgeInsets.symmetric(
            horizontal: 19,
            vertical: 15,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: const TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 13,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppPalette.primary,
          side: const BorderSide(color: AppPalette.border),
          padding: const EdgeInsets.symmetric(
            horizontal: 17,
            vertical: 14,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          textStyle: const TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 13,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppPalette.primary,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          textStyle: const TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 13,
          ),
        ),
      ),
      iconTheme: const IconThemeData(
        color: AppPalette.muted,
        size: 20,
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: AppPalette.ink,
          borderRadius: BorderRadius.circular(9),
        ),
        textStyle: const TextStyle(
          color: Colors.white,
          fontSize: 12,
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppPalette.ink,
        contentTextStyle: const TextStyle(
          color: Colors.white,
          fontSize: 13,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),
      dataTableTheme: const DataTableThemeData(
        headingTextStyle: TextStyle(
          color: AppPalette.ink,
          fontWeight: FontWeight.w700,
          fontSize: 12,
        ),
        dataTextStyle: TextStyle(
          color: AppPalette.text,
          fontSize: 12,
        ),
        dividerThickness: 0.6,
      ),
      listTileTheme: const ListTileThemeData(
        iconColor: AppPalette.muted,
        textColor: AppPalette.text,
        contentPadding: EdgeInsets.symmetric(horizontal: 14),
        minVerticalPadding: 8,
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return AppPalette.primary;
          }
          return null;
        }),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(5),
        ),
      ),
      tabBarTheme: const TabBarThemeData(
        labelColor: AppPalette.primary,
        unselectedLabelColor: AppPalette.muted,
        indicatorColor: AppPalette.primary,
        labelStyle: TextStyle(
          fontWeight: FontWeight.w700,
          fontSize: 13,
        ),
        unselectedLabelStyle: TextStyle(
          fontWeight: FontWeight.w500,
          fontSize: 13,
        ),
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
      popupMenuTheme: PopupMenuThemeData(
        color: AppPalette.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 5,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(13),
          side: const BorderSide(color: AppPalette.border),
        ),
        textStyle: const TextStyle(
          color: AppPalette.text,
          fontSize: 13,
        ),
      ),
    );
  }
}
