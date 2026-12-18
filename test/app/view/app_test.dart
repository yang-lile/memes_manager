import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:memes_manager/app/app.dart';
import 'package:memes_manager/app/theme/app_theme.dart';
import 'package:memes_manager/app/theme/system_accent.dart';
import 'package:memes_manager/home/riverpod/memes_packages_riverpod.dart';
import 'package:memes_manager/home/view/home_page.dart';
import 'package:memes_manager/work_directory/provider/app_document_directory_provider.dart';

void main() {
  Future<MaterialApp> pumpApp(WidgetTester tester, {Color? accent}) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDocumentDirectoryProvider.overrideWithValue(Directory('root')),
          getMemesPackagesRiverpodProvider.overrideWith((ref) => []),
          systemAccentProvider.overrideWithValue(accent),
        ],
        // Built at run time so that coverage sees the constructor.
        // ignore: prefer_const_constructors
        child: App(),
      ),
    );
    await tester.pump();
    return tester.widget<MaterialApp>(find.byType(MaterialApp));
  }

  testWidgets('opens on the home page', (tester) async {
    await pumpApp(tester);

    expect(find.byType(HomePage), findsOneWidget);
  });

  testWidgets('follows the system between light and dark', (tester) async {
    final app = await pumpApp(tester);

    expect(app.themeMode, ThemeMode.system);
    expect(app.theme, buildAppTheme(brightness: Brightness.light));
    expect(app.darkTheme, buildAppTheme(brightness: Brightness.dark));
  });

  testWidgets('takes the accent of the system', (tester) async {
    const accent = Color(0xFF3F51B5);

    final app = await pumpApp(tester, accent: accent);

    expect(
      app.theme!.colorScheme,
      buildAppTheme(brightness: Brightness.light, accent: accent).colorScheme,
    );
  });
}
