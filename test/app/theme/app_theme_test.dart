import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:memes_manager/app/theme/app_theme.dart';

void main() {
  test('takes the colors of the phone when the system has an accent', () {
    const accent = Color(0xFF3F51B5);

    final theme = buildAppTheme(brightness: Brightness.light, accent: accent);

    expect(theme.colorScheme, ColorScheme.fromSeed(seedColor: accent));
  });

  test('has vivid colors of its own otherwise', () {
    final theme = buildAppTheme(brightness: Brightness.light);

    expect(
      theme.colorScheme,
      ColorScheme.fromSeed(
        seedColor: fallbackSeedColor,
        dynamicSchemeVariant: DynamicSchemeVariant.vibrant,
      ),
    );
  });

  test('takes the colors of the pack on screen before any other', () {
    const accent = Color(0xFF3F51B5);
    const packColor = Color(0xFFE53935);

    final theme = buildAppTheme(
      brightness: Brightness.dark,
      accent: accent,
      packColor: packColor,
    );

    expect(
      theme.colorScheme,
      ColorScheme.fromSeed(
        seedColor: packColor,
        brightness: Brightness.dark,
        dynamicSchemeVariant: DynamicSchemeVariant.content,
      ),
    );
  });

  test('comes in light and in dark', () {
    final light = buildAppTheme(brightness: Brightness.light);
    final dark = buildAppTheme(brightness: Brightness.dark);

    expect(light.colorScheme.brightness, Brightness.light);
    expect(dark.colorScheme.brightness, Brightness.dark);
    expect(dark.colorScheme.surface, isNot(light.colorScheme.surface));
  });

  test('is Material 3 Expressive wherever components have that variant', () {
    final theme = buildAppTheme(brightness: Brightness.light);
    const expressive = StyleVariant.material3Expressive;

    expect(theme.useMaterial3, isTrue);
    expect(theme.filledButtonTheme.variant, expressive);
    expect(theme.outlinedButtonTheme.variant, expressive);
    expect(theme.textButtonTheme.variant, expressive);
    expect(theme.elevatedButtonTheme.variant, expressive);
    expect(theme.iconButtonTheme.variant, expressive);
    expect(theme.floatingActionButtonTheme.variant, expressive);
    expect(theme.textTheme.titleMediumEmphasized, isNotNull);
  });
}
