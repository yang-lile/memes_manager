import 'package:flutter/gestures.dart' show kLongPressTimeout;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:memes_manager/home/view/sort_memes_page.dart';
import 'package:memes_manager/memes_package/model/meme_pack.dart';

import '../../helpers/helpers.dart';

void main() {
  /// What sorting handed back: an order, or `null` for backing out.
  late List<List<String>?> results;

  Future<void> openSorting(WidgetTester tester, MemePack pack) async {
    results = [];
    await tester.pumpApp(
      Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () async =>
                results.add(await showSortMemes(context, pack: pack)),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  Finder tile(String id) => find.byKey(ValueKey(id));

  /// Picks [from] up with a long press and drops it where [to] is.
  Future<void> drag(WidgetTester tester, String from, String to) async {
    final gesture = await tester.startGesture(tester.getCenter(tile(from)));
    await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
    await gesture.moveTo(tester.getCenter(tile(to)));
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();
  }

  bool canFinish(WidgetTester tester) =>
      tester.widget<TextButton>(find.widgetWithText(TextButton, '完成')).enabled;

  final cats = imagePack('cats', 4);

  testWidgets('says how to sort, and has nothing to save at first', (
    tester,
  ) async {
    await openSorting(tester, cats);

    expect(find.text('排序'), findsOneWidget);
    expect(find.text('长按表情，拖到想要的位置'), findsOneWidget);
    expect(canFinish(tester), isFalse);
  });

  testWidgets('a long press and a drag move a meme', (tester) async {
    await openSorting(tester, cats);

    await drag(tester, 'cats-1.png', 'cats-3.png');
    expect(canFinish(tester), isTrue);
    await tester.tap(find.text('完成'));
    await tester.pumpAndSettle();

    expect(results, [
      ['cats-2.png', 'cats-3.png', 'cats-1.png', 'cats-4.png'],
    ]);
  });

  testWidgets('a meme can be moved back to the start', (tester) async {
    await openSorting(tester, cats);

    await drag(tester, 'cats-4.png', 'cats-1.png');
    await tester.tap(find.text('完成'));
    await tester.pumpAndSettle();

    expect(results, [
      ['cats-4.png', 'cats-1.png', 'cats-2.png', 'cats-3.png'],
    ]);
  });

  testWidgets('a picked up meme leaves a place for it, and is lifted', (
    tester,
  ) async {
    await openSorting(tester, cats);

    final gesture = await tester.startGesture(
      tester.getCenter(tile('cats-1.png')),
    );
    await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
    await tester.pumpAndSettle();

    // The meme under the finger, and a copy of it lifted with the finger.
    expect(
      find.descendant(
        of: find.byType(Transform),
        matching: find.byType(Material),
      ),
      findsWidgets,
    );
    await gesture.up();
    await tester.pumpAndSettle();
    expect(canFinish(tester), isFalse);
  });

  testWidgets('a quick tap moves nothing', (tester) async {
    await openSorting(tester, cats);

    await tester.tap(tile('cats-1.png'));
    await tester.pumpAndSettle();

    expect(canFinish(tester), isFalse);
  });

  testWidgets('a drop beside the grid lands at the nearest place', (
    tester,
  ) async {
    await openSorting(tester, cats);

    final gesture = await tester.startGesture(
      tester.getCenter(tile('cats-1.png')),
    );
    await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
    // Far to the right of the last meme, and below it.
    await gesture.moveTo(const Offset(790, 590));
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();
    await tester.tap(find.text('完成'));
    await tester.pumpAndSettle();

    expect(results.single!.last, 'cats-1.png');
  });

  testWidgets('scrolls while a meme is held near the bottom', (tester) async {
    tester.view.physicalSize = const Size(400, 500);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await openSorting(tester, imagePack('many', 40));

    final scrollable = tester.state<ScrollableState>(
      find.byType(Scrollable).last,
    );
    final gesture = await tester.startGesture(
      tester.getCenter(tile('many-1.png')),
    );
    await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
    await gesture.moveTo(const Offset(200, 480));
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    final scrolledDown = scrollable.position.pixels;

    expect(scrolledDown, greaterThan(0));

    // And back up near the top.
    await gesture.moveTo(const Offset(200, 140));
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(scrollable.position.pixels, lessThan(scrolledDown));

    // In the middle it holds still.
    await gesture.moveTo(const Offset(200, 300));
    await tester.pump(const Duration(milliseconds: 16));
    final held = scrollable.position.pixels;
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(scrollable.position.pixels, held);

    await gesture.up();
    await tester.pumpAndSettle();
  });

  group('closing', () {
    Future<void> close(WidgetTester tester) async {
      await tester.tap(find.byTooltip('关闭'));
      await tester.pumpAndSettle();
    }

    testWidgets('is at once when nothing was moved', (tester) async {
      await openSorting(tester, cats);

      await close(tester);

      expect(results, [null]);
    });

    testWidgets('asks first when an order would be lost', (tester) async {
      await openSorting(tester, cats);
      await drag(tester, 'cats-1.png', 'cats-2.png');

      await close(tester);
      expect(find.text('放弃修改？'), findsOneWidget);
      await tester.tap(find.text('继续编辑'));
      await tester.pumpAndSettle();
      expect(results, isEmpty);

      await close(tester);
      await tester.tap(find.text('放弃'));
      await tester.pumpAndSettle();
      expect(results, [null]);
      expect(find.byType(SortMemesPage), findsNothing);
    });
  });
}
