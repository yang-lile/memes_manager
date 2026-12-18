import 'package:flutter_test/flutter_test.dart';
import 'package:memes_manager/memes_package/model/meme.dart';
import 'package:memes_manager/memes_package/model/meme_content.dart';
import 'package:memes_manager/memes_package/model/pack_cover.dart';

import '../../helpers/helpers.dart';

void main() {
  final shrug = Meme(
    id: 'shrug',
    content: const MemeContent.text(text: 'shrug'),
    addedAt: DateTime.utc(2026),
  );

  test('is the first picture of the pack', () {
    final pack = imagePack('cats', 2);

    expect(
      pack.copyWith(memes: [shrug, ...pack.memes]).cover?.relativePath,
      'cats-1.png',
    );
  });

  test('is the cover meme when the pack names one', () {
    final pack = imagePack('cats', 2).copyWith(coverMemeId: 'cats-2.png');

    expect(pack.cover?.relativePath, 'cats-2.png');
  });

  test('is the first picture when the cover meme is gone', () {
    final pack = imagePack('cats', 2).copyWith(coverMemeId: 'gone');

    expect(pack.cover?.relativePath, 'cats-1.png');
  });

  test('is none in a pack without pictures', () {
    expect(imagePack('cats', 0).cover, isNull);
    expect(samplePack('text', memes: [shrug]).cover, isNull);
  });
}
