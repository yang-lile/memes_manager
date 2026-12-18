import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:memes_manager/memes_package/model/import_summary.dart';
import 'package:memes_manager/memes_package/model/incoming_file.dart';
import 'package:memes_manager/memes_package/model/meme.dart';
import 'package:memes_manager/memes_package/model/meme_content.dart';
import 'package:memes_manager/memes_package/model/meme_pack.dart';
import 'package:memes_manager/memes_package/model/pack_manifest.dart';
import 'package:memes_manager/memes_package/repository/memes_package_repository.dart';
import 'package:memes_manager/memes_package/script/pack_document.dart';
import 'package:memes_manager/memes_package/script/pack_script.dart';
import 'package:memes_manager/work_directory/provider/app_document_directory_provider.dart';
import 'package:memes_manager/work_directory/service/work_directory_service.dart';
import 'package:path/path.dart' as p;

import '../../helpers/media_fixtures.dart';

void main() {
  late Directory root;
  late Directory memes;
  late WorkDirectoryService workDirectoryService;
  late MemesPackageRepository repository;
  final clock = DateTime.utc(2026, 12, 17, 9);

  setUp(() async {
    root = await Directory.systemTemp.createTemp('memes_manager_test');
    addTearDown(() => root.delete(recursive: true));
    memes = Directory(p.join(root.path, 'memes'));
    workDirectoryService = WorkDirectoryService(root);

    var nextId = 0;
    repository = MemesPackageRepository(
      workDirectoryService,
      newId: () => 'id-${nextId++}',
      now: () => clock,
    );
  });

  Future<void> writeFile(String relativePath, List<int> bytes) async {
    final file = File(p.join(memes.path, relativePath));
    await file.create(recursive: true);
    await file.writeAsBytes(bytes);
  }

  Map<String, Object?> readManifest(String packId) {
    final file = File(p.join(memes.path, packId, PackDocument.fileName));
    final manifest = PackDocument.decode(file.readAsStringSync()).manifest;
    return jsonDecode(jsonEncode(manifest)) as Map<String, Object?>;
  }

  group('MemesPackageRepository', () {
    test('is provided with real ids and clock', () async {
      final container = ProviderContainer(
        overrides: [appDocumentDirectoryProvider.overrideWithValue(root)],
      );
      addTearDown(container.dispose);
      await writeFile('cats/a.png', png());

      final packs = await container
          .read(memesPackageRepositoryProvider)
          .getAllMemesPackage();

      expect(packs.single.id, hasLength(36));
      expect(packs.single.memes.single.id, isNot(packs.single.id));
    });

    test('creates the work directory on first launch', () async {
      expect(await repository.getAllMemesPackage(), isEmpty);
      expect(memes.existsSync(), isTrue);
    });

    test('ignores loose files in the work directory', () async {
      await writeFile('stray.png', png());

      expect(await repository.getAllMemesPackage(), isEmpty);
    });

    group('adopting a folder of files', () {
      test('names the pack after the folder', () async {
        await writeFile('cats_alice/a.png', png());

        final pack = (await repository.getAllMemesPackage()).single;

        expect(pack.name, 'cats');
        expect(pack.author, 'alice');
        expect(pack.createdAt, clock);
      });

      test('leaves the author out when the folder has none', () async {
        await writeFile('cats/a.png', png());
        await writeFile('dogs_/a.png', png());

        final packs = await repository.getAllMemesPackage();

        expect(packs.map((pack) => pack.name), ['cats', 'dogs']);
        expect(packs.map((pack) => pack.author), [null, null]);
      });

      test('describes every supported file, in name order', () async {
        await writeFile('pack/c.webm', matroska('webm'));
        await writeFile('pack/a.gif', gif(frameDelays: [10, 10]));
        await writeFile('pack/d.tgs', tgs());
        await writeFile('pack/b.png', png());

        final pack = (await repository.getAllMemesPackage()).single;

        expect(pack.memes.map((meme) => meme.content.asset!.relativePath), [
          'a.gif',
          'b.png',
          'c.webm',
          'd.tgs',
        ]);
        expect(pack.memes.map((meme) => meme.content.runtimeType), [
          ImageContent,
          ImageContent,
          VideoContent,
          VectorContent,
        ]);

        final animated = pack.memes[0].content as ImageContent;
        expect(animated.animated, isTrue);
        expect(animated.frameCount, 2);
        expect(animated.durationMs, 200);

        final still = pack.memes[1];
        expect(still.addedAt, clock);
        expect(still.content.asset!.mimeType, 'image/png');
        expect(still.content.asset!.byteSize, png().length);
        expect(still.content.asset!.sha256, hasLength(64));
        expect(
          (still.content.asset!.width, still.content.asset!.height),
          (512, 256),
        );

        final sticker = pack.memes[3].content as VectorContent;
        expect(sticker.kind, VectorKind.tgs);
        expect(sticker.durationMs, 3000);
      });

      test('detects the format from the content, not the name', () async {
        await writeFile('pack/really-a-gif.jpg', gif());

        final pack = (await repository.getAllMemesPackage()).single;

        expect(pack.memes.single.content.asset!.mimeType, 'image/gif');
      });

      test('skips hidden files, folders and unknown formats', () async {
        await writeFile('pack/a.png', png());
        await writeFile('pack/.DS_Store', [0, 1, 2]);
        await writeFile('pack/notes.txt', text('remember the milk'));
        await writeFile('pack/nested/b.png', png());

        final pack = (await repository.getAllMemesPackage()).single;

        expect(pack.memes, hasLength(1));
      });

      test('renames the folder to the pack id and writes a manifest', () async {
        await writeFile('cats_alice/a.png', png());

        final pack = (await repository.getAllMemesPackage()).single;

        expect(Directory(p.join(memes.path, 'cats_alice')).existsSync(), false);
        expect(
          workDirectoryService.getPackFile(pack.id, 'a.png').existsSync(),
          isTrue,
        );
        final manifest = readManifest(pack.id);
        expect(manifest['schemaVersion'], PackManifest.currentSchemaVersion);
        expect(
          MemePack.fromJson(manifest['pack']! as Map<String, Object?>),
          pack,
        );
      });
    });

    group('loading packs', () {
      test('reads the manifest back without touching the files', () async {
        await writeFile('cats_alice/a.png', png());
        final adopted = (await repository.getAllMemesPackage()).single;
        // The manifest, not the folder, is the source of truth from now on.
        await writeFile('${adopted.id}/b.png', png());

        final loaded = (await repository.getAllMemesPackage()).single;

        expect(loaded, adopted);
      });

      test('sorts packs by creation date, then by name', () async {
        for (final (id, name, day) in [
          ('3', 'zebra', 2),
          ('2', 'dogs', 1),
          ('1', 'cats', 1),
        ]) {
          await repository.savePack(
            MemePack(id: id, name: name, createdAt: DateTime.utc(2026, 1, day)),
          );
        }

        final packs = await repository.getAllMemesPackage();

        expect(packs.map((pack) => pack.name), ['cats', 'dogs', 'zebra']);
      });

      test('keeps the rules of a pack whose data is damaged', () async {
        await writeFile('pack-7/a.png', png());
        await writeFile(
          'pack-7/pack.lua',
          text('--[==[ mmpack:data\n{ not json\n]==]\nreturn {}\n'),
        );

        final pack = (await repository.getAllMemesPackage()).single;

        expect(pack.memes, hasLength(1));
        expect(await repository.getScript('pack-7'), 'return {}\n');
      });

      test('rebuilds a pack whose file is not text at all', () async {
        await writeFile('pack-7/a.png', png());
        await writeFile('pack-7/pack.lua', [0xff, 0xfe, 0x00, 0xc3]);

        final pack = (await repository.getAllMemesPackage()).single;

        expect(pack.id, 'pack-7');
        expect(pack.memes, hasLength(1));
        expect(await repository.getScript('pack-7'), isEmpty);
      });

      test('rebuilds a damaged manifest and keeps the pack id', () async {
        await writeFile('pack-7/a.png', png());
        await writeFile(
          'pack-7/pack.lua',
          text('--[==[ mmpack:data\n{ not json'),
        );

        final pack = (await repository.getAllMemesPackage()).single;

        expect(pack.id, 'pack-7');
        expect(pack.name, 'pack-7');
        expect(pack.memes, hasLength(1));
        expect(readManifest('pack-7')['pack'], isNotNull);
      });
    });

    group('creating a pack', () {
      test('stores an empty pack that can be read back', () async {
        final pack = await repository.createPack(name: '猫猫', author: '作者甲');

        expect(pack.id, 'id-0');
        expect(pack.createdAt, clock);
        expect(await repository.getPack('id-0'), pack);
        expect(await repository.getAllMemesPackage(), [pack]);
      });

      test('leaves an empty author out', () async {
        final pack = await repository.createPack(name: 'cats', author: '');

        expect(pack.author, isNull);
      });

      test('getPack knows nothing of a pack that was never made', () async {
        expect(await repository.getPack('nope'), isNull);
      });
    });

    group('adding memes', () {
      IncomingFile incoming(String name, List<int> bytes) => IncomingFile(
        name: name,
        readAsBytes: () async => Uint8List.fromList(bytes),
      );

      late String packId;
      setUp(() async => packId = (await repository.createPack(name: 'p')).id);

      group('to a pack with rules', () {
        const square = '''
return {
  check = function(meme, pack)
    if meme.width ~= meme.height then return "not square" end
    if pack.count >= 1 and meme.name == "late.png" then return false end
  end,
}
''';

        List<String> filesOf(String packId) => [
          for (final entity in Directory(p.join(memes.path, packId)).listSync())
            p.basename(entity.path),
        ]..sort();

        test('leaves out what the rules turn away, and tells why', () async {
          await repository.setScript(packId, square);

          final summary = await repository.addMemes(packId, [
            incoming('wide.png', png(width: 4, height: 2)),
            incoming('a.png', png(width: 2, height: 2)),
            incoming('tall.png', png(width: 2, height: 4)),
            incoming('notes.txt', text('hi')),
            incoming('again.png', png(width: 2, height: 2)),
          ]);

          expect(
            summary,
            const ImportSummary(
              added: 1,
              duplicates: 1,
              unsupported: 1,
              rejected: 2,
              rejection: 'not square',
            ),
          );
          expect(filesOf(packId), ['a.png', 'pack.lua']);
          expect((await repository.getPack(packId))!.memes, hasLength(1));
        });

        test('may be turned away without a reason', () async {
          await repository.setScript(packId, square);
          await repository.addMemes(packId, [
            incoming('a.png', png(width: 2, height: 2)),
          ]);

          final summary = await repository.addMemes(packId, [
            incoming('late.png', png(width: 3, height: 3)),
          ]);

          expect(summary, const ImportSummary(rejected: 1));
        });

        test('adds nothing when the rules cannot be run', () async {
          await repository.setScript(
            packId,
            'return { check = function(meme)\n'
            '  if meme.name == "b.png" then error("broken") end\nend }',
          );

          await expectLater(
            repository.addMemes(packId, [
              incoming('a.png', png()),
              incoming('b.png', png(width: 2)),
            ]),
            throwsA(
              isA<PackScriptException>()
                  .having((e) => e.message, 'message', 'broken')
                  .having((e) => e.line, 'line', 2),
            ),
          );

          expect(filesOf(packId), ['pack.lua']);
          expect((await repository.getPack(packId))!.memes, isEmpty);

          await expectLater(
            repository.setScript(packId, 'return {'),
            completes,
            reason: 'the repository stores a script, the editor checks it',
          );
          await expectLater(
            repository.addMemes(packId, [incoming('a.png', png())]),
            throwsA(isA<PackScriptException>()),
          );
        });

        test('keeps two files of one name apart', () async {
          final summary = await repository.addMemes(packId, [
            incoming('a.png', png()),
            incoming('a.png', png(width: 2)),
          ]);

          expect(summary, const ImportSummary(added: 2));
          expect(filesOf(packId), ['a-1.png', 'a.png', 'pack.lua']);
        });
      });

      group('the rules of a pack', () {
        test('are none to begin with', () async {
          expect(await repository.getScript(packId), isEmpty);
          expect(await repository.getScript('nope'), isEmpty);
        });

        test('stay as they are whatever happens to the pack', () async {
          const script = '-- mine\nreturn {}\n';
          await repository.setScript(packId, script);

          await repository.addMemes(packId, [incoming('a.png', png())]);
          await repository.renamePack(packId, name: 'q');
          final meme = (await repository.getPack(packId))!.memes.single;
          await repository.recordUse(packId, meme.id);
          await repository.deleteMeme(packId, meme.id);

          expect(await repository.getScript(packId), script);
          expect((await repository.getPack(packId))!.name, 'q');
          expect(await repository.getAllMemesPackage(), hasLength(1));
        });

        test('can be taken away again', () async {
          await repository.setScript(packId, 'return {}');
          await repository.setScript(packId, '');

          expect(await repository.getScript(packId), isEmpty);
        });

        test('cannot be given to a pack that does not exist', () async {
          await expectLater(
            repository.setScript('nope', 'return {}'),
            throwsStateError,
          );
        });
      });

      test('copies the files in and describes them', () async {
        final summary = await repository.addMemes(packId, [
          incoming('a.png', png(width: 4, height: 2)),
          incoming('b.gif', gif(frameDelays: [10, 10])),
        ]);

        expect(summary, const ImportSummary(added: 2));
        final pack = (await repository.getPack(packId))!;
        expect(
          [for (final meme in pack.memes) meme.content.asset!.relativePath],
          ['a.png', 'b.gif'],
        );
        expect(pack.memes.first.addedAt, clock);
        expect(pack.memes.first.content.asset!.width, 4);
        expect((pack.memes.last.content as ImageContent).animated, isTrue);
        expect(
          File(p.join(memes.path, packId, 'a.png')).readAsBytesSync(),
          png(width: 4, height: 2),
        );
      });

      test('keeps what the pack already had', () async {
        await repository.addMemes(packId, [incoming('a.png', png())]);
        await repository.addMemes(packId, [incoming('b.png', png(width: 9))]);

        expect((await repository.getPack(packId))!.memes, hasLength(2));
      });

      test('does not add the same content twice', () async {
        await repository.addMemes(packId, [incoming('a.png', png())]);

        final summary = await repository.addMemes(packId, [
          incoming('copy.png', png()),
          incoming('new.png', png(width: 9)),
          incoming('new again.png', png(width: 9)),
        ]);

        expect(summary, const ImportSummary(added: 1, duplicates: 2));
        expect((await repository.getPack(packId))!.memes, hasLength(2));
        expect(
          File(p.join(memes.path, packId, 'copy.png')).existsSync(),
          isFalse,
        );
      });

      test('leaves unsupported files out and the manifest alone', () async {
        final before = readManifest(packId);

        final summary = await repository.addMemes(packId, [
          incoming('notes.txt', text('hello')),
        ]);

        expect(summary, const ImportSummary(unsupported: 1));
        expect(readManifest(packId), before);
        expect(
          File(p.join(memes.path, packId, 'notes.txt')).existsSync(),
          isFalse,
        );
      });

      test('gives files of the same name a name each', () async {
        await repository.addMemes(packId, [
          incoming('a.png', png()),
          incoming('a.png', png(width: 2)),
          incoming('a.png', png(width: 3)),
        ]);

        final pack = (await repository.getPack(packId))!;
        expect(
          [for (final meme in pack.memes) meme.content.asset!.relativePath],
          ['a.png', 'a-1.png', 'a-2.png'],
        );
      });

      test(
        'never lets a file name leave the pack or shadow the manifest',
        () async {
          await repository.addMemes(packId, [
            incoming('../../evil.png', png()),
            incoming(PackDocument.fileName, png(width: 2)),
            incoming('.hidden', png(width: 3)),
            incoming('', png(width: 4)),
          ]);

          final pack = (await repository.getPack(packId))!;
          expect(
            [for (final meme in pack.memes) meme.content.asset!.relativePath],
            ['meme.._.._evil.png', 'memepack.lua', 'meme.hidden', 'meme'],
          );
          expect(File(p.join(root.path, 'evil.png')).existsSync(), isFalse);
          expect(readManifest(packId)['pack'], isA<Map<String, Object?>>());
        },
      );

      test('refuses a pack that does not exist', () async {
        await expectLater(
          repository.addMemes('nope', [incoming('a.png', png())]),
          throwsStateError,
        );
      });
    });

    group('recording a use', () {
      test('counts it and notes when, for that meme only', () async {
        final pack = await repository.createPack(name: 'p');
        await repository.addMemes(pack.id, [
          IncomingFile(name: 'a.png', readAsBytes: () async => png()),
          IncomingFile(name: 'b.png', readAsBytes: () async => png(width: 2)),
        ]);
        final [first, second] = (await repository.getPack(pack.id))!.memes;

        await repository.recordUse(pack.id, second.id);
        await repository.recordUse(pack.id, second.id);

        final memes = (await repository.getPack(pack.id))!.memes;
        expect(memes.first, first);
        expect(memes.last.useCount, 2);
        expect(memes.last.lastUsedAt, clock);
      });

      test('lets a pack that is gone be', () async {
        await repository.recordUse('nope', 'meme');

        expect(await repository.getPack('nope'), isNull);
      });
    });

    group('renaming a pack', () {
      test('changes its name and author, and nothing else', () async {
        final pack = await repository.createPack(name: 'cats', author: 'me');
        await repository.addMemes(pack.id, [
          IncomingFile(name: 'a.png', readAsBytes: () async => png()),
        ]);
        final before = (await repository.getPack(pack.id))!;

        await repository.renamePack(pack.id, name: '猫/猫', author: 'you');

        expect(
          await repository.getPack(pack.id),
          before.copyWith(name: '猫/猫', author: 'you'),
        );
        expect(File(p.join(memes.path, pack.id, 'a.png')).existsSync(), isTrue);
      });

      test('leaves an empty author out', () async {
        final pack = await repository.createPack(name: 'cats', author: 'me');

        await repository.renamePack(pack.id, name: 'cats', author: '');
        expect((await repository.getPack(pack.id))!.author, isNull);

        await repository.renamePack(pack.id, name: 'cats');
        expect((await repository.getPack(pack.id))!.author, isNull);
      });

      test('refuses a pack that does not exist', () async {
        await expectLater(
          repository.renamePack('nope', name: 'cats'),
          throwsStateError,
        );
      });
    });

    group('deleting a pack', () {
      test('removes it with its files, and no other pack', () async {
        final cats = await repository.createPack(name: 'cats');
        final dogs = await repository.createPack(name: 'dogs');
        await repository.addMemes(cats.id, [
          IncomingFile(name: 'a.png', readAsBytes: () async => png()),
        ]);

        await repository.deletePack(cats.id);

        expect(Directory(p.join(memes.path, cats.id)).existsSync(), isFalse);
        final packs = await repository.getAllMemesPackage();
        expect(packs.map((pack) => pack.id), [dogs.id]);
      });

      test('lets a pack that is gone be', () async {
        await repository.deletePack('nope');

        expect(await repository.getAllMemesPackage(), isEmpty);
      });
    });

    group('ordering memes', () {
      late MemePack pack;

      setUp(() async {
        final created = await repository.createPack(name: 'cats');
        await repository.addMemes(created.id, [
          IncomingFile(name: 'a.png', readAsBytes: () async => png()),
          IncomingFile(name: 'b.png', readAsBytes: () async => png(width: 2)),
          IncomingFile(name: 'c.png', readAsBytes: () async => png(width: 3)),
        ]);
        pack = (await repository.getPack(created.id))!;
      });

      Future<List<String>> order() async => [
        for (final meme in (await repository.getPack(pack.id))!.memes)
          meme.content.asset!.relativePath,
      ];
      String idOf(String file) => pack.memes
          .firstWhere((meme) => meme.content.asset!.relativePath == file)
          .id;

      test('puts them in the order given', () async {
        await repository.reorderMemes(pack.id, [
          idOf('c.png'),
          idOf('a.png'),
          idOf('b.png'),
        ]);

        expect(await order(), ['c.png', 'a.png', 'b.png']);
      });

      test('keeps memes it was not told about, after the others', () async {
        await repository.reorderMemes(pack.id, [idOf('c.png'), 'gone']);

        expect(await order(), ['c.png', 'a.png', 'b.png']);
      });

      test('fails for a pack that is gone', () {
        expect(repository.reorderMemes('nope', []), throwsStateError);
      });
    });

    group('deleting a meme', () {
      late MemePack pack;

      setUp(() async {
        final created = await repository.createPack(name: 'cats');
        await repository.addMemes(created.id, [
          IncomingFile(name: 'a.png', readAsBytes: () async => png()),
          IncomingFile(name: 'b.png', readAsBytes: () async => png(width: 2)),
        ]);
        pack = (await repository.getPack(created.id))!;
      });

      bool hasFile(String name) =>
          File(p.join(memes.path, pack.id, name)).existsSync();

      test('removes it and its file, and keeps the others', () async {
        await repository.deleteMeme(pack.id, pack.memes.first.id);

        expect((await repository.getPack(pack.id))!.memes, [pack.memes.last]);
        expect(hasFile('a.png'), isFalse);
        expect(hasFile('b.png'), isTrue);
      });

      test('keeps a file another meme still shows', () async {
        final twin = pack.memes.first.copyWith(id: 'twin');
        await repository.savePack(pack.copyWith(memes: [...pack.memes, twin]));

        await repository.deleteMeme(pack.id, 'twin');

        expect((await repository.getPack(pack.id))!.memes, pack.memes);
        expect(hasFile('a.png'), isTrue);
      });

      test('removes a meme whose file is already gone', () async {
        File(p.join(memes.path, pack.id, 'a.png')).deleteSync();

        await repository.deleteMeme(pack.id, pack.memes.first.id);

        expect((await repository.getPack(pack.id))!.memes, [pack.memes.last]);
      });

      test('removes a meme that has no file', () async {
        final shrug = Meme(
          id: 'shrug',
          content: const MemeContent.text(text: 'shrug'),
          addedAt: clock,
        );
        await repository.savePack(pack.copyWith(memes: [...pack.memes, shrug]));

        await repository.deleteMeme(pack.id, 'shrug');

        expect((await repository.getPack(pack.id))!.memes, pack.memes);
      });

      test('no longer uses it as the cover of the pack', () async {
        final first = pack.memes.first.id;
        final last = pack.memes.last.id;
        await repository.savePack(pack.copyWith(coverMemeId: last));

        await repository.deleteMeme(pack.id, first);
        expect((await repository.getPack(pack.id))!.coverMemeId, last);

        await repository.deleteMeme(pack.id, last);
        expect((await repository.getPack(pack.id))!.coverMemeId, isNull);
      });

      test('lets a meme or a pack that is gone be', () async {
        await repository.deleteMeme(pack.id, 'nope');
        await repository.deleteMeme('nope', 'nope');

        expect(await repository.getPack(pack.id), pack);
      });
    });

    test('savePack stores memes that have no file', () async {
      final pack = MemePack(
        id: 'kaomoji',
        name: '颜文字 / 2026',
        createdAt: clock,
        memes: [
          Meme(
            id: 'shrug',
            content: const MemeContent.text(text: r'¯\_(ツ)_/¯'),
            addedAt: clock,
            tags: const ['shrug'],
            emojis: const ['🤷'],
          ),
        ],
      );

      await repository.savePack(pack);

      expect(await repository.getAllMemesPackage(), [pack]);
      expect(
        File(p.join(memes.path, 'kaomoji', 'pack.lua.tmp')).existsSync(),
        isFalse,
      );
    });
  });
}
