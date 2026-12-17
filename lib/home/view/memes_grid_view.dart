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

/// Renders one meme according to what it is made of. A tap shares it.
class MemeTile extends ConsumerWidget {
  const new({required this.packId, required this.meme, super.key});

  final String packId;
  final Meme meme;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final workDirectory = ref.watch(workDirectoryServiceProvider);
    final l10n = context.l10n;

    Future<void> share() async {
      final messenger = ScaffoldMessenger.of(context);
      try {
        await ref.read(packActionsProvider).shareMeme(packId, meme);
      } on Object catch (error) {
        messenger.showSnackBar(
          SnackBar(content: Text(l10n.actionFailed(error.toString()))),
        );
      }
    }

    return InkWell(
      onTap: share,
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
