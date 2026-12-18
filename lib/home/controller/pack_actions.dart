import 'dart:io';

import 'package:memes_manager/home/riverpod/memes_packages_riverpod.dart';
import 'package:memes_manager/intake/service/file_picker_service.dart';
import 'package:memes_manager/memes_package/backup/pack_backup_service.dart';
import 'package:memes_manager/memes_package/backup/pack_file.dart';
import 'package:memes_manager/memes_package/model/import_summary.dart';
import 'package:memes_manager/memes_package/model/incoming_file.dart';
import 'package:memes_manager/memes_package/model/meme.dart';
import 'package:memes_manager/memes_package/model/meme_content.dart';
import 'package:memes_manager/memes_package/model/meme_pack.dart';
import 'package:memes_manager/memes_package/repository/memes_package_repository.dart';
import 'package:memes_manager/settings/controller/app_cache.dart';
import 'package:memes_manager/settings/controller/settings.dart';
import 'package:memes_manager/share/service/meme_share_service.dart';
import 'package:memes_manager/work_directory/service/work_directory_service.dart';
import 'package:path/path.dart' as p;
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'pack_actions.g.dart';

// Kept alive because an action outlives the widget that started it.
@Riverpod(keepAlive: true)
PackActions packActions(Ref ref) => PackActions(ref);

/// What the user can do with packs. Every change reloads the list of packs.
class PackActions {
  new(this._ref);

  final Ref _ref;

  MemesPackageRepository get _repository =>
      _ref.read(memesPackageRepositoryProvider);

  /// Makes a pack. Without an [author], it gets the default author of the
  /// settings, if there is one.
  Future<MemePack> createPack({required String name, String? author}) async {
    final pack = await _repository.createPack(
      name: name,
      author: author == null || author.isEmpty
          ? _ref.read(settingsProvider).author
          : author,
    );
    _ref.invalidate(getMemesPackagesRiverpodProvider);
    return pack;
  }

  Future<ImportSummary> addMemes(
    String packId,
    Iterable<IncomingFile> files,
  ) async {
    final summary = await _repository.addMemes(packId, files);
    _ref.invalidate(getMemesPackagesRiverpodProvider);
    return summary;
  }

  Future<void> renamePack(
    String packId, {
    required String name,
    String? author,
  }) async {
    await _repository.renamePack(packId, name: name, author: author);
    _ref.invalidate(getMemesPackagesRiverpodProvider);
  }

  /// The rules of the pack identified by [packId], as Lua code.
  /// Puts the memes of a pack in the order of [memeIds].
  Future<void> reorderMemes(String packId, List<String> memeIds) async {
    await _repository.reorderMemes(packId, memeIds);
    _ref.invalidate(getMemesPackagesRiverpodProvider);
  }

  Future<String> getPackScript(String packId) => _repository.getScript(packId);

  Future<void> setPackScript(String packId, String script) =>
      _repository.setScript(packId, script);

  Future<void> deletePack(String packId) async {
    await _repository.deletePack(packId);
    _ref.invalidate(getMemesPackagesRiverpodProvider);
  }

  Future<void> deleteMeme(String packId, String memeId) async {
    await _repository.deleteMeme(packId, memeId);
    _ref.invalidate(getMemesPackagesRiverpodProvider);
  }

  /// Offers [meme] to other apps, and counts it as used unless the user
  /// backed out.
  Future<void> shareMeme(String packId, Meme meme) async {
    final asset = meme.content.asset;
    final file = asset == null
        ? null
        : _ref
              .read(workDirectoryServiceProvider)
              .getPackFile(packId, asset.relativePath);
    if (await _ref.read(memeShareServiceProvider).share(meme, file)) {
      await _repository.recordUse(packId, meme.id);
      _ref.invalidate(getMemesPackagesRiverpodProvider);
    }
  }

  /// Lets the user pick memes and adds them to the pack identified by
  /// [packId]. Returns `null` when nothing was picked.
  Future<ImportSummary?> pickAndAddMemes(
    String packId, {
    required bool fromGallery,
  }) async {
    final picker = _ref.read(filePickerServiceProvider);
    final files = await picker.pickMemes(fromGallery: fromGallery);
    if (files.isEmpty) return null;
    try {
      return await addMemes(packId, files);
    } finally {
      await picker.clearPicked();
    }
  }

  /// Saves [packs] to a file the user chooses a place for. Returns whether
  /// the file was saved.
  Future<bool> exportPacks(List<MemePack> packs) =>
      _withScratch((scratch) async {
        final now = DateTime.now();
        String two(int value) => value.toString().padLeft(2, '0');
        final date = '${now.year}${two(now.month)}${two(now.day)}';
        final title = packs.length == 1 ? packs.single.name : 'memes';
        final fileName = PackFile.nameFor('$title-$date');

        final file = await _writePackFile(scratch, packs, 'export');
        return await _ref
            .read(filePickerServiceProvider)
            .saveBackup(file, fileName: fileName);
      });

  /// Offers [pack] to other apps, as a file this app opens on the phone it
  /// lands on. Returns `false` when the user backed out.
  Future<bool> sharePack(MemePack pack) => _withScratch((scratch) async {
    final file = await _writePackFile(scratch, [
      pack,
    ], p.basenameWithoutExtension(PackFile.nameFor(pack.name)));
    return await _ref.read(memeShareServiceProvider).sharePackFile(file);
  });

  /// Brings in the packs of [files], pack files another app handed over.
  ///
  /// Throws a [FormatException] when one of them is no pack file.
  Future<RestoreSummary> importPackFiles(Iterable<IncomingFile> files) =>
      _withScratch((scratch) async {
        final backups = _ref.read(packBackupServiceProvider);
        var summary = const RestoreSummary();
        try {
          for (final (index, file) in files.indexed) {
            var onDisk = file.file;
            if (onDisk == null) {
              onDisk = File(
                p.join(scratch.path, '$index.${PackFile.extension}'),
              );
              await onDisk.writeAsBytes(await file.readAsBytes());
            }
            summary += await backups.restore(onDisk);
          }
        } finally {
          // A file that turns bad half way may have brought some packs in.
          _ref.invalidate(getMemesPackagesRiverpodProvider);
        }
        return summary;
      });

  Future<File> _writePackFile(
    Directory scratch,
    List<MemePack> packs,
    String name,
  ) async {
    final file = File(p.join(scratch.path, '$name.${PackFile.extension}'));
    await _ref.read(packBackupServiceProvider).writeBackup([
      for (final pack in packs) pack.id,
    ], file);
    return file;
  }

  /// Lets the user pick a backup and brings its packs back. Returns `null`
  /// when nothing was picked.
  ///
  /// Throws a [FormatException] when the file is not a backup.
  Future<RestoreSummary?> restoreBackup() => _withScratch((scratch) async {
    final picker = _ref.read(filePickerServiceProvider);
    final backup = await picker.pickBackup(scratch);
    if (backup == null) return null;
    try {
      return await _ref.read(packBackupServiceProvider).restore(backup);
    } finally {
      // A backup that turns bad half way may have restored some packs.
      _ref.invalidate(getMemesPackagesRiverpodProvider);
      await picker.clearPicked();
    }
  });

  /// Runs [body] with a directory of its own that is gone afterwards.
  Future<T> _withScratch<T>(Future<T> Function(Directory) body) async {
    final scratch = await _ref
        .read(cacheDirectoryProvider)
        .createTemp('memes_manager');
    try {
      return await body(scratch);
    } finally {
      await scratch.delete(recursive: true);
    }
  }
}
