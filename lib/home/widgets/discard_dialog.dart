import 'package:material_ui/material_ui.dart';
import 'package:memes_manager/l10n/l10n.dart';

/// Asks whether changes that were not saved may be thrown away. Anything
/// but a yes, tapping beside the dialog included, keeps them.
Future<bool> showDiscardDialog(BuildContext context) async {
  final l10n = context.l10n;
  final discard = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(l10n.discardTitle),
      content: Text(l10n.discardContent),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.discardNo),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(l10n.discardYes),
        ),
      ],
    ),
  );
  return discard ?? false;
}
