import 'package:flutter_lua_bridge/flutter_lua_bridge.dart';
import 'package:memes_manager/memes_package/model/meme.dart';
import 'package:memes_manager/memes_package/model/meme_content.dart';
import 'package:memes_manager/memes_package/model/meme_pack.dart';
import 'package:memes_manager/memes_package/script/pack_document.dart';
import 'package:path/path.dart' as p;

/// The ways the script of a pack can go wrong.
enum PackScriptFault {
  /// Lua could not read the script, or the script raised an error.
  failed,

  /// The script ran longer than [PackScript.timeLimit].
  tookTooLong,

  /// The script held more than [PackScript.memoryLimit].
  tooMuchMemory,

  /// The script returned something that is not a table.
  notATable,

  /// The `check` the script returned is not a function.
  checkNotAFunction,

  /// `check` answered with something other than nothing or a string.
  badAnswer,
}

/// What went wrong in the script of a pack.
class PackScriptException implements Exception {
  const new(this.fault, {this.message = '', this.line});

  final PackScriptFault fault;

  /// What Lua said, in its own words, when the fault is
  /// [PackScriptFault.failed]. Empty otherwise.
  final String message;

  /// The line of the script the message is about, counted from 1, when the
  /// script got that far.
  final int? line;

  @override
  String toString() => [
    'PackScriptException',
    fault.name,
    ?line,
    if (message.isNotEmpty) message,
  ].join(': ');
}

/// The rules a pack sets for itself, written in Lua by its author.
///
/// The script is the part of `pack.lua` after the data. It returns a table:
///
/// ```lua
/// return {
///   -- Called for every meme about to be added. Returning a string turns
///   -- the meme away, and tells why.
///   check = function(meme, pack)
///     if meme.bytes > 512 * 1024 then return "larger than 512 KB" end
///   end,
/// }
/// ```
///
/// A script travels with its pack, so it may be written by anyone. It runs
/// with the language itself and the `table` and `math` libraries only, has
/// no way to reach files or the network, and is stopped when it takes too
/// long or too much memory.
class PackScript {
  new _(this._runtime, this._check);

  /// Runs [script] and keeps what it returns. Returns `null` for a script
  /// that says nothing, without starting Lua at all.
  ///
  /// Throws a [PackScriptException] when the script cannot be run or does
  /// not return what is expected of it.
  static PackScript? load(String script) {
    if (script.trim().isEmpty) return null;

    final runtime = LuaRuntime.create(
      libraries: LuaLibrary.base | LuaLibrary.table | LuaLibrary.math,
      memoryLimit: memoryLimit,
      timeLimit: timeLimit,
    );
    try {
      final rules = runtime.eval(script, name: PackDocument.fileName);
      final check = switch (rules) {
        null => null,
        LuaTable() => rules['check'],
        _ => throw const PackScriptException(PackScriptFault.notATable),
      };
      if (check != null && check is! LuaFunction) {
        throw const PackScriptException(PackScriptFault.checkNotAFunction);
      }
      return PackScript._(runtime, check as LuaFunction?);
    } on LuaBridgeException catch (error) {
      runtime.close();
      throw _explain(error);
    } on PackScriptException {
      runtime.close();
      rethrow;
    }
  }

  /// The most memory a script may hold, in bytes.
  static const int memoryLimit = 16 * 1024 * 1024;

  /// The longest a script may run each time it is called.
  static const timeLimit = Duration(milliseconds: 200);

  final LuaRuntime _runtime;
  final LuaFunction? _check;

  /// Asks the script whether [meme] may join [pack]. Returns why not, or
  /// `null` when it may.
  String? check(Meme meme, MemePack pack) {
    final check = _check;
    if (check == null) return null;

    final List<Object?> answer;
    try {
      answer = check.call([_describeMeme(meme), _describePack(pack)]);
    } on LuaBridgeException catch (error) {
      throw _explain(error);
    }
    return switch (answer.firstOrNull) {
      null || true => null,
      false => '',
      final String reason => reason,
      _ => throw const PackScriptException(PackScriptFault.badAnswer),
    };
  }

  /// Frees the script. It cannot be asked anything afterwards.
  void close() => _runtime.close();

  static Map<String, Object?> _describeMeme(Meme meme) {
    final content = meme.content;
    final asset = content.asset;
    return {
      'name': ?(asset == null ? null : p.posix.basename(asset.relativePath)),
      'title': ?meme.title,
      'kind': switch (content) {
        ImageContent() => 'image',
        VideoContent() => 'video',
        VectorContent() => 'vector',
        TextContent() => 'text',
      },
      'animated': content is ImageContent && content.animated,
      'mime': ?asset?.mimeType,
      'bytes': asset?.byteSize ?? 0,
      'width': ?asset?.width,
      'height': ?asset?.height,
      'tags': meme.tags,
    };
  }

  static Map<String, Object?> _describePack(MemePack pack) => {
    'id': pack.id,
    'name': pack.name,
    'author': ?pack.author,
    'count': pack.memes.length,
  };

  static PackScriptException _explain(LuaBridgeException error) {
    final fault = switch (error.status) {
      LuaStatus.interrupted => PackScriptFault.tookTooLong,
      LuaStatus.memory => PackScriptFault.tooMuchMemory,
      _ => PackScriptFault.failed,
    };
    return PackScriptException(
      fault,
      message: fault == PackScriptFault.failed
          ? _withoutPosition(error.message)
          : '',
      line: error.line,
    );
  }

  /// Lua starts messages with where they come from, `[string "pack.lua"]:12: `,
  /// which [PackScriptException] tells apart.
  static String _withoutPosition(String message) =>
      message.replaceFirst(RegExp(r'^(\[string "[^"]*"\]|[^:\s]+):\d+: '), '');
}
