import 'package:memes_manager/l10n/l10n.dart';
import 'package:memes_manager/memes_package/script/pack_script.dart';

/// Tells the author of a script what is wrong with it, and where.
String describeScriptError(AppLocalizations l10n, PackScriptException error) {
  final message = switch (error.fault) {
    PackScriptFault.failed => error.message,
    PackScriptFault.tookTooLong => l10n.scriptTookTooLong,
    PackScriptFault.tooMuchMemory => l10n.scriptTooMuchMemory,
    PackScriptFault.notATable => l10n.scriptNotATable,
    PackScriptFault.checkNotAFunction => l10n.scriptCheckNotAFunction,
    PackScriptFault.badAnswer => l10n.scriptBadAnswer,
  };
  final line = error.line;
  return line == null ? message : l10n.scriptErrorAt(line, message);
}
