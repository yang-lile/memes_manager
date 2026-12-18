import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:memes_manager/home/controller/pack_actions.dart';
import 'package:memes_manager/home/view/memes_grid_view.dart';
import 'package:memes_manager/memes_package/model/media_asset.dart';
import 'package:memes_manager/memes_package/model/meme.dart';
import 'package:memes_manager/memes_package/model/meme_content.dart';
import 'package:memes_manager/memes_package/model/meme_pack.dart';
import 'package:memes_manager/settings/model/app_settings.dart';
import 'package:memes_manager/share/service/meme_share_service.dart';
import 'package:path/path.dart' as p;

import '../../helpers/helpers.dart';

void main() {
  Future<void> pumpGrid(
    WidgetTester tester,
    MemePack pack, {
    Widget? header,
    PackActions? actions,
    MemeShareService? share,
    MemeLayout layout = MemeLayout.cards,
  }) => tester.pumpApp(
    Scaffold(
      body: MemesGridView(pack: pack, header: header),
    ),
    overrides: [
      if (actions != null) packActionsProvider.overrideWithValue(actions),
      if (share != null) memeShareServiceProvider.overrideWithValue(share),
    ],
    settings: MemorySettingsStore(AppSettings(memeLayout: layout)),
  );

  testWidgets('shows image memes from the pack directory', (tester) async {
    await pumpGrid(tester, imagePack('cats', 3));

    expect(find.byType(MemeTile), findsNWidgets(3));
    for (var i = 1; i <= 3; i++) {
      final file = File(p.join('root', 'memes', 'id-cats', 'cats-$i.png'));
      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is Image &&
              (widget.image as ResizeImage).imageProvider == FileImage(file),
        ),
        findsOneWidget,
      );
    }
  });

  testWidgets('renders each kind of content its own way', (tester) async {
    final asset = sampleAsset('a');
    Meme meme(String id, MemeContent content) =>
        Meme(id: id, content: content, addedAt: DateTime.utc(2026));

    await pumpGrid(
      tester,
      samplePack(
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
    );

    expect(find.byType(Image), findsOneWidget);
    expect(find.byIcon(Icons.movie_outlined), findsOneWidget);
    expect(find.byIcon(Icons.animation_outlined), findsOneWidget);
    expect(find.text(r'¯\_(ツ)_/¯'), findsOneWidget);
  });

  group('the layout', () {
    /// A picture of [width] × [height].
    Meme shaped(String id, int width, int height) => Meme(
      id: id,
      addedAt: DateTime.utc(2026),
      content: MemeContent.image(
        asset: sampleAsset('$id.png').copyWith(width: width, height: height),
      ),
    );

    final shapes = samplePack(
      'shapes',
      memes: [
        shaped('square', 200, 200),
        shaped('wide', 400, 200),
        shaped('tall', 200, 400),
        shaped('square2', 100, 100),
        Meme(
          id: 'text',
          content: const MemeContent.text(text: 'shrug'),
          addedAt: DateTime.utc(2026),
        ),
      ],
    );

    Material frameOf(WidgetTester tester, String id) => tester.widget<Material>(
      find.descendant(
        of: find.byWidgetPredicate(
          (widget) => widget is MemeTile && widget.meme.id == id,
        ),
        matching: find.byType(Material),
      ),
    );

    Size sizeOf(WidgetTester tester, String id) => tester.getSize(
      find.byWidgetPredicate(
        (widget) => widget is MemeTile && widget.meme.id == id,
      ),
    );

    BoxFit? fitOf(WidgetTester tester, String id) => tester
        .widget<Image>(
          find.descendant(
            of: find.byWidgetPredicate(
              (widget) => widget is MemeTile && widget.meme.id == id,
            ),
            matching: find.byType(Image),
          ),
        )
        .fit;

    double radiusOf(WidgetTester tester, String id) =>
        ((frameOf(tester, id).shape! as RoundedRectangleBorder).borderRadius
                as BorderRadius)
            .topLeft
            .x;

    testWidgets('cards frame every meme whole, on a card', (tester) async {
      await pumpGrid(tester, shapes);

      expect(find.byType(MemeTile), findsNWidgets(5));
      expect(radiusOf(tester, 'wide'), 16);
      expect(frameOf(tester, 'wide').color, isNot(Colors.transparent));
      expect(fitOf(tester, 'wide'), BoxFit.cover);
      expect(sizeOf(tester, 'wide'), sizeOf(tester, 'tall'));
    });

    testWidgets('cards round each picture at its own edges', (tester) async {
      await pumpGrid(tester, shapes);

      Finder within(String id, Type type) => find.descendant(
        of: find.byWidgetPredicate(
          (widget) => widget is MemeTile && widget.meme.id == id,
        ),
        matching: find.byType(type),
      );

      final clip = tester.widget<ClipRRect>(within('wide', ClipRRect));
      expect(clip.borderRadius, BorderRadius.circular(8));
      // The corners are those of the picture, not of the square around it.
      final picture = tester.getSize(within('wide', ClipRRect));
      expect(picture.width / picture.height, closeTo(2, 0.01));
    });

    testWidgets('pictures are decoded at the size they are shown at', (
      tester,
    ) async {
      await pumpGrid(tester, shapes);

      ResizeImage decoded(String id) =>
          tester
                  .widget<Image>(
                    find.descendant(
                      of: find.byWidgetPredicate(
                        (widget) => widget is MemeTile && widget.meme.id == id,
                      ),
                      matching: find.byType(Image),
                    ),
                  )
                  .image
              as ResizeImage;
      final room = tester.getSize(
        find
            .descendant(
              of: find.byWidgetPredicate(
                (widget) => widget is MemeTile && widget.meme.id == 'wide',
              ),
              matching: find.byType(Center),
            )
            .first,
      );
      final ratio = tester.view.devicePixelRatio;

      // A wide picture is as wide as its room; a tall one as high.
      expect(decoded('wide').width, (room.width * ratio).ceil());
      expect(decoded('wide').height, isNull);
      expect(decoded('tall').width, isNull);
      expect(decoded('tall').height, (room.height * ratio).ceil());
      // Never more than the picture has.
      expect(decoded('wide').allowUpscaling, isFalse);
    });

    testWidgets('photos are decoded to cover their cells', (tester) async {
      await pumpGrid(tester, shapes, layout: MemeLayout.photos);

      final wide =
          tester
                  .widget<Image>(
                    find.descendant(
                      of: find.byWidgetPredicate(
                        (widget) =>
                            widget is MemeTile && widget.meme.id == 'wide',
                      ),
                      matching: find.byType(Image),
                    ),
                  )
                  .image
              as ResizeImage;

      expect(wide.width, isNull);
      expect(wide.height, isNotNull);
    });

    testWidgets('a picture of unknown size is rounded as its room', (
      tester,
    ) async {
      await pumpGrid(
        tester,
        samplePack(
          'p',
          memes: [
            Meme(
              id: 'm',
              addedAt: DateTime.utc(2026),
              content: MemeContent.image(asset: sampleAsset('m.png')),
            ),
          ],
        ),
      );

      expect(find.byType(ClipRRect), findsOneWidget);
      expect(find.byType(AspectRatio), findsNothing);
      expect(tester.widget<Image>(find.byType(Image)).fit, BoxFit.contain);
    });

    testWidgets('stickers show every meme whole, on nothing', (tester) async {
      await pumpGrid(tester, shapes, layout: MemeLayout.stickers);

      expect(frameOf(tester, 'wide').color, Colors.transparent);
      expect(fitOf(tester, 'wide'), BoxFit.cover);
      // Smaller than cards, so more fit in a row.
      expect(sizeOf(tester, 'square').width, lessThanOrEqualTo(100));
    });

    testWidgets('photos fill square cells from edge to edge', (tester) async {
      await pumpGrid(tester, shapes, layout: MemeLayout.photos);

      expect(radiusOf(tester, 'wide'), 0);
      expect(fitOf(tester, 'wide'), BoxFit.cover);
      expect(find.byType(ClipRRect), findsNothing);
      expect(sizeOf(tester, 'wide').width, sizeOf(tester, 'wide').height);
      expect(tester.getTopLeft(find.byType(MemeTile).first).dx, 0);
    });

    testWidgets('masonry keeps the shape of every meme', (tester) async {
      await pumpGrid(tester, shapes, layout: MemeLayout.masonry);

      expect(find.byType(MemeTile), findsNWidgets(5));
      expect(fitOf(tester, 'wide'), BoxFit.cover);
      final wide = sizeOf(tester, 'wide');
      final tall = sizeOf(tester, 'tall');
      expect(wide.width / wide.height, closeTo(2, 0.01));
      expect(tall.width / tall.height, closeTo(0.5, 0.01));
      expect(sizeOf(tester, 'text').aspectRatio, closeTo(1, 0.01));
    });

    testWidgets('masonry puts each meme under the shortest column', (
      tester,
    ) async {
      await pumpGrid(tester, shapes, layout: MemeLayout.masonry);

      Offset at(String id) => tester.getTopLeft(
        find.byWidgetPredicate(
          (widget) => widget is MemeTile && widget.meme.id == id,
        ),
      );
      final columns = {
        for (final id in ['square', 'wide', 'tall', 'square2', 'text'])
          at(id).dx,
      };
      // The test screen is 800 wide: six columns of at most 140.
      expect(columns, hasLength(5));
      expect(at('wide').dy, at('square').dy);
    });

    testWidgets('masonry has a column at least, however narrow', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(60, 600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await pumpGrid(tester, shapes, layout: MemeLayout.masonry);

      final square = tester.getTopLeft(find.byType(MemeTile).first);
      final wide = tester.getTopLeft(find.byType(MemeTile).at(1));
      expect(wide.dx, square.dx);
      expect(wide.dy, greaterThan(square.dy));
    });

    testWidgets('text gets room around it where pictures get none', (
      tester,
    ) async {
      await pumpGrid(tester, shapes, layout: MemeLayout.photos);

      EdgeInsetsGeometry paddingOf(String id) => tester
          .widget<Padding>(
            find
                .descendant(
                  of: find.byWidgetPredicate(
                    (widget) => widget is MemeTile && widget.meme.id == id,
                  ),
                  matching: find.byType(Padding),
                )
                .first,
          )
          .padding;

      expect(paddingOf('wide'), EdgeInsets.zero);
      expect(paddingOf('text'), const EdgeInsets.all(8));
    });
  });

  group('the shape of a meme', () {
    Meme meme(MemeContent content) =>
        Meme(id: 'm', content: content, addedAt: DateTime.utc(2026));
    MemeContent picture({int? width, int? height}) => MemeContent.image(
      asset: const MediaAsset(
        relativePath: 'a.png',
        mimeType: 'image/png',
        byteSize: 1,
        sha256: 'a',
      ).copyWith(width: width, height: height),
    );

    test('is its width over its height', () {
      expect(memeAspectRatio(meme(picture(width: 300, height: 200))), 1.5);
    });

    test('is square when it is not known', () {
      expect(memeAspectRatio(meme(const MemeContent.text(text: 'hi'))), 1);
      expect(memeAspectRatio(meme(picture(width: 300))), 1);
      expect(memeAspectRatio(meme(picture(height: 300))), 1);
      expect(memeAspectRatio(meme(picture(width: 0, height: 300))), 1);
      expect(memeAspectRatio(meme(picture(width: 300, height: 0))), 1);
    });

    test('is kept within reason', () {
      expect(memeAspectRatio(meme(picture(width: 1000, height: 100))), 2);
      expect(memeAspectRatio(meme(picture(width: 100, height: 1000))), 0.5);
    });
  });

  testWidgets('names each meme for those who cannot see it', (tester) async {
    await pumpGrid(tester, imagePack('cats', 1));

    expect(find.bySemanticsLabel('cats-1.png'), findsOneWidget);
  });

  testWidgets('says so when the pack is empty', (tester) async {
    await pumpGrid(tester, imagePack('cats', 0));

    expect(find.text('这里还是空的'), findsOneWidget);
    expect(find.text('从相册添加表情，或者在别的应用里把图片分享到这里。'), findsOneWidget);
    expect(find.byType(MemeTile), findsNothing);
  });

  testWidgets('puts what introduces the pack above the memes', (tester) async {
    await pumpGrid(tester, imagePack('cats', 1), header: const Text('header'));

    expect(
      tester.getTopLeft(find.text('header')).dy,
      lessThan(tester.getTopLeft(find.byType(MemeTile)).dy),
    );

    await pumpGrid(tester, imagePack('cats', 0), header: const Text('header'));
    expect(find.text('header'), findsOneWidget);
  });

  testWidgets('tells when a meme cannot be shared', (tester) async {
    await pumpGrid(tester, imagePack('cats', 1), share: _BrokenShare());

    await tester.tap(find.byType(MemeTile));
    await tester.pump();
    await tester.pump();

    expect(find.text('操作失败：Bad state: no app to share with'), findsOneWidget);
  });

  group('a long press', () {
    late _RecordingActions actions;

    Future<void> pumpAndPress(WidgetTester tester, {MemePack? pack}) async {
      actions = _RecordingActions();
      await pumpGrid(tester, pack ?? imagePack('cats', 1), actions: actions);
      await tester.longPress(find.byType(MemeTile));
      await tester.pumpAndSettle();
    }

    testWidgets('shows the meme larger, with what there is to know', (
      tester,
    ) async {
      final pack = imagePack('cats', 1);
      final used = pack.memes.single.copyWith(useCount: 3);

      await pumpAndPress(tester, pack: pack.copyWith(memes: [used]));

      expect(find.byType(BottomSheet), findsOneWidget);
      expect(find.text('cats-1.png'), findsOneWidget);
      expect(find.text('PNG · 1 B · 已分享 3 次'), findsOneWidget);
      // Once in the grid, once in the sheet.
      expect(find.byType(Image), findsNWidgets(2));
    });

    testWidgets('leaves out details a meme does not have', (tester) async {
      final shrug = Meme(
        id: 'shrug',
        content: const MemeContent.text(text: 'shrug'),
        addedAt: DateTime.utc(2026),
      );

      await pumpAndPress(tester, pack: samplePack('text', memes: [shrug]));

      // In the grid, as the preview, and as the name.
      expect(find.text('shrug'), findsNWidgets(3));
      expect(find.textContaining('·'), findsNothing);
    });

    testWidgets('offers to share the meme', (tester) async {
      await pumpAndPress(tester);

      await tester.tap(find.text('分享'));
      await tester.pumpAndSettle();

      expect(actions.calls, ['share cats-1.png of id-cats']);
      expect(find.byType(BottomSheet), findsNothing);
    });

    testWidgets('does nothing when the sheet is dismissed', (tester) async {
      await pumpAndPress(tester);

      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      expect(actions.calls, isEmpty);
      expect(find.byType(BottomSheet), findsNothing);
    });

    testWidgets('deletes the meme once confirmed', (tester) async {
      await pumpAndPress(tester);
      await tester.tap(find.text('删除'));
      await tester.pumpAndSettle();
      expect(find.text('删除这个表情？'), findsOneWidget);
      expect(find.text('删除后无法恢复。'), findsOneWidget);
      expect(actions.calls, isEmpty);

      await tester.tap(find.text('删除'));
      await tester.pumpAndSettle();

      expect(actions.calls, ['delete cats-1.png of id-cats']);
      expect(find.text('已删除'), findsOneWidget);
    });

    testWidgets('keeps the meme when deleting is not confirmed', (
      tester,
    ) async {
      await pumpAndPress(tester);
      await tester.tap(find.text('删除'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();

      expect(actions.calls, isEmpty);
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('keeps the meme when the question is dismissed', (
      tester,
    ) async {
      await pumpAndPress(tester);
      await tester.tap(find.text('删除'));
      await tester.pumpAndSettle();

      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      expect(actions.calls, isEmpty);
      expect(find.byType(AlertDialog), findsNothing);
    });

    testWidgets('tells when the meme cannot be deleted', (tester) async {
      await pumpAndPress(tester);
      actions.fails = true;
      await tester.tap(find.text('删除'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('删除'));
      await tester.pumpAndSettle();

      expect(find.text('操作失败：Bad state: read only'), findsOneWidget);
    });
  });
}

class _RecordingActions extends Fake implements PackActions {
  final calls = <String>[];
  bool fails = false;

  @override
  Future<void> shareMeme(String packId, Meme meme) async =>
      calls.add('share ${meme.id} of $packId');

  @override
  Future<void> deleteMeme(String packId, String memeId) async {
    if (fails) throw StateError('read only');
    calls.add('delete $memeId of $packId');
  }
}

class _BrokenShare extends MemeShareService {
  @override
  Future<bool> share(Meme meme, File? file) =>
      throw StateError('no app to share with');
}
