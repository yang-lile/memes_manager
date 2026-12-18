import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:memes_manager/home/controller/pack_actions.dart';
import 'package:memes_manager/home/riverpod/memes_packages_riverpod.dart';
import 'package:memes_manager/intake/service/file_picker_service.dart';
import 'package:memes_manager/memes_package/backup/pack_backup_service.dart';
import 'package:memes_manager/memes_package/model/import_summary.dart';
import 'package:memes_manager/memes_package/model/incoming_file.dart';
import 'package:memes_manager/memes_package/model/meme.dart';
import 'package:memes_manager/memes_package/model/meme_content.dart';
import 'package:memes_manager/memes_package/model/meme_pack.dart';
import 'package:memes_manager/settings/controller/app_cache.dart';
import 'package:memes_manager/settings/controller/settings.dart';
import 'package:memes_manager/share/service/meme_share_service.dart';
import 'package:memes_manager/work_directory/provider/app_document_directory_provider.dart';
import 'package:path/path.dart' as p;

import '../../helpers/media_fixtures.dart';

IncomingFile _incoming(String name, List<int> bytes) => IncomingFile(
  name: name,
  readAsBytes: () async => Uint8List.fromList(bytes),
);

/// Stands for the system pickers, and for what the user does in them.
class _FakePicker extends FilePickerService {
  new(this.downloads);

  /// Where the user saves backups.
  final Directory downloads;

  List<IncomingFile> picked = [];
  bool? askedGallery;
  int cleared = 0;

  /// The backup the user picks to restore, if any.
  File? backupToRestore;

  /// Whether the user goes through with saving.
  bool saves = true;
  File? savedBackup;
  File? scratchBackup;

  @override
  Future<List<IncomingFile>> pickMemes({required bool fromGallery}) async {
    askedGallery = fromGallery;
    return picked;
  }

  @override
  Future<void> clearPicked() async => cleared++;

  @override
  Future<File?> pickBackup(Directory directory) async {
    final backup = backupToRestore;
    if (backup == null) return null;
    return scratchBackup = backup.copySync(p.join(directory.path, 'r.zip'));
  }

  @override
  Future<bool> saveBackup(File backup, {required String fileName}) async {
    scratchBackup = backup;
    if (!saves) return false;
    savedBackup = backup.copySync(p.join(downloads.path, fileName));
    return true;
  }
}

class _FakeShare extends MemeShareService {
  bool shares = true;
  Meme? shared;
  File? sharedFile;

  @override
  Future<bool> share(Meme meme, File? file) async {
    shared = meme;
    sharedFile = file;
    return shares;
  }

  /// The pack file that was shared, and what was in it at the time.
  File? sharedPackFile;
  List<String> sharedPackEntries = [];

  @override
  Future<bool> sharePackFile(File file) async {
    sharedPackFile = file;
    sharedPackEntries = [
      for (final entry in ZipDecoder().decodeBytes(file.readAsBytesSync()))
        entry.name,
    ];
    return shares;
  }
}

void main() {
  late Directory temp;
  late _FakePicker picker;
  late _FakeShare share;
  late ProviderContainer container;
  late PackActions actions;

  ProviderContainer appIn(String name) {
    final container = ProviderContainer(
      overrides: [
        appDocumentDirectoryProvider.overrideWithValue(
          Directory(p.join(temp.path, name)),
        ),
        cacheDirectoryProvider.overrideWithValue(
          Directory(p.join(temp.path, '$name-cache'))..createSync(),
        ),
        filePickerServiceProvider.overrideWithValue(picker),
        memeShareServiceProvider.overrideWithValue(share),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('pack_actions_test');
    addTearDown(() => temp.delete(recursive: true));
    picker = _FakePicker(
      Directory(p.join(temp.path, 'downloads'))..createSync(),
    );
    share = _FakeShare();
    container = appIn('app');
    actions = container.read(packActionsProvider);
  });

  Future<List<String>> packNames() async => [
    for (final pack in await container.read(
      getMemesPackagesRiverpodProvider.future,
    ))
      pack.name,
  ];

  test('a new pack shows up in the list', () async {
    expect(await packNames(), isEmpty);

    final pack = await actions.createPack(name: '猫猫', author: '甲');

    expect(pack.author, '甲');
    expect(await packNames(), ['猫猫']);
  });

  test('added memes show up in the list', () async {
    final pack = await actions.createPack(name: 'cats');
    await packNames();

    final summary = await actions.addMemes(pack.id, [
      _incoming('a.png', png()),
    ]);

    expect(summary, const ImportSummary(added: 1));
    final packs = await container.read(getMemesPackagesRiverpodProvider.future);
    expect(packs.single.memes, hasLength(1));
  });

  group('picking memes', () {
    test('adds what the user picked and drops the picker copies', () async {
      final pack = await actions.createPack(name: 'cats');
      picker.picked = [
        _incoming('a.png', png()),
        _incoming('n.txt', text('x')),
      ];

      final summary = await actions.pickAndAddMemes(pack.id, fromGallery: true);

      expect(summary, const ImportSummary(added: 1, unsupported: 1));
      expect(picker.askedGallery, isTrue);
      expect(picker.cleared, 1);
    });

    test('does nothing when the user backs out', () async {
      final pack = await actions.createPack(name: 'cats');

      final summary = await actions.pickAndAddMemes(
        pack.id,
        fromGallery: false,
      );

      expect(summary, isNull);
      expect(picker.askedGallery, isFalse);
      expect(picker.cleared, 0);
    });
  });

  test('a pack made without an author gets the default author', () async {
    await container.read(settingsProvider.notifier).setAuthor('小李');

    final defaulted = await actions.createPack(name: 'cats');
    final blank = await actions.createPack(name: 'dogs', author: '');
    final own = await actions.createPack(name: 'ants', author: '甲');

    expect(defaulted.author, '小李');
    expect(blank.author, '小李');
    expect(own.author, '甲');
  });

  group('changing packs', () {
    Future<List<MemePack>> packs() =>
        container.read(getMemesPackagesRiverpodProvider.future);

    test('renames a pack, which shows in the list', () async {
      final pack = await actions.createPack(name: 'cats', author: 'me');
      await packs();

      await actions.renamePack(pack.id, name: 'kittens', author: 'you');

      final renamed = (await packs()).single;
      expect(renamed.name, 'kittens');
      expect(renamed.author, 'you');
    });

    test('deletes a pack, which leaves the list', () async {
      final cats = await actions.createPack(name: 'cats');
      final dogs = await actions.createPack(name: 'dogs');
      await packs();

      await actions.deletePack(cats.id);

      expect((await packs()).map((pack) => pack.id), [dogs.id]);
    });

    test('memes put in another order show up in it', () async {
      final pack = await actions.createPack(name: 'cats');
      await actions.addMemes(pack.id, [
        _incoming('a.png', png()),
        _incoming('b.png', png(width: 2)),
      ]);
      final [first, second] = (await packs()).single.memes;

      await actions.reorderMemes(pack.id, [second.id, first.id]);

      expect((await packs()).single.memes, [second, first]);
    });

    test('deletes a meme, which leaves its pack', () async {
      final pack = await actions.createPack(name: 'cats');
      await actions.addMemes(pack.id, [
        _incoming('a.png', png()),
        _incoming('b.png', png(width: 2)),
      ]);
      final [first, second] = (await packs()).single.memes;

      await actions.deleteMeme(pack.id, first.id);

      expect((await packs()).single.memes, [second]);
    });
  });

  group('sharing a meme', () {
    Future<(String, Meme)> packWithMeme() async {
      final pack = await actions.createPack(name: 'cats');
      await actions.addMemes(pack.id, [_incoming('a.png', png())]);
      final packs = await container.read(
        getMemesPackagesRiverpodProvider.future,
      );
      return (pack.id, packs.single.memes.single);
    }

    test('offers its file and counts the use', () async {
      final (packId, meme) = await packWithMeme();

      await actions.shareMeme(packId, meme);

      expect(share.shared, meme);
      expect(
        share.sharedFile!.path,
        p.join(temp.path, 'app', 'memes', packId, 'a.png'),
      );
      final packs = await container.read(
        getMemesPackagesRiverpodProvider.future,
      );
      expect(packs.single.memes.single.useCount, 1);
    });

    test('does not count a share the user backed out of', () async {
      final (packId, meme) = await packWithMeme();
      share.shares = false;

      await actions.shareMeme(packId, meme);

      final packs = await container.read(
        getMemesPackagesRiverpodProvider.future,
      );
      expect(packs.single.memes.single.useCount, 0);
    });

    test('offers a text meme without a file', () async {
      final pack = await actions.createPack(name: 'cats');
      final meme = Meme(
        id: 'shrug',
        content: const MemeContent.text(text: 'shrug'),
        addedAt: DateTime.utc(2026),
      );

      await actions.shareMeme(pack.id, meme);

      expect(share.shared, meme);
      expect(share.sharedFile, isNull);
    });
  });

  group('exporting', () {
    final today = RegExp(r'-\d{8}\.mmpack$');

    test('saves one pack under its name, made safe for a file', () async {
      final pack = await actions.createPack(name: 'cats/dogs: 1?');
      await actions.addMemes(pack.id, [_incoming('a.png', png())]);

      final saved = await actions.exportPacks([pack]);

      expect(saved, isTrue);
      final name = p.basename(picker.savedBackup!.path);
      expect(name, startsWith('cats_dogs_ 1_-'));
      expect(name, matches(today));
    });

    test('saves several packs as one backup that restores them all', () async {
      final cats = await actions.createPack(name: 'cats');
      final dogs = await actions.createPack(name: 'dogs');
      await actions.addMemes(cats.id, [_incoming('a.png', png())]);

      await actions.exportPacks([cats, dogs]);

      final name = p.basename(picker.savedBackup!.path);
      expect(name, startsWith('memes-'));
      expect(name, matches(today));
      // The working copy is gone, only what the user saved remains.
      expect(picker.scratchBackup!.existsSync(), isFalse);

      container = appIn('new phone');
      actions = container.read(packActionsProvider);
      expect(await packNames(), isEmpty);
      picker.backupToRestore = picker.savedBackup;

      final summary = await actions.restoreBackup();

      expect(summary, const RestoreSummary(packs: 2, added: 1));
      expect(await packNames(), ['cats', 'dogs']);
      expect(picker.scratchBackup!.existsSync(), isFalse);
      expect(picker.cleared, 1);
    });

    test('reports when the user does not save', () async {
      final pack = await actions.createPack(name: 'cats');
      picker.saves = false;

      expect(await actions.exportPacks([pack]), isFalse);
      expect(picker.scratchBackup!.existsSync(), isFalse);
    });
  });

  test('the rules of a pack can be read and written', () async {
    final pack = await actions.createPack(name: 'cats');
    expect(await actions.getPackScript(pack.id), isEmpty);

    await actions.setPackScript(pack.id, 'return {}');

    expect(await actions.getPackScript(pack.id), 'return {}');
  });

  group('sharing a pack', () {
    test('offers it as a pack file named after it', () async {
      final pack = await actions.createPack(name: 'cats/dogs');
      await actions.addMemes(pack.id, [_incoming('a.png', png())]);

      expect(await actions.sharePack(pack), isTrue);

      expect(p.basename(share.sharedPackFile!.path), 'cats_dogs.mmpack');
      expect(share.sharedPackEntries, [
        'mimetype',
        '${pack.id}/pack.lua',
        '${pack.id}/a.png',
      ]);
      // The working copy is gone once the share sheet has it.
      expect(share.sharedPackFile!.existsSync(), isFalse);
    });

    test('tells when the user backed out', () async {
      final pack = await actions.createPack(name: 'cats');
      share.shares = false;

      expect(await actions.sharePack(pack), isFalse);
    });
  });

  group('pack files handed over by another app', () {
    Future<File> packFileOf(String app, String packName) async {
      container = appIn(app);
      actions = container.read(packActionsProvider);
      final pack = await actions.createPack(name: packName);
      await actions.addMemes(pack.id, [
        _incoming('$packName.png', png(width: packName.length)),
      ]);
      await actions.exportPacks([pack]);
      return picker.savedBackup!;
    }

    test('are brought in, from disk or from memory', () async {
      final cats = await packFileOf('friend a', 'cats');
      final dogs = await packFileOf('friend b', 'puppies');
      container = appIn('mine');
      actions = container.read(packActionsProvider);
      expect(await packNames(), isEmpty);

      final summary = await actions.importPackFiles([
        IncomingFile.file(cats),
        _incoming('dogs.mmpack', dogs.readAsBytesSync()),
      ]);

      expect(summary, const RestoreSummary(packs: 2, added: 2));
      expect(await packNames(), ['cats', 'puppies']);
    });

    test('keep what came in before a file that is no pack file', () async {
      final cats = await packFileOf('friend a', 'cats');
      container = appIn('mine');
      actions = container.read(packActionsProvider);
      expect(await packNames(), isEmpty);

      await expectLater(
        actions.importPackFiles([
          IncomingFile.file(cats),
          _incoming('photo.mmpack', png()),
        ]),
        throwsFormatException,
      );

      expect(await packNames(), ['cats']);
    });
  });

  group('restoring', () {
    test('does nothing when the user backs out', () async {
      expect(await actions.restoreBackup(), isNull);
      expect(picker.cleared, 0);
    });

    test('refuses a file that is no backup and cleans up', () async {
      picker.backupToRestore = File(p.join(temp.path, 'photo.zip'))
        ..writeAsBytesSync(png());

      await expectLater(actions.restoreBackup(), throwsFormatException);

      expect(picker.scratchBackup!.existsSync(), isFalse);
      expect(picker.cleared, 1);
    });
  });
}
