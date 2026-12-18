import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:material_ui/material_ui.dart';
import 'package:memes_manager/l10n/l10n.dart';
import 'package:memes_manager/memes_package/model/meme_pack.dart';

typedef NewPack = ({String name, String author});

/// Asks for the name and author of a pack to create, or the new ones of the
/// pack to [rename]. Returns `null` when the user backs out.
Future<NewPack?> showCreatePackDialog(
  BuildContext context, {
  MemePack? rename,
}) => showDialog<NewPack>(
  context: context,
  builder: (context) => CreatePackDialog(rename: rename),
);

class CreatePackDialog extends HookWidget {
  const new({this.rename, super.key});

  /// The pack being renamed, if the dialog is not making a new one.
  final MemePack? rename;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final name = useTextEditingController(text: rename?.name);
    final author = useTextEditingController(text: rename?.author);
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
      icon: Icon(
        rename == null ? Icons.create_new_folder_outlined : Icons.edit_outlined,
      ),
      title: Text(
        rename == null ? l10n.addMemesPackageTitle : l10n.renamePackTitle,
      ),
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
          const SizedBox(height: 16),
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
          child: Text(
            rename == null
                ? l10n.addMemesPackageConfirm
                : l10n.removeMemesPackageYes,
          ),
        ),
      ],
    );
  }
}
