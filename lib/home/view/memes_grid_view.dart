import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:memes_manager/home/controller/pack_actions.dart';
import 'package:memes_manager/home/widgets/confirm_delete_dialog.dart';
import 'package:memes_manager/home/widgets/empty_state.dart';
import 'package:memes_manager/home/widgets/meme_details.dart';
import 'package:memes_manager/home/widgets/meme_sheet.dart';
import 'package:memes_manager/l10n/l10n.dart';
import 'package:memes_manager/memes_package/model/meme.dart';
import 'package:memes_manager/memes_package/model/meme_content.dart';
import 'package:memes_manager/memes_package/model/meme_pack.dart';
import 'package:memes_manager/work_directory/service/work_directory_service.dart';

/// The memes of a pack, under whatever introduces the pack.
class MemesGridView extends StatelessWidget {
  const new({required this.pack, this.header, super.key});

  final MemePack pack;

  /// Shown above the memes, and scrolls away with them.
  final Widget? header;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    // Room for the button that floats over the last row.
    final bottom = 96 + MediaQuery.paddingOf(context).bottom;

    return CustomScrollView(
      slivers: [
        if (header case final header?) SliverToBoxAdapter(child: header),
        if (pack.memes.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Padding(
              padding: EdgeInsets.only(bottom: bottom),
              child: EmptyState(
                icon: Icons.add_photo_alternate_outlined,
                title: l10n.emptyPackTitle,
                message: l10n.emptyPackHint,
              ),
            ),
          )
        else
          SliverPadding(
            padding: EdgeInsets.fromLTRB(16, 4, 16, bottom),
            sliver: SliverGrid.builder(
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 128,
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
              ),
              itemCount: pack.memes.length,
              itemBuilder: (context, index) =>
                  MemeTile(packId: pack.id, meme: pack.memes[index]),
            ),
          ),
      ],
    );
  }
}

/// One meme of a pack. A tap shares it, and a long press shows it larger,
/// with what else can be done with it.
class MemeTile extends ConsumerWidget {
  const new({required this.packId, required this.meme, super.key});

  final String packId;
  final Meme meme;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final colorScheme = Theme.of(context).colorScheme;

    /// Runs [action], then says it is [done], or how it failed.
    Future<void> attempt(Future<void> Function() action, {String? done}) async {
      final messenger = ScaffoldMessenger.of(context);
      String? message;
      try {
        await action();
        message = done;
      } on Object catch (error) {
        message = l10n.actionFailed(error.toString());
      }
      if (message != null) {
        messenger.showSnackBar(SnackBar(content: Text(message)));
      }
    }

    Future<void> share() {
      final actions = ref.read(packActionsProvider);
      return attempt(() => actions.shareMeme(packId, meme));
    }

    Future<void> showDetails() async {
      final actions = ref.read(packActionsProvider);
      final choice = await showMemeSheet(context, packId: packId, meme: meme);
      if (choice == MemeAction.share) await share();
      if (choice != MemeAction.delete || !context.mounted) return;

      final confirmed = await showConfirmDeleteDialog(
        context,
        title: l10n.deleteMemeTitle,
        content: l10n.deleteMemeContent,
      );
      if (!confirmed || !context.mounted) return;
      await attempt(
        () => actions.deleteMeme(packId, meme.id),
        done: l10n.memeDeleted,
      );
    }

    return Semantics(
      label: memeName(meme),
      button: true,
      child: Material(
        color: colorScheme.surfaceContainerHigh,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: share,
          onLongPress: showDetails,
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: MemeContentView(packId: packId, meme: meme),
          ),
        ),
      ),
    );
  }
}

/// Renders a meme according to what it is made of.
class MemeContentView extends ConsumerWidget {
  const new({required this.packId, required this.meme, super.key});

  final String packId;
  final Meme meme;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final workDirectory = ref.watch(workDirectoryServiceProvider);
    final colorScheme = Theme.of(context).colorScheme;

    return switch (meme.content) {
      // Small pictures are scaled up, so that all memes come at one size.
      ImageContent(:final asset) => Image.file(
        workDirectory.getPackFile(packId, asset.relativePath),
        fit: BoxFit.contain,
      ),
      TextContent(:final text) => FittedBox(child: Text(text)),
      // Playback is not implemented yet, so these show what they are
      // instead of a broken image.
      VideoContent() => Center(
        child: Icon(Icons.movie_outlined, color: colorScheme.onSurfaceVariant),
      ),
      VectorContent() => Center(
        child: Icon(
          Icons.animation_outlined,
          color: colorScheme.onSurfaceVariant,
        ),
      ),
    };
  }
}
