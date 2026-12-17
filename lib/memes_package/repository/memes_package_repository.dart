import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:memes_manager/app/logger/app_log.dart';
import 'package:memes_manager/memes_package/model/media_asset.dart';
import 'package:memes_manager/memes_package/model/meme.dart';
import 'package:memes_manager/memes_package/model/meme_content.dart';
import 'package:memes_manager/memes_package/model/meme_pack.dart';
import 'package:memes_manager/memes_package/model/pack_manifest.dart';
import 'package:memes_manager/memes_package/service/media_sniffer.dart';
import 'package:memes_manager/work_directory/service/work_directory_service.dart';
import 'package:path/path.dart' as p;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:uuid/uuid.dart';

part 'memes_package_repository.g.dart';

@riverpod
MemesPackageRepository memesPackageRepository(Ref ref) =>
    MemesPackageRepository(ref.watch(workDirectoryServiceProvider));

/// Stores packs on disk, one directory per pack:
///
/// ```text
/// memes/
///   <pack id>/
///     manifest.json   everything known about the pack and its memes
///     cat.gif         the files, addressed relative to the pack directory
/// ```
///
/// The manifest is the source of truth. A directory without one is treated as
/// a folder of files dropped in by hand and gets adopted on the next load.
class MemesPackageRepository {
  new(
    this._workDirectoryService, {
    String Function()? newId,
    DateTime Function()? now,
  }) : _newId = newId ?? const Uuid().v4,
       _now = now ?? DateTime.now;

  final WorkDirectoryService _workDirectoryService;
  final String Function() _newId;
  final DateTime Function() _now;

  /// Loads every pack, oldest first.
  Future<List<MemePack>> getAllMemesPackage() async {
    final workDirectory = _workDirectoryService.getWorkDirecory();
    if (!workDirectory.existsSync()) {
      // First launch: nothing has been imported yet.
      await workDirectory.create(recursive: true);
      return [];
    }

    final packs = <MemePack>[];
    await for (final entity in workDirectory.list()) {
      if (entity is! Directory) continue;
      final hasManifest = _manifestOf(entity).existsSync();
      final pack =
          (hasManifest ? await _loadPack(entity) : null) ??
          await _adoptDirectory(entity, keepIdentity: hasManifest);
      packs.add(pack);
    }
    return packs..sort((a, b) {
      final byDate = a.createdAt.compareTo(b.createdAt);
      return byDate != 0 ? byDate : a.name.compareTo(b.name);
    });
  }

  /// Writes [pack] to its manifest, creating the pack directory if needed.
  Future<void> savePack(MemePack pack) async {
    final directory = _workDirectoryService.getPackDirectory(pack.id);
    await directory.create(recursive: true);
    await _writeManifest(directory, pack);
  }

  Future<MemePack?> _loadPack(Directory directory) async {
    final file = _manifestOf(directory);
    try {
      final json = jsonDecode(await file.readAsString());
      return PackManifest.fromJson(json as Map<String, Object?>).pack;
    } on Object catch (error, stackTrace) {
      // A manifest that cannot be read must not take the other packs down
      // with it. The files are still there, so index them again.
      logger.w(
        'Unreadable manifest in ${directory.path}, rebuilding it',
        error: error,
        stackTrace: stackTrace,
      );
      return null;
    }
  }

  /// Turns a plain folder of files into a pack.
  ///
  /// The folder name gives the pack its name, using the historical
  /// `name_author` convention, and the folder is renamed to the new pack id.
  ///
  /// With [keepIdentity] the folder already is a pack whose manifest got
  /// lost or damaged: it keeps its id, and so its name on disk.
  Future<MemePack> _adoptDirectory(
    Directory directory, {
    required bool keepIdentity,
  }) async {
    final directoryName = p.basename(directory.path);
    final [name, ...rest] = keepIdentity
        ? [directoryName]
        : directoryName.split('_');
    final author = rest.firstOrNull;
    final now = _now();

    final files = [
      await for (final entity in directory.list())
        if (entity is File) entity,
    ]..sort((a, b) => a.path.compareTo(b.path));

    final memes = <Meme>[];
    for (final file in files) {
      final fileName = p.basename(file.path);
      if (fileName.startsWith('.') || fileName == PackManifest.fileName) {
        continue;
      }
      final content = await _readContent(file, relativePath: fileName);
      if (content == null) continue;
      memes.add(Meme(id: _newId(), content: content, addedAt: now));
    }

    final pack = MemePack(
      id: keepIdentity ? directoryName : _newId(),
      name: name,
      author: author == null || author.isEmpty ? null : author,
      createdAt: now,
      memes: memes,
    );
    final packDirectory = keepIdentity
        ? directory
        : await directory.rename(
            _workDirectoryService.getPackDirectory(pack.id).path,
          );
    await _writeManifest(packDirectory, pack);
    return pack;
  }

  File _manifestOf(Directory directory) =>
      File(p.join(directory.path, PackManifest.fileName));

  /// Describes [file], or returns `null` when it is not a supported format.
  Future<MemeContent?> _readContent(
    File file, {
    required String relativePath,
  }) async {
    final bytes = await file.readAsBytes();
    final media = sniffMedia(bytes);
    if (media == null) return null;

    final asset = MediaAsset(
      relativePath: relativePath,
      mimeType: media.mimeType,
      byteSize: bytes.length,
      sha256: sha256.convert(bytes).toString(),
      width: media.width,
      height: media.height,
    );
    return switch (media.kind) {
      MediaKind.image => MemeContent.image(
        asset: asset,
        animated: media.animated,
        frameCount: media.frameCount,
        durationMs: media.durationMs,
      ),
      MediaKind.video => MemeContent.video(
        asset: asset,
        durationMs: media.durationMs,
      ),
      MediaKind.vector => MemeContent.vector(
        asset: asset,
        kind: media.vectorKind!,
        durationMs: media.durationMs,
        frameRate: media.frameRate,
      ),
    };
  }

  Future<void> _writeManifest(Directory directory, MemePack pack) async {
    final target = _manifestOf(directory);
    // Write next to the manifest and swap, so a crash never leaves a
    // half-written manifest behind.
    final temporary = File('${target.path}.tmp');
    await temporary.writeAsString(
      const JsonEncoder.withIndent('  ').convert(PackManifest(pack: pack)),
      flush: true,
    );
    await temporary.rename(target.path);
  }
}
