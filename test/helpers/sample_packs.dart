import 'package:memes_manager/memes_package/model/media_asset.dart';
import 'package:memes_manager/memes_package/model/meme.dart';
import 'package:memes_manager/memes_package/model/meme_content.dart';
import 'package:memes_manager/memes_package/model/meme_pack.dart';

final _epoch = DateTime.utc(2026);

MediaAsset sampleAsset(String relativePath) => MediaAsset(
  relativePath: relativePath,
  mimeType: 'image/png',
  byteSize: 1,
  sha256: relativePath,
);

Meme imageMeme(String relativePath) => Meme(
  id: relativePath,
  content: MemeContent.image(asset: sampleAsset(relativePath)),
  addedAt: _epoch,
);

MemePack samplePack(String name, {List<Meme> memes = const []}) =>
    MemePack(id: 'id-$name', name: name, createdAt: _epoch, memes: memes);

/// A pack holding [count] image memes.
MemePack imagePack(String name, int count) => samplePack(
  name,
  memes: [for (var i = 1; i <= count; i++) imageMeme('$name-$i.png')],
);
