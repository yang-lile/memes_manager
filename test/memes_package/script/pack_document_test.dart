import 'package:flutter_test/flutter_test.dart';
import 'package:memes_manager/memes_package/model/pack_manifest.dart';
import 'package:memes_manager/memes_package/script/pack_document.dart';

import '../../helpers/helpers.dart';

void main() {
  final manifest = PackManifest(pack: imagePack('cats', 2));
  const script = 'return {\n  check = function(meme) end,\n}\n';

  test('is a Lua script that starts with its data, as a comment', () {
    final text = PackDocument(manifest: manifest, script: script).encode();

    expect(text, startsWith('--[==[ mmpack:data\n{\n  "pack": {'));
    expect(text, endsWith('\n]==]\n$script'));
  });

  test('reads back what it wrote', () {
    for (final document in [
      PackDocument(manifest: manifest),
      PackDocument(manifest: manifest, script: script),
      // A script is kept byte for byte, whatever it looks like.
      PackDocument(manifest: manifest, script: '\n\n  return {}  '),
      PackDocument(manifest: manifest, script: '--[==[ a comment ]==]'),
    ]) {
      expect(PackDocument.decode(document.encode()), document);
    }
  });

  test('keeps its data apart from whatever the data says', () {
    final tricky = PackManifest(
      pack: imagePack('cats', 0).copyWith(name: 'a ]==] b ]===] c\n]==]\n'),
    );

    final text = PackDocument(manifest: tricky, script: script).encode();

    expect(text, startsWith('--[====[ mmpack:data\n'));
    expect(
      PackDocument.decode(text),
      PackDocument(manifest: tricky, script: script),
    );
  });

  test('reads a file edited on another system, or cut short', () {
    final text = PackDocument(manifest: manifest, script: script).encode();

    expect(
      PackDocument.decode(text.replaceAll('\n', '\r\n')).manifest,
      manifest,
    );
    // Nothing after the data, not even the end of the line.
    final bare = text.substring(0, text.indexOf(script) - 1);
    expect(bare, endsWith(']==]'));
    expect(PackDocument.decode(bare), PackDocument(manifest: manifest));
  });

  group('is refused when', () {
    void refuses(String text, String message) => expect(
      () => PackDocument.decode(text),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'message',
          startsWith(message),
        ),
      ),
    );

    test('it does not start with data', () {
      refuses('', 'No pack data');
      refuses('return {}', 'No pack data');
      refuses('\n--[==[ mmpack:data\n{}\n]==]\n', 'No pack data');
      refuses('--[==[ something else\n{}\n]==]\n', 'No pack data');
    });

    test('its data does not end', () {
      refuses('--[==[ mmpack:data\n{}\n', 'No pack data');
      refuses('--[==[ mmpack:data\n{}\n]=]\n', 'No pack data');
    });

    test('its data cannot be read', () {
      refuses('--[==[ mmpack:data\n{ not json\n]==]\n', 'Unreadable pack data');
      refuses('--[==[ mmpack:data\n[1, 2]\n]==]\n', 'Unreadable pack data');
      refuses(
        '--[==[ mmpack:data\n{"pack": 1}\n]==]\n',
        'Unreadable pack data',
      );
    });
  });

  group('the script of a file whose data is lost', () {
    test('is what comes after the data', () {
      expect(
        PackDocument.scriptOf('--[==[ mmpack:data\n{ not json\n]==]\n$script'),
        script,
      );
    });

    test('is the whole file when there is no data', () {
      expect(PackDocument.scriptOf(script), script);
    });

    test('is nothing when the data does not end', () {
      expect(PackDocument.scriptOf('--[==[ mmpack:data\n{ "pack": '), isEmpty);
    });
  });

  test('compares by value and describes itself', () {
    final document = PackDocument(manifest: manifest, script: script);

    expect(document, PackDocument(manifest: manifest, script: script));
    expect(
      document.hashCode,
      PackDocument(manifest: manifest, script: script).hashCode,
    );
    expect(document, isNot(PackDocument(manifest: manifest)));
    expect(
      document,
      isNot(
        PackDocument(
          manifest: PackManifest(pack: imagePack('dogs', 1)),
          script: script,
        ),
      ),
    );
    expect(document.toString(), startsWith('PackDocument(PackManifest('));
  });
}
