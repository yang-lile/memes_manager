import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:hooks_riverpod/misc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:memes_manager/l10n/l10n.dart';
import 'package:memes_manager/settings/controller/app_cache.dart';
import 'package:memes_manager/settings/controller/settings.dart';
import 'package:memes_manager/work_directory/provider/app_document_directory_provider.dart';

import 'fake_app_cache.dart';
import 'memory_settings_store.dart';

extension PumpApp on WidgetTester {
  /// Shows [widget] in the app, with [settings] kept in memory.
  Future<void> pumpApp(
    Widget widget, {
    List<Override> overrides = const [],
    SettingsStore? settings,
    AppCache? cache,
  }) {
    return pumpWidget(
      ProviderScope(
        overrides: [
          appDocumentDirectoryProvider.overrideWithValue(Directory('root')),
          appCacheProvider.overrideWithValue(cache ?? FakeAppCache()),
          settingsStoreProvider.overrideWithValue(
            settings ?? MemorySettingsStore(),
          ),
          ...overrides,
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: widget,
        ),
      ),
    );
  }
}
