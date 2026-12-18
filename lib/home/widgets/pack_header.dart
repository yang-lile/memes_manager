import 'package:material_ui/material_ui.dart';
import 'package:memes_manager/home/widgets/action_menu.dart';
import 'package:memes_manager/home/widgets/pack_cover.dart';
import 'package:memes_manager/l10n/l10n.dart';
import 'package:memes_manager/memes_package/model/meme_pack.dart';

/// Introduces a pack above its memes, and holds what can be done with it.
class PackHeader extends StatelessWidget {
  const new({
    required this.pack,
    required this.enabled,
    required this.onShare,
    required this.onAddFromFiles,
    required this.onRename,
    required this.onEditRules,
    required this.onSort,
    required this.onSave,
    required this.onDelete,
    super.key,
  });

  final MemePack pack;

  /// Whether the actions can be used. They cannot while one is running.
  final bool enabled;

  final VoidCallback onShare;
  final VoidCallback onAddFromFiles;
  final VoidCallback onRename;
  final VoidCallback onEditRules;
  final VoidCallback onSort;
  final VoidCallback onSave;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final count = l10n.packMemeCount(pack.memes.length);
    final hasMemes = pack.memes.isNotEmpty;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              PackCoverView(pack: pack, size: 72),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      pack.name,
                      style: theme.textTheme.headlineSmall,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      pack.author == null ? count : '${pack.author} · $count',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              FilledButton.tonalIcon(
                // An empty pack has nothing to give.
                onPressed: enabled && hasMemes ? onShare : null,
                icon: const Icon(Icons.share_outlined),
                label: Text(l10n.memeShare),
              ),
              const SizedBox(width: 8),
              ActionMenuButton(
                tooltip: l10n.packMore,
                icon: Icons.more_horiz,
                enabled: enabled,
                tonal: true,
                actions: [
                  MenuAction(
                    icon: Icons.folder_open_outlined,
                    label: l10n.menuAddFromFiles,
                    onSelected: onAddFromFiles,
                  ),
                  MenuAction(
                    icon: Icons.edit_outlined,
                    label: l10n.packRename,
                    onSelected: onRename,
                  ),
                  MenuAction(
                    icon: Icons.swap_vert,
                    label: l10n.packSort,
                    // There is no order to change with fewer than two.
                    onSelected: pack.memes.length > 1 ? onSort : null,
                  ),
                  MenuAction(
                    icon: Icons.rule,
                    label: l10n.packRules,
                    onSelected: onEditRules,
                  ),
                  MenuAction(
                    icon: Icons.save_alt,
                    label: l10n.packSave,
                    onSelected: hasMemes ? onSave : null,
                  ),
                  MenuAction(
                    icon: Icons.delete_outline,
                    label: l10n.packDelete,
                    onSelected: onDelete,
                    destructive: true,
                    dividerAbove: true,
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}
