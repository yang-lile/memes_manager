import 'package:memes_manager/memes_package/model/media_asset.dart';
import 'package:memes_manager/memes_package/model/meme_content.dart';
import 'package:memes_manager/memes_package/model/meme_pack.dart';

extension PackCover on MemePack {
  /// The picture the pack goes by: its cover meme, or else its first
  /// picture. `null` for a pack without pictures.
  MediaAsset? get cover {
    final pictures = [
      for (final meme in memes)
        if (meme.content case ImageContent(:final asset)) (meme.id, asset),
    ];
    final chosen =
        pictures.where((picture) => picture.$1 == coverMemeId).firstOrNull ??
        pictures.firstOrNull;
    return chosen?.$2;
  }
}
