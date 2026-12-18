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
import 'package:memes_manager/home/view/pack_script_page.dart';
import 'package:memes_manager/home/view/sort_memes_page.dart';
import 'package:memes_manager/home/widgets/action_menu.dart';
import 'package:memes_manager/home/widgets/choose_pack_sheet.dart';
import 'package:memes_manager/home/widgets/confirm_delete_dialog.dart';
import 'package:memes_manager/home/widgets/empty_state.dart';
import 'package:memes_manager/home/widgets/pack_header.dart';
import 'package:memes_manager/home/widgets/script_error.dart';
import 'package:memes_manager/intake/service/share_intake_service.dart';
import 'package:memes_manager/l10n/l10n.dart';
import 'package:memes_manager/memes_package/backup/pack_backup_service.dart';
import 'package:memes_manager/memes_package/backup/pack_file.dart';
import 'package:memes_manager/memes_package/model/import_summary.dart';
import 'package:memes_manager/memes_package/model/incoming_file.dart';
import 'package:memes_manager/memes_package/model/meme_pack.dart';
import 'package:memes_manager/memes_package/script/pack_script.dart';
import 'package:memes_manager/settings/controller/settings.dart';
import 'package:memes_manager/settings/view/settings_page.dart';

class HomePage extends ConsumerWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncValue = ref.watch(getMemesPackagesRiverpodProvider);

    return switch (asyncValue) {
      // Packs stay on screen while they are loaded again after a change.
      AsyncValue(:final value?) => HomeView(memesPackages: value),
      AsyncError(:final error) => Scaffold(
        body: EmptyState(
          icon: Icons.error_outline,
          title: context.l10n.getMemesError,
          message: error.toString(),
        ),
      ),
      _ => Scaffold(
        body: Center(
          child: LoadingIndicator(semanticsLabel: context.l10n.loading),
        ),
      ),
    };
  }
}

class HomeView extends HookConsumerWidget {
  const new({required this.memesPackages, super.key});
  final List<MemePack> memesPackages;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final colorScheme = Theme.of(context).colorScheme;
    final actions = ref.watch(packActionsProvider);
    final busy = useState(false);

    // The pack on screen is remembered by id, since adding a pack moves the
    // others around, and kept in the settings, so that the app opens on it
    // next time and takes its colors.
    final settings = ref.read(settingsProvider.notifier);
    final selectedPackId = ref.watch(
      settingsProvider.select((settings) => settings.lastPackId),
    );
    final selectedIndex = max(
      0,
      memesPackages.indexWhere((pack) => pack.id == selectedPackId),
    );
    final tabController = useTabController(
      initialLength: memesPackages.length,
      initialIndex: selectedIndex,
      keys: [for (final pack in memesPackages) pack.id],
    );
    useEffect(() {
      void remember() {
        if (memesPackages.isEmpty) return;
        unawaited(settings.setLastPack(memesPackages[tabController.index].id));
      }

      // A pack that is gone leaves another on screen, which is now the one
      // to remember, once the page is built.
      WidgetsBinding.instance.addPostFrameCallback((_) => remember());
      tabController.addListener(remember);
      return () => tabController.removeListener(remember);
    }, [tabController]);
    final currentPack = memesPackages.isEmpty
        ? null
        : memesPackages[tabController.index];

    /// Brings [pack] on screen. A pack that was just made is not among the
    /// tabs yet, and comes up once the list is loaded again.
    void select(MemePack pack) {
      unawaited(settings.setLastPack(pack.id));
      final index = memesPackages.indexWhere((other) => other.id == pack.id);
      if (index >= 0) tabController.animateTo(index);
    }

    Future<String?> sortMemes(MemePack pack) async {
      final order = await showSortMemes(context, pack: pack);
      if (order == null) return null;
      await actions.reorderMemes(pack.id, order);
      return l10n.memesSorted;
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
      } on PackScriptException catch (error) {
        message = l10n.scriptFailed(describeScriptError(l10n, error));
      } on Object catch (error) {
        message = l10n.actionFailed(error.toString());
      } finally {
        if (context.mounted) busy.value = false;
      }
      if (message != null) {
        messenger.showSnackBar(SnackBar(content: Text(message)));
      }
    }

    String describe(ImportSummary summary) => [
      l10n.importSummary(
        summary.added,
        summary.duplicates,
        summary.unsupported,
      ),
      if (summary.rejected > 0)
        switch (summary.rejection) {
          null => l10n.importRejected(summary.rejected),
          final reason => l10n.importRejectedBecause(summary.rejected, reason),
        },
    ].join('\n');

    String describeRestore(RestoreSummary summary) => l10n.restoreSummary(
      summary.packs,
      summary.added,
      summary.alreadyPresent,
      summary.failed,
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

    Future<String?> pickAndAdd(
      MemePack pack, {
      required bool fromGallery,
    }) async {
      final summary = await actions.pickAndAddMemes(
        pack.id,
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

    Future<String?> editRules(MemePack pack) async {
      final script = await actions.getPackScript(pack.id);
      if (!context.mounted) return null;
      final edited = await showPackScriptEditor(context, script: script);
      if (edited == null) return null;
      await actions.setPackScript(pack.id, edited);
      return l10n.scriptSaved;
    }

    Future<String?> deletePack(MemePack pack) async {
      final confirmed = await showConfirmDeleteDialog(
        context,
        title: l10n.removeMemesPackageTitle(pack.name),
        content: l10n.removeMemesPackageContent(pack.memes.length),
      );
      if (!confirmed) return null;
      await actions.deletePack(pack.id);
      return l10n.packDeleted(pack.name);
    }

    Future<String?> sharePack(MemePack pack) async {
      await actions.sharePack(pack);
      return null;
    }

    Future<String?> export(List<MemePack> packs) async =>
        await actions.exportPacks(packs) ? l10n.exportDone : null;

    Future<String?> restore() async {
      final summary = await actions.restoreBackup();
      return summary == null ? null : describeRestore(summary);
    }

    /// Asks which pack new memes go to. Without any pack, one is made.
    Future<MemePack?> choosePack() async {
      if (memesPackages.isEmpty) return await createPack();
      return switch (await showChoosePackSheet(context, memesPackages)) {
        ExistingPack(:final pack) => pack,
        BrandNewPack() => await createPack(),
        null => null,
      };
    }

    /// What another app hands over: pack files are brought in as they are,
    /// and pictures go to a pack the user chooses.
    Future<String?> receive(List<IncomingFile> files) async {
      final packFiles = files.where((file) => PackFile.hasName(file.name));
      final memes = files.where((file) => !PackFile.hasName(file.name));
      final messages = <String>[];

      if (packFiles.isNotEmpty) {
        messages.add(describeRestore(await actions.importPackFiles(packFiles)));
      }
      if (memes.isNotEmpty) {
        final pack = await choosePack();
        if (pack != null) {
          select(pack);
          messages.add(describe(await actions.addMemes(pack.id, memes)));
        }
      }
      return messages.isEmpty ? null : messages.join('\n');
    }

    ref.listen(sharedFilesProvider, (_, next) {
      if (next case AsyncData(:final value)) {
        unawaited(run(() => receive(value)));
      }
    });

    final idle = !busy.value;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.appTitle),
        actions: [
          ActionMenuButton(
            tooltip: l10n.libraryMenu,
            icon: Icons.more_vert,
            enabled: idle,
            actions: [
              MenuAction(
                icon: Icons.file_open_outlined,
                label: l10n.menuRestore,
                onSelected: () => run(restore),
              ),
              MenuAction(
                icon: Icons.save_alt,
                label: l10n.menuExportAll,
                onSelected: memesPackages.isEmpty
                    ? null
                    : () => run(() => export(memesPackages)),
              ),
              MenuAction(
                icon: Icons.settings_outlined,
                label: l10n.settings,
                onSelected: () => showSettings(context),
                dividerAbove: true,
              ),
            ],
          ),
          const SizedBox(width: 4),
        ],
        bottom: memesPackages.isEmpty
            ? null
            : PreferredSize(
                preferredSize: const Size.fromHeight(kTextTabBarHeight),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(color: colorScheme.outlineVariant),
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: TabBar(
                          controller: tabController,
                          isScrollable: true,
                          tabAlignment: TabAlignment.start,
                          tabs: [
                            for (final pack in memesPackages)
                              Tab(text: pack.name),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: l10n.addMemesPackageTitle,
                        onPressed: idle
                            ? () => run(() async {
                                await createPack();
                                return null;
                              })
                            : null,
                        icon: const Icon(Icons.add),
                      ),
                      const SizedBox(width: 4),
                    ],
                  ),
                ),
              ),
      ),
      body: Stack(
        children: [
          if (memesPackages.isEmpty)
            EmptyState(
              icon: Icons.emoji_emotions_outlined,
              title: l10n.emptyPacksTitle,
              message: l10n.emptyPacksHint,
              actions: [
                FilledButton.icon(
                  onPressed: idle
                      ? () => run(() async {
                          await createPack();
                          return null;
                        })
                      : null,
                  icon: const Icon(Icons.add),
                  label: Text(l10n.addMemesPackageTitle),
                ),
                OutlinedButton.icon(
                  onPressed: idle ? () => run(restore) : null,
                  icon: const Icon(Icons.file_open_outlined),
                  label: Text(l10n.menuRestore),
                ),
              ],
            )
          else
            TabBarView(
              controller: tabController,
              children: [
                for (final pack in memesPackages)
                  MemesGridView(
                    pack: pack,
                    header: PackHeader(
                      pack: pack,
                      enabled: idle,
                      onShare: () => run(() => sharePack(pack)),
                      onAddFromFiles: () =>
                          run(() => pickAndAdd(pack, fromGallery: false)),
                      onRename: () => run(() => renamePack(pack)),
                      onEditRules: () => run(() => editRules(pack)),
                      onSort: () => run(() => sortMemes(pack)),
                      onSave: () => run(() => export([pack])),
                      onDelete: () => run(() => deletePack(pack)),
                    ),
                  ),
              ],
            ),
          // Over the content, so that nothing jumps when work starts.
          if (busy.value)
            const Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: LinearProgressIndicator(),
            ),
        ],
      ),
      floatingActionButton: currentPack == null
          ? null
          : FloatingActionButton.extended(
              onPressed: idle
                  ? () => run(() => pickAndAdd(currentPack, fromGallery: true))
                  : null,
              icon: const Icon(Icons.add_photo_alternate_outlined),
              label: Text(l10n.fabAddMemes),
            ),
    );
  }
}
