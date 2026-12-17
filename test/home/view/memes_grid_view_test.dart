import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:memes_manager/home/view/memes_grid_view.dart';
import 'package:memes_manager/memes_package/model/meme.dart';
import 'package:memes_manager/memes_package/model/meme_content.dart';
import 'package:memes_manager/share/service/meme_share_service.dart';
import 'package:path/path.dart' as p;

import '../../helpers/helpers.dart';

void main() {
  testWidgets('shows image memes from the pack directory', (tester) async {
    await tester.pumpApp(
      Scaffold(body: MemesGridView(pack: imagePack('cats', 3))),
    );

    expect(find.byType(GridView), findsOneWidget);
    expect(find.byType(Image), findsNWidgets(3));
    for (var i = 1; i <= 3; i++) {
      final file = File(p.join('root', 'memes', 'id-cats', 'cats-$i.png'));
      expect(find.image(Image.file(file).image), findsOneWidget);
    }
  });

  testWidgets('renders each kind of content its own way', (tester) async {
    final asset = sampleAsset('a');
    Meme meme(String id, MemeContent content) =>
        Meme(id: id, content: content, addedAt: DateTime.utc(2026));

    await tester.pumpApp(
      Scaffold(
        body: MemesGridView(
          pack: samplePack(
            'mixed',
            memes: [
              meme('image', MemeContent.image(asset: asset)),
              meme('video', MemeContent.video(asset: asset)),
              meme(
                'vector',
                MemeContent.vector(asset: asset, kind: VectorKind.tgs),
              ),
              meme('text', const MemeContent.text(text: r'¯\_(ツ)_/¯')),
            ],
          ),
        ),
      ),
    );

    expect(find.byType(Image), findsOneWidget);
    expect(find.byIcon(Icons.movie_outlined), findsOneWidget);
    expect(find.byIcon(Icons.animation_outlined), findsOneWidget);
    expect(find.text(r'¯\_(ツ)_/¯'), findsOneWidget);
  });

  testWidgets('tells when a meme cannot be shared', (tester) async {
    await tester.pumpApp(
      Scaffold(body: MemesGridView(pack: imagePack('cats', 1))),
      overrides: [memeShareServiceProvider.overrideWithValue(_BrokenShare())],
    );

    await tester.tap(find.byType(Image));
    await tester.pump();
    await tester.pump();

    expect(find.text('操作失败：Bad state: no app to share with'), findsOneWidget);
  });
}

class _BrokenShare extends MemeShareService {
  @override
  Future<bool> share(Meme meme, File? file) =>
      throw StateError('no app to share with');
}
