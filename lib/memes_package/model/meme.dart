import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:memes_manager/memes_package/model/meme_content.dart';

part 'meme.freezed.dart';
part 'meme.g.dart';

/// A single meme or sticker.
@freezed
abstract class Meme with _$Meme {
  const factory({
    /// Stable identity. Survives renames and moves, unlike a file path.
    required String id,
    required MemeContent content,
    required DateTime addedAt,
    String? title,

    /// Free form keywords used for search.
    @Default(<String>[]) List<String> tags,

    /// Emojis this meme stands for. Most sticker platforms require at least
    /// one per sticker.
    @Default(<String>[]) List<String> emojis,

    /// Where the meme was taken from, if known.
    String? sourceUrl,
    @Default(false) bool favorite,
    @Default(0) int useCount,
    DateTime? lastUsedAt,
  }) = _Meme;

  factory fromJson(Map<String, Object?> json) => _$MemeFromJson(json);
}
