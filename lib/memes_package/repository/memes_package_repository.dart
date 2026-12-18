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
import 'package:memes_manager/memes_package/script/pack_document.dart';
import 'package:memes_manager/memes_package/script/pack_script.dart';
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
///     pack.lua   everything known about the pack and its memes, and the
///                rules its author wrote for it: see [PackDocument]
///     cat.gif    the files, addressed relative to the pack directory
/// ```
///
/// The `pack.lua` is the source of truth. A directory without one is treated
/// as a folder of files dropped in by hand and gets adopted on the next load.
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

  /// Writes [pack] to its `pack.lua`, creating the pack directory if needed.
  ///
  /// The script of the pack stays as it is, unless [script] gives another.
  Future<void> savePack(MemePack pack, {String? script}) async {
    final directory = _workDirectoryService.getPackDirectory(pack.id);
    await directory.create(recursive: true);
    await _writeDocument(directory, pack, script: script);
  }

  /// The script of the pack identified by [packId]: the rules its author
  /// wrote, as Lua code. Empty when there are none.
  Future<String> getScript(String packId) =>
      _scriptIn(_workDirectoryService.getPackDirectory(packId));

  /// Replaces the script of the pack identified by [packId].
  Future<void> setScript(String packId, String script) async {
    final pack = await getPack(packId);
    if (pack == null) throw StateError('No pack with id $packId');
    await savePack(pack, script: script);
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
  /// and a file in a format the app cannot keep is left out. So is a file
  /// that the script of the pack turns away.
  ///
  /// Throws a [PackScriptException] when the script cannot be run. Nothing
  /// is added then.
  Future<ImportSummary> addMemes(
    String packId,
    Iterable<IncomingFile> files,
  ) async {
    final pack = await getPack(packId);
    if (pack == null) throw StateError('No pack with id $packId');

    final directory = _workDirectoryService.getPackDirectory(packId);
    final hashes = {for (final meme in pack.memes) ?meme.content.asset?.sha256};
    final added = <(Meme, String, Uint8List)>[];
    var duplicates = 0;
    var unsupported = 0;
    var rejected = 0;
    String? rejection;
    final rules = PackScript.load(await _scriptIn(directory));
    try {
      final taken = <String>{};
      for (final file in files) {
        final bytes = await file.readAsBytes();
        final fileName = _freeFileName(directory, file.name, taken: taken);
        final content = _describe(bytes, relativePath: fileName);
        if (content == null) {
          unsupported++;
          continue;
        }
        if (hashes.contains(content.asset!.sha256)) {
          duplicates++;
          continue;
        }
        final meme = Meme(id: _newId(), content: content, addedAt: _now());
        final reason = rules?.check(meme, pack);
        if (reason != null) {
          rejected++;
          if (reason.isNotEmpty) rejection ??= reason;
          continue;
        }
        hashes.add(content.asset!.sha256);
        taken.add(fileName);
        added.add((meme, fileName, bytes));
      }
    } finally {
      rules?.close();
    }

    // Files are written once the script has heard of them all, so that a
    // script that fails half way leaves nothing behind.
    for (final (_, fileName, bytes) in added) {
      await File(p.join(directory.path, fileName)).writeAsBytes(bytes);
    }
    if (added.isNotEmpty) {
      await savePack(
        pack.copyWith(
          memes: [...pack.memes, for (final (meme, _, _) in added) meme],
        ),
      );
    }
    return ImportSummary(
      added: added.length,
      duplicates: duplicates,
      unsupported: unsupported,
      rejected: rejected,
      rejection: rejection,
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

  /// Puts the memes of the pack identified by [packId] in the order of
  /// [memeIds]. Memes that are not named keep their order, after the
  /// others, so that memes added in the meantime are not lost; ids of memes
  /// that are gone are passed over.
  Future<void> reorderMemes(String packId, List<String> memeIds) async {
    final pack = await getPack(packId);
    if (pack == null) throw StateError('No pack with id $packId');
    final byId = {for (final meme in pack.memes) meme.id: meme};
    final named = {for (final id in memeIds) id: ?byId[id]};
    await savePack(
      pack.copyWith(
        memes: [
          ...named.values,
          for (final meme in pack.memes)
            if (!named.containsKey(meme.id)) meme,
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
  /// taken, by a file in [directory] or by one of [taken].
  String _freeFileName(
    Directory directory,
    String name, {
    Set<String> taken = const {},
  }) {
    var safe = name.replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1f]'), '_');
    if (safe.isEmpty || safe.startsWith('.') || safe == PackDocument.fileName) {
      safe = 'meme$safe';
    }
    final stem = p.basenameWithoutExtension(safe);
    final extension = p.extension(safe);
    var candidate = safe;
    bool isTaken(String name) =>
        taken.contains(name) || File(p.join(directory.path, name)).existsSync();
    for (var n = 1; isTaken(candidate); n++) {
      candidate = '$stem-$n$extension';
    }
    return candidate;
  }

  Future<MemePack?> _loadPack(Directory directory) async {
    final file = _manifestOf(directory);
    try {
      return PackDocument.decode(await file.readAsString()).manifest.pack;
    } on Object catch (error, stackTrace) {
      // A pack whose data cannot be read must not take the other packs down
      // with it. The files are still there, so index them again.
      logger.w(
        'Unreadable pack data in ${directory.path}, rebuilding it',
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
  /// With [keepIdentity] the folder already is a pack whose data got lost
  /// or damaged: it keeps its id, its name on disk, and its script.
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
      if (fileName.startsWith('.') || fileName == PackDocument.fileName) {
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
    await _writeDocument(packDirectory, pack);
    return pack;
  }

  File _manifestOf(Directory directory) =>
      File(p.join(directory.path, PackDocument.fileName));

  /// The script in the `pack.lua` of [directory], readable or not.
  Future<String> _scriptIn(Directory directory) async {
    final file = _manifestOf(directory);
    if (!file.existsSync()) return '';
    try {
      return PackDocument.scriptOf(await file.readAsString());
    } on FileSystemException {
      // Not text at all: nothing an author wrote.
      return '';
    }
  }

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

  Future<void> _writeDocument(
    Directory directory,
    MemePack pack, {
    String? script,
  }) async {
    final target = _manifestOf(directory);
    final document = PackDocument(
      manifest: PackManifest(pack: pack),
      script: script ?? await _scriptIn(directory),
    );
    // Write next to the file and swap, so a crash never leaves a
    // half-written pack behind.
    final temporary = File('${target.path}.tmp');
    await temporary.writeAsString(document.encode(), flush: true);
    await temporary.rename(target.path);
  }
}
