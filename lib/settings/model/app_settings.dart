import 'package:freezed_annotation/freezed_annotation.dart';

part 'app_settings.freezed.dart';
part 'app_settings.g.dart';

/// How the memes of a pack are laid out.
enum MemeLayout {
  /// Each meme whole, on a rounded card of its own, with room around it.
  cards,

  /// Each meme whole, on nothing: memes with a clear background float, as
  /// in the sticker panel of a chat app.
  stickers,

  /// Squares from edge to edge with hairline gaps, as in a photo gallery.
  /// Memes that are not square are cropped.
  photos,

  /// Columns in which each meme keeps its own shape, as on a pin board.
  masonry,
}

/// What the user chose, kept between launches.
@freezed
abstract class AppSettings with _$AppSettings {
  const factory({
    /// Given to new packs that are made without an author.
    String? author,

    /// The pack that was on screen last, to come back to.
    String? lastPackId,
    @JsonKey(unknownEnumValue: MemeLayout.cards)
    @Default(MemeLayout.cards)
    MemeLayout memeLayout,
  }) = _AppSettings;

  factory fromJson(Map<String, Object?> json) => _$AppSettingsFromJson(json);
}
