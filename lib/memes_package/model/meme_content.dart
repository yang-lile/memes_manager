import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:memes_manager/memes_package/model/media_asset.dart';

part 'meme_content.freezed.dart';
part 'meme_content.g.dart';

/// The flavour of a vector sticker.
enum VectorKind {
  /// A plain SVG document.
  svg,

  /// A Lottie animation stored as JSON.
  lottie,

  /// A gzipped Lottie animation, as used by Telegram animated stickers.
  tgs,
}

/// What a meme is made of.
///
/// Each case needs its own renderer and its own export rules, which is why
/// this is a sealed union: adding a case forces every `switch` to handle it.
@Freezed(unionKey: 'type')
sealed class MemeContent with _$MemeContent {
  /// A raster image: PNG, JPEG, WebP, GIF, APNG, AVIF or HEIC.
  const factory image({
    required MediaAsset asset,

    /// Whether the file holds more than one frame.
    @Default(false) bool animated,
    int? frameCount,

    /// Length of one loop, in milliseconds.
    int? durationMs,
  }) = ImageContent;

  /// A video sticker: WebM, MP4 or QuickTime.
  const factory video({
    required MediaAsset asset,
    int? durationMs,
    bool? hasAudio,
  }) = VideoContent;

  /// A resolution independent sticker: SVG, Lottie or TGS.
  const factory vector({
    required MediaAsset asset,
    required VectorKind kind,
    int? durationMs,
    double? frameRate,
  }) = VectorContent;

  /// A meme without any file, such as a kaomoji or a catchphrase.
  const factory text({required String text}) = TextContent;

  factory fromJson(Map<String, Object?> json) => _$MemeContentFromJson(json);
}

extension MemeContentX on MemeContent {
  /// The file behind this content, or `null` for text memes.
  MediaAsset? get asset => switch (this) {
    ImageContent(:final asset) ||
    VideoContent(:final asset) ||
    VectorContent(:final asset) => asset,
    TextContent() => null,
  };

  /// This content with its file at [relativePath]. Text content has no file
  /// and is returned as it is.
  MemeContent movedTo(String relativePath) => switch (this) {
    final ImageContent content => content.copyWith.asset(
      relativePath: relativePath,
    ),
    final VideoContent content => content.copyWith.asset(
      relativePath: relativePath,
    ),
    final VectorContent content => content.copyWith.asset(
      relativePath: relativePath,
    ),
    TextContent() => this,
  };
}
