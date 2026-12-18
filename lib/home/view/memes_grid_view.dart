import 'dart:io';
import 'dart:math' as math;

import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:memes_manager/home/controller/pack_actions.dart';
import 'package:memes_manager/home/widgets/confirm_delete_dialog.dart';
import 'package:memes_manager/home/widgets/decode_size.dart';
import 'package:memes_manager/home/widgets/empty_state.dart';
import 'package:memes_manager/home/widgets/meme_details.dart';
import 'package:memes_manager/home/widgets/meme_sheet.dart';
import 'package:memes_manager/l10n/l10n.dart';
import 'package:memes_manager/memes_package/model/media_asset.dart';
import 'package:memes_manager/memes_package/model/meme.dart';
import 'package:memes_manager/memes_package/model/meme_content.dart';
import 'package:memes_manager/memes_package/model/meme_pack.dart';
import 'package:memes_manager/settings/controller/settings.dart';
import 'package:memes_manager/settings/model/app_settings.dart';
import 'package:memes_manager/work_directory/service/work_directory_service.dart';

/// The memes of a pack, under whatever introduces the pack, laid out as the
/// settings say.
class MemesGridView extends ConsumerWidget {
  const new({required this.pack, this.header, super.key});

  final MemePack pack;

  /// Shown above the memes, and scrolls away with them.
  final Widget? header;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final layout = ref.watch(
      settingsProvider.select((settings) => settings.memeLayout),
    );
    // Room for the button that floats over the last row.
    final bottom = 96 + MediaQuery.paddingOf(context).bottom;

    Widget tile(int index) =>
        MemeTile(packId: pack.id, meme: pack.memes[index], layout: layout);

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
          switch (layout) {
            MemeLayout.cards => SliverPadding(
              padding: EdgeInsets.fromLTRB(16, 4, 16, bottom),
              sliver: SliverGrid.builder(
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 128,
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 8,
                ),
                itemCount: pack.memes.length,
                itemBuilder: (context, index) => tile(index),
              ),
            ),
            MemeLayout.stickers => SliverPadding(
              padding: EdgeInsets.fromLTRB(12, 4, 12, bottom),
              sliver: SliverGrid.builder(
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 100,
                  mainAxisSpacing: 4,
                  crossAxisSpacing: 4,
                ),
                itemCount: pack.memes.length,
                itemBuilder: (context, index) => tile(index),
              ),
            ),
            MemeLayout.photos => SliverPadding(
              padding: EdgeInsets.only(top: 4, bottom: bottom),
              sliver: SliverGrid.builder(
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 128,
                  mainAxisSpacing: 2,
                  crossAxisSpacing: 2,
                ),
                itemCount: pack.memes.length,
                itemBuilder: (context, index) => tile(index),
              ),
            ),
            MemeLayout.masonry => SliverPadding(
              padding: EdgeInsets.fromLTRB(12, 4, 12, bottom),
              sliver: _MasonrySliver(
                memes: pack.memes,
                maxColumnWidth: 140,
                spacing: 6,
                builder: tile,
              ),
            ),
          },
      ],
    );
  }
}

/// Memes in columns, each keeping its own shape. Every meme goes to the
/// column that is shortest so far, so the columns end close together.
class _MasonrySliver extends StatelessWidget {
  const new({
    required this.memes,
    required this.maxColumnWidth,
    required this.spacing,
    required this.builder,
  });

  final List<Meme> memes;
  final double maxColumnWidth;
  final double spacing;
  final Widget Function(int index) builder;

  @override
  Widget build(BuildContext context) => SliverLayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.crossAxisExtent;
      final count = math.max(
        1,
        ((width + spacing) / (maxColumnWidth + spacing)).ceil(),
      );
      final columns = [for (var i = 0; i < count; i++) <int>[]];
      final heights = List<double>.filled(count, 0);
      for (final (index, meme) in memes.indexed) {
        var shortest = 0;
        for (var column = 1; column < count; column++) {
          if (heights[column] < heights[shortest]) shortest = column;
        }
        columns[shortest].add(index);
        heights[shortest] += 1 / memeAspectRatio(meme);
      }

      return SliverCrossAxisGroup(
        slivers: [
          for (final (column, indices) in columns.indexed) ...[
            if (column > 0)
              SliverConstrainedCrossAxis(
                maxExtent: spacing,
                sliver: const SliverToBoxAdapter(),
              ),
            SliverList.separated(
              itemCount: indices.length,
              separatorBuilder: (context, _) => SizedBox(height: spacing),
              itemBuilder: (context, row) => AspectRatio(
                aspectRatio: memeAspectRatio(memes[indices[row]]),
                child: builder(indices[row]),
              ),
            ),
          ],
        ],
      );
    },
  );
}

/// The shape of [meme], width over height, kept within reason so that a
/// very long or very wide meme does not take over a column.
double memeAspectRatio(Meme meme) {
  final asset = meme.content.asset;
  final width = asset?.width;
  final height = asset?.height;
  if (width == null || height == null || width <= 0 || height <= 0) return 1;
  return (width / height).clamp(0.5, 2);
}

/// One meme of a pack. A tap shares it, and a long press shows it larger,
/// with what else can be done with it.
class MemeTile extends ConsumerWidget {
  const new({
    required this.packId,
    required this.meme,
    this.layout = MemeLayout.cards,
    super.key,
  });

  final String packId;
  final Meme meme;

  /// How the tile looks: each layout frames memes its own way.
  final MemeLayout layout;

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

    // The corners of a picture follow those of its tile, less the room
    // between them, so that square pictures do not stand out on round tiles.
    final (color, radius, padding, fit, pictureRadius) = switch (layout) {
      MemeLayout.cards => (
        colorScheme.surfaceContainerHigh,
        16.0,
        8.0,
        BoxFit.contain,
        8.0,
      ),
      MemeLayout.stickers => (
        Colors.transparent,
        20.0,
        6.0,
        BoxFit.contain,
        12.0,
      ),
      MemeLayout.photos => (
        colorScheme.surfaceContainerHigh,
        0.0,
        0.0,
        BoxFit.cover,
        0.0,
      ),
      MemeLayout.masonry => (
        colorScheme.surfaceContainerHigh,
        12.0,
        0.0,
        BoxFit.cover,
        0.0,
      ),
    };
    // Text and placeholders need room that a picture does not.
    final room = meme.content is ImageContent
        ? padding
        : math.max<double>(padding, 8);

    return Semantics(
      label: memeName(meme),
      button: true,
      child: Material(
        color: color,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: share,
          onLongPress: showDetails,
          child: Padding(
            padding: EdgeInsets.all(room),
            child: MemeContentView(
              packId: packId,
              meme: meme,
              fit: fit,
              radius: pictureRadius,
            ),
          ),
        ),
      ),
    );
  }
}

/// Renders a meme according to what it is made of.
class MemeContentView extends ConsumerWidget {
  const new({
    required this.packId,
    required this.meme,
    this.fit = BoxFit.contain,
    this.radius = 0,
    super.key,
  });

  final String packId;
  final Meme meme;

  /// How a picture fills its room.
  final BoxFit fit;

  /// How round the corners of a picture are.
  final double radius;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final workDirectory = ref.watch(workDirectoryServiceProvider);
    final colorScheme = Theme.of(context).colorScheme;

    return switch (meme.content) {
      ImageContent(:final asset) => _picture(
        workDirectory.getPackFile(packId, asset.relativePath),
        asset,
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

  /// The picture in [file], with round corners where the picture is, not
  /// where its room is: a wide picture in a square room is rounded at its
  /// own edges. It is decoded at the size it is shown at.
  Widget _picture(File file, MediaAsset asset) => LayoutBuilder(
    builder: (context, constraints) {
      final devicePixelRatio = MediaQuery.devicePixelRatioOf(context);
      // Small pictures are scaled up, so that all memes come at one size.
      Widget image(BoxFit fit) {
        final (cacheWidth, cacheHeight) = decodeSize(
          box: constraints.biggest,
          devicePixelRatio: devicePixelRatio,
          fit: fit,
          width: asset.width,
          height: asset.height,
        );
        return Image.file(
          file,
          fit: fit,
          width: double.infinity,
          height: double.infinity,
          cacheWidth: cacheWidth,
          cacheHeight: cacheHeight,
        );
      }

      if (radius == 0) return image(fit);

      final corners = BorderRadius.circular(radius);
      final (width, height) = (asset.width, asset.height);
      if (fit != BoxFit.contain ||
          width == null ||
          height == null ||
          width <= 0 ||
          height <= 0) {
        return ClipRRect(borderRadius: corners, child: image(fit));
      }
      // Shown whole and rounded at its own edges: as the picture covers
      // the room of its own shape, it is decoded as if it were contained.
      final (cacheWidth, cacheHeight) = decodeSize(
        box: constraints.biggest,
        devicePixelRatio: devicePixelRatio,
        fit: BoxFit.contain,
        width: width,
        height: height,
      );
      return Center(
        child: AspectRatio(
          aspectRatio: width / height,
          child: ClipRRect(
            borderRadius: corners,
            child: Image.file(
              file,
              fit: BoxFit.cover,
              width: double.infinity,
              height: double.infinity,
              cacheWidth: cacheWidth,
              cacheHeight: cacheHeight,
            ),
          ),
        ),
      );
    },
  );
}
