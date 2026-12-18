import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:memes_manager/memes_package/model/meme_pack.dart';

part 'pack_manifest.freezed.dart';
part 'pack_manifest.g.dart';

/// What the app knows about a pack: the data in its `pack.lua`. See
/// `PackDocument` for the file around it.
@freezed
abstract class PackManifest with _$PackManifest {
  const factory({
    required MemePack pack,
    @Default(PackManifest.currentSchemaVersion) int schemaVersion,
  }) = _PackManifest;

  factory fromJson(Map<String, Object?> json) => _$PackManifestFromJson(json);

  static const currentSchemaVersion = 1;
}
