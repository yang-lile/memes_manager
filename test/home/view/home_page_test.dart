import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:memes_manager/home/riverpod/memes_packages_riverpod.dart';
import 'package:memes_manager/home/view/home_page.dart';
import 'package:memes_manager/home/view/memes_grid_view.dart';
import 'package:memes_manager/memes_package/model/meme_pack.dart';

import '../../helpers/helpers.dart';

void main() {
  group('home page', () {
    testWidgets('shows that packs are being loaded', (tester) async {
      final packs = Completer<List<MemePack>>();
      await tester.pumpApp(
        // Built at run time so that coverage sees the constructor.
        // ignore: prefer_const_constructors
        HomePage(),
        overrides: [
          getMemesPackagesRiverpodProvider.overrideWith((ref) => packs.future),
        ],
      );

      expect(find.byType(LoadingIndicator), findsOneWidget);
      expect(find.bySemanticsLabel('正在加载'), findsOneWidget);

      packs.complete([imagePack('cats', 3)]);
      await tester.pump();
      await tester.pump();

      expect(find.byType(LoadingIndicator), findsNothing);
      expect(find.byType(HomeView), findsOneWidget);
      expect(find.byType(MemeTile), findsNWidgets(3));
    });

    testWidgets('tells when packs cannot be loaded', (tester) async {
      await tester.pumpApp(
        const HomePage(),
        overrides: [
          getMemesPackagesRiverpodProvider.overrideWith(
            (ref) => throw StateError('disk gone'),
          ),
        ],
      );
      await tester.pump();

      expect(find.text('获取表情包错误！'), findsOneWidget);
      expect(find.text('Bad state: disk gone'), findsOneWidget);
      expect(find.byType(HomeView), findsNothing);
    });

    testWidgets('shows a pack per tab, one at a time', (tester) async {
      final packs = [
        imagePack('packageName1', 1),
        imagePack('packageName2', 2),
        imagePack('packageName3', 3),
      ];
      await tester.pumpApp(
        const HomePage(),
        overrides: [
          getMemesPackagesRiverpodProvider.overrideWith((ref) => packs),
        ],
      );
      await tester.pumpAndSettle();

      expect(find.byType(MemesGridView), findsOneWidget);
      for (final pack in packs) {
        expect(find.widgetWithText(Tab, pack.name), findsOneWidget);
      }
      expect(find.byType(MemeTile), findsNWidgets(1));

      await tester.fling(find.byType(TabBarView), const Offset(-200, 0), 1500);
      await tester.pumpAndSettle();
      expect(find.byType(MemeTile), findsNWidgets(2));

      await tester.fling(find.byType(TabBarView), const Offset(-200, 0), 1500);
      await tester.pumpAndSettle();
      expect(find.byType(MemeTile), findsNWidgets(3));
    });
  });
}
