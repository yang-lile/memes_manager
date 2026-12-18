import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:memes_manager/app/theme/system_accent.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('top.lilua.memes_manager/system');

  void answer(Future<Object?> Function(MethodCall)? handler) {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          ..setMockMethodCallHandler(channel, handler);
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
  }

  test('reads the accent the system drew from the wallpaper', () async {
    // Android hands colors over as signed 32 bit integers.
    answer((call) async => call.method == 'accentColor' ? -12627531 : null);

    expect(await readSystemAccent(), const Color(0xFF3F51B5));
  });

  test('has none on a system that has no accent', () async {
    answer((call) async => null);

    expect(await readSystemAccent(), isNull);
  });

  test('has none where the platform does not answer', () async {
    expect(await readSystemAccent(), isNull);
  });

  test('is none until the app is started with one', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    expect(container.read(systemAccentProvider), isNull);
  });
}
