import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:memes_manager/memes_package/model/incoming_file.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'share_intake_service.g.dart';

@riverpod
ShareIntakeService shareIntakeService(Ref ref) {
  final service = ShareIntakeService();
  ref.onDispose(service.dispose);
  return service;
}

/// The files other apps share with this one, batch by batch.
@riverpod
Stream<List<IncomingFile>> sharedFiles(Ref ref) =>
    ref.watch(shareIntakeServiceProvider).batches;

/// Receives what other apps send through the system share sheet.
///
/// The platform side copies the shared files into the cache and hands their
/// paths over; a batch is taken exactly once.
class ShareIntakeService {
  new() {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'shared') await _take();
    });
    _controller.onListen = _take;
  }

  static const _channel = MethodChannel('top.lilua.memes_manager/share');

  final _controller = StreamController<List<IncomingFile>>();

  Stream<List<IncomingFile>> get batches => _controller.stream;

  Future<void> _take() async {
    final List<String>? paths;
    try {
      paths = await _channel.invokeListMethod<String>('take');
    } on MissingPluginException {
      // Only Android has a share sheet wired to this app.
      return;
    }
    if (paths == null || paths.isEmpty || _controller.isClosed) return;
    _controller.add([for (final path in paths) IncomingFile.file(File(path))]);
  }

  Future<void> dispose() async {
    _channel.setMethodCallHandler(null);
    await _controller.close();
  }
}
