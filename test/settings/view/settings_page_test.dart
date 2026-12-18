import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:memes_manager/settings/model/app_settings.dart';
import 'package:memes_manager/settings/view/settings_page.dart';

import '../../helpers/helpers.dart';

void main() {
  late MemorySettingsStore store;

  Future<void> pumpSettings(
    WidgetTester tester, [
    AppSettings settings = const AppSettings(),
  ]) async {
    store = MemorySettingsStore(settings);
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
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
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
        expect(find.textContaining(hint), findsOneWidget);
      }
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
