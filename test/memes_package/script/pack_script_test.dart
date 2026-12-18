import 'package:flutter_test/flutter_test.dart';
import 'package:memes_manager/memes_package/model/media_asset.dart';
import 'package:memes_manager/memes_package/model/meme.dart';
import 'package:memes_manager/memes_package/model/meme_content.dart';
import 'package:memes_manager/memes_package/script/pack_script.dart';

import '../../helpers/helpers.dart';

void main() {
  final pack = imagePack('cats', 2).copyWith(author: '小李');

  Meme picture({int bytes = 1000, int? width = 240, int? height = 240}) => Meme(
    id: 'm',
    title: '猫',
    tags: const ['cat', 'cute'],
    addedAt: DateTime.utc(2026),
    content: MemeContent.image(
      animated: true,
      asset: MediaAsset(
        relativePath: 'stickers/cat.gif',
        mimeType: 'image/gif',
        byteSize: bytes,
        sha256: 'hash',
        width: width,
        height: height,
      ),
    ),
  );

  /// What the script answers about [meme].
  String? ask(String script, [Meme? meme]) {
    final rules = PackScript.load(script)!;
    addTearDown(rules.close);
    return rules.check(meme ?? picture(), pack);
  }

  Matcher failsWith(
    PackScriptFault fault, {
    Object message = '',
    Object? line,
  }) => throwsA(
    isA<PackScriptException>()
        .having((e) => e.fault, 'fault', fault)
        .having((e) => e.message, 'message', message)
        .having((e) => e.line, 'line', line),
  );

  group('a script', () {
    test('that says nothing is not run at all', () {
      expect(PackScript.load(''), isNull);
      expect(PackScript.load('  \n\t\n'), isNull);
    });

    test('may set no rule', () {
      expect(ask('return {}'), isNull);
      expect(ask('-- nothing yet'), isNull);
    });

    test('lets a meme in by returning nothing, or true', () {
      expect(ask('return { check = function() end }'), isNull);
      expect(ask('return { check = function() return true end }'), isNull);
    });

    test('turns a meme away, and tells why', () {
      const script = '''
return {
  check = function(meme)
    if meme.bytes > 512 * 1024 then
      return "larger than " .. 512 .. " KB"
    end
  end,
}''';

      expect(ask(script), isNull);
      expect(ask(script, picture(bytes: 600 * 1024)), 'larger than 512 KB');
    });

    test('may turn a meme away without a reason', () {
      expect(ask('return { check = function() return false end }'), '');
    });

    test('is told about the meme and the pack', () {
      const script = '''
return {
  check = function(meme, pack)
    return table.concat({
      meme.name, meme.title, meme.kind, tostring(meme.animated), meme.mime,
      meme.bytes, meme.width, meme.height, #meme.tags, meme.tags[2],
      pack.id, pack.name, pack.author, pack.count,
    }, "|")
  end,
}''';

      expect(
        ask(script),
        'cat.gif|猫|image|true|image/gif|1000|240|240|2|cute|'
        'id-cats|cats|小李|2',
      );
    });

    test('finds nothing where a meme has nothing to tell', () {
      const script = '''
return {
  check = function(meme, pack)
    return table.concat({
      meme.kind, tostring(meme.name), tostring(meme.mime), meme.bytes,
      tostring(meme.width), tostring(meme.animated), tostring(pack.author),
    }, "|")
  end,
}''';
      Meme meme(MemeContent content) =>
          Meme(id: 'm', content: content, addedAt: DateTime.utc(2026));
      final asset = sampleAsset('a.webm');

      expect(
        ask(script, meme(const MemeContent.text(text: 'shrug'))),
        'text|nil|nil|0|nil|false|小李',
      );
      expect(
        ask(script, meme(MemeContent.video(asset: asset))),
        startsWith('video|a.webm|'),
      );
      expect(
        ask(
          script,
          meme(MemeContent.vector(asset: asset, kind: VectorKind.tgs)),
        ),
        startsWith('vector|'),
      );

      final rules = PackScript.load(script)!;
      addTearDown(rules.close);
      expect(
        rules.check(picture(), pack.copyWith(author: null)),
        endsWith('|nil'),
      );
    });
  });

  group('a script that is wrong', () {
    test('tells where it cannot be read', () {
      expect(
        () => PackScript.load('return {\n  check = function(\n}'),
        failsWith(
          PackScriptFault.failed,
          message: contains('expected'),
          line: 3,
        ),
      );
    });

    test('tells where it fails', () {
      expect(
        () => PackScript.load('local a = nil\nreturn a.b'),
        failsWith(
          PackScriptFault.failed,
          message: contains('nil value'),
          line: 2,
        ),
      );
      expect(
        () => ask('return {\n check = function(meme)\n  error("no")\n end }'),
        failsWith(PackScriptFault.failed, message: 'no', line: 3),
      );
    });

    test('must return a table, with a function for a rule', () {
      expect(
        () => PackScript.load('return 3'),
        failsWith(PackScriptFault.notATable),
      );
      expect(
        () => PackScript.load('return { check = "yes" }'),
        failsWith(PackScriptFault.checkNotAFunction),
      );
      expect(
        () => ask('return { check = function() return 3 end }'),
        failsWith(PackScriptFault.badAnswer),
      );
    });

    test('reads as its place and what is wrong', () {
      expect(
        const PackScriptException(
          PackScriptFault.failed,
          message: 'no',
          line: 3,
        ).toString(),
        'PackScriptException: failed: 3: no',
      );
      expect(
        const PackScriptException(PackScriptFault.notATable).toString(),
        'PackScriptException: notATable',
      );
    });
  });

  group('a script nobody vouches for', () {
    test('is stopped when it never ends', () {
      final watch = Stopwatch()..start();

      expect(
        () => PackScript.load('while true do end'),
        failsWith(PackScriptFault.tookTooLong, line: 1),
      );
      expect(
        () => ask('return { check = function() while true do end end }'),
        failsWith(PackScriptFault.tookTooLong, line: 1),
      );
      expect(watch.elapsed, lessThan(const Duration(seconds: 2)));
    });

    test('is stopped when it takes all the memory', () {
      expect(
        () => PackScript.load(
          'local t = {} for i = 1, 1e9 do t[i] = { i, i, i, i } end',
        ),
        failsWith(PackScriptFault.tooMuchMemory, line: anything),
      );
    });

    test('has no way out of the language', () {
      for (final name in ['os', 'io', 'debug', 'string', 'require', 'dofile']) {
        expect(
          ask('return { check = function() return type($name) end }'),
          'nil',
        );
      }
    });
  });
}
