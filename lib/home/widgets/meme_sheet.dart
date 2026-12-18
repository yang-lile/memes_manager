import 'package:material_ui/material_ui.dart';
import 'package:memes_manager/home/view/memes_grid_view.dart';
import 'package:memes_manager/home/widgets/meme_details.dart';
import 'package:memes_manager/l10n/l10n.dart';
import 'package:memes_manager/memes_package/model/meme.dart';

/// What the user chose to do with a meme.
enum MemeAction { share, delete }

/// Shows the meme at a larger size, with what there is to know about it and
/// what can be done with it. Returns `null` when the user backs out.
Future<MemeAction?> showMemeSheet(
  BuildContext context, {
  required String packId,
  required Meme meme,
}) => showModalBottomSheet<MemeAction>(
  context: context,
  isScrollControlled: true,
  builder: (context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final details = memeDetails(l10n, meme);

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Material(
              color: colorScheme.surfaceContainerHighest,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(28),
              ),
              clipBehavior: Clip.antiAlias,
              child: SizedBox(
                height: 220,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: MemeContentView(
                    packId: packId,
                    meme: meme,
                    radius: 12,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              memeName(meme),
              style: theme.textTheme.titleMedium,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            if (details.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                details,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: 24),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () =>
                        Navigator.of(context).pop(MemeAction.share),
                    icon: const Icon(Icons.share_outlined),
                    label: Text(l10n.memeShare),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton.tonalIcon(
                    style: FilledButton.styleFrom(
                      backgroundColor: colorScheme.errorContainer,
                      foregroundColor: colorScheme.onErrorContainer,
                    ),
                    onPressed: () =>
                        Navigator.of(context).pop(MemeAction.delete),
                    icon: const Icon(Icons.delete_outline),
                    label: Text(l10n.deleteMeme),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  },
);
