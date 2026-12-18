import 'dart:convert';

import 'package:memes_manager/memes_package/model/pack_manifest.dart';
import 'package:meta/meta.dart';

/// The `pack.lua` stored in every pack directory: what the app knows about
/// the pack, followed by what its author has to say.
///
/// ```lua
/// --[==[ mmpack:data
/// { "schemaVersion": 1, "pack": { "name": "cats", "memes": [ ... ] } }
/// ]==]
/// return {
///   check = function(meme, pack) ... end,
/// }
/// ```
///
/// The file is a Lua script from its first byte to its last. The data comes
/// first, as JSON inside a comment: the app rewrites it on every change, and
/// reads it without running anything, so that a pack can always be listed,
/// whatever its script does. JSON also keeps what a Lua table cannot tell
/// apart, an empty list from an empty map and a missing value from `null`.
///
/// Everything after the comment is the [script]. It belongs to the author
/// of the pack and is kept as it is, byte for byte.
@immutable
class PackDocument {
  const new({required this.manifest, this.script = ''});

  /// Reads the text of a `pack.lua`.
  ///
  /// Throws a [FormatException] when the data is missing or damaged.
  factory decode(String text) {
    final (data, script) = _split(text);
    if (data == null) throw const FormatException('No pack data');
    final Object? json;
    try {
      json = jsonDecode(data);
    } on FormatException catch (error) {
      throw FormatException('Unreadable pack data: ${error.message}');
    }
    if (json is! Map<String, Object?>) {
      throw const FormatException('Unreadable pack data: not an object');
    }
    try {
      return PackDocument(
        manifest: PackManifest.fromJson(json),
        script: script,
      );
    } on Object catch (error) {
      throw FormatException('Unreadable pack data: $error');
    }
  }

  static const fileName = 'pack.lua';

  /// What opens the data, after `--[`, `[` and any number of `=` in between.
  static const _marker = ' mmpack:data';

  final PackManifest manifest;

  /// The Lua code after the data, empty when the author wrote none.
  final String script;

  /// The script in [text], for when its data cannot be read: whatever comes
  /// after the data, or all of it when there is no data to begin with.
  static String scriptOf(String text) => _split(text).$2;

  /// The text of the `pack.lua`.
  String encode() {
    final data = const JsonEncoder.withIndent('  ').convert(manifest);
    // A comment ends at the first `]==]` with as many `=` as it began with,
    // so take a level that the data does not happen to contain.
    var length = 2;
    while (data.contains(']${'=' * length}]')) {
      length++;
    }
    final level = '=' * length;
    return '--[$level[$_marker\n$data\n]$level]\n$script';
  }

  /// The data and the script in [text]. The data is `null` when [text] does
  /// not start with it, or when it does not end.
  static (String?, String) _split(String text) {
    final opening = RegExp(
      '^--\\[(=*)\\[${RegExp.escape(_marker)}[ \\t]*\\r?\\n',
    ).firstMatch(text);
    if (opening == null) return (null, text);

    final closing = RegExp('\\n\\]${opening[1]}\\][ \\t]*(\\r?\\n|\$)')
        .allMatches(text, opening.end - 1)
        .firstOrNull;
    if (closing == null) return (null, '');

    return (
      text.substring(opening.end - 1, closing.start),
      text.substring(closing.end),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is PackDocument &&
      other.manifest == manifest &&
      other.script == script;

  @override
  int get hashCode => Object.hash(manifest, script);

  @override
  String toString() => 'PackDocument($manifest, script: $script)';
}
