import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:material_ui/material_ui.dart';
import 'package:memes_manager/l10n/l10n.dart';

typedef NewPack = ({String name, String author});

/// Asks for the name and author of a pack to create. Returns `null` when the
/// user backs out.
Future<NewPack?> showCreatePackDialog(BuildContext context) =>
    showDialog<NewPack>(
      context: context,
      builder: (context) => const CreatePackDialog(),
    );

class CreatePackDialog extends HookWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final name = useTextEditingController();
    final author = useTextEditingController();
    final nameMissing = useState(false);

    void submit() {
      final trimmed = name.text.trim();
      if (trimmed.isEmpty) {
        nameMissing.value = true;
        return;
      }
      Navigator.of(context).pop((name: trimmed, author: author.text.trim()));
    }

    return AlertDialog(
      title: Text(l10n.addMemesPackageTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: name,
            autofocus: true,
            textInputAction: TextInputAction.next,
            decoration: InputDecoration(
              labelText: l10n.addMemesPackageMemesGroupNameLabelText,
              errorText: nameMissing.value
                  ? l10n.addMemesPackageErrorHint
                  : null,
            ),
          ),
          TextField(
            controller: author,
            onSubmitted: (_) => submit(),
            decoration: InputDecoration(
              labelText: l10n.addMemesPackageMemesAuthorLabelText,
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.removeMemesPackageNo),
        ),
        FilledButton(
          onPressed: submit,
          child: Text(l10n.addMemesPackageConfirm),
        ),
      ],
    );
  }
}
