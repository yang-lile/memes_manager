import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:memes_manager/memes_package/export/export_target.dart';
import 'package:memes_manager/memes_package/model/meme.dart';
import 'package:memes_manager/memes_package/model/meme_content.dart';
import 'package:memes_manager/memes_package/model/meme_pack.dart';

/// Why a meme or a pack cannot go to a platform as it is.
enum ExportIssueKind {
  /// The platform takes no file of this type; it has to be converted.
  unsupportedFormat,
  wrongDimensions,
  fileTooLarge,
  tooLong,
  missingEmoji,
  tooFewStickers,
  tooManyStickers,

  /// The pack mixes still and animated stickers and the platform forbids it.
  mixedAnimation,
}

@immutable
class ExportIssue {
  const new(this.kind, {this.memeId});

  final ExportIssueKind kind;

  /// The meme at fault, or `null` when the pack as a whole is.
  final String? memeId;

  @override
  bool operator ==(Object other) =>
      other is ExportIssue && other.kind == kind && other.memeId == memeId;

  @override
  int get hashCode => Object.hash(kind, memeId);

  @override
  String toString() => 'ExportIssue(${kind.name}, memeId: $memeId)';
}

extension on MemeContent {
  bool get isAnimated => switch (this) {
    ImageContent(:final animated) => animated,
    VideoContent() => true,
    VectorContent(:final kind) => kind != VectorKind.svg,
    TextContent() => false,
  };

  int? get durationMs => switch (this) {
    ImageContent(:final durationMs) ||
    VideoContent(:final durationMs) ||
    VectorContent(:final durationMs) => durationMs,
    TextContent() => null,
  };
}

/// Lists what keeps [meme] from being a sticker on [target].
///
/// An empty list means it can be exported unchanged. A size or duration that
/// is not known is not reported, since nothing can be said about it.
List<ExportIssue> checkMeme(Meme meme, ExportTarget target) {
  ExportIssue issue(ExportIssueKind kind) => ExportIssue(kind, memeId: meme.id);

  final content = meme.content;
  final asset = content.asset;
  final rule = asset == null
      ? null
      : target.rules
            .where(
              (rule) =>
                  rule.mimeTypes.contains(asset.mimeType) &&
                  (rule.animated == null ||
                      rule.animated == content.isAnimated),
            )
            .firstOrNull;

  final width = asset?.width;
  final height = asset?.height;
  final durationMs = content.durationMs;
  final maxDurationMs = rule?.maxDurationMs;
  return [
    if (asset == null || rule == null)
      issue(ExportIssueKind.unsupportedFormat)
    else ...[
      if (width != null &&
          height != null &&
          !rule.dimensions.accepts(width, height))
        issue(ExportIssueKind.wrongDimensions),
      if (asset.byteSize > rule.maxBytes) issue(ExportIssueKind.fileTooLarge),
      if (durationMs != null &&
          maxDurationMs != null &&
          durationMs > maxDurationMs)
        issue(ExportIssueKind.tooLong),
    ],
    if (meme.emojis.length < target.minEmojis)
      issue(ExportIssueKind.missingEmoji),
  ];
}

/// Lists what keeps [pack] from being exported to [target], for the pack as
/// a whole and then for each of its memes.
List<ExportIssue> checkPack(MemePack pack, ExportTarget target) {
  final count = pack.memes.length;
  final maxStickers = target.maxStickers;
  final animations = {for (final meme in pack.memes) meme.content.isAnimated};
  return [
    if (count < target.minStickers)
      const ExportIssue(ExportIssueKind.tooFewStickers),
    if (maxStickers != null && count > maxStickers)
      const ExportIssue(ExportIssueKind.tooManyStickers),
    if (!target.allowsMixedAnimation && animations.length > 1)
      const ExportIssue(ExportIssueKind.mixedAnimation),
    for (final meme in pack.memes) ...checkMeme(meme, target),
  ];
}
