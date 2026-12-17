import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:memes_manager/home/controller/pack_actions.dart';
import 'package:memes_manager/l10n/l10n.dart';
import 'package:memes_manager/memes_package/model/meme.dart';
import 'package:memes_manager/memes_package/model/meme_content.dart';
import 'package:memes_manager/memes_package/model/meme_pack.dart';
import 'package:memes_manager/work_directory/service/work_directory_service.dart';

class MemesGridView extends StatelessWidget {
  const new({required this.pack, super.key});

  final MemePack pack;

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 100,
      ),
      itemCount: pack.memes.length,
      itemBuilder: (context, index) {
        return Padding(
          padding: const EdgeInsets.all(4),
          child: MemeTile(packId: pack.id, meme: pack.memes[index]),
        );
      },
    );
  }
}

enum _MemeAction { share, delete }

/// Renders one meme according to what it is made of. A tap shares it, and a
/// long press offers what else can be done with it.
class MemeTile extends ConsumerWidget {
  const new({required this.packId, required this.meme, super.key});

  final String packId;
  final Meme meme;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final workDirectory = ref.watch(workDirectoryServiceProvider);
    final l10n = context.l10n;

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

    /// Offers what else can be done with the meme.
    Future<void> showOptions() async {
      final actions = ref.read(packActionsProvider);
      final choice = await showModalBottomSheet<_MemeAction>(
        context: context,
        showDragHandle: true,
        builder: (context) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.share_outlined),
                title: Text(l10n.memeShare),
                onTap: () => Navigator.of(context).pop(_MemeAction.share),
              ),
              ListTile(
                leading: const Icon(Icons.delete_outline),
                title: Text(l10n.deleteMeme),
                onTap: () => Navigator.of(context).pop(_MemeAction.delete),
              ),
            ],
          ),
        ),
      );
      if (choice == _MemeAction.share) await share();
      if (choice != _MemeAction.delete || !context.mounted) return;

      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(l10n.deleteMemeTitle),
          content: Text(l10n.deleteMemeContent),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(l10n.removeMemesPackageNo),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(l10n.deleteMeme),
            ),
          ],
        ),
      );
      if (confirmed != true || !context.mounted) return;
      await attempt(
        () => actions.deleteMeme(packId, meme.id),
        done: l10n.memeDeleted,
      );
    }

    return InkWell(
      onTap: share,
      onLongPress: showOptions,
      borderRadius: BorderRadius.circular(8),
      child: switch (meme.content) {
        ImageContent(:final asset) => Image.file(
          workDirectory.getPackFile(packId, asset.relativePath),
        ),
        TextContent(:final text) => FittedBox(child: Text(text)),
        // Playback is not implemented yet, so these show what they are
        // instead of a broken image.
        VideoContent() => const _Placeholder(Icons.movie_outlined),
        VectorContent() => const _Placeholder(Icons.animation_outlined),
      },
    );
  }
}

class _Placeholder extends StatelessWidget {
  const new(this.icon);

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Center(child: Icon(icon)),
    );
  }
}
