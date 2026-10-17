import 'package:flutter/material.dart';

abstract final class AppColors {
  static const navy = Color(0xFF202F58);
  static const blue = Color(0xFF3463AC);
  static const yellow = Color(0xFFF9E348);
  static const orange = Color(0xFFF08519);
  static const charcoal = Color(0xFF575757);
  static const lightGray = Color(0xFFB2B2B2);
  static const surface = Color(0xFFFAFBFD);
  static const paleBlue = Color(0xFFF2F6FC);
  static const softOrange = Color(0xFFFFF5E9);
  static const outlineSoft = Color(0xFFE2E7EF);
}

abstract final class AppSpacing {
  static const xSmall = 8.0;
  static const small = 12.0;
  static const medium = 16.0;
  static const large = 24.0;
  static const xLarge = 32.0;
  static const xxLarge = 48.0;
}

abstract final class AppRadii {
  static const small = 12.0;
  static const medium = 18.0;
  static const large = 28.0;
  static const pill = 999.0;
}

abstract final class AppElevation {
  static const low = 2.0;
  static const medium = 6.0;
}

abstract final class AppTheme {
  static ThemeData get light {
    const colorScheme = ColorScheme.light(
      primary: AppColors.blue,
      onPrimary: Colors.white,
      primaryContainer: AppColors.paleBlue,
      onPrimaryContainer: AppColors.navy,
      secondary: AppColors.orange,
      onSecondary: AppColors.navy,
      secondaryContainer: AppColors.softOrange,
      onSecondaryContainer: AppColors.navy,
      surface: Colors.white,
      onSurface: AppColors.navy,
      onSurfaceVariant: AppColors.charcoal,
      outline: AppColors.lightGray,
      outlineVariant: AppColors.outlineSoft,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      fontFamily: 'Montserrat',
      scaffoldBackgroundColor: AppColors.surface,
      textTheme: Typography.material2021().black.apply(
        fontFamily: 'Montserrat',
        bodyColor: AppColors.charcoal,
        displayColor: AppColors.navy,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: colorScheme.surface,
        foregroundColor: colorScheme.onSurface,
        centerTitle: false,
        elevation: 0,
        scrolledUnderElevation: AppElevation.low,
        titleTextStyle: TextStyle(
          color: colorScheme.onSurface,
          fontFamily: 'Montserrat',
          fontSize: 20,
          fontWeight: FontWeight.w700,
        ),
      ),
      cardTheme: CardThemeData(
        color: colorScheme.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.medium),
          side: BorderSide(color: colorScheme.outlineVariant),
        ),
      ),
      chipTheme: const ChipThemeData(
        backgroundColor: Colors.white,
        selectedColor: AppColors.paleBlue,
        checkmarkColor: AppColors.blue,
        side: BorderSide(color: AppColors.outlineSoft),
        labelStyle: TextStyle(color: AppColors.navy),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: colorScheme.surface,
        indicatorColor: colorScheme.primaryContainer,
        elevation: AppElevation.low,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);

          return TextStyle(
            color: selected
                ? colorScheme.primary
                : colorScheme.onSurfaceVariant,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
          );
        }),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: colorScheme.primary,
        foregroundColor: colorScheme.onPrimary,
        elevation: AppElevation.low,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.medium),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          textStyle: const TextStyle(fontWeight: FontWeight.w600),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadii.pill),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.navy,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          textStyle: const TextStyle(fontWeight: FontWeight.w600),
          side: const BorderSide(color: AppColors.outlineSoft),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadii.pill),
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.paleBlue,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.medium),
          borderSide: const BorderSide(color: AppColors.outlineSoft),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.medium),
          borderSide: const BorderSide(color: AppColors.outlineSoft),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.medium),
          borderSide: const BorderSide(color: AppColors.blue, width: 1.5),
        ),
      ),
    );
  }
}
