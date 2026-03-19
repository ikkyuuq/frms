/// Material 3 theme configuration for the FRMS mobile app.
///
/// Defines:
/// - [AppColors] — a comprehensive color palette with semantic naming for
///   primary, alert, warning, success, info, and neutral colors in both
///   light and dark variants.
/// - [StatusType] — enum for semantic status coloring.
/// - [AppTheme] — pre-built [ThemeData] for light and dark modes using
///   the Poppins font family (via Google Fonts).
/// - [ThemeColorsExtension] — convenience getters on [BuildContext] for
///   accessing theme colors without boilerplate.
library;

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Comprehensive color palette for the FMS application.
///
/// Supports both light and dark themes with semantic color naming.
/// Component-specific helpers (e.g. [cardBackground], [primaryButtonBg])
/// accept an `isDark` boolean so widgets can adapt to the current brightness.
abstract final class AppColors {
  // ============================================
  // Primary Brand Colors
  // ============================================
  static const Color primary = Color(0xFF0D9488); // Teal-600
  static const Color primaryLight = Color(0xFF14B8A6); // Teal-500
  static const Color primaryDark = Color(0xFF0F766E); // Teal-700

  // ============================================
  // Semantic Status Colors
  // ============================================
  // Alert/Danger - Red scale
  static const Color alert = Color(0xFFDC2626); // Red-600
  static const Color alertLight = Color(0xFFFEE2E2); // Red-100
  static const Color alertDark = Color(0xFF991B1B); // Red-800
  static const Color alertBg = Color(0xFFFEF2F2); // Red-50
  static const Color alertBorder = Color(0xFFFECACA); // Red-200

  // Warning - Orange/Amber scale
  static const Color warning = Color(0xFFF59E0B); // Amber-500
  static const Color warningLight = Color(0xFFFEF3C7); // Amber-100
  static const Color warningDark = Color(0xFFB45309); // Amber-700
  static const Color warningBg = Color(0xFFFFFBEB); // Amber-50
  static const Color warningBorder = Color(0xFFFDE68A); // Amber-200

  // Success - Green scale
  static const Color success = Color(0xFF10B981); // Emerald-500
  static const Color successLight = Color(0xFFD1FAE5); // Emerald-100
  static const Color successDark = Color(0xFF047857); // Emerald-700
  static const Color successBg = Color(0xFFECFDF5); // Emerald-50
  static const Color successBorder = Color(0xFFA7F3D0); // Emerald-200

  // Info - Blue scale
  static const Color info = Color(0xFF3B82F6); // Blue-500
  static const Color infoLight = Color(0xFFDBEAFE); // Blue-100
  static const Color infoDark = Color(0xFF1D4ED8); // Blue-700
  static const Color infoBg = Color(0xFFEFF6FF); // Blue-50
  static const Color infoBorder = Color(0xFFBFDBFE); // Blue-200

  // ============================================
  // Neutral Scale (Light Mode)
  // ============================================
  static const Color neutral0 = Color(0xFFFFFFFF); // White
  static const Color neutral50 = Color(0xFFF9FAFB); // Gray-50
  static const Color neutral100 = Color(0xFFF3F4F6); // Gray-100
  static const Color neutral200 = Color(0xFFE5E7EB); // Gray-200
  static const Color neutral300 = Color(0xFFD1D5DB); // Gray-300
  static const Color neutral400 = Color(0xFF9CA3AF); // Gray-400
  static const Color neutral500 = Color(0xFF6B7280); // Gray-500
  static const Color neutral600 = Color(0xFF4B5563); // Gray-600
  static const Color neutral700 = Color(0xFF374151); // Gray-700
  static const Color neutral800 = Color(0xFF1F2937); // Gray-800
  static const Color neutral900 = Color(0xFF111827); // Gray-900

  // ============================================
  // Neutral Scale (Dark Mode)
  // ============================================
  static const Color darkSurface = Color(0xFF18181B); // Zinc-900
  static const Color darkSurfaceElevated = Color(0xFF27272A); // Zinc-800
  static const Color darkSurfaceHigh = Color(0xFF3F3F46); // Zinc-700
  static const Color darkBorder = Color(0xFF52525B); // Zinc-600
  static const Color darkTextPrimary = Color(0xFFFAFAFA); // Zinc-50
  static const Color darkTextSecondary = Color(0xFFD4D4D8); // Zinc-300
  static const Color darkTextTertiary = Color(0xFFA1A1AA); // Zinc-400

  // ============================================
  // Component-specific Colors
  // ============================================
  // Cards
  static Color cardBackground(bool isDark) =>
      isDark ? darkSurfaceElevated : neutral0;
  static Color cardBorder(bool isDark) =>
      isDark ? darkBorder.withOpacity(0.5) : neutral200;
  static Color cardShadow(bool isDark) =>
      isDark ? neutral900.withOpacity(0.5) : neutral500.withOpacity(0.08);

  // Buttons - Primary
  static Color primaryButtonBg(bool isDark) => isDark ? primaryLight : primary;
  static Color primaryButtonFg(bool isDark) => isDark ? neutral900 : neutral0;

  // Buttons - Secondary
  static Color secondaryButtonBg(bool isDark) =>
      isDark ? darkSurfaceHigh : neutral100;
  static Color secondaryButtonFg(bool isDark) =>
      isDark ? darkTextPrimary : neutral700;

  // Status indicators
  static Color statusIndicatorBg(bool isDark, StatusType type) {
    switch (type) {
      case StatusType.alert:
        return isDark ? alertDark : alertBg;
      case StatusType.warning:
        return isDark ? warningDark : warningBg;
      case StatusType.success:
        return isDark ? successDark : successBg;
      case StatusType.info:
        return isDark ? infoDark : infoBg;
      case StatusType.neutral:
        return isDark ? darkSurfaceHigh : neutral100;
    }
  }

  static Color statusIndicatorBorder(bool isDark, StatusType type) {
    switch (type) {
      case StatusType.alert:
        return isDark ? alert : alertBorder;
      case StatusType.warning:
        return isDark ? warning : warningBorder;
      case StatusType.success:
        return isDark ? success : successBorder;
      case StatusType.info:
        return isDark ? info : infoBorder;
      case StatusType.neutral:
        return isDark ? darkBorder : neutral300;
    }
  }

  static Color statusIndicatorFg(bool isDark, StatusType type) {
    switch (type) {
      case StatusType.alert:
        return isDark ? alertLight : alert;
      case StatusType.warning:
        return isDark ? warningLight : warningDark;
      case StatusType.success:
        return isDark ? successLight : successDark;
      case StatusType.info:
        return isDark ? infoLight : infoDark;
      case StatusType.neutral:
        return isDark ? darkTextSecondary : neutral600;
    }
  }

  // Text colors
  static Color textPrimary(bool isDark) =>
      isDark ? darkTextPrimary : neutral900;
  static Color textSecondary(bool isDark) =>
      isDark ? darkTextSecondary : neutral600;
  static Color textTertiary(bool isDark) =>
      isDark ? darkTextTertiary : neutral500;

  // Surface colors
  static Color surface(bool isDark) => isDark ? darkSurface : neutral50;
  static Color surfaceElevated(bool isDark) =>
      isDark ? darkSurfaceElevated : neutral0;
}

/// Semantic status categories used for color-coding UI elements.
///
/// Each value maps to a distinct color scale in [AppColors]:
/// - [alert] — Red (critical / danger)
/// - [warning] — Amber (caution)
/// - [success] — Green (safe / good)
/// - [info] — Blue (informational)
/// - [neutral] — Gray (default)
enum StatusType { alert, warning, success, info, neutral }

/// Builds and exposes pre-configured [ThemeData] instances for the app.
///
/// Uses [ColorScheme.fromSeed] with [AppColors.primary] as the seed color
/// and customizes every Material 3 component theme (cards, buttons, inputs,
/// sheets, dialogs, etc.) for a consistent look across light and dark modes.
///
/// ```dart
/// MaterialApp(
///   theme: AppTheme.light,
///   darkTheme: AppTheme.dark,
///   themeMode: ThemeMode.system,
/// )
/// ```
abstract final class AppTheme {
  // Seed color for Material 3 dynamic theming
  static const Color seedColor = AppColors.primary;

  /// Pre-built light theme
  static final ThemeData light = _build(Brightness.light);

  /// Pre-built dark theme
  static final ThemeData dark = _build(Brightness.dark);

  /// Build a complete ThemeData for the given brightness
  static ThemeData _build(Brightness brightness) {
    final isDark = brightness == Brightness.dark;

    // Base color scheme from seed
    final scheme = ColorScheme.fromSeed(
      seedColor: seedColor,
      brightness: brightness,
      primary: AppColors.primary,
      error: AppColors.alert,
    );

    // Component radii
    const double defaultRadius = 16.0;
    const double pillRadius = 999.0;

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,

      // ============================================
      // Scaffold & Background
      // ============================================
      scaffoldBackgroundColor: AppColors.surface(isDark),

      // ============================================
      // Typography
      // ============================================
      textTheme:
          GoogleFonts.poppinsTextTheme(
            brightness == Brightness.dark
                ? ThemeData.dark().textTheme
                : ThemeData.light().textTheme,
          ).apply(
            bodyColor: AppColors.textPrimary(isDark),
            displayColor: AppColors.textPrimary(isDark),
          ),

      // ============================================
      // App Bar
      // ============================================
      appBarTheme: AppBarTheme(
        backgroundColor: isDark ? AppColors.darkSurface : AppColors.neutral0,
        foregroundColor: AppColors.textPrimary(isDark),
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        centerTitle: true,
        titleTextStyle: GoogleFonts.poppins(
          fontSize: 18,
          fontWeight: FontWeight.w600,
          color: AppColors.textPrimary(isDark),
        ),
        iconTheme: IconThemeData(
          color: AppColors.textSecondary(isDark),
          size: 24,
        ),
      ),

      // ============================================
      // Cards
      // ============================================
      cardTheme: CardThemeData(
        color: AppColors.cardBackground(isDark),
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(defaultRadius),
          side: BorderSide(color: AppColors.cardBorder(isDark), width: 1),
        ),
        margin: EdgeInsets.zero,
      ),

      // ============================================
      // Buttons
      // ============================================
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.primaryButtonBg(isDark),
          foregroundColor: AppColors.primaryButtonFg(isDark),
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(defaultRadius),
          ),
          textStyle: GoogleFonts.poppins(
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),

      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.primaryButtonBg(isDark),
          foregroundColor: AppColors.primaryButtonFg(isDark),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(defaultRadius),
          ),
        ),
      ),

      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.textPrimary(isDark),
          side: BorderSide(color: AppColors.cardBorder(isDark)),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(defaultRadius),
          ),
        ),
      ),

      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.primary,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          textStyle: GoogleFonts.poppins(fontWeight: FontWeight.w600),
        ),
      ),

      // ============================================
      // Input Fields
      // ============================================
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.transparent,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(defaultRadius),
          borderSide: BorderSide(color: AppColors.cardBorder(isDark), width: 1),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(defaultRadius),
          borderSide: BorderSide(color: AppColors.cardBorder(isDark), width: 1),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(defaultRadius),
          borderSide: const BorderSide(color: AppColors.primary, width: 2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(defaultRadius),
          borderSide: const BorderSide(color: AppColors.alert, width: 1),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
        hintStyle: GoogleFonts.poppins(
          color: AppColors.textTertiary(isDark),
          fontSize: 14,
        ),
      ),

      // ============================================
      // Dropdown Buttons
      // ============================================
      dropdownMenuTheme: DropdownMenuThemeData(
        menuStyle: MenuStyle(
          backgroundColor: WidgetStateProperty.all(
            AppColors.cardBackground(isDark),
          ),
          elevation: const WidgetStatePropertyAll(0),
          shape: WidgetStateProperty.all(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(defaultRadius),
              side: BorderSide(color: AppColors.cardBorder(isDark), width: 1),
            ),
          ),
        ),
      ),

      // ============================================
      // Chips
      // ============================================
      chipTheme: ChipThemeData(
        backgroundColor: AppColors.secondaryButtonBg(isDark),
        labelStyle: GoogleFonts.poppins(
          fontSize: 13,
          fontWeight: FontWeight.w500,
          color: AppColors.secondaryButtonFg(isDark),
        ),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(pillRadius)),
        ),
        side: BorderSide.none,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      ),

      // ============================================
      // Bottom Sheets
      // ============================================
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: AppColors.surfaceElevated(isDark),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        dragHandleColor: AppColors.textTertiary(isDark),
      ),

      // ============================================
      // Dialogs
      // ============================================
      dialogTheme: DialogThemeData(
        backgroundColor: AppColors.surfaceElevated(isDark),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(defaultRadius),
        ),
        elevation: 0,
      ),

      // ============================================
      // Dividers
      // ============================================
      dividerTheme: DividerThemeData(
        color: AppColors.cardBorder(isDark),
        thickness: 1,
        space: 1,
      ),

      // ============================================
      // List Tiles
      // ============================================
      listTileTheme: ListTileThemeData(
        contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(defaultRadius),
        ),
        iconColor: AppColors.textSecondary(isDark),
        textColor: AppColors.textPrimary(isDark),
      ),

      // ============================================
      // Floating Action Buttons
      // ============================================
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: AppColors.primaryButtonBg(isDark),
        foregroundColor: AppColors.primaryButtonFg(isDark),
        elevation: 0,
        highlightElevation: 0,
        shape: const CircleBorder(),
      ),

      // ============================================
      // Icon Buttons
      // ============================================
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          padding: const EdgeInsets.all(12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(defaultRadius),
          ),
        ),
      ),

      // ============================================
      // Snack Bars
      // ============================================
      snackBarTheme: SnackBarThemeData(
        backgroundColor: isDark
            ? AppColors.darkSurfaceHigh
            : AppColors.neutral800,
        contentTextStyle: GoogleFonts.poppins(
          color: AppColors.neutral0,
          fontSize: 14,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(defaultRadius),
        ),
        behavior: SnackBarBehavior.floating,
      ),

      // ============================================
      // Progress Indicators
      // ============================================
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: AppColors.primary,
        linearTrackColor: isDark ? AppColors.darkBorder : AppColors.neutral200,
        circularTrackColor: isDark
            ? AppColors.darkBorder
            : AppColors.neutral200,
      ),

      // ============================================
      // Switches & Checkboxes
      // ============================================
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return AppColors.primary;
          }
          return isDark ? AppColors.darkTextTertiary : AppColors.neutral400;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return AppColors.primary.withOpacity(0.5);
          }
          return isDark ? AppColors.darkBorder : AppColors.neutral300;
        }),
      ),

      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return AppColors.primary;
          }
          return Colors.transparent;
        }),
        checkColor: WidgetStateProperty.all(AppColors.neutral0),
        side: BorderSide(color: AppColors.textTertiary(isDark)),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
      ),

      // ============================================
      // Tabs
      // ============================================
      tabBarTheme: TabBarThemeData(
        labelColor: AppColors.primary,
        unselectedLabelColor: AppColors.textSecondary(isDark),
        indicatorColor: AppColors.primary,
        labelStyle: GoogleFonts.poppins(
          fontWeight: FontWeight.w600,
          fontSize: 14,
        ),
        unselectedLabelStyle: GoogleFonts.poppins(
          fontWeight: FontWeight.w500,
          fontSize: 14,
        ),
      ),
    );
  }
}

/// Convenience getters on [BuildContext] for accessing theme colors.
///
/// Eliminates the need to repeatedly call `Theme.of(context)` and
/// `AppColors.*` with the `isDark` flag.
///
/// ```dart
/// Color textColor = context.textPrimary;
/// Color bg = context.statusBg(StatusType.alert);
/// ```
extension ThemeColorsExtension on BuildContext {
  /// The current [Brightness] (light or dark).
  Brightness get brightness => Theme.of(this).brightness;

  /// Whether the current theme is dark mode.
  bool get isDark => brightness == Brightness.dark;

  /// The active [ColorScheme].
  ColorScheme get scheme => Theme.of(this).colorScheme;

  /// Primary text color for the current brightness.
  Color get textPrimary => AppColors.textPrimary(isDark);

  /// Secondary / subdued text color.
  Color get textSecondary => AppColors.textSecondary(isDark);

  /// Tertiary / muted text color (placeholders, hints).
  Color get textTertiary => AppColors.textTertiary(isDark);

  /// Card background color.
  Color get cardBg => AppColors.cardBackground(isDark);

  /// Card border color.
  Color get cardBorder => AppColors.cardBorder(isDark);

  /// Main surface / scaffold background color.
  Color get surfaceColor => AppColors.surface(isDark);

  /// Elevated surface color (sheets, dialogs, cards).
  Color get surfaceElevated => AppColors.surfaceElevated(isDark);

  /// Status indicator background color for [type].
  Color statusBg(StatusType type) => AppColors.statusIndicatorBg(isDark, type);

  /// Status indicator border color for [type].
  Color statusBorder(StatusType type) =>
      AppColors.statusIndicatorBorder(isDark, type);

  /// Status indicator foreground / text color for [type].
  Color statusFg(StatusType type) => AppColors.statusIndicatorFg(isDark, type);
}
