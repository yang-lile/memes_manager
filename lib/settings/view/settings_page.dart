import 'dart:math' as math;

import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:memes_manager/home/widgets/meme_details.dart';
import 'package:memes_manager/l10n/l10n.dart';
import 'package:memes_manager/settings/controller/app_cache.dart';
import 'package:memes_manager/settings/controller/settings.dart';
import 'package:memes_manager/settings/model/app_settings.dart';

/// Opens the settings.
Future<void> showSettings(BuildContext context) => Navigator.of(context)
    .push(MaterialPageRoute<void>(builder: (context) => const SettingsPage()));

class SettingsPage extends ConsumerWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final settings = ref.watch(settingsProvider);
    final controller = ref.read(settingsProvider.notifier);

    final cacheSize = ref.watch(cacheSizeProvider);

    Future<void> clearCache() async {
      final messenger = ScaffoldMessenger.of(context);
      // Pictures decoded for the screen are kept in memory as well.
      PaintingBinding.instance.imageCache
        ..clear()
        ..clearLiveImages();
      final freed = await ref.read(appCacheProvider).clear();
      ref.invalidate(cacheSizeProvider);
      messenger.showSnackBar(
        SnackBar(content: Text(l10n.cacheCleared(formatByteSize(freed)))),
      );
    }

    Future<void> editAuthor() async {
      final author = await showDialog<String>(
        context: context,
        builder: (context) => _AuthorDialog(author: settings.author),
      );
      if (author != null) await controller.setAuthor(author);
    }

    return Scaffold(
      appBar: AppBar(title: Text(l10n.settings)),
      body: ListView(
        padding: EdgeInsets.only(
          bottom: 24 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          _SectionTitle(l10n.settingsPacks),
          ListTile(
            leading: const Icon(Icons.person_outline),
            title: Text(l10n.defaultAuthor),
            subtitle: Text(settings.author ?? l10n.defaultAuthorUnset),
            trailing: const Icon(Icons.edit_outlined),
            onTap: editAuthor,
          ),
          _SectionTitle(l10n.settingsDisplay),
          // A setting like any other, which happens to be chosen from the
          // drawings below it rather than from a dialog.
          ListTile(
            leading: const Icon(Icons.dashboard_outlined),
            title: Text(l10n.memeLayout),
            subtitle: Text(layoutHint(l10n, settings.memeLayout)),
          ),
          _LayoutChooser(
            selected: settings.memeLayout,
            onSelected: controller.setMemeLayout,
          ),
          _SectionTitle(l10n.settingsStorage),
          ListTile(
            leading: const Icon(Icons.cleaning_services_outlined),
            title: Text(l10n.clearCache),
            subtitle: Text(switch (cacheSize) {
              AsyncData(value: 0) => l10n.cacheEmpty,
              AsyncData(:final value) => l10n.cacheSize(formatByteSize(value)),
              _ => l10n.cacheMeasuring,
            }),
            enabled: (cacheSize.value ?? 0) > 0,
            onTap: clearCache,
          ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const new(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 8),
      child: Semantics(
        header: true,
        child: Text(
          title,
          // A heading over the settings in it: a title, which in Material 3
          // is smaller than the settings themselves and set apart by color.
          style: theme.textTheme.titleSmall?.copyWith(
            color: theme.colorScheme.primary,
          ),
        ),
      ),
    );
  }
}

class _AuthorDialog extends HookWidget {
  const new({required this.author});

  final String? author;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final controller = useTextEditingController(text: author);

    void submit() => Navigator.of(context).pop(controller.text);

    return AlertDialog(
      icon: const Icon(Icons.person_outline),
      title: Text(l10n.defaultAuthor),
      content: TextField(
        controller: controller,
        autofocus: true,
        onSubmitted: (_) => submit(),
        decoration: InputDecoration(
          labelText: l10n.addMemesPackageMemesAuthorLabelText,
          helperText: l10n.defaultAuthorHelper,
          helperMaxLines: 2,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.removeMemesPackageNo),
        ),
        FilledButton(onPressed: submit, child: Text(l10n.scriptSave)),
      ],
    );
  }
}

/// The layouts side by side, each drawn in small, so that they can be told
/// apart before one is chosen.
class _LayoutChooser extends StatelessWidget {
  const new({required this.selected, required this.onSelected});

  final MemeLayout selected;
  final ValueChanged<MemeLayout> onSelected;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: GridView.count(
        crossAxisCount: 2,
        shrinkWrap: true,
        // Not the room for the system bars: the page around it sees to that.
        padding: EdgeInsets.zero,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
        childAspectRatio: 1.1,
        children: [
          for (final layout in MemeLayout.values)
            _LayoutOption(
              layout: layout,
              label: layoutName(l10n, layout),
              selected: layout == selected,
              onTap: () => onSelected(layout),
            ),
        ],
      ),
    );
  }
}

String layoutName(AppLocalizations l10n, MemeLayout layout) => switch (layout) {
  MemeLayout.cards => l10n.layoutCards,
  MemeLayout.stickers => l10n.layoutStickers,
  MemeLayout.photos => l10n.layoutPhotos,
  MemeLayout.masonry => l10n.layoutMasonry,
};

String layoutHint(AppLocalizations l10n, MemeLayout layout) => switch (layout) {
  MemeLayout.cards => l10n.layoutCardsHint,
  MemeLayout.stickers => l10n.layoutStickersHint,
  MemeLayout.photos => l10n.layoutPhotosHint,
  MemeLayout.masonry => l10n.layoutMasonryHint,
};

class _LayoutOption extends StatelessWidget {
  const new({
    required this.layout,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final MemeLayout layout;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Semantics(
      selected: selected,
      inMutuallyExclusiveGroup: true,
      button: true,
      label: label,
      excludeSemantics: true,
      child: Material(
        color: selected
            ? colorScheme.secondaryContainer
            : colorScheme.surfaceContainerHigh,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(selected ? 28 : 16),
          side: selected
              ? BorderSide(color: colorScheme.primary, width: 2)
              : BorderSide.none,
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: CustomPaint(
                    painter: LayoutSketch(layout, colorScheme),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        label,
                        // The label of a control, as on a chip or a button.
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: selected
                              ? colorScheme.onSecondaryContainer
                              : colorScheme.onSurface,
                        ),
                      ),
                    ),
                    if (selected)
                      Icon(
                        Icons.check_circle,
                        size: 20,
                        color: colorScheme.primary,
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A small drawing of [layout]: blocks of color where memes would be.
class LayoutSketch extends CustomPainter {
  const new(this.layout, this.colorScheme);

  final MemeLayout layout;
  final ColorScheme colorScheme;

  @override
  void paint(Canvas canvas, Size size) {
    final colors = [
      colorScheme.primary,
      colorScheme.tertiary,
      colorScheme.secondary,
      colorScheme.primaryFixedDim,
      colorScheme.tertiaryFixedDim,
      colorScheme.inversePrimary,
    ];
    final card = Paint()..color = colorScheme.surfaceContainerHighest;
    Paint fill(int i) => Paint()..color = colors[i % colors.length];

    switch (layout) {
      case MemeLayout.cards:
        _cells(size, columns: 3, rows: 2, gap: 6, (i, cell) {
          canvas
            ..drawRRect(
              RRect.fromRectAndRadius(cell, const Radius.circular(6)),
              card,
            )
            ..drawCircle(cell.center, cell.shortestSide * 0.3, fill(i));
        });
      case MemeLayout.stickers:
        _cells(size, columns: 4, rows: 2, gap: 4, (i, cell) {
          canvas.drawCircle(cell.center, cell.shortestSide * 0.42, fill(i));
        });
      case MemeLayout.photos:
        _cells(size, columns: 3, rows: 2, gap: 1.5, (i, cell) {
          canvas.drawRect(cell, fill(i));
        });
      case MemeLayout.masonry:
        const gap = 4.0;
        const heights = [
          [0.55, 0.45],
          [0.3, 0.7],
          [0.65, 0.35],
        ];
        final width = (size.width - gap * 2) / 3;
        for (var column = 0; column < 3; column++) {
          var top = 0.0;
          for (final (row, share) in heights[column].indexed) {
            final height = (size.height - gap) * share;
            final cell = Rect.fromLTWH(
              column * (width + gap),
              top,
              width,
              height,
            );
            canvas.drawRRect(
              RRect.fromRectAndRadius(cell, const Radius.circular(4)),
              fill(column * 2 + row),
            );
            top += height + gap;
          }
        }
    }
  }

  /// Splits [size] into a grid of square cells, centered, and hands each to
  /// [paint] with its index.
  static void _cells(
    Size size,
    void Function(int index, Rect cell) paint, {
    required int columns,
    required int rows,
    required double gap,
  }) {
    final side = math.min(
      (size.width - gap * (columns - 1)) / columns,
      (size.height - gap * (rows - 1)) / rows,
    );
    final left = (size.width - side * columns - gap * (columns - 1)) / 2;
    final top = (size.height - side * rows - gap * (rows - 1)) / 2;
    for (var row = 0; row < rows; row++) {
      for (var column = 0; column < columns; column++) {
        paint(
          row * columns + column,
          Rect.fromLTWH(
            left + column * (side + gap),
            top + row * (side + gap),
            side,
            side,
          ),
        );
      }
    }
  }

  @override
  bool shouldRepaint(LayoutSketch oldDelegate) =>
      oldDelegate.layout != layout || oldDelegate.colorScheme != colorScheme;
}
