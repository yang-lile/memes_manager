import 'package:flutter_test/flutter_test.dart';
import 'package:memes_manager/settings/model/app_settings.dart';

void main() {
  test('start with no author and memes on cards', () {
    const settings = AppSettings();

    expect(settings.author, isNull);
    expect(settings.memeLayout, MemeLayout.cards);
  });

  test('read back what they wrote', () {
    const settings = AppSettings(
      author: '小李',
      lastPackId: 'cats',
      memeLayout: MemeLayout.masonry,
    );

    expect(AppSettings.fromJson(settings.toJson()), settings);
  });

  test('fall back to cards for a layout this version does not know', () {
    final settings = AppSettings.fromJson({'memeLayout': 'carousel'});

    expect(settings.memeLayout, MemeLayout.cards);
  });
}
