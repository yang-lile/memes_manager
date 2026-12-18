import 'dart:async';

import 'package:flutter/gestures.dart' show kLongPressTimeout;
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:hooks_riverpod/legacy.dart';
import 'package:material_ui/material_ui.dart';
import 'package:memes_manager/home/controller/pack_actions.dart';
import 'package:memes_manager/home/riverpod/memes_packages_riverpod.dart';
import 'package:memes_manager/home/view/home_page.dart';
import 'package:memes_manager/home/view/memes_grid_view.dart';
import 'package:memes_manager/home/view/sort_memes_page.dart';
import 'package:memes_manager/intake/service/share_intake_service.dart';
import 'package:memes_manager/memes_package/backup/pack_backup_service.dart';
import 'package:memes_manager/memes_package/model/import_summary.dart';
import 'package:memes_manager/memes_package/model/incoming_file.dart';
import 'package:memes_manager/memes_package/model/meme.dart';
import 'package:memes_manager/memes_package/model/meme_pack.dart';
import 'package:memes_manager/memes_package/script/pack_script.dart';
import 'package:memes_manager/settings/model/app_settings.dart';
import 'package:memes_manager/settings/view/settings_page.dart';

import '../../helpers/helpers.dart';

final _packs = StateProvider<List<MemePack>>((ref) => []);

/// Records what the page asks for, and answers as the test says.
class _FakeActions implements PackActions {
  new(this._container);

  final ProviderContainer Function() _container;
  final calls = <String>[];

  ImportSummary? importSummary = const ImportSummary(added: 2, duplicates: 1);

  /// What picking memes fails with, if anything.
  Exception? pickFailure;
  bool saves = true;
  Future<RestoreSummary?> Function() onRestore = () async =>
      const RestoreSummary(packs: 1, added: 2, alreadyPresent: 3, failed: 4);

  @override
  Future<MemePack> createPack({required String name, String? author}) async {
    calls.add('create $name by $author');
    final pack = samplePack(name);
    _container().read(_packs.notifier).update((packs) => [...packs, pack]);
    return pack;
  }

  @override
  Future<ImportSummary> addMemes(
    String packId,
    Iterable<IncomingFile> files,
  ) async {
    calls.add('add ${[for (final file in files) file.name]} to $packId');
    return importSummary!;
  }

  @override
  Future<ImportSummary?> pickAndAddMemes(
    String packId, {
    required bool fromGallery,
  }) async {
    calls.add('pick ${fromGallery ? 'gallery' : 'files'} into $packId');
    if (pickFailure case final failure?) throw failure;
    return importSummary;
  }

  @override
  Future<void> renamePack(
    String packId, {
    required String name,
    String? author,
  }) async {
    calls.add('rename $packId to $name by $author');
    _container()
        .read(_packs.notifier)
        .update(
          (packs) => [
            for (final pack in packs)
              if (pack.id == packId) pack.copyWith(name: name) else pack,
          ],
        );
  }

  @override
  Future<void> deletePack(String packId) async {
    calls.add('delete $packId');
    _container()
        .read(_packs.notifier)
        .update((packs) => [...packs.where((pack) => pack.id != packId)]);
  }

  @override
  Future<void> deleteMeme(String packId, String memeId) async =>
      calls.add('delete $memeId of $packId');

  @override
  Future<void> shareMeme(String packId, Meme meme) async =>
      calls.add('share ${meme.id} of $packId');

  @override
  Future<bool> exportPacks(List<MemePack> packs) async {
    calls.add('export ${[for (final pack in packs) pack.name]}');
    return saves;
  }

  @override
  Future<RestoreSummary?> restoreBackup() {
    calls.add('restore');
    return onRestore();
  }

  String script = '';

  @override
  Future<String> getPackScript(String packId) async => script;

  @override
  Future<void> reorderMemes(String packId, List<String> memeIds) async {
    calls.add('order $packId: ${memeIds.join(', ')}');
  }

  @override
  Future<void> setPackScript(String packId, String script) async {
    calls.add('script of $packId: $script');
    this.script = script;
  }

  @override
  Future<bool> sharePack(MemePack pack) async {
    calls.add('share pack ${pack.name}');
    return true;
  }

  @override
  Future<RestoreSummary> importPackFiles(Iterable<IncomingFile> files) async {
    calls.add('import ${[for (final file in files) file.name]}');
    return (await onRestore())!;
  }
}

/// Lets dialogs, menus and tabs finish moving. The page shows a progress bar
/// for as long as an action runs, so it may never come to rest.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 250));
  }
}

void main() {
  late _FakeActions actions;
  late StreamController<List<IncomingFile>> shares;

  Future<void> pumpHome(
    WidgetTester tester,
    List<MemePack> packs, {
    AppSettings settings = const AppSettings(),
    MemorySettingsStore? store,
  }) async {
    shares = StreamController();
    addTearDown(shares.close);
    actions = _FakeActions(
      () => ProviderScope.containerOf(tester.element(find.byType(HomePage))),
    );
    await tester.pumpApp(
      const HomePage(),
      overrides: [
        _packs.overrideWith((ref) => packs),
        getMemesPackagesRiverpodProvider.overrideWith(
          (ref) => ref.watch(_packs),
        ),
        packActionsProvider.overrideWithValue(actions),
        sharedFilesProvider.overrideWith((ref) => shares.stream),
      ],
      settings: store ?? MemorySettingsStore(settings),
    );
    await settle(tester);
  }

  IncomingFile incoming(String name) => IncomingFile(
    name: name,
    readAsBytes: () async => throw UnimplementedError(),
  );

  /// Opens the menu behind the button called [menu] and picks [item].
  Future<void> choose(WidgetTester tester, String menu, String item) async {
    await tester.tap(find.byTooltip(menu));
    await settle(tester);
    await tester.tap(find.text(item));
    await settle(tester);
  }

  const library = '更多';
  const packMenu = '更多操作';
  const restored = '导入了 1 个表情包组：新增 2 个，已存在 3 个，损坏或缺失 4 个';

  group('with no pack yet', () {
    testWidgets('says so and offers to create a pack or bring one in', (
      tester,
    ) async {
      await pumpHome(tester, []);

      expect(find.text('还没有表情包'), findsOneWidget);
      expect(find.text('新建一个表情包组，或者导入朋友发来的表情包文件。'), findsOneWidget);
      expect(find.text('新增表情包组'), findsOneWidget);
      expect(find.text('从文件导入'), findsOneWidget);
      expect(find.byType(FloatingActionButton), findsNothing);
      expect(find.byType(TabBar), findsNothing);
    });

    testWidgets('there is nothing to save yet', (tester) async {
      await pumpHome(tester, []);

      await choose(tester, library, '全部保存到文件');

      expect(actions.calls, isEmpty);
    });

    testWidgets('a pack can be created and is shown', (tester) async {
      await pumpHome(tester, []);
      await tester.tap(find.text('新增表情包组'));
      await settle(tester);

      // A pack needs a name.
      await tester.tap(find.text('添加'));
      await settle(tester);
      expect(find.text('不可为空'), findsOneWidget);
      expect(actions.calls, isEmpty);

      await tester.enterText(find.byType(TextField).first, ' 猫猫 ');
      await tester.enterText(find.byType(TextField).last, '作者甲');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await settle(tester);

      expect(actions.calls, ['create 猫猫 by 作者甲']);
      expect(find.widgetWithText(Tab, '猫猫'), findsOneWidget);
      expect(find.byType(FloatingActionButton), findsOneWidget);
      // The new pack says that it is empty, and cannot be shared yet.
      expect(find.text('这里还是空的'), findsOneWidget);
    });

    testWidgets('the author is left to the default when there is one', (
      tester,
    ) async {
      await pumpHome(tester, [], settings: const AppSettings(author: '小李'));
      await tester.tap(find.text('新增表情包组'));
      await settle(tester);

      final author = tester.widget<TextField>(find.byType(TextField).last);
      expect(author.decoration!.hintText, '小李');
      expect(find.text('不填就用「小李」'), findsOneWidget);

      await tester.enterText(find.byType(TextField).first, 'cats');
      await tester.tap(find.text('添加'));
      await settle(tester);

      // The page hands over no author, and the default is filled in later.
      expect(actions.calls, ['create cats by ']);
    });

    testWidgets('without a default the author field says nothing more', (
      tester,
    ) async {
      await pumpHome(tester, []);
      await tester.tap(find.text('新增表情包组'));
      await settle(tester);

      final author = tester.widget<TextField>(find.byType(TextField).last);
      expect(author.decoration!.hintText, isNull);
      expect(find.textContaining('不填就用'), findsNothing);
    });

    testWidgets('the menu opens the settings', (tester) async {
      await pumpHome(tester, []);

      await choose(tester, library, '设置');

      expect(find.byType(SettingsPage), findsOneWidget);
    });

    testWidgets('backing out of the dialog creates nothing', (tester) async {
      await pumpHome(tester, []);
      await tester.tap(find.text('新增表情包组'));
      await settle(tester);

      await tester.tap(find.text('取消'));
      await settle(tester);

      expect(actions.calls, isEmpty);
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('a pack file can be brought in', (tester) async {
      await pumpHome(tester, []);

      await tester.tap(find.text('从文件导入'));
      await settle(tester);

      expect(actions.calls, ['restore']);
      expect(find.text(restored), findsOneWidget);
    });

    testWidgets('files shared by another app go to a new pack', (tester) async {
      await pumpHome(tester, []);

      shares.add([incoming('a.png')]);
      await settle(tester);
      await tester.enterText(find.byType(TextField).first, 'cats');
      await tester.tap(find.text('添加'));
      await settle(tester);

      expect(actions.calls, ['create cats by ', 'add [a.png] to id-cats']);
      expect(find.text('已添加 2 个，重复 1 个，不支持 0 个'), findsOneWidget);
    });

    testWidgets('shared files are let go when no pack is made', (tester) async {
      await pumpHome(tester, []);

      shares.add([incoming('a.png')]);
      await settle(tester);
      await tester.tap(find.text('取消'));
      await settle(tester);

      expect(actions.calls, isEmpty);
    });
  });

  group('with packs', () {
    final packs = [imagePack('cats', 1), imagePack('dogs', 2)];

    Future<void> showDogs(WidgetTester tester) async {
      await tester.tap(find.widgetWithText(Tab, 'dogs'));
      await settle(tester);
    }

    testWidgets('opens on the pack that was on screen last time', (
      tester,
    ) async {
      final store = MemorySettingsStore(
        const AppSettings(lastPackId: 'id-dogs'),
      );
      await pumpHome(tester, packs, store: store);

      expect(find.text('2 个表情'), findsOneWidget);
      expect(find.byType(MemeTile), findsNWidgets(2));
    });

    testWidgets('remembers the pack that comes on screen', (tester) async {
      final store = MemorySettingsStore();
      await pumpHome(tester, packs, store: store);
      expect(store.saved.lastPackId, 'id-cats');

      await showDogs(tester);
      expect(store.saved.lastPackId, 'id-dogs');

      // A pack that is gone leaves the next one on screen, remembered.
      await choose(tester, packMenu, '删除表情包组');
      await tester.tap(find.text('删除'));
      await settle(tester);
      expect(store.saved.lastPackId, 'id-cats');
    });

    testWidgets('opens on the first pack when the last one is gone', (
      tester,
    ) async {
      final store = MemorySettingsStore(const AppSettings(lastPackId: 'gone'));
      await pumpHome(tester, packs, store: store);

      expect(find.text('1 个表情'), findsOneWidget);
      expect(store.saved.lastPackId, 'id-cats');
    });

    testWidgets('introduces the pack on screen', (tester) async {
      final author = imagePack('dogs', 2).copyWith(author: '作者甲');
      await pumpHome(tester, [imagePack('cats', 1), author]);

      expect(find.text('1 个表情'), findsOneWidget);

      await showDogs(tester);
      expect(find.text('作者甲 · 2 个表情'), findsOneWidget);
      expect(find.byType(MemeTile), findsNWidgets(2));
    });

    testWidgets('the button adds from the gallery to the pack on screen', (
      tester,
    ) async {
      await pumpHome(tester, packs);
      await showDogs(tester);

      await tester.tap(find.byType(FloatingActionButton));
      await settle(tester);

      expect(actions.calls, ['pick gallery into id-dogs']);
      expect(find.text('已添加 2 个，重复 1 个，不支持 0 个'), findsOneWidget);
    });

    testWidgets('shares the pack on screen as one file', (tester) async {
      await pumpHome(tester, packs);
      await showDogs(tester);

      await tester.tap(find.text('分享'));
      await settle(tester);

      expect(actions.calls, ['share pack dogs']);
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('an empty pack has nothing to share or to save', (
      tester,
    ) async {
      await pumpHome(tester, [imagePack('cats', 0)]);

      await tester.tap(find.text('分享'));
      await settle(tester);
      await choose(tester, packMenu, '保存到文件');

      expect(actions.calls, isEmpty);
    });

    testWidgets('the menu renames the pack on screen', (tester) async {
      final author = imagePack('dogs', 2).copyWith(author: '作者甲');
      await pumpHome(tester, [
        imagePack('cats', 1),
        author,
      ], settings: const AppSettings(author: '小李'));
      await showDogs(tester);
      await choose(tester, packMenu, '重命名');

      // The dialog starts from what the pack is called now.
      expect(find.text('重命名表情包组'), findsOneWidget);
      // A pack that is renamed keeps its author: no default is offered.
      expect(find.textContaining('不填就用'), findsNothing);
      expect(find.widgetWithText(TextField, 'dogs'), findsOneWidget);
      expect(find.widgetWithText(TextField, '作者甲'), findsOneWidget);

      await tester.enterText(find.byType(TextField).first, 'puppies');
      await tester.tap(find.text('确定'));
      await settle(tester);

      expect(actions.calls, ['rename id-dogs to puppies by 作者甲']);
      expect(find.widgetWithText(Tab, 'puppies'), findsOneWidget);
      expect(find.widgetWithText(Tab, 'dogs'), findsNothing);
      expect(find.byType(SnackBar), findsNothing);
      // The renamed pack stays on screen.
      expect(find.byType(MemeTile), findsNWidgets(2));
    });

    testWidgets('backing out of renaming changes nothing', (tester) async {
      await pumpHome(tester, packs);
      await choose(tester, packMenu, '重命名');

      await tester.tap(find.text('取消'));
      await settle(tester);

      expect(actions.calls, isEmpty);
    });

    testWidgets('the menu deletes the pack on screen, once confirmed', (
      tester,
    ) async {
      await pumpHome(tester, packs);
      await showDogs(tester);
      await choose(tester, packMenu, '删除表情包组');

      expect(find.text('是否删除dogs？'), findsOneWidget);
      expect(find.text('其中包含了2个表情包。'), findsOneWidget);
      expect(actions.calls, isEmpty);

      await tester.tap(find.text('删除'));
      await settle(tester);

      expect(actions.calls, ['delete id-dogs']);
      expect(find.text('已删除dogs'), findsOneWidget);
      expect(find.widgetWithText(Tab, 'dogs'), findsNothing);
      // The pack that is left comes on screen.
      expect(find.byType(MemeTile), findsOneWidget);
    });

    testWidgets('a pack is kept when deleting is not confirmed', (
      tester,
    ) async {
      await pumpHome(tester, packs);
      await choose(tester, packMenu, '删除表情包组');

      await tester.tap(find.text('取消'));
      await settle(tester);

      expect(actions.calls, isEmpty);
      expect(find.byType(SnackBar), findsNothing);
      expect(find.widgetWithText(Tab, 'cats'), findsOneWidget);
    });

    testWidgets('deleting the last pack leaves the empty page', (tester) async {
      await pumpHome(tester, [imagePack('cats', 1)]);
      await choose(tester, packMenu, '删除表情包组');

      await tester.tap(find.text('删除'));
      await settle(tester);

      expect(find.text('还没有表情包'), findsOneWidget);
      expect(find.byType(FloatingActionButton), findsNothing);
    });

    testWidgets('a long press on a meme offers to delete it', (tester) async {
      await pumpHome(tester, packs);
      await showDogs(tester);

      await tester.longPress(find.byType(MemeTile).last);
      await settle(tester);
      await tester.tap(find.text('删除'));
      await settle(tester);
      expect(find.text('删除这个表情？'), findsOneWidget);
      expect(actions.calls, isEmpty);

      await tester.tap(find.text('删除'));
      await settle(tester);

      expect(actions.calls, ['delete dogs-2.png of id-dogs']);
      expect(find.text('已删除'), findsOneWidget);
    });

    testWidgets('a tap on a meme shares it', (tester) async {
      await pumpHome(tester, packs);
      await showDogs(tester);

      await tester.tap(find.byType(MemeTile).last);
      await settle(tester);

      expect(actions.calls, ['share dogs-2.png of id-dogs']);
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('the menu adds from the file browser', (tester) async {
      await pumpHome(tester, packs);

      await choose(tester, packMenu, '从文件添加');

      expect(actions.calls, ['pick files into id-cats']);
    });

    testWidgets('tells how many memes the rules turned away, and why', (
      tester,
    ) async {
      await pumpHome(tester, packs);
      actions.importSummary = const ImportSummary(
        added: 1,
        rejected: 2,
        rejection: '不是正方形',
      );

      await tester.tap(find.byType(FloatingActionButton));
      await settle(tester);

      expect(
        find.text('已添加 1 个，重复 0 个，不支持 0 个\n2 个不符合这组的规则：不是正方形'),
        findsOneWidget,
      );
    });

    testWidgets('tells how many when the rules gave no reason', (tester) async {
      await pumpHome(tester, packs);
      actions.importSummary = const ImportSummary(rejected: 1);

      await tester.tap(find.byType(FloatingActionButton));
      await settle(tester);

      expect(find.text('已添加 0 个，重复 0 个，不支持 0 个\n1 个不符合这组的规则'), findsOneWidget);
    });

    testWidgets('tells when the rules of the pack cannot be run', (
      tester,
    ) async {
      await pumpHome(tester, packs);
      actions.pickFailure = const PackScriptException(
        PackScriptFault.failed,
        message: 'broken',
        line: 2,
      );

      await tester.tap(find.byType(FloatingActionButton));
      await settle(tester);

      expect(find.text('规则脚本出错：第 2 行：broken'), findsOneWidget);
    });

    testWidgets('the menu opens the rules of the pack on screen', (
      tester,
    ) async {
      await pumpHome(tester, packs);
      actions.script = 'return {}';
      await showDogs(tester);
      await choose(tester, packMenu, '规则脚本');

      expect(find.widgetWithText(TextField, 'return {}'), findsOneWidget);

      await tester.enterText(find.byType(TextField), '-- none');
      await tester.pump();
      await tester.tap(find.text('保存'));
      await settle(tester);

      expect(actions.calls, ['script of id-dogs: -- none']);
      expect(find.text('规则已保存'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
    });

    testWidgets('the menu sorts the memes of the pack on screen', (
      tester,
    ) async {
      await pumpHome(tester, packs);
      await showDogs(tester);
      await choose(tester, packMenu, '排序');
      expect(find.byType(SortMemesPage), findsOneWidget);

      final gesture = await tester.startGesture(
        tester.getCenter(find.byKey(const ValueKey('dogs-1.png'))),
      );
      await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
      await gesture.moveTo(
        tester.getCenter(find.byKey(const ValueKey('dogs-2.png'))),
      );
      await tester.pump();
      await gesture.up();
      await settle(tester);
      await tester.tap(find.text('完成'));
      await settle(tester);

      expect(actions.calls, ['order id-dogs: dogs-2.png, dogs-1.png']);
      expect(find.text('顺序已保存'), findsOneWidget);
    });

    testWidgets('a pack of one has no order to change', (tester) async {
      await pumpHome(tester, packs);

      await tester.tap(find.byTooltip(packMenu));
      await settle(tester);

      final sort = tester.widget<PopupMenuItem<VoidCallback>>(
        find.widgetWithText(PopupMenuItem<VoidCallback>, '排序'),
      );
      expect(sort.enabled, isFalse);
    });

    testWidgets('the order stays as it is when sorting is closed', (
      tester,
    ) async {
      await pumpHome(tester, packs);
      await showDogs(tester);
      await choose(tester, packMenu, '排序');

      await tester.tap(find.byTooltip('关闭'));
      await settle(tester);

      expect(actions.calls, isEmpty);
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('rules stay as they are when the editor is closed', (
      tester,
    ) async {
      await pumpHome(tester, packs);
      await choose(tester, packMenu, '规则脚本');

      await tester.tap(find.byTooltip('关闭'));
      await settle(tester);

      expect(actions.calls, isEmpty);
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('says nothing when nothing was picked', (tester) async {
      await pumpHome(tester, packs);
      actions.importSummary = null;

      await tester.tap(find.byType(FloatingActionButton));
      await settle(tester);

      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('saves the pack on screen, or all of them', (tester) async {
      await pumpHome(tester, packs);
      await showDogs(tester);

      await choose(tester, packMenu, '保存到文件');
      expect(find.text('已保存'), findsOneWidget);

      await choose(tester, library, '全部保存到文件');

      expect(actions.calls, ['export [dogs]', 'export [cats, dogs]']);
    });

    testWidgets('says nothing when the file was not saved', (tester) async {
      await pumpHome(tester, packs);
      actions.saves = false;

      await choose(tester, library, '全部保存到文件');

      expect(find.byType(SnackBar), findsNothing);
    });

    Future<void> restore(WidgetTester tester) =>
        choose(tester, library, '从文件导入');

    testWidgets('tells what a pack file brought in', (tester) async {
      await pumpHome(tester, packs);

      await restore(tester);

      expect(actions.calls, ['restore']);
      expect(find.text(restored), findsOneWidget);
    });

    testWidgets('says nothing when no file was picked', (tester) async {
      await pumpHome(tester, packs);
      actions.onRestore = () async => null;

      await restore(tester);

      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('tells when the file is not a pack file', (tester) async {
      await pumpHome(tester, packs);
      actions.onRestore = () async => throw const FormatException('nope');

      await restore(tester);

      expect(find.text('这不是表情包文件'), findsOneWidget);
    });

    testWidgets('tells when something else goes wrong', (tester) async {
      await pumpHome(tester, packs);
      actions.onRestore = () async => throw StateError('disk full');

      await restore(tester);

      expect(find.text('操作失败：Bad state: disk full'), findsOneWidget);
    });

    testWidgets('shows that it is working, and waits', (tester) async {
      await pumpHome(tester, packs);
      final answer = Completer<RestoreSummary?>();
      actions.onRestore = () => answer.future;

      await tester.tap(find.byTooltip(library));
      await settle(tester);
      await tester.tap(find.text('从文件导入'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      // Nothing else can be started meanwhile.
      await tester.tap(find.byType(FloatingActionButton));
      await tester.tap(find.text('分享'));
      await tester.tap(find.byTooltip('新增表情包组'));
      await tester.tap(find.byTooltip(library));
      await tester.tap(find.byTooltip(packMenu));
      await settle(tester);
      expect(actions.calls, ['restore']);
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('重命名'), findsNothing);

      answer.complete(null);
      await settle(tester);
      expect(find.byType(LinearProgressIndicator), findsNothing);
    });

    testWidgets('files shared by another app go to the chosen pack', (
      tester,
    ) async {
      await pumpHome(tester, packs);

      shares.add([incoming('a.png'), incoming('b.gif')]);
      await settle(tester);
      expect(find.text('添加到哪个表情包组？'), findsOneWidget);
      expect(find.widgetWithText(ListTile, '1 个表情'), findsOneWidget);
      await tester.tap(find.widgetWithText(ListTile, 'dogs'));
      await settle(tester);

      expect(actions.calls, ['add [a.png, b.gif] to id-dogs']);
      expect(find.text('已添加 2 个，重复 1 个，不支持 0 个'), findsOneWidget);
      // The pack that received them is the one on screen.
      expect(find.byType(MemeTile), findsNWidgets(2));
    });

    testWidgets('shared files can go to a pack made for them', (tester) async {
      await pumpHome(tester, packs);

      shares.add([incoming('a.png')]);
      await settle(tester);
      await tester.tap(find.widgetWithText(ListTile, '新增表情包组'));
      await settle(tester);
      await tester.enterText(find.byType(TextField).first, 'new');
      await tester.tap(find.text('添加'));
      await settle(tester);

      expect(actions.calls, ['create new by ', 'add [a.png] to id-new']);
      expect(find.byType(BottomSheet), findsNothing);
    });

    testWidgets('shared files are let go when no pack is chosen', (
      tester,
    ) async {
      await pumpHome(tester, packs);

      shares.add([incoming('a.png')]);
      await settle(tester);
      await tester.tapAt(const Offset(5, 5));
      await settle(tester);

      expect(actions.calls, isEmpty);
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('a pack file from another app is brought in as it is', (
      tester,
    ) async {
      await pumpHome(tester, packs);

      shares.add([incoming('friend.mmpack'), incoming('FAMILY.MMPACK')]);
      await settle(tester);

      // Nobody is asked where it goes: it brings its own packs.
      expect(actions.calls, ['import [friend.mmpack, FAMILY.MMPACK]']);
      expect(find.text(restored), findsOneWidget);
    });

    testWidgets('pack files and pictures handed over together both land', (
      tester,
    ) async {
      await pumpHome(tester, packs);

      shares.add([incoming('friend.mmpack'), incoming('a.png')]);
      await settle(tester);
      await tester.tap(find.widgetWithText(ListTile, 'cats'));
      await settle(tester);

      expect(actions.calls, [
        'import [friend.mmpack]',
        'add [a.png] to id-cats',
      ]);
      expect(find.text('$restored\n已添加 2 个，重复 1 个，不支持 0 个'), findsOneWidget);
    });

    testWidgets('tells when what another app handed over is no pack file', (
      tester,
    ) async {
      await pumpHome(tester, packs);
      actions.onRestore = () async => throw const FormatException('nope');

      shares.add([incoming('photos.mmpack')]);
      await settle(tester);

      expect(find.text('这不是表情包文件'), findsOneWidget);
    });

    testWidgets('a new pack comes on screen, the others stay put', (
      tester,
    ) async {
      await pumpHome(tester, packs);
      await showDogs(tester);
      expect(find.byType(MemeTile), findsNWidgets(2));

      // Another pack turns up ahead of the one on screen.
      final container = ProviderScope.containerOf(
        tester.element(find.byType(HomePage)),
      );
      container.read(_packs.notifier).state = [imagePack('ants', 3), ...packs];
      await settle(tester);
      expect(find.byType(MemeTile), findsNWidgets(2));

      await tester.tap(find.byTooltip('新增表情包组'));
      await settle(tester);
      await tester.enterText(find.byType(TextField).first, 'new');
      await tester.tap(find.text('添加'));
      await settle(tester);

      expect(find.byType(MemeTile), findsNothing);
      expect(find.widgetWithText(Tab, 'new'), findsOneWidget);
    });
  });
}
