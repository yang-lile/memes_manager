import 'dart:io';

import 'package:memes_manager/settings/controller/app_cache.dart';

/// A cache of [bytes] that is only pretended, so that widget tests touch no
/// disk.
class FakeAppCache extends AppCache {
  new([this.bytes = 0]) : super(Directory('cache'));

  int bytes;
  int cleared = 0;

  @override
  Future<int> size() async => bytes;

  @override
  Future<int> clear() async {
    cleared++;
    final freed = bytes;
    bytes = 0;
    return freed;
  }
}
