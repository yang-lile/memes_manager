import 'dart:async';
import 'dart:math';

import 'package:flutter_hooks/flutter_hooks.dart' hide useTabController;
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_hooks/material_hooks.dart';
import 'package:material_ui/material_ui.dart';
import 'package:memes_manager/home/controller/pack_actions.dart';
import 'package:memes_manager/home/riverpod/memes_packages_riverpod.dart';
import 'package:memes_manager/home/view/create_pack_dialog.dart';
import 'package:memes_manager/home/view/memes_grid_view.dart';
import 'package:memes_manager/intake/service/share_intake_service.dart';
import 'package:memes_manager/l10n/l10n.dart';
import 'package:memes_manager/memes_package/model/import_summary.dart';
import 'package:memes_manager/memes_package/model/incoming_file.dart';
import 'package:memes_manager/memes_package/model/meme_pack.dart';

class HomePage extends ConsumerWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncValue = ref.watch(getMemesPackagesRiverpodProvider);

    return switch (asyncValue) {
      // Packs stay on screen while they are loaded again after a change.
      AsyncValue(:final value?) => HomeView(memesPackages: value),
      AsyncError(:final error) => Scaffold(body: Text(error.toString())),
      _ => const Scaffold(
        body: Center(child: CircularProgressIndicator.adaptive()),
      ),
    };
  }
}

enum _MenuAction {
  createPack,
  addFromFiles,
  renamePack,
  deletePack,
  exportPack,
  exportAll,
  restore,
}

class HomeView extends HookConsumerWidget {
  const new({required this.memesPackages, super.key});
  final List<MemePack> memesPackages;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final actions = ref.watch(packActionsProvider);
    final busy = useState(false);

    // The pack on screen is remembered by id, since adding a pack moves the
    // others around.
    final selectedPackId = useState<String?>(null);
    final selectedIndex = max(
      0,
      memesPackages.indexWhere((pack) => pack.id == selectedPackId.value),
    );
    final tabController = useTabController(
      initialLength: memesPackages.length,
      initialIndex: selectedIndex,
      keys: [for (final pack in memesPackages) pack.id],
    );
    useEffect(() {
      void remember() =>
          selectedPackId.value = memesPackages[tabController.index].id;

      tabController.addListener(remember);
      return () => tabController.removeListener(remember);
    }, [tabController]);
    final currentPack = memesPackages.isEmpty
        ? null
        : memesPackages[tabController.index];

    /// Brings [pack] on screen. A pack that was just made is not among the
    /// tabs yet, and comes up once the list is loaded again.
    void select(MemePack pack) {
      selectedPackId.value = pack.id;
      final index = memesPackages.indexWhere((other) => other.id == pack.id);
      if (index >= 0) tabController.animateTo(index);
    }

    /// Runs [action] and tells the user how it went, with the message it
    /// returns. It returns none when the user backed out.
    Future<void> run(Future<String?> Function() action) async {
      final messenger = ScaffoldMessenger.of(context);
      busy.value = true;
      String? message;
      try {
        message = await action();
      } on FormatException {
        message = l10n.restoreInvalid;
      } on Object catch (error) {
        message = l10n.actionFailed(error.toString());
      } finally {
        if (context.mounted) busy.value = false;
      }
      if (message != null) {
        messenger.showSnackBar(SnackBar(content: Text(message)));
      }
    }

    String describe(ImportSummary summary) => l10n.importSummary(
      summary.added,
      summary.duplicates,
      summary.unsupported,
    );

    Future<MemePack?> createPack() async {
      final input = await showCreatePackDialog(context);
      if (input == null) return null;
      final pack = await actions.createPack(
        name: input.name,
        author: input.author,
      );
      select(pack);
      return pack;
    }

    Future<String?> pickAndAdd({required bool fromGallery}) async {
      final summary = await actions.pickAndAddMemes(
        currentPack!.id,
        fromGallery: fromGallery,
      );
      return summary == null ? null : describe(summary);
    }

    Future<String?> renamePack(MemePack pack) async {
      final input = await showCreatePackDialog(context, rename: pack);
      if (input == null) return null;
      await actions.renamePack(pack.id, name: input.name, author: input.author);
      return null;
    }

    Future<String?> deletePack(MemePack pack) async {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(l10n.removeMemesPackageTitle(pack.name)),
          content: Text(l10n.removeMemesPackageContent(pack.memes.length)),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(l10n.removeMemesPackageNo),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(l10n.removeMemesPackageYes),
            ),
          ],
        ),
      );
      if (confirmed != true) return null;
      await actions.deletePack(pack.id);
      return l10n.packDeleted(pack.name);
    }

    Future<String?> export(List<MemePack> packs) async =>
        await actions.exportPacks(packs) ? l10n.exportDone : null;

    Future<String?> restore() async {
      final summary = await actions.restoreBackup();
      if (summary == null) return null;
      return l10n.restoreSummary(
        summary.packs,
        summary.added,
        summary.alreadyPresent,
        summary.failed,
      );
    }

    /// Files shared by another app go to a pack the user chooses.
    Future<String?> receive(List<IncomingFile> files) async {
      final pack = memesPackages.isEmpty
          ? await createPack()
          : await showDialog<MemePack>(
              context: context,
              builder: (context) => SimpleDialog(
                title: Text(l10n.choosePackTitle),
                children: [
                  for (final pack in memesPackages)
                    SimpleDialogOption(
                      onPressed: () => Navigator.of(context).pop(pack),
                      child: Text(pack.name),
                    ),
                ],
              ),
            );
      if (pack == null) return null;
      select(pack);
      return describe(await actions.addMemes(pack.id, files));
    }

    ref.listen(sharedFilesProvider, (_, next) {
      if (next case AsyncData(:final value)) {
        unawaited(run(() => receive(value)));
      }
    });

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.appTitle),
        actions: [
          PopupMenuButton<_MenuAction>(
            enabled: !busy.value,
            onSelected: (action) => run(switch (action) {
              _MenuAction.createPack => () async {
                await createPack();
                return null;
              },
              _MenuAction.addFromFiles => () => pickAndAdd(fromGallery: false),
              _MenuAction.renamePack => () => renamePack(currentPack!),
              _MenuAction.deletePack => () => deletePack(currentPack!),
              _MenuAction.exportPack => () => export([currentPack!]),
              _MenuAction.exportAll => () => export(memesPackages),
              _MenuAction.restore => restore,
            }),
            itemBuilder: (context) => [
              PopupMenuItem(
                value: _MenuAction.createPack,
                child: Text(l10n.addMemesPackageTitle),
              ),
              if (memesPackages.isNotEmpty) ...[
                PopupMenuItem(
                  value: _MenuAction.addFromFiles,
                  child: Text(l10n.menuAddFromFiles),
                ),
                PopupMenuItem(
                  value: _MenuAction.renamePack,
                  child: Text(l10n.menuRenamePack),
                ),
                PopupMenuItem(
                  value: _MenuAction.deletePack,
                  child: Text(l10n.menuDeletePack),
                ),
                PopupMenuItem(
                  value: _MenuAction.exportPack,
                  child: Text(l10n.menuExportPack),
                ),
                PopupMenuItem(
                  value: _MenuAction.exportAll,
                  child: Text(l10n.menuExportAll),
                ),
              ],
              PopupMenuItem(
                value: _MenuAction.restore,
                child: Text(l10n.menuRestore),
              ),
            ],
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size(double.infinity, kTextTabBarHeight),
          child: TabBar(
            controller: tabController,
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [...memesPackages.map((e) => Tab(text: e.name))],
          ),
        ),
      ),
      body: Column(
        children: [
          if (busy.value) const LinearProgressIndicator(),
          Expanded(
            child: memesPackages.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        l10n.emptyPacksHint,
                        textAlign: TextAlign.center,
                      ),
                    ),
                  )
                : TabBarView(
                    controller: tabController,
                    children: [
                      for (final element in memesPackages)
                        MemesGridView(pack: element),
                    ],
                  ),
          ),
        ],
      ),
      floatingActionButton: memesPackages.isEmpty
          ? null
          : FloatingActionButton.extended(
              onPressed: busy.value
                  ? null
                  : () => run(() => pickAndAdd(fromGallery: true)),
              icon: const Icon(Icons.add_photo_alternate_outlined),
              label: Text(l10n.fabAddMemes),
            ),
    );
  }
}
