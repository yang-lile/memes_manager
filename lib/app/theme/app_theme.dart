import 'package:material_ui/material_ui.dart';

/// The color the app is built around on phones that have no wallpaper colors
/// to offer.
const fallbackSeedColor = Color(0xFFFF8A00);

/// The Material 3 theme of the app, in its Expressive variant wherever the
/// components have one.
///
/// [accent] is the accent the system drew from the wallpaper. With it the app
/// takes the colors of the rest of the phone, without it colors of its own.
ThemeData buildAppTheme({required Brightness brightness, Color? accent}) {
  final colorScheme = ColorScheme.fromSeed(
    seedColor: accent ?? fallbackSeedColor,
    brightness: brightness,
    dynamicSchemeVariant: accent == null
        ? DynamicSchemeVariant.vibrant
        : DynamicSchemeVariant.tonalSpot,
  );
  const expressive = StyleVariant.material3Expressive;

  return ThemeData(
    colorScheme: colorScheme,
    typography: Typography.material2025(colorScheme: colorScheme),
    filledButtonTheme: const FilledButtonThemeData(variant: expressive),
    elevatedButtonTheme: const ElevatedButtonThemeData(variant: expressive),
    outlinedButtonTheme: const OutlinedButtonThemeData(variant: expressive),
    textButtonTheme: const TextButtonThemeData(variant: expressive),
    iconButtonTheme: const IconButtonThemeData(variant: expressive),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      variant: expressive,
    ),
    // The 2024 look: a rounded track with a gap and a stop indicator.
    // ignore: deprecated_member_use
    progressIndicatorTheme: const ProgressIndicatorThemeData(year2023: false),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
    bottomSheetTheme: const BottomSheetThemeData(showDragHandle: true),
    inputDecorationTheme: const InputDecorationThemeData(
      border: OutlineInputBorder(),
    ),
    tabBarTheme: const TabBarThemeData(dividerColor: Colors.transparent),
  );
}
