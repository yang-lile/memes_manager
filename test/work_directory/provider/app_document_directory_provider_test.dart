import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:memes_manager/work_directory/provider/app_document_directory_provider.dart';

void main() {
  test('has to be given by whoever starts the app', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    expect(
      () => container.read(appDocumentDirectoryProvider),
      throwsA(anything),
    );
  });
}
