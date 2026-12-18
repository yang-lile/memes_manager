import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:memes_manager/settings/controller/settings.dart';
import 'package:memes_manager/settings/model/app_settings.dart';
import 'package:memes_manager/work_directory/provider/app_document_directory_provider.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory root;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('settings_test');
    addTearDown(() => root.delete(recursive: true));
  });

  File settingsFile() => File(p.join(root.path, 'settings.json'));

  ProviderContainer app() {
    final container = ProviderContainer(
      overrides: [appDocumentDirectoryProvider.overrideWithValue(root)],
    );
    addTearDown(container.dispose);
    return container;
  }

  test('are the defaults on first launch', () {
    expect(app().read(settingsProvider), const AppSettings());
    expect(settingsFile().existsSync(), isFalse);
  });

  test('are kept between launches', () async {
    final first = app();
    await first.read(settingsProvider.notifier).setAuthor('  小李 ');
    await first
        .read(settingsProvider.notifier)
        .setMemeLayout(MemeLayout.stickers);

    expect(
      first.read(settingsProvider),
      const AppSettings(author: '小李', memeLayout: MemeLayout.stickers),
    );
    expect(
      app().read(settingsProvider),
      const AppSettings(author: '小李', memeLayout: MemeLayout.stickers),
    );
    expect(jsonDecode(settingsFile().readAsStringSync()), {
      'author': '小李',
      'memeLayout': 'stickers',
    });
    expect(File('${settingsFile().path}.tmp').existsSync(), isFalse);
  });

  test('remember the pack on screen', () async {
    final container = app();
    await container.read(settingsProvider.notifier).setLastPack('cats');
    final written = settingsFile().lastModifiedSync();

    // The same pack again changes nothing, and writes nothing.
    await container.read(settingsProvider.notifier).setLastPack('cats');

    expect(app().read(settingsProvider).lastPackId, 'cats');
    expect(settingsFile().lastModifiedSync(), written);
  });

  test('an empty author means none', () async {
    final container = app();
    await container.read(settingsProvider.notifier).setAuthor('小李');

    await container.read(settingsProvider.notifier).setAuthor('   ');

    expect(container.read(settingsProvider).author, isNull);
    expect(app().read(settingsProvider).author, isNull);
  });

  test('start over when the file cannot be read', () {
    settingsFile().writeAsStringSync('{ not json');
    expect(app().read(settingsProvider), const AppSettings());

    settingsFile().writeAsStringSync('[1, 2]');
    expect(app().read(settingsProvider), const AppSettings());
  });

  test('are written where the app keeps its files', () async {
    final store = app().read(settingsStoreProvider);
    final nested = SettingsStore(
      File(p.join(root.path, 'not yet', SettingsStore.fileName)),
    );

    await nested.save(const AppSettings(author: 'a'));

    expect(store.file.path, settingsFile().path);
    expect(nested.load(), const AppSettings(author: 'a'));
  });
}
