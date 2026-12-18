import 'package:flutter_test/flutter_test.dart';
import 'package:memes_manager/home/widgets/meme_details.dart';
import 'package:memes_manager/l10n/gen/app_localizations_zh.dart';
import 'package:memes_manager/memes_package/model/meme.dart';
import 'package:memes_manager/memes_package/model/meme_content.dart';

import '../../helpers/helpers.dart';

void main() {
  final l10n = AppLocalizationsZh();
  final asset = sampleAsset('stickers/cat 1.png');

  Meme meme(MemeContent content, {String? title, int useCount = 0}) => Meme(
    id: 'm',
    content: content,
    addedAt: DateTime.utc(2026),
    title: title,
    useCount: useCount,
  );

  test('a meme goes by its title, or else its file name or its text', () {
    final picture = MemeContent.image(asset: asset);

    expect(memeName(meme(picture, title: '猫')), '猫');
    expect(memeName(meme(picture)), 'cat 1.png');
    expect(memeName(meme(const MemeContent.text(text: 'shrug'))), 'shrug');
  });

  test('formats go by a short name', () {
    expect(formatName('image/png'), 'PNG');
    expect(formatName('image/svg+xml'), 'SVG');
    expect(formatName('application/x-tgsticker'), 'TGSTICKER');
    expect(formatName('video/webm'), 'WEBM');
  });

  test('sizes read in the unit that fits', () {
    expect(formatByteSize(972), '972 B');
    expect(formatByteSize(17644), '17 KB');
    expect(formatByteSize(3 * 1024 * 1024 + 300000), '3.3 MB');
  });

  test('details tell the format, the size and the use of a meme', () {
    final sized = asset.copyWith(width: 240, height: 120, byteSize: 2048);

    expect(
      memeDetails(l10n, meme(MemeContent.image(asset: asset))),
      'PNG · 1 B',
    );
    expect(
      memeDetails(l10n, meme(MemeContent.image(asset: sized), useCount: 3)),
      'PNG · 240×120 · 2 KB · 已分享 3 次',
    );
    // A width alone is no size.
    expect(
      memeDetails(
        l10n,
        meme(MemeContent.image(asset: sized.copyWith(height: null))),
      ),
      'PNG · 2 KB',
    );
  });

  test('a text meme has only its use to tell', () {
    const text = MemeContent.text(text: 'shrug');

    expect(memeDetails(l10n, meme(text)), isEmpty);
    expect(memeDetails(l10n, meme(text, useCount: 1)), '已分享 1 次');
  });
}
