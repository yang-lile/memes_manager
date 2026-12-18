import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:memes_manager/home/widgets/decode_size.dart';
import 'package:memes_manager/memes_package/model/meme_pack.dart';
import 'package:memes_manager/memes_package/model/pack_cover.dart';
import 'package:memes_manager/work_directory/service/work_directory_service.dart';

/// The picture a pack goes by: its cover meme, or else its first picture.
class PackCoverView extends ConsumerWidget {
  const new({required this.pack, this.size = 56, super.key});

  final MemePack pack;
  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colorScheme = Theme.of(context).colorScheme;
    final cover = pack.cover;
    final decoded = cover == null
        ? (null, null)
        : decodeSize(
            box: Size.square(size),
            devicePixelRatio: MediaQuery.devicePixelRatioOf(context),
            fit: BoxFit.cover,
            width: cover.width,
            height: cover.height,
          );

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
                    .getPackFile(pack.id, cover.relativePath),
                fit: BoxFit.cover,
                cacheWidth: decoded.$1,
                cacheHeight: decoded.$2,
              ),
      ),
    );
  }
}
