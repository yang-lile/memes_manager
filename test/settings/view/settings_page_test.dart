import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:memes_manager/settings/model/app_settings.dart';
import 'package:memes_manager/settings/view/settings_page.dart';

import '../../helpers/helpers.dart';

void main() {
  late MemorySettingsStore store;
  late FakeAppCache cache;

  Future<void> pumpSettings(
    WidgetTester tester, [
    AppSettings settings = const AppSettings(),
    FakeAppCache? withCache,
  ]) async {
    store = MemorySettingsStore(settings);
    cache = withCache ?? FakeAppCache();
    await tester.pumpApp(
      Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => showSettings(context),
            child: const Text('open'),
          ),
        ),
      ),
      settings: store,
      cache: cache,
    );
    await tester.tap(find.text('open'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  group('the default author', () {
    testWidgets('is not set at first', (tester) async {
      await pumpSettings(tester);

      expect(find.text('设置'), findsOneWidget);
      expect(find.text('默认作者名'), findsOneWidget);
      expect(find.text('未设置'), findsOneWidget);
    });

    testWidgets('can be set, and is saved', (tester) async {
      await pumpSettings(tester);

      await tester.tap(find.text('默认作者名'));
      await tester.pumpAndSettle();
      expect(find.text('新建表情包组时不填作者，就用这个名字'), findsOneWidget);
      await tester.enterText(find.byType(TextField), ' 小李 ');
      await tester.tap(find.text('保存'));
      await tester.pumpAndSettle();

      expect(find.text('小李'), findsOneWidget);
      expect(store.saved.author, '小李');
    });

    testWidgets('is set from the keyboard as well', (tester) async {
      await pumpSettings(tester, const AppSettings(author: '小李'));

      await tester.tap(find.text('默认作者名'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(TextField, '小李'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      expect(find.text('未设置'), findsOneWidget);
      expect(store.saved.author, isNull);
    });

    testWidgets('stays as it is when the dialog is cancelled', (tester) async {
      await pumpSettings(tester, const AppSettings(author: '小李'));

      await tester.tap(find.text('默认作者名'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '别人');
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();

      expect(find.text('小李'), findsOneWidget);
      expect(store.saved.author, '小李');
    });
  });

  group('the layout of memes', () {
    bool isSelected(WidgetTester tester, String label) => tester
        .getSemantics(find.bySemanticsLabel(label))
        .flagsCollection
        .isSelected
        .toBoolOrNull()!;

    testWidgets('shows every layout, drawn, with the chosen one', (
      tester,
    ) async {
      await pumpSettings(tester);

      expect(find.text('表情排列'), findsOneWidget);
      for (final label in ['卡片', '贴纸', '相册', '瀑布流']) {
        expect(find.text(label), findsOneWidget);
      }
      expect(
        find.byWidgetPredicate(
          (widget) => widget is CustomPaint && widget.painter is LayoutSketch,
        ),
        findsNWidgets(4),
      );
      expect(isSelected(tester, '卡片'), isTrue);
      expect(isSelected(tester, '贴纸'), isFalse);
      expect(find.byIcon(Icons.check_circle), findsOneWidget);
      expect(find.textContaining('每个表情一张圆角卡片'), findsOneWidget);
    });

    testWidgets('is chosen with a tap, and saved', (tester) async {
      await pumpSettings(tester);

      for (final (label, layout, hint) in [
        ('贴纸', MemeLayout.stickers, '像聊天软件的表情面板'),
        ('相册', MemeLayout.photos, '会被裁掉边'),
        ('瀑布流', MemeLayout.masonry, '保持原来的长宽比例'),
        ('卡片', MemeLayout.cards, '留有间距'),
      ]) {
        await tester.ensureVisible(find.text(label));
        await tester.pumpAndSettle();
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();

        expect(store.saved.memeLayout, layout);
        expect(isSelected(tester, label), isTrue);
        // Told above the drawings, under the name of the setting.
        await tester.drag(find.byType(Scrollable).first, const Offset(0, 1000));
        await tester.pumpAndSettle();
        expect(find.textContaining(hint), findsOneWidget);
      }
    });
  });

  group('the cache', () {
    Future<void> showCache(WidgetTester tester) async {
      await tester.scrollUntilVisible(
        find.text('清理缓存'),
        100,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
    }

    bool canClear(WidgetTester tester) =>
        tester.widget<ListTile>(find.widgetWithText(ListTile, '清理缓存')).enabled;

    testWidgets('says how much room it takes', (tester) async {
      await pumpSettings(
        tester,
        const AppSettings(),
        FakeAppCache(3 * 1024 * 1024),
      );
      await showCache(tester);

      expect(find.text('存储'), findsOneWidget);
      expect(find.text('占用 3.0 MB，表情包不受影响'), findsOneWidget);
      expect(canClear(tester), isTrue);
    });

    testWidgets('cannot be cleared before it is measured', (tester) async {
      final slow = _SlowCache();
      await pumpSettings(tester, const AppSettings(), slow);
      await showCache(tester);

      expect(find.text('正在计算…'), findsOneWidget);
      expect(canClear(tester), isFalse);

      slow.measured.complete(0);
      await tester.pumpAndSettle();
      expect(find.text('没有缓存'), findsOneWidget);
    });

    testWidgets('is cleared with a tap, pictures in memory too', (
      tester,
    ) async {
      await pumpSettings(tester, const AppSettings(), FakeAppCache(2048));
      await showCache(tester);
      final images = PaintingBinding.instance.imageCache;

      await tester.tap(find.text('清理缓存'));
      await tester.pumpAndSettle();

      expect(cache.cleared, 1);
      expect(images.currentSize, 0);
      expect(find.text('已清理 2 KB'), findsOneWidget);
      expect(find.text('没有缓存'), findsOneWidget);
      expect(canClear(tester), isFalse);
    });
  });

  test('a drawing is redrawn only when it would look different', () {
    final light = ColorScheme.fromSeed(seedColor: Colors.orange);
    final dark = ColorScheme.fromSeed(
      seedColor: Colors.orange,
      brightness: Brightness.dark,
    );
    final sketch = LayoutSketch(MemeLayout.cards, light);

    expect(
      sketch.shouldRepaint(LayoutSketch(MemeLayout.cards, light)),
      isFalse,
    );
    expect(
      sketch.shouldRepaint(LayoutSketch(MemeLayout.photos, light)),
      isTrue,
    );
    expect(sketch.shouldRepaint(LayoutSketch(MemeLayout.cards, dark)), isTrue);
  });
}

/// A cache that takes its time to be measured.
class _SlowCache extends FakeAppCache {
  final measured = Completer<int>();

  @override
  Future<int> size() => measured.future;
}
