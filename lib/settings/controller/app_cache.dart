import 'dart:io';

import 'package:memes_manager/app/logger/app_log.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'app_cache.g.dart';

/// The directory the system lets the app keep throwaway files in: copies of
/// picked files, files handed to other apps when sharing, and the scratch
/// of saving and restoring. It never changes while the app runs.
@Riverpod(keepAlive: true)
Directory cacheDirectory(Ref ref) => throw UnimplementedError();

@Riverpod(keepAlive: true)
AppCache appCache(Ref ref) => AppCache(ref.watch(cacheDirectoryProvider));

/// How many bytes the cache takes up.
@riverpod
Future<int> cacheSize(Ref ref) => ref.watch(appCacheProvider).size();

/// The files of the app that may be thrown away at any time.
class AppCache {
  new(this.directory);

  final Directory directory;

  /// How many bytes the files in the cache take up.
  Future<int> size() async {
    if (!directory.existsSync()) return 0;
    var total = 0;
    await for (final entity in directory.list(
      recursive: true,
      followLinks: false,
    )) {
      // A file gone in the meantime is no longer a file, and counts for
      // nothing.
      if (entity is! File) continue;
      final stat = entity.statSync();
      if (stat.type == FileSystemEntityType.file) total += stat.size;
    }
    return total;
  }

  /// Deletes everything in the cache, as far as it can: a file another app
  /// still holds open is left for next time. Returns the bytes it freed.
  Future<int> clear() async {
    final before = await size();
    if (directory.existsSync()) {
      await for (final entity in directory.list(followLinks: false)) {
        try {
          await entity.delete(recursive: true);
        } on FileSystemException catch (error) {
          logger.w('Kept ${entity.path} in the cache', error: error);
        }
      }
    }
    return before - await size();
  }
}
