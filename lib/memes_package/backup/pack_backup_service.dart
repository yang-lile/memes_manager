import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:crypto/crypto.dart';
import 'package:memes_manager/memes_package/backup/pack_file.dart';
import 'package:memes_manager/memes_package/model/meme.dart';
import 'package:memes_manager/memes_package/model/meme_content.dart';
import 'package:memes_manager/memes_package/model/pack_manifest.dart';
import 'package:memes_manager/memes_package/repository/memes_package_repository.dart';
import 'package:memes_manager/memes_package/script/pack_document.dart';
import 'package:memes_manager/work_directory/service/work_directory_service.dart';
import 'package:meta/meta.dart';
import 'package:path/path.dart' as p;
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'pack_backup_service.g.dart';

@riverpod
PackBackupService packBackupService(Ref ref) => PackBackupService(
  ref.watch(workDirectoryServiceProvider),
  ref.watch(memesPackageRepositoryProvider),
);

/// What a restore did with the content of a backup.
@immutable
class RestoreSummary {
  const new({
    this.packs = 0,
    this.added = 0,
    this.alreadyPresent = 0,
    this.failed = 0,
  });

  /// Packs found in the backup.
  final int packs;

  /// Memes brought back.
  final int added;

  /// Memes left alone because the app already has them.
  final int alreadyPresent;

  /// Memes whose file is missing from the backup or damaged.
  final int failed;

  /// What this restore and [other] did together.
  RestoreSummary operator +(RestoreSummary other) => RestoreSummary(
    packs: packs + other.packs,
    added: added + other.added,
    alreadyPresent: alreadyPresent + other.alreadyPresent,
    failed: failed + other.failed,
  );

  @override
  bool operator ==(Object other) =>
      other is RestoreSummary &&
      other.packs == packs &&
      other.added == added &&
      other.alreadyPresent == alreadyPresent &&
      other.failed == failed;

  @override
  int get hashCode => Object.hash(packs, added, alreadyPresent, failed);

  @override
  String toString() =>
      'RestoreSummary(packs: $packs, added: $added, '
      'alreadyPresent: $alreadyPresent, failed: $failed)';
}

/// Writes packs to a file and reads them back. See [PackFile] for what is in
/// the file.
class PackBackupService {
  new(this._workDirectoryService, this._repository);

  final WorkDirectoryService _workDirectoryService;
  final MemesPackageRepository _repository;

  /// Writes the packs identified by [packIds] to [target].
  Future<void> writeBackup(Iterable<String> packIds, File target) async {
    final encoder = ZipFileEncoder()..create(target.path);
    try {
      encoder.addArchiveFile(
        ArchiveFile.string(PackFile.mimeTypeEntry, PackFile.mimeType)
          ..compression = CompressionType.none,
      );
      for (final packId in packIds) {
        final pack = await _repository.getPack(packId);
        if (pack == null) throw StateError('No pack with id $packId');

        await encoder.addFile(
          _workDirectoryService.getPackFile(packId, PackDocument.fileName),
          '$packId/${PackDocument.fileName}',
        );
        for (final meme in pack.memes) {
          final relativePath = meme.content.asset?.relativePath;
          if (relativePath == null) continue;
          final file = _workDirectoryService.getPackFile(packId, relativePath);
          // The media is compressed already, deflating it again only costs
          // time.
          if (file.existsSync()) {
            await encoder.addFile(
              file,
              '$packId/$relativePath',
              ZipFileEncoder.store,
            );
          }
        }
      }
    } finally {
      await encoder.close();
    }
  }

  /// Brings the packs in [backup] back.
  ///
  /// Nothing the app holds is removed or overwritten: a pack that already
  /// exists only gains the memes it lacks.
  ///
  /// Throws a [FormatException] when [backup] is not a pack file: any other
  /// zip is turned away, even one that happens to hold a `pack.lua`.
  Future<RestoreSummary> restore(File backup) async {
    final input = InputFileStream(backup.path);
    try {
      // A file that is no zip decodes to an empty archive, and a damaged
      // entry to empty content, which the checks below turn away.
      final archive = ZipDecoder().decodeStream(input);
      final manifests = [
        for (final entry in archive)
          if (entry.isFile &&
              p.posix.basename(entry.name) == PackDocument.fileName)
            entry,
      ];
      final type = archive.find(PackFile.mimeTypeEntry);
      if (type == null || utf8.decode(type.content) != PackFile.mimeType) {
        throw const FormatException('Not a pack file');
      }
      if (manifests.isEmpty) {
        throw const FormatException('No pack in this file');
      }

      var summary = const RestoreSummary();
      for (final entry in manifests) {
        summary = await _restorePack(archive, entry, summary);
      }
      return summary;
    } finally {
      await input.close();
    }
  }

  Future<RestoreSummary> _restorePack(
    Archive archive,
    ArchiveFile manifestEntry,
    RestoreSummary summary,
  ) async {
    final document = PackDocument.decode(utf8.decode(manifestEntry.content));
    final manifest = document.manifest;
    if (manifest.schemaVersion > PackManifest.currentSchemaVersion) {
      throw const FormatException('Made by a newer version of the app');
    }
    final backedUp = manifest.pack;
    if (!_isSafeSegment(backedUp.id)) {
      throw const FormatException('Invalid pack id');
    }

    final existing = await _repository.getPack(backedUp.id);
    final knownIds = {for (final meme in existing?.memes ?? <Meme>[]) meme.id};
    final knownHashes = {
      for (final meme in existing?.memes ?? <Meme>[])
        ?meme.content.asset?.sha256,
    };
    final prefix = p.posix.dirname(manifestEntry.name);
    final directory = _workDirectoryService.getPackDirectory(backedUp.id);
    await directory.create(recursive: true);

    final restored = <Meme>[];
    var alreadyPresent = 0;
    var failed = 0;
    for (final meme in backedUp.memes) {
      final asset = meme.content.asset;
      if (knownIds.contains(meme.id) ||
          (asset != null && knownHashes.contains(asset.sha256))) {
        alreadyPresent++;
        continue;
      }
      if (asset == null) {
        restored.add(meme);
        continue;
      }

      final entry = _isSafeRelativePath(asset.relativePath)
          ? archive.find(p.posix.normalize('$prefix/${asset.relativePath}'))
          : null;
      // The size is checked first so a damaged or hostile entry is never
      // inflated.
      final bytes = entry != null && entry.size == asset.byteSize
          ? entry.content
          : null;
      if (bytes == null || sha256.convert(bytes).toString() != asset.sha256) {
        failed++;
        continue;
      }

      // A file of the same name may belong to another meme of the pack, and
      // must be left as it is.
      final relativePath = _freeRelativePath(backedUp.id, asset.relativePath);
      final file = _workDirectoryService.getPackFile(backedUp.id, relativePath);
      await file.parent.create(recursive: true);
      await file.writeAsBytes(bytes);
      knownHashes.add(asset.sha256);
      restored.add(meme.copyWith(content: meme.content.movedTo(relativePath)));
    }

    await _repository.savePack(
      (existing ?? backedUp).copyWith(
        memes: [...?existing?.memes, ...restored],
      ),
      // A pack the app already has keeps the rules it has.
      script: existing == null ? document.script : null,
    );
    return RestoreSummary(
      packs: summary.packs + 1,
      added: summary.added + restored.length,
      alreadyPresent: summary.alreadyPresent + alreadyPresent,
      failed: summary.failed + failed,
    );
  }

  String _freeRelativePath(String packId, String relativePath) {
    final stem = p.posix.withoutExtension(relativePath);
    final extension = p.posix.extension(relativePath);
    var candidate = relativePath;
    for (
      var n = 1;
      _workDirectoryService.getPackFile(packId, candidate).existsSync();
      n++
    ) {
      candidate = '$stem-$n$extension';
    }
    return candidate;
  }

  static bool _isSafeSegment(String segment) =>
      segment.isNotEmpty &&
      segment != '.' &&
      segment != '..' &&
      !segment.contains(RegExp(r'[/\\\x00]'));

  static bool _isSafeRelativePath(String path) =>
      path.isNotEmpty && path.split('/').every(_isSafeSegment);
}
