import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:memes_manager/home/widgets/action_menu.dart';

import '../../helpers/helpers.dart';

void main() {
  late List<String> chosen;

  Future<void> pumpMenu(
    WidgetTester tester, {
    bool enabled = true,
    bool tonal = false,
  }) async {
    chosen = [];
    await tester.pumpApp(
      Scaffold(
        body: Center(
          child: ActionMenuButton(
            tooltip: 'more',
            icon: Icons.more_horiz,
            enabled: enabled,
            tonal: tonal,
            actions: [
              MenuAction(
                icon: Icons.edit_outlined,
                label: 'rename',
                onSelected: () => chosen.add('rename'),
              ),
              const MenuAction(
                icon: Icons.save_alt,
                label: 'save',
                onSelected: null,
              ),
              MenuAction(
                icon: Icons.delete_outline,
                label: 'delete',
                onSelected: () => chosen.add('delete'),
                destructive: true,
                dividerAbove: true,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> open(WidgetTester tester) async {
    await tester.tap(find.byTooltip('more'));
    await tester.pumpAndSettle();
  }

  Color? colorOf(WidgetTester tester, String label) =>
      tester.widget<Text>(find.text(label)).style?.color;

  testWidgets('does what was chosen', (tester) async {
    await pumpMenu(tester);
    await open(tester);

    await tester.tap(find.text('delete'));
    await tester.pumpAndSettle();

    expect(chosen, ['delete']);
    expect(find.text('rename'), findsNothing);
  });

  testWidgets('sets apart and warns of what cannot be undone', (tester) async {
    await pumpMenu(tester);
    await open(tester);

    final colorScheme = Theme.of(tester.element(find.text('delete')))
        .colorScheme;
    expect(find.byType(PopupMenuDivider), findsOneWidget);
    expect(colorOf(tester, 'delete'), colorScheme.error);
    expect(colorOf(tester, 'rename'), isNull);
  });

  testWidgets('greys out what cannot be done right now', (tester) async {
    await pumpMenu(tester);
    await open(tester);

    await tester.tap(find.text('save'));
    await tester.pumpAndSettle();

    expect(chosen, isEmpty);
    expect(colorOf(tester, 'save'), isNot(colorOf(tester, 'rename')));
    // The menu stays, waiting for a choice that can be made.
    expect(find.text('rename'), findsOneWidget);
  });

  testWidgets('closes on the back button without doing anything', (
    tester,
  ) async {
    await pumpMenu(tester);
    await open(tester);

    await tester.pageBack().catchError((_) async {
      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      await navigator.maybePop();
    });
    await tester.pumpAndSettle();

    expect(find.text('rename'), findsNothing);
    expect(chosen, isEmpty);
  });

  testWidgets('does not open while disabled', (tester) async {
    await pumpMenu(tester, enabled: false);
    await open(tester);

    expect(find.text('rename'), findsNothing);
  });

  testWidgets('stands out on a tonal background when asked to', (tester) async {
    await pumpMenu(tester, tonal: true);

    final button = tester.widget<IconButton>(find.byType(IconButton));
    final colorScheme = Theme.of(tester.element(find.byType(IconButton)))
        .colorScheme;
    expect(
      button.style?.backgroundColor?.resolve({}),
      colorScheme.secondaryContainer,
    );
  });
}
