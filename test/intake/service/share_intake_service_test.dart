import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:memes_manager/intake/service/share_intake_service.dart';
import 'package:memes_manager/memes_package/model/incoming_file.dart';
import 'package:path/path.dart' as p;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('top.lilua.memes_manager/share');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  late Directory temp;
  late ProviderContainer container;
  late List<List<IncomingFile>> batches;

  /// What the platform has waiting, handed over once.
  late List<String> waiting;
  late int takes;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('share_test');
    addTearDown(() => temp.delete(recursive: true));
    waiting = [];
    takes = 0;
    batches = [];
    container = ProviderContainer();
    addTearDown(container.dispose);
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
  });

  void mockPlatform() =>
      messenger.setMockMethodCallHandler(channel, (call) async {
        expect(call.method, 'take');
        takes++;
        final handed = waiting;
        waiting = [];
        return handed;
      });

  String shared(String name, List<int> bytes) {
    final file = File(p.join(temp.path, name))..writeAsBytesSync(bytes);
    return file.path;
  }

  void listen() => container.listen(sharedFilesProvider, (_, next) {
    if (next case AsyncData(:final value)) batches.add(value);
  });

  /// Stands for the platform telling that another app shared something.
  Future<void> announce(String method) => messenger.handlePlatformMessage(
    channel.name,
    channel.codec.encodeMethodCall(MethodCall(method)),
    (_) {},
  );

  test('offers what the app was opened with', () async {
    mockPlatform();
    waiting = [
      shared('a.png', [1, 2]),
      shared('b.png', [3]),
    ];

    listen();
    await pumpEventQueue();

    expect(batches, hasLength(1));
    expect([for (final file in batches.single) file.name], ['a.png', 'b.png']);
    expect(await batches.single.first.readAsBytes(), [1, 2]);
  });

  test('offers nothing when the app was opened the usual way', () async {
    mockPlatform();

    listen();
    await pumpEventQueue();

    expect(takes, 1);
    expect(batches, isEmpty);
  });

  test('offers what is shared while the app is open', () async {
    mockPlatform();
    listen();
    await pumpEventQueue();

    waiting = [
      shared('c.png', [4]),
    ];
    await announce('shared');
    await pumpEventQueue();

    expect([for (final file in batches.single) file.name], ['c.png']);
  });

  test('pays no attention to other calls', () async {
    mockPlatform();
    listen();
    await pumpEventQueue();

    waiting = [
      shared('c.png', [4]),
    ];
    await announce('something else');
    await pumpEventQueue();

    expect(takes, 1);
    expect(batches, isEmpty);
  });

  test('stays quiet where nothing can be shared with the app', () async {
    // No platform side at all, as on every platform but Android.
    listen();
    await pumpEventQueue();

    expect(batches, isEmpty);
  });

  test('offers nothing once it is disposed of', () async {
    final answer = Completer<List<String>>();
    messenger.setMockMethodCallHandler(channel, (call) => answer.future);
    final service = container.read(shareIntakeServiceProvider);
    final received = <List<IncomingFile>>[];
    final subscription = service.batches.listen(received.add);
    await pumpEventQueue();

    await subscription.cancel();
    await service.dispose();
    answer.complete([
      shared('late.png', [5]),
    ]);
    await pumpEventQueue();

    expect(received, isEmpty);
  });
}
