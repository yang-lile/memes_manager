import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:memes_manager/home/riverpod/memes_packages_riverpod.dart';
import 'package:memes_manager/home/view/home_page.dart';
import 'package:memes_manager/home/view/memes_grid_view.dart';

import '../../helpers/helpers.dart';

void main() {
  group('home page', () {
    testWidgets('with 0 data', (tester) async {
      final list = [imagePack('packageName', 0)];
      await tester.pumpApp(
        // Built at run time so that coverage sees the constructor.
        // ignore: prefer_const_constructors
        HomePage(),
        overrides: [
          getMemesPackagesRiverpodProvider.overrideWith((ref) => list),
        ],
      );
      expect(find.byType(HomeView), findsOneWidget);
      expect(find.byType(Image), findsNothing);
    });
    testWidgets('with some meme data', (tester) async {
      final list = [imagePack('packageName', 3)];
      await tester.pumpApp(
        const HomePage(),
        overrides: [
          getMemesPackagesRiverpodProvider.overrideWith(
            (ref) => Future.syncValue(list),
          ),
        ],
      );
      // loading...
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      // waitting loading.
      await tester.pumpAndSettle();
      // has data!
      expect(find.byType(HomeView), findsOneWidget);
      expect(find.byType(Image), findsNWidgets(3));
    });
    testWidgets('with some meme package data', (tester) async {
      final list = [
        imagePack('packageName1', 1),
        imagePack('packageName2', 2),
        imagePack('packageName3', 3),
      ];
      await tester.pumpApp(
        const HomePage(),
        overrides: [
          getMemesPackagesRiverpodProvider.overrideWith(
            (ref) => Future.syncValue(list),
          ),
        ],
      );
      // loading...
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      // waitting loading.
      await tester.pumpAndSettle();
      // has data!
      expect(find.byType(MemesGridView), findsOneWidget);
      expect(find.text('packageName1'), findsOneWidget);
      expect(find.text('packageName2'), findsOneWidget);
      expect(find.text('packageName3'), findsOneWidget);
      expect(find.byType(Image), findsNWidgets(1));

      // scoll to second page
      await tester.fling(find.byType(TabBarView), const Offset(-200, 0), 1500);
      await tester.pumpAndSettle();
      expect(find.byType(Image), findsNWidgets(2));

      await tester.fling(find.byType(TabBarView), const Offset(-200, 0), 1500);
      await tester.pumpAndSettle();
      expect(find.byType(Image), findsNWidgets(3));
    });
  });
}
