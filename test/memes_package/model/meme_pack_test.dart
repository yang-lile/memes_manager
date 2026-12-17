import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:memes_manager/memes_package/model/media_asset.dart';
import 'package:memes_manager/memes_package/model/meme.dart';
import 'package:memes_manager/memes_package/model/meme_content.dart';
import 'package:memes_manager/memes_package/model/meme_pack.dart';
import 'package:memes_manager/memes_package/model/pack_manifest.dart';

void main() {
  const asset = MediaAsset(
    relativePath: 'a.webp',
    mimeType: 'image/webp',
    byteSize: 1024,
    sha256: 'abc',
    width: 512,
    height: 512,
  );
  final addedAt = DateTime.utc(2026, 12, 17);

  final pack = MemePack(
    id: 'pack',
    name: 'Everything',
    author: 'alice',
    description: 'One of each kind',
    coverMemeId: 'image',
    sourceUrl: 'https://example.com/pack',
    createdAt: addedAt,
    memes: [
      Meme(
        id: 'image',
        content: const MemeContent.image(
          asset: asset,
          animated: true,
          frameCount: 12,
          durationMs: 1200,
        ),
        addedAt: addedAt,
        title: 'Dancing cat',
        tags: const ['cat', 'dance'],
        emojis: const ['🐱', '💃'],
        sourceUrl: 'https://example.com/cat',
        favorite: true,
        useCount: 3,
        lastUsedAt: addedAt,
      ),
      Meme(
        id: 'video',
        content: const MemeContent.video(
          asset: asset,
          durationMs: 2500,
          hasAudio: false,
        ),
        addedAt: addedAt,
      ),
      Meme(
        id: 'vector',
        content: const MemeContent.vector(
          asset: asset,
          kind: VectorKind.tgs,
          durationMs: 3000,
          frameRate: 60,
        ),
        addedAt: addedAt,
      ),
      Meme(
        id: 'text',
        content: const MemeContent.text(text: '(╯°□°)╯︵ ┻━┻'),
        addedAt: addedAt,
      ),
    ],
  );

  test('a manifest survives a trip through JSON', () {
    final json = jsonEncode(PackManifest(pack: pack));

    final decoded = PackManifest.fromJson(
      jsonDecode(json) as Map<String, Object?>,
    );

    expect(decoded.pack, pack);
    expect(decoded.schemaVersion, PackManifest.currentSchemaVersion);
  });

  test('content is tagged with its type in JSON', () {
    final types = pack.memes.map((meme) => meme.content.toJson()['type']);

    expect(types, ['image', 'video', 'vector', 'text']);
  });

  test('only text content has no asset', () {
    final assets = pack.memes.map((meme) => meme.content.asset);

    expect(assets, [asset, asset, asset, null]);
  });

  test('a new meme starts unused, untagged and not a favorite', () {
    final meme = pack.memes.last;

    expect(meme.useCount, 0);
    expect(meme.favorite, isFalse);
    expect(meme.tags, isEmpty);
    expect(meme.emojis, isEmpty);
    expect(meme.lastUsedAt, isNull);
  });
}
