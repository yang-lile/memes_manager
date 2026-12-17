import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:memes_manager/memes_package/model/meme.dart';

part 'meme_pack.freezed.dart';
part 'meme_pack.g.dart';

/// An ordered collection of memes, stored as one directory.
@freezed
abstract class MemePack with _$MemePack {
  const factory({
    /// Stable identity, also the name of the pack directory.
    required String id,

    /// Display name. Unlike a directory name it may contain any character.
    required String name,
    required DateTime createdAt,
    String? author,
    String? description,

    /// The meme shown as the pack icon. Falls back to the first meme.
    String? coverMemeId,
    String? sourceUrl,

    /// The memes, in display order.
    @Default(<Meme>[]) List<Meme> memes,
  }) = _MemePack;

  factory fromJson(Map<String, Object?> json) => _$MemePackFromJson(json);
}
