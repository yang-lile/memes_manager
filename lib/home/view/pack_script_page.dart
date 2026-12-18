import 'dart:async';

import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:material_ui/material_ui.dart';
import 'package:memes_manager/home/widgets/script_error.dart';
import 'package:memes_manager/l10n/l10n.dart';
import 'package:memes_manager/memes_package/script/pack_script.dart';

/// A script to start from, for an author who has none yet.
const exampleScript = '''
-- meme: name, kind, mime, bytes, width, height, animated, tags
-- pack: name, author, count
return {
  check = function(meme, pack)
    if meme.bytes > 512 * 1024 then
      return "超过 512 KB"
    end
    if meme.width ~= meme.height then
      return "不是正方形"
    end
  end,
}
''';

/// Lets the user edit the rules of a pack, starting from [script]. Returns
/// the new script, or `null` when the user backed out.
Future<String?> showPackScriptEditor(
  BuildContext context, {
  required String script,
}) => Navigator.of(context).push<String>(
  MaterialPageRoute(
    fullscreenDialog: true,
    builder: (context) => PackScriptPage(script: script),
  ),
);

/// A full-screen dialog to write the script of a pack in. A script is only
/// handed back once it runs.
class PackScriptPage extends HookWidget {
  const new({required this.script, super.key});

  final String script;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final controller = useTextEditingController(text: script);
    final text = useValueListenable(controller).text;
    final error = useState<String?>(null);
    final changed = text != script;

    void save() {
      try {
        PackScript.load(controller.text)?.close();
      } on PackScriptException catch (problem) {
        error.value = describeScriptError(l10n, problem);
        return;
      }
      Navigator.of(context).pop(controller.text);
    }

    Future<void> leave() async {
      final navigator = Navigator.of(context);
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
      if (discard ?? false) navigator.pop();
    }

    return PopScope(
      // Work that was not saved is not thrown away without a word.
      canPop: !changed,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(leave());
      },
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            tooltip: l10n.close,
            onPressed: () => Navigator.of(context).maybePop(),
            icon: const Icon(Icons.close),
          ),
          title: Text(l10n.packRules),
          actions: [
            TextButton(
              onPressed: changed ? save : null,
              child: Text(l10n.scriptSave),
            ),
            const SizedBox(width: 8),
          ],
        ),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  l10n.scriptHint,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 16),
                if (error.value case final message?) ...[
                  Semantics(
                    liveRegion: true,
                    child: Material(
                      color: colorScheme.errorContainer,
                      borderRadius: BorderRadius.circular(12),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              Icons.error_outline,
                              color: colorScheme.onErrorContainer,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                message,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: colorScheme.onErrorContainer,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
                Expanded(
                  child: TextField(
                    controller: controller,
                    onChanged: (_) => error.value = null,
                    expands: true,
                    maxLines: null,
                    textAlignVertical: TextAlignVertical.top,
                    keyboardType: TextInputType.multiline,
                    autocorrect: false,
                    enableSuggestions: false,
                    smartDashesType: SmartDashesType.disabled,
                    smartQuotesType: SmartQuotesType.disabled,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontFamily: 'monospace',
                      height: 1.4,
                    ),
                    decoration: InputDecoration(
                      hintText: l10n.scriptFieldHint,
                      alignLabelWithHint: true,
                    ),
                  ),
                ),
                if (text.trim().isEmpty) ...[
                  const SizedBox(height: 12),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: OutlinedButton.icon(
                      onPressed: () => controller.text = exampleScript,
                      icon: const Icon(Icons.auto_fix_high_outlined),
                      label: Text(l10n.scriptInsertExample),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
