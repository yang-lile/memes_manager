import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:memes_manager/memes_package/model/import_summary.dart';
import 'package:memes_manager/memes_package/model/incoming_file.dart';
import 'package:memes_manager/memes_package/model/meme_content.dart';
import 'package:path/path.dart' as p;

import '../../helpers/helpers.dart';

void main() {
  test('a file on disk is offered under its own name', () async {
    final directory = await Directory.systemTemp.createTemp('incoming');
    addTearDown(() => directory.delete(recursive: true));
    final file = File(p.join(directory.path, '猫 1.png'));
    await file.writeAsBytes([1, 2, 3]);

    final incoming = IncomingFile.file(file);

    expect(incoming.name, '猫 1.png');
    expect(await incoming.readAsBytes(), [1, 2, 3]);
    expect(incoming.file, file);
  });

  test('import summaries compare by value and describe themselves', () {
    const summary = ImportSummary(added: 1, duplicates: 2, unsupported: 3);

    expect(
      summary,
      const ImportSummary(added: 1, duplicates: 2, unsupported: 3),
    );
    expect(summary, isNot(const ImportSummary(added: 1)));
    expect(
      summary.hashCode,
      const ImportSummary(added: 1, duplicates: 2, unsupported: 3).hashCode,
    );
    expect(
      summary.toString(),
      'ImportSummary(added: 1, duplicates: 2, unsupported: 3, rejected: 0, '
      'rejection: null)',
    );

    const turnedAway = ImportSummary(rejected: 2, rejection: 'too large');
    expect(
      turnedAway,
      const ImportSummary(rejected: 2, rejection: 'too large'),
    );
    expect(turnedAway, isNot(const ImportSummary(rejected: 2)));
    expect(turnedAway, isNot(const ImportSummary(rejection: 'too large')));
    expect(
      turnedAway.toString(),
      contains('rejected: 2, rejection: too large'),
    );
  });

  test('content can be pointed at another file, text has none', () {
    final asset = sampleAsset('a.png');
    const text = MemeContent.text(text: 'hi');

    for (final content in [
      MemeContent.image(asset: asset),
      MemeContent.video(asset: asset),
      MemeContent.vector(asset: asset, kind: VectorKind.tgs),
    ]) {
      final moved = content.movedTo('b.png');

      expect(moved.runtimeType, content.runtimeType);
      expect(moved.asset, asset.copyWith(relativePath: 'b.png'));
    }
    expect(text.movedTo('b.png'), text);
  });
}
