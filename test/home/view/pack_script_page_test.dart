import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:memes_manager/home/view/pack_script_page.dart';

import '../../helpers/helpers.dart';

void main() {
  /// What the editor handed back: a script, or `null` for backing out.
  late List<String?> results;

  Future<void> openEditor(WidgetTester tester, String script) async {
    results = [];
    await tester.pumpApp(
      Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () async => results.add(
              await showPackScriptEditor(context, script: script),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  Future<void> write(WidgetTester tester, String script) async {
    await tester.enterText(find.byType(TextField), script);
    await tester.pump();
  }

  Future<void> save(WidgetTester tester) async {
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
  }

  bool canSave(WidgetTester tester) =>
      tester.widget<TextButton>(find.widgetWithText(TextButton, '保存')).enabled;

  testWidgets('shows the script there is, and says what a script is for', (
    tester,
  ) async {
    await openEditor(tester, 'return {}');

    expect(find.text('规则脚本'), findsOneWidget);
    expect(find.textContaining('check(meme, pack)'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'return {}'), findsOneWidget);
    // Nothing to save yet, and no example over what is already written.
    expect(canSave(tester), isFalse);
    expect(find.text('插入示例'), findsNothing);
  });

  testWidgets('hands back a script that runs', (tester) async {
    await openEditor(tester, '');

    await write(tester, 'return { check = function() end }');
    expect(canSave(tester), isTrue);
    await save(tester);

    expect(results, ['return { check = function() end }']);
    expect(find.byType(PackScriptPage), findsNothing);
  });

  testWidgets('offers an example to start from, which runs as it is', (
    tester,
  ) async {
    await openEditor(tester, '');
    expect(find.text('还没有规则'), findsOneWidget);

    await tester.tap(find.text('插入示例'));
    await tester.pump();
    expect(find.text('插入示例'), findsNothing);
    await save(tester);

    expect(results, [exampleScript]);
  });

  testWidgets('rules can be taken away by saving nothing', (tester) async {
    await openEditor(tester, 'return {}');

    await write(tester, '');
    await save(tester);

    expect(results, ['']);
  });

  testWidgets('keeps a script that does not run, and tells what is wrong', (
    tester,
  ) async {
    await openEditor(tester, '');

    await write(tester, 'return {\n  check = function(\n}');
    await save(tester);

    expect(results, isEmpty);
    expect(find.byType(PackScriptPage), findsOneWidget);
    expect(find.textContaining('第 3 行：'), findsOneWidget);
    expect(find.byIcon(Icons.error_outline), findsOneWidget);

    // The complaint goes away once the author works on it.
    await write(tester, 'return 3');
    expect(find.byIcon(Icons.error_outline), findsNothing);
    await save(tester);
    expect(find.text('脚本要返回一个表'), findsOneWidget);

    await write(tester, 'return {}');
    await save(tester);
    expect(results, ['return {}']);
  });

  group('closing', () {
    Future<void> close(WidgetTester tester) async {
      await tester.tap(find.byTooltip('关闭'));
      await tester.pumpAndSettle();
    }

    testWidgets('is at once when nothing was changed', (tester) async {
      await openEditor(tester, 'return {}');

      await close(tester);

      expect(results, [null]);
      expect(find.byType(AlertDialog), findsNothing);
    });

    testWidgets('asks first when work would be lost', (tester) async {
      await openEditor(tester, 'return {}');
      await write(tester, 'return { }');

      await close(tester);
      expect(find.text('放弃修改？'), findsOneWidget);
      expect(find.text('修改还没有保存。'), findsOneWidget);
      await tester.tap(find.text('继续编辑'));
      await tester.pumpAndSettle();

      expect(results, isEmpty);
      expect(find.widgetWithText(TextField, 'return { }'), findsOneWidget);

      await close(tester);
      await tester.tap(find.text('放弃'));
      await tester.pumpAndSettle();

      expect(results, [null]);
      expect(find.byType(PackScriptPage), findsNothing);
    });

    testWidgets('asks first for the back button too', (tester) async {
      await openEditor(tester, 'return {}');
      await write(tester, 'return { }');

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('放弃修改？'), findsOneWidget);

      // Tapping beside the question is no answer: the work stays.
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();

      expect(results, isEmpty);
      expect(find.byType(PackScriptPage), findsOneWidget);
    });
  });
}
