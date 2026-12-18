import 'dart:convert';
import 'dart:io';

import 'package:memes_manager/app/logger/app_log.dart';
import 'package:memes_manager/settings/model/app_settings.dart';
import 'package:memes_manager/work_directory/provider/app_document_directory_provider.dart';
import 'package:path/path.dart' as p;
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'settings.g.dart';

@Riverpod(keepAlive: true)
SettingsStore settingsStore(Ref ref) => SettingsStore(
  File(
    p.join(
      ref.watch(appDocumentDirectoryProvider).path,
      SettingsStore.fileName,
    ),
  ),
);

/// Keeps the settings in a JSON file.
class SettingsStore {
  new(this.file);

  static const fileName = 'settings.json';

  final File file;

  /// The settings saved last, or the defaults when there are none, or when
  /// they cannot be read: settings are a convenience, and losing them must
  /// not stop the app.
  AppSettings load() {
    if (!file.existsSync()) return const AppSettings();
    try {
      final json = jsonDecode(file.readAsStringSync());
      return AppSettings.fromJson(json as Map<String, Object?>);
    } on Object catch (error, stackTrace) {
      logger.w(
        'Unreadable settings, starting over',
        error: error,
        stackTrace: stackTrace,
      );
      return const AppSettings();
    }
  }

  Future<void> save(AppSettings settings) async {
    await file.parent.create(recursive: true);
    // Written next to the file and swapped in, so that a crash never leaves
    // half of it behind.
    final temporary = File('${file.path}.tmp');
    await temporary.writeAsString(jsonEncode(settings), flush: true);
    await temporary.rename(file.path);
  }
}

/// The settings of the app, saved on every change.
@Riverpod(keepAlive: true)
class Settings extends _$Settings {
  @override
  AppSettings build() => ref.watch(settingsStoreProvider).load();

  /// Sets the author given to new packs. An empty [author] means none.
  Future<void> setAuthor(String author) async {
    final trimmed = author.trim();
    state = state.copyWith(author: trimmed.isEmpty ? null : trimmed);
    await ref.read(settingsStoreProvider).save(state);
  }

  /// Remembers the pack identified by [packId] as the one on screen.
  Future<void> setLastPack(String packId) async {
    if (state.lastPackId == packId) return;
    state = state.copyWith(lastPackId: packId);
    await ref.read(settingsStoreProvider).save(state);
  }

  Future<void> setMemeLayout(MemeLayout layout) async {
    state = state.copyWith(memeLayout: layout);
    await ref.read(settingsStoreProvider).save(state);
  }
}
