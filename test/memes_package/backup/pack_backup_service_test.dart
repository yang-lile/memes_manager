import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive_io.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:memes_manager/memes_package/backup/pack_backup_service.dart';
import 'package:memes_manager/memes_package/backup/pack_file.dart';
import 'package:memes_manager/memes_package/model/incoming_file.dart';
import 'package:memes_manager/memes_package/model/media_asset.dart';
import 'package:memes_manager/memes_package/model/meme.dart';
import 'package:memes_manager/memes_package/model/meme_content.dart';
import 'package:memes_manager/memes_package/model/meme_pack.dart';
import 'package:memes_manager/memes_package/model/pack_manifest.dart';
import 'package:memes_manager/memes_package/repository/memes_package_repository.dart';
import 'package:memes_manager/memes_package/script/pack_document.dart';
import 'package:memes_manager/work_directory/provider/app_document_directory_provider.dart';
import 'package:memes_manager/work_directory/service/work_directory_service.dart';
import 'package:path/path.dart' as p;

import '../../helpers/media_fixtures.dart';

/// An app with its own storage, so a backup can be moved between two.
class _App {
  new(this.root) {
    final workDirectory = WorkDirectoryService(root);
    var nextId = 0;
    repository = MemesPackageRepository(
      workDirectory,
      newId: () => '${p.basename(root.path)}-${nextId++}',
      now: () => DateTime.utc(2026, 12, 17),
    );
    backups = PackBackupService(workDirectory, repository);
  }

  final Directory root;
  late final MemesPackageRepository repository;
  late final PackBackupService backups;

  File file(String packId, String name) =>
      File(p.join(root.path, 'memes', packId, name));
}

IncomingFile _incoming(String name, List<int> bytes) => IncomingFile(
  name: name,
  readAsBytes: () async => Uint8List.fromList(bytes),
);

void main() {
  late Directory temp;
  late _App phone;
  late _App newPhone;
  late File backup;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('memes_backup_test');
    addTearDown(() => temp.delete(recursive: true));
    phone = _App(Directory(p.join(temp.path, 'old')));
    newPhone = _App(Directory(p.join(temp.path, 'new')));
    backup = File(p.join(temp.path, 'backup.zip'));
  });

  /// Writes a zip by hand, to stand for a backup the app did not make.
  /// Writes a pack file by hand. [type] is what it says it is; `null`
  /// leaves that out, as in any other zip.
  void writeZip(
    Map<String, List<int>> entries, {
    String? type = PackFile.mimeType,
  }) {
    final archive = Archive();
    if (type != null) {
      archive.addFile(ArchiveFile.string(PackFile.mimeTypeEntry, type));
    }
    for (final MapEntry(:key, :value) in entries.entries) {
      archive.addFile(ArchiveFile.bytes(key, value));
    }
    backup.writeAsBytesSync(ZipEncoder().encodeBytes(archive));
  }

  List<int> manifestOf(MemePack pack, {int schemaVersion = 1}) => utf8.encode(
    PackDocument(
      manifest: PackManifest(pack: pack, schemaVersion: schemaVersion),
    ).encode(),
  );

  Meme imageMeme(String id, String relativePath, List<int> bytes) => Meme(
    id: id,
    addedAt: DateTime.utc(2026),
    content: MemeContent.image(
      asset: MediaAsset(
        relativePath: relativePath,
        mimeType: 'image/png',
        byteSize: bytes.length,
        sha256: sha256.convert(bytes).toString(),
      ),
    ),
  );

  MemePack packOf(List<Meme> memes, {String id = 'pack'}) => MemePack(
    id: id,
    name: 'pack',
    createdAt: DateTime.utc(2026),
    memes: memes,
  );

  test('is provided', () {
    final container = ProviderContainer(
      overrides: [appDocumentDirectoryProvider.overrideWithValue(temp)],
    );
    addTearDown(container.dispose);

    expect(container.read(packBackupServiceProvider), isA<PackBackupService>());
  });

  group('a backup', () {
    test('brings every pack back as it was on another phone', () async {
      final cats = await phone.repository.createPack(name: '猫猫', author: '甲');
      final dogs = await phone.repository.createPack(name: '狗狗');
      await phone.repository.addMemes(cats.id, [
        _incoming('a.png', png()),
        _incoming('b.gif', gif(frameDelays: [10, 10])),
      ]);
      await phone.repository.addMemes(dogs.id, [
        _incoming('c.webp', webpLossy()),
      ]);
      final text = Meme(
        id: 'shrug',
        content: const MemeContent.text(text: r'¯\_(ツ)_/¯'),
        addedAt: DateTime.utc(2026),
      );
      final dogsNow = (await phone.repository.getPack(dogs.id))!;
      await phone.repository.savePack(
        dogsNow.copyWith(memes: [...dogsNow.memes, text]),
      );
      final before = await phone.repository.getAllMemesPackage();

      await phone.backups.writeBackup([cats.id, dogs.id], backup);
      final summary = await newPhone.backups.restore(backup);

      expect(summary, const RestoreSummary(packs: 2, added: 4));
      expect(await newPhone.repository.getAllMemesPackage(), before);
      expect(newPhone.file(cats.id, 'a.png').readAsBytesSync(), png());
      expect(
        newPhone.file(cats.id, 'b.gif').readAsBytesSync(),
        gif(frameDelays: [10, 10]),
      );
      expect(newPhone.file(dogs.id, 'c.webp').readAsBytesSync(), webpLossy());
    });

    test('holds only the packs that were asked for', () async {
      final cats = await phone.repository.createPack(name: 'cats');
      await phone.repository.createPack(name: 'dogs');

      await phone.backups.writeBackup([cats.id], backup);
      await newPhone.backups.restore(backup);

      expect(await newPhone.repository.getAllMemesPackage(), [cats]);
    });

    test(
      'carries the rules of a pack to a phone that lacks the pack',
      () async {
        const theirs = 'return { check = function() end }\n';
        final cats = await phone.repository.createPack(name: 'cats');
        await phone.repository.setScript(cats.id, theirs);
        await phone.repository.addMemes(cats.id, [_incoming('a.png', png())]);
        await phone.backups.writeBackup([cats.id], backup);

        await newPhone.backups.restore(backup);

        expect(await newPhone.repository.getScript(cats.id), theirs);

        // A pack the phone already has keeps the rules it has.
        const mine = '-- mine\n';
        await newPhone.repository.setScript(cats.id, mine);
        await phone.repository.addMemes(cats.id, [
          _incoming('b.png', png(width: 2)),
        ]);
        await phone.backups.writeBackup([cats.id], backup);

        final summary = await newPhone.backups.restore(backup);

        expect(
          summary,
          const RestoreSummary(packs: 1, added: 1, alreadyPresent: 1),
        );
        expect(await newPhone.repository.getScript(cats.id), mine);
      },
    );

    test('tells what it is in its first bytes', () async {
      final pack = await phone.repository.createPack(name: 'cats');
      await phone.backups.writeBackup([pack.id], backup);

      final archive = ZipDecoder().decodeBytes(backup.readAsBytesSync());
      final first = archive.first;
      expect(first.name, 'mimetype');
      expect(utf8.decode(first.content), PackFile.mimeType);
      // Stored as it is, right after the 30 byte header and the name.
      final head = latin1.decode(backup.readAsBytesSync().sublist(0, 80));
      expect(head, startsWith('PK'));
      expect(head.substring(30), startsWith('mimetype${PackFile.mimeType}'));
    });

    test('is a plain zip that mirrors the storage', () async {
      final cats = await phone.repository.createPack(name: 'cats');
      await phone.repository.addMemes(cats.id, [_incoming('a.png', png())]);

      await phone.backups.writeBackup([cats.id], backup);

      final archive = ZipDecoder().decodeBytes(backup.readAsBytesSync());
      expect(
        {for (final entry in archive) entry.name},
        {'mimetype', '${cats.id}/pack.lua', '${cats.id}/a.png'},
      );
    });

    test('leaves out a file that has gone missing', () async {
      final cats = await phone.repository.createPack(name: 'cats');
      await phone.repository.addMemes(cats.id, [
        _incoming('a.png', png()),
        _incoming('b.png', png(width: 2)),
      ]);
      phone.file(cats.id, 'a.png').deleteSync();

      await phone.backups.writeBackup([cats.id], backup);
      final summary = await newPhone.backups.restore(backup);

      expect(summary, const RestoreSummary(packs: 1, added: 1, failed: 1));
    });

    test('cannot be made of a pack that does not exist', () async {
      await expectLater(
        phone.backups.writeBackup(['nope'], backup),
        throwsStateError,
      );
    });
  });

  group('restoring over packs the app already has', () {
    test('changes nothing when everything is there', () async {
      final cats = await phone.repository.createPack(name: 'cats');
      await phone.repository.addMemes(cats.id, [_incoming('a.png', png())]);
      await phone.backups.writeBackup([cats.id], backup);
      final before = await phone.repository.getAllMemesPackage();

      final summary = await phone.backups.restore(backup);

      expect(summary, const RestoreSummary(packs: 1, alreadyPresent: 1));
      expect(await phone.repository.getAllMemesPackage(), before);
    });

    test('adds what is missing and keeps what was added since', () async {
      final cats = await phone.repository.createPack(name: 'cats');
      await phone.repository.addMemes(cats.id, [
        _incoming('a.png', png()),
        _incoming('b.png', png(width: 2)),
      ]);
      await phone.backups.writeBackup([cats.id], backup);
      // Since the backup, b was lost, the pack renamed and c added.
      final afterBackup = (await phone.repository.getPack(cats.id))!;
      await phone.repository.savePack(
        afterBackup.copyWith(name: 'renamed', memes: [afterBackup.memes.first]),
      );
      phone.file(cats.id, 'b.png').deleteSync();
      await phone.repository.addMemes(cats.id, [
        _incoming('c.png', png(width: 3)),
      ]);

      final summary = await phone.backups.restore(backup);

      expect(
        summary,
        const RestoreSummary(packs: 1, added: 1, alreadyPresent: 1),
      );
      final pack = (await phone.repository.getPack(cats.id))!;
      expect(pack.name, 'renamed');
      expect(
        [for (final meme in pack.memes) meme.content.asset!.relativePath],
        ['a.png', 'c.png', 'b.png'],
      );
      expect(phone.file(cats.id, 'b.png').readAsBytesSync(), png(width: 2));
    });

    test('never overwrites a file of the same name', () async {
      final mine = png(width: 7);
      final theirs = png(width: 8);
      await phone.repository.savePack(
        packOf([imageMeme('mine', 'a.png', mine)]),
      );
      phone.file('pack', 'a.png').writeAsBytesSync(mine);
      phone.file('pack', 'a-1.png').writeAsBytesSync([0]);
      writeZip({
        'pack/pack.lua': manifestOf(
          packOf([imageMeme('theirs', 'a.png', theirs)]),
        ),
        'pack/a.png': theirs,
      });

      final summary = await phone.backups.restore(backup);

      expect(summary, const RestoreSummary(packs: 1, added: 1));
      expect(phone.file('pack', 'a.png').readAsBytesSync(), mine);
      expect(phone.file('pack', 'a-1.png').readAsBytesSync(), [0]);
      expect(phone.file('pack', 'a-2.png').readAsBytesSync(), theirs);
      final pack = (await phone.repository.getPack('pack'))!;
      expect(pack.memes.last.content.asset!.relativePath, 'a-2.png');
    });

    test('takes the same picture under another id as already there', () async {
      final bytes = png();
      await phone.repository.savePack(
        packOf([imageMeme('one', 'a.png', bytes)]),
      );
      writeZip({
        'pack/pack.lua': manifestOf(
          packOf([imageMeme('two', 'copy.png', bytes)]),
        ),
        'pack/copy.png': bytes,
      });

      final summary = await phone.backups.restore(backup);

      expect(summary, const RestoreSummary(packs: 1, alreadyPresent: 1));
    });
  });

  group('a backup that cannot be trusted', () {
    final good = png();

    test('loses the memes whose file is missing, resized or altered', () async {
      final altered = png(width: 5);
      writeZip({
        'pack/pack.lua': manifestOf(
          packOf([
            imageMeme('good', 'good.png', good),
            imageMeme('missing', 'missing.png', png(width: 2)),
            imageMeme('resized', 'resized.png', png(width: 3)),
            imageMeme('altered', 'altered.png', png(width: 4)),
          ]),
        ),
        'pack/good.png': good,
        'pack/resized.png': [1, 2, 3],
        // Same length as the original, other content.
        'pack/altered.png': altered,
      });
      expect(altered.length, png(width: 4).length);

      final summary = await newPhone.backups.restore(backup);

      expect(summary, const RestoreSummary(packs: 1, added: 1, failed: 3));
      final pack = (await newPhone.repository.getPack('pack'))!;
      expect([for (final meme in pack.memes) meme.id], ['good']);
      expect(newPhone.file('pack', 'altered.png').existsSync(), isFalse);
    });

    test('cannot write outside the pack', () async {
      writeZip({
        'pack/pack.lua': manifestOf(
          packOf([
            imageMeme('up', '../../escaped.png', good),
            imageMeme('dot', './a.png', good),
            imageMeme('empty', '', good),
          ]),
        ),
        'escaped.png': good,
        'pack/a.png': good,
      });

      final summary = await newPhone.backups.restore(backup);

      expect(summary, const RestoreSummary(packs: 1, failed: 3));
      expect(
        newPhone.root
            .listSync(recursive: true)
            .whereType<File>()
            .map((file) => p.basename(file.path)),
        ['pack.lua'],
      );
    });

    test('is refused when a pack id is not a plain name', () async {
      for (final id in ['..', '.', '', 'a/b', r'a\b']) {
        writeZip({'pack/pack.lua': manifestOf(packOf([], id: id))});

        await expectLater(
          newPhone.backups.restore(backup),
          throwsFormatException,
          reason: 'id "$id"',
        );
      }
      expect(newPhone.root.existsSync(), isFalse);
    });

    test('is refused when it comes from a newer version', () async {
      writeZip({'pack/pack.lua': manifestOf(packOf([]), schemaVersion: 2)});

      await expectLater(
        newPhone.backups.restore(backup),
        throwsFormatException,
      );
    });

    test('is refused when a manifest cannot be read', () async {
      writeZip({
        'pack/pack.lua': utf8.encode('--[==[ mmpack:data\n{"pack": 1}\n]==]\n'),
      });

      await expectLater(
        newPhone.backups.restore(backup),
        throwsFormatException,
      );
    });

    test('is refused when it holds no pack', () async {
      writeZip({'holiday.png': good});

      await expectLater(
        newPhone.backups.restore(backup),
        throwsFormatException,
      );
    });

    test('is refused when it does not say that it is a pack file', () async {
      final entries = {
        'pack/pack.lua': manifestOf(packOf([imageMeme('a', 'a.png', good)])),
        'pack/a.png': good,
      };

      for (final type in [null, 'application/epub+zip']) {
        writeZip(entries, type: type);

        await expectLater(
          newPhone.backups.restore(backup),
          throwsFormatException,
          reason: 'type $type',
        );
      }
      expect(newPhone.root.existsSync(), isFalse);

      writeZip(entries);
      expect(
        await newPhone.backups.restore(backup),
        const RestoreSummary(packs: 1, added: 1),
      );
    });

    test('is refused when it is not a zip', () async {
      backup.writeAsBytesSync(good);

      await expectLater(
        newPhone.backups.restore(backup),
        throwsFormatException,
      );
    });
  });

  test('a pack at the top of the zip is restored too', () async {
    final bytes = png();
    writeZip({
      'pack.lua': manifestOf(packOf([imageMeme('a', 'a.png', bytes)])),
      'a.png': bytes,
    });

    final summary = await newPhone.backups.restore(backup);

    expect(summary, const RestoreSummary(packs: 1, added: 1));
    expect(newPhone.file('pack', 'a.png').readAsBytesSync(), bytes);
  });

  test('restore summaries add up', () {
    expect(
      const RestoreSummary(packs: 1, added: 2, alreadyPresent: 3, failed: 4) +
          const RestoreSummary(packs: 10, added: 20, alreadyPresent: 30),
      const RestoreSummary(packs: 11, added: 22, alreadyPresent: 33, failed: 4),
    );
  });

  test('restore summaries compare by value and describe themselves', () {
    const summary = RestoreSummary(
      packs: 1,
      added: 2,
      alreadyPresent: 3,
      failed: 4,
    );

    expect(
      summary,
      const RestoreSummary(packs: 1, added: 2, alreadyPresent: 3, failed: 4),
    );
    expect(summary, isNot(const RestoreSummary(packs: 1)));
    expect(
      summary.hashCode,
      const RestoreSummary(
        packs: 1,
        added: 2,
        alreadyPresent: 3,
        failed: 4,
      ).hashCode,
    );
    expect(
      summary.toString(),
      'RestoreSummary(packs: 1, added: 2, alreadyPresent: 3, failed: 4)',
    );
  });
}
