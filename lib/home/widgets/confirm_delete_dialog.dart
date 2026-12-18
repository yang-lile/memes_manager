import 'package:material_ui/material_ui.dart';
import 'package:memes_manager/l10n/l10n.dart';

/// Asks before something is deleted for good. Returns whether the user went
/// through with it.
Future<bool> showConfirmDeleteDialog(
  BuildContext context, {
  required String title,
  required String content,
}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) {
      final l10n = context.l10n;
      final colorScheme = Theme.of(context).colorScheme;
      return AlertDialog(
        icon: const Icon(Icons.delete_outline),
        title: Text(title),
        content: Text(content),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.removeMemesPackageNo),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: colorScheme.error,
              foregroundColor: colorScheme.onError,
            ),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.deleteMeme),
          ),
        ],
      );
    },
  );
  return confirmed ?? false;
}
