import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:memes_manager/home/widgets/pack_cover.dart';
import 'package:memes_manager/memes_package/model/meme.dart';
import 'package:memes_manager/memes_package/model/meme_content.dart';
import 'package:memes_manager/memes_package/model/meme_pack.dart';
import 'package:path/path.dart' as p;

import '../../helpers/helpers.dart';

void main() {
  Future<void> pumpCover(WidgetTester tester, MemePack pack) =>
      tester.pumpApp(Center(child: PackCoverView(pack: pack)));

  /// The picture [name] of the pack, decoded no larger than it is shown.
  Finder picture(String name) => find.byWidgetPredicate(
    (widget) =>
        widget is Image &&
        widget.image is ResizeImage &&
        (widget.image as ResizeImage).imageProvider ==
            FileImage(File(p.join('root', 'memes', 'id-cats', name))) &&
        (widget.image as ResizeImage).width ==
            (56 *
                    WidgetsBinding
                        .instance
                        .platformDispatcher
                        .implicitView!
                        .devicePixelRatio)
                .ceil(),
  );

  testWidgets('shows the first picture of the pack', (tester) async {
    final shrug = Meme(
      id: 'shrug',
      content: const MemeContent.text(text: 'shrug'),
      addedAt: DateTime.utc(2026),
    );
    final pack = imagePack('cats', 2);

    await pumpCover(tester, pack.copyWith(memes: [shrug, ...pack.memes]));

    expect(picture('cats-1.png'), findsOneWidget);
  });

  testWidgets('shows the cover meme when the pack names one', (tester) async {
    await pumpCover(
      tester,
      imagePack('cats', 2).copyWith(coverMemeId: 'cats-2.png'),
    );

    expect(picture('cats-2.png'), findsOneWidget);
  });

  testWidgets('falls back to the first picture when the cover is gone', (
    tester,
  ) async {
    await pumpCover(tester, imagePack('cats', 2).copyWith(coverMemeId: 'gone'));

    expect(picture('cats-1.png'), findsOneWidget);
  });

  testWidgets('shows a face when the pack has no picture', (tester) async {
    await pumpCover(tester, imagePack('cats', 0));

    expect(find.byType(Image), findsNothing);
    expect(find.byIcon(Icons.emoji_emotions_outlined), findsOneWidget);
  });
}
