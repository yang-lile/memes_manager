import 'package:flutter_test/flutter_test.dart';
import 'package:memes_manager/memes_package/backup/pack_file.dart';

void main() {
  test('pack files go by their extension, whatever the case', () {
    expect(PackFile.hasName('cats.mmpack'), isTrue);
    expect(PackFile.hasName('CATS.MMPACK'), isTrue);
    expect(PackFile.hasName('cats.png'), isFalse);
    expect(PackFile.hasName('mmpack'), isFalse);
  });

  test('a zip may hold packs too, as older backups do', () {
    expect(PackFile.hasName('memes-20261217.zip'), isTrue);
  });

  test('names a file after what it holds, made safe for a file', () {
    expect(PackFile.nameFor('cats'), 'cats.mmpack');
    expect(PackFile.nameFor('猫/猫: 1?'), '猫_猫_ 1_.mmpack');
    expect(PackFile.nameFor('  '), 'memes.mmpack');
  });
}
