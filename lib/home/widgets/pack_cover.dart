import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:memes_manager/memes_package/model/meme_content.dart';
import 'package:memes_manager/memes_package/model/meme_pack.dart';
import 'package:memes_manager/work_directory/service/work_directory_service.dart';

/// The picture a pack goes by: its cover meme, or else its first picture.
class PackCover extends ConsumerWidget {
  const new({required this.pack, this.size = 56, super.key});

  final MemePack pack;
  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colorScheme = Theme.of(context).colorScheme;
    final pictures = [
      for (final meme in pack.memes)
        if (meme.content case ImageContent(:final asset)) (meme.id, asset),
    ];
    final cover =
        pictures
            .where((picture) => picture.$1 == pack.coverMemeId)
            .firstOrNull ??
        pictures.firstOrNull;

    return Material(
      color: colorScheme.secondaryContainer,
      shape: MaterialShapeBorder(shape: MaterialShapes.cookie6Sided),
      clipBehavior: Clip.antiAlias,
      child: SizedBox.square(
        dimension: size,
        child: cover == null
            ? Icon(
                Icons.emoji_emotions_outlined,
                size: size / 2,
                color: colorScheme.onSecondaryContainer,
              )
            : Image.file(
                ref
                    .watch(workDirectoryServiceProvider)
                    .getPackFile(pack.id, cover.$2.relativePath),
                fit: BoxFit.cover,
              ),
      ),
    );
  }
}
