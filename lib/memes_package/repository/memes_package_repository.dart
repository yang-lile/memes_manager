import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:memes_manager/app/logger/app_log.dart';
import 'package:memes_manager/memes_package/model/import_summary.dart';
import 'package:memes_manager/memes_package/model/incoming_file.dart';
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

  /// Loads the pack identified by [packId], or `null` if there is none.
  Future<MemePack?> getPack(String packId) async {
    final directory = _workDirectoryService.getPackDirectory(packId);
    if (!_manifestOf(directory).existsSync()) return null;
    return await _loadPack(directory);
  }

  /// Creates an empty pack.
  Future<MemePack> createPack({required String name, String? author}) async {
    final pack = MemePack(
      id: _newId(),
      name: name,
      author: author == null || author.isEmpty ? null : author,
      createdAt: _now(),
    );
    await savePack(pack);
    return pack;
  }

  /// Copies [files] into the pack identified by [packId].
  ///
  /// A file the pack already holds, whatever its name, is not added twice,
  /// and a file in a format the app cannot keep is left out.
  Future<ImportSummary> addMemes(
    String packId,
    Iterable<IncomingFile> files,
  ) async {
    final pack = await getPack(packId);
    if (pack == null) throw StateError('No pack with id $packId');

    final directory = _workDirectoryService.getPackDirectory(packId);
    final hashes = {for (final meme in pack.memes) ?meme.content.asset?.sha256};
    final added = <Meme>[];
    var duplicates = 0;
    var unsupported = 0;
    for (final file in files) {
      final bytes = await file.readAsBytes();
      final fileName = _freeFileName(directory, file.name);
      final content = _describe(bytes, relativePath: fileName);
      if (content == null) {
        unsupported++;
      } else if (!hashes.add(content.asset!.sha256)) {
        duplicates++;
      } else {
        await File(p.join(directory.path, fileName)).writeAsBytes(bytes);
        added.add(Meme(id: _newId(), content: content, addedAt: _now()));
      }
    }

    if (added.isNotEmpty) {
      await savePack(pack.copyWith(memes: [...pack.memes, ...added]));
    }
    return ImportSummary(
      added: added.length,
      duplicates: duplicates,
      unsupported: unsupported,
    );
  }

  /// Notes that the meme identified by [memeId] was just used.
  Future<void> recordUse(String packId, String memeId) async {
    final pack = await getPack(packId);
    if (pack == null) return;
    await savePack(
      pack.copyWith(
        memes: [
          for (final meme in pack.memes)
            if (meme.id == memeId)
              meme.copyWith(useCount: meme.useCount + 1, lastUsedAt: _now())
            else
              meme,
        ],
      ),
    );
  }

  /// Gives the pack identified by [packId] another name and author. Its
  /// directory is named after its id, and stays where it is.
  Future<void> renamePack(
    String packId, {
    required String name,
    String? author,
  }) async {
    final pack = await getPack(packId);
    if (pack == null) throw StateError('No pack with id $packId');
    await savePack(
      pack.copyWith(
        name: name,
        author: author == null || author.isEmpty ? null : author,
      ),
    );
  }

  /// Removes the pack identified by [packId], and every file in it.
  Future<void> deletePack(String packId) async {
    final directory = _workDirectoryService.getPackDirectory(packId);
    if (directory.existsSync()) await directory.delete(recursive: true);
  }

  /// Removes the meme identified by [memeId] from its pack, and its file
  /// unless another meme of the pack shows the same file.
  Future<void> deleteMeme(String packId, String memeId) async {
    final pack = await getPack(packId);
    if (pack == null) return;
    final kept = [
      for (final meme in pack.memes)
        if (meme.id != memeId) meme,
    ];
    final removed = pack.memes.where((meme) => meme.id == memeId).firstOrNull;
    if (removed == null) return;

    await savePack(
      pack.copyWith(
        memes: kept,
        coverMemeId: pack.coverMemeId == memeId ? null : pack.coverMemeId,
      ),
    );
    final path = removed.content.asset?.relativePath;
    final shared = kept.any((meme) => meme.content.asset?.relativePath == path);
    if (path != null && !shared) {
      final file = _workDirectoryService.getPackFile(packId, path);
      if (file.existsSync()) await file.delete();
    }
  }

  /// Picks a file name for [name] that is safe on every file system and not
  /// taken in [directory].
  String _freeFileName(Directory directory, String name) {
    var safe = name.replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1f]'), '_');
    if (safe.isEmpty || safe.startsWith('.') || safe == PackManifest.fileName) {
      safe = 'meme$safe';
    }
    final stem = p.basenameWithoutExtension(safe);
    final extension = p.extension(safe);
    var candidate = safe;
    for (var n = 1; File(p.join(directory.path, candidate)).existsSync(); n++) {
      candidate = '$stem-$n$extension';
    }
    return candidate;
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
  }) async => _describe(await file.readAsBytes(), relativePath: relativePath);

  MemeContent? _describe(Uint8List bytes, {required String relativePath}) {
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
