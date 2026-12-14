import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// AFLAH brand palette.
class AppColors {
  AppColors._();

  static const primary = Color(0xFF7A1F24); // Logo maroon
  static const primaryLight = Color(0xFF9B2F35);
  static const primarySoft = Color(0xFFF5E8E8);
  static const primaryDark = Color(0xFF3B0E11); // Footer
  static const accent = Color(0xFFB8862F); // Warm gold
  static const accentSoft = Color(0xFFF7EEDC);
  static const gold = Color(0xFFB45309); // Accent badge (Low GI)
  static const goldSoft = Color(0xFFFEF3C7);
  static const background = Color(0xFFFAF8F5);
  static const surface = Color(0xFFFFFFFF);
  static const border = Color(0xFFE6E2D8);
  static const textPrimary = Color(0xFF241A1B);
  static const textSecondary = Color(0xFF675B5C);
  static const error = Color(0xFFB91C1C);
  static const errorSoft = Color(0xFFFDECEC);
}

/// Responsive breakpoints: mobile < 600, tablet 600–1024, desktop > 1024.
class Breakpoints {
  Breakpoints._();

  static const double mobile = 600;
  static const double desktop = 1024;

  static double width(BuildContext context) => MediaQuery.sizeOf(context).width;
  static bool isMobile(BuildContext context) => width(context) < mobile;
  static bool isTablet(BuildContext context) {
    final w = width(context);
    return w >= mobile && w <= desktop;
  }

  static bool isDesktop(BuildContext context) => width(context) > desktop;

  /// Returns one of three values depending on the current breakpoint.
  static T value<T>(
    BuildContext context, {
    required T mobile,
    required T tablet,
    required T desktop,
  }) {
    if (isDesktop(context)) return desktop;
    if (isMobile(context)) return mobile;
    return tablet;
  }

  static double hPadding(BuildContext context) =>
      value(context, mobile: 16.0, tablet: 28.0, desktop: 48.0);
}

/// Typography helpers.
class AppText {
  AppText._();

  static TextStyle serif(
    double size, {
    FontWeight weight = FontWeight.w600,
    Color color = AppColors.textPrimary,
    double? height,
    FontStyle? style,
  }) => GoogleFonts.fraunces(
    fontSize: size,
    fontWeight: weight,
    color: color,
    height: height ?? 1.15,
    fontStyle: style,
  );

  static TextStyle sans(
    double size, {
    FontWeight weight = FontWeight.w400,
    Color color = AppColors.textPrimary,
    double? height,
    double? letterSpacing,
    TextDecoration? decoration,
  }) => GoogleFonts.plusJakartaSans(
    fontSize: size,
    fontWeight: weight,
    color: color,
    height: height,
    letterSpacing: letterSpacing,
    decoration: decoration,
    decorationColor: color,
  );

  static TextStyle eyebrow({Color color = AppColors.accent}) =>
      sans(12, weight: FontWeight.w700, color: color, letterSpacing: 1.6);
}

class AppTheme {
  AppTheme._();

  static ThemeData light() {
    final base = ThemeData(
      useMaterial3: true,
      fontFamily: GoogleFonts.plusJakartaSans().fontFamily,
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppColors.primary,
        primary: AppColors.primary,
        secondary: AppColors.accent,
        surface: AppColors.surface,
        error: AppColors.error,
      ),
      scaffoldBackgroundColor: AppColors.background,
    );
    final textTheme = base.textTheme.apply(
      bodyColor: AppColors.textPrimary,
      displayColor: AppColors.textPrimary,
    );
    return base.copyWith(
      textTheme: textTheme,
      dividerColor: AppColors.border,
      dividerTheme: const DividerThemeData(color: AppColors.border, space: 1),
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.surface,
        foregroundColor: AppColors.textPrimary,
        elevation: 0,
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          textStyle: AppText.sans(14, weight: FontWeight.w700),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.primary,
          side: const BorderSide(color: AppColors.primary, width: 1.4),
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          textStyle: AppText.sans(14, weight: FontWeight.w700),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.primary,
          textStyle: AppText.sans(14, weight: FontWeight.w600),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.surface,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 14,
        ),
        labelStyle: AppText.sans(14, color: AppColors.textSecondary),
        hintStyle: AppText.sans(14, color: AppColors.textSecondary),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: AppColors.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: AppColors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
        ),
      ),
      chipTheme: base.chipTheme.copyWith(
        backgroundColor: AppColors.surface,
        selectedColor: AppColors.primary,
        side: const BorderSide(color: AppColors.border),
        // White on the dark selected fill, dark otherwise.
        labelStyle: AppText.sans(13, weight: FontWeight.w600).copyWith(
          color: WidgetStateColor.resolveWith(
            (s) =>
                s.contains(WidgetState.selected) &&
                    !s.contains(WidgetState.disabled)
                ? Colors.white
                : AppColors.textPrimary,
          ),
        ),
        checkmarkColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.textPrimary,
        contentTextStyle: AppText.sans(14, color: Colors.white),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? Colors.white : null,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? AppColors.primary : null,
        ),
      ),
      sliderTheme: base.sliderTheme.copyWith(
        activeTrackColor: AppColors.primary,
        thumbColor: AppColors.primary,
        inactiveTrackColor: AppColors.border,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
      expansionTileTheme: const ExpansionTileThemeData(
        iconColor: AppColors.primary,
        collapsedIconColor: AppColors.textSecondary,
        shape: Border(),
        collapsedShape: Border(),
      ),
    );
  }
}

/// Formats a value in Qatari Riyals, e.g. "QAR 1,234.50".
String qar(num value, {bool decimals = true}) {
  final negative = value < 0;
  final fixed = value.abs().toStringAsFixed(decimals ? 2 : 0);
  final parts = fixed.split('.');
  final grouped = parts[0].replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => ',',
  );
  return '${negative ? '-' : ''}QAR $grouped${decimals ? '.${parts[1]}' : ''}';
}

const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];
const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

/// e.g. "Sat, 5 Dec 2026"
String formatDate(DateTime d) =>
    '${_weekdays[d.weekday - 1]}, ${d.day} ${_months[d.month - 1]} ${d.year}';

/// e.g. "05 Dec 2026, 18:05"
String formatDateTime(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')} ${_months[d.month - 1]} ${d.year}, '
    '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

/// e.g. "05 Dec 2026"
String formatShortDate(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')} ${_months[d.month - 1]} ${d.year}';

/// e.g. "5 Dec"
String formatDayMonth(DateTime d) => '${d.day} ${_months[d.month - 1]}';
