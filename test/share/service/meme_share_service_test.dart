import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:memes_manager/memes_package/model/meme.dart';
import 'package:memes_manager/memes_package/model/meme_content.dart';
import 'package:memes_manager/share/service/meme_share_service.dart';
import 'package:share_plus/share_plus.dart';
import 'package:share_plus_platform_interface/share_plus_platform_interface.dart';

import '../../helpers/helpers.dart';

class _FakeShare extends SharePlatform {
  ShareParams? shared;
  ShareResultStatus status = ShareResultStatus.success;

  @override
  Future<ShareResult> share(ShareParams params) async {
    shared = params;
    return ShareResult('', status);
  }
}

void main() {
  late _FakeShare platform;
  late MemeShareService service;
  final file = File('/packs/cats/a.png');

  Meme meme(MemeContent content) =>
      Meme(id: 'm', content: content, addedAt: DateTime.utc(2026));

  setUp(() {
    platform = _FakeShare();
    service = MemeShareService(share: SharePlus.custom(platform));
  });

  test('is there for the app, on the system share sheet', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    expect(container.read(memeShareServiceProvider), isA<MemeShareService>());
  });

  test('shares the file of a meme, as what it is', () async {
    final image = meme(MemeContent.image(asset: sampleAsset('a.png')));

    expect(await service.share(image, file), isTrue);

    final shared = platform.shared!.files!.single;
    expect(shared.path, file.path);
    expect(shared.mimeType, 'image/png');
    expect(platform.shared!.text, isNull);
  });

  test('keeps the type of videos and stickers', () async {
    for (final mimeType in ['video/webm', 'application/x-tgsticker']) {
      final asset = sampleAsset('a').copyWith(mimeType: mimeType);

      await service.share(meme(MemeContent.video(asset: asset)), file);

      expect(platform.shared!.files!.single.mimeType, mimeType);
    }
  });

  test('offers an animated PNG as a PNG, which every app takes', () async {
    final asset = sampleAsset('a.png').copyWith(mimeType: 'image/apng');

    await service.share(
      meme(MemeContent.image(asset: asset, animated: true)),
      file,
    );

    expect(platform.shared!.files!.single.mimeType, 'image/png');
  });

  test('shares a text meme as text', () async {
    final shrug = meme(const MemeContent.text(text: r'¯\_(ツ)_/¯'));

    expect(await service.share(shrug, null), isTrue);

    expect(platform.shared!.text, r'¯\_(ツ)_/¯');
    expect(platform.shared!.files, isNull);
  });

  test('shares a pack file as what it is', () async {
    final packFile = File('/scratch/cats.mmpack');

    expect(await service.sharePackFile(packFile), isTrue);

    final shared = platform.shared!.files!.single;
    expect(shared.path, packFile.path);
    expect(shared.mimeType, 'application/vnd.memes-manager.pack+zip');

    platform.status = ShareResultStatus.dismissed;
    expect(await service.sharePackFile(packFile), isFalse);
  });

  test('tells when the user backed out', () async {
    platform.status = ShareResultStatus.dismissed;
    final image = meme(MemeContent.image(asset: sampleAsset('a.png')));

    expect(await service.share(image, file), isFalse);
  });

  test('takes it as shared when the platform cannot tell', () async {
    platform.status = ShareResultStatus.unavailable;
    final image = meme(MemeContent.image(asset: sampleAsset('a.png')));

    expect(await service.share(image, file), isTrue);
  });
}
