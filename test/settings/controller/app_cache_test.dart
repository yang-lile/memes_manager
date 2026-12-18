import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:memes_manager/settings/controller/app_cache.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory root;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('app_cache_test');
    addTearDown(() async {
      await Process.run('chmod', ['-R', 'u+w', root.path]);
      await root.delete(recursive: true);
    });
  });

  Future<void> write(String path, int bytes) async {
    final file = File(p.join(root.path, path));
    await file.create(recursive: true);
    await file.writeAsBytes(List.filled(bytes, 0));
  }

  test('counts the files in it, however deep', () async {
    await write('a.mmpack', 100);
    await write('share_plus/b.png', 20);
    await Link(p.join(root.path, 'link')).create(p.join(root.path, 'a.mmpack'));

    expect(await AppCache(root).size(), 120);
  });

  test('is empty when there is no directory yet', () async {
    final cache = AppCache(Directory(p.join(root.path, 'none')));

    expect(await cache.size(), 0);
    expect(await cache.clear(), 0);
  });

  test('clears everything in it, and keeps itself', () async {
    await write('a.mmpack', 100);
    await write('share_plus/b.png', 20);

    final freed = await AppCache(root).clear();

    expect(freed, 120);
    expect(root.existsSync(), isTrue);
    expect(root.listSync(), isEmpty);
  });

  test('leaves what cannot be deleted, and counts it out', () async {
    await write('a.mmpack', 100);
    await write('held/b.png', 20);
    // A directory that cannot be changed keeps what is in it.
    await Process.run('chmod', ['a-w', p.join(root.path, 'held')]);

    final freed = await AppCache(root).clear();

    expect(freed, 100);
    expect(File(p.join(root.path, 'held', 'b.png')).existsSync(), isTrue);
  });

  test('is the cache directory of the app, measured afresh', () async {
    await write('a.mmpack', 7);
    final container = ProviderContainer(
      overrides: [cacheDirectoryProvider.overrideWithValue(root)],
    );
    addTearDown(container.dispose);

    expect(container.read(appCacheProvider).directory, root);
    expect(await container.read(cacheSizeProvider.future), 7);
  });

  test('has no directory until the app is given one', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    expect(
      () => container.read(cacheDirectoryProvider),
      throwsA(isA<Object>()),
    );
  });
}
