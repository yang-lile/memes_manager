import 'package:freezed_annotation/freezed_annotation.dart';

part 'media_asset.freezed.dart';
part 'media_asset.g.dart';

/// A file that belongs to a pack.
///
/// The file is addressed by a path relative to the pack directory, so a pack
/// can be moved, backed up or zipped without rewriting anything.
@freezed
abstract class MediaAsset with _$MediaAsset {
  const factory({
    /// Path relative to the pack directory, always using `/`.
    required String relativePath,

    /// Detected from the file content, never from the extension.
    required String mimeType,
    required int byteSize,

    /// Hex encoded SHA-256 of the file, used to spot duplicates.
    required String sha256,

    /// Pixel size, when the format declares one.
    int? width,
    int? height,
  }) = _MediaAsset;

  factory fromJson(Map<String, Object?> json) => _$MediaAssetFromJson(json);
}
