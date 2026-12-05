import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novelforge/features/browser/widgets/blocked_prompt.dart';

void main() {
  Future<BuildContext> pumpHost(WidgetTester tester) async {
    late BuildContext context;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (inner) {
              context = inner;
              return const SizedBox.expand();
            },
          ),
        ),
      ),
    );
    return context;
  }

  testWidgets('offers the three choices and returns the one tapped', (
    tester,
  ) async {
    final context = await pumpHost(tester);
    BlockChoice? chosen;
    var answered = false;
    unawaited(
      showBlockedPrompt(
        context,
        message: 'Blocked a new window to ads.test',
      ).then((choice) {
        chosen = choice;
        answered = true;
      }),
    );
    await tester.pumpAndSettle();
    expect(find.text('Blocked a new window to ads.test'), findsOneWidget);
    expect(find.text('Always block'), findsOneWidget);
    expect(find.text('Block this time'), findsOneWidget);
    expect(find.text('Allow this time'), findsOneWidget);

    await tester.tap(find.text('Always block'));
    await tester.pumpAndSettle();
    expect(answered, isTrue);
    expect(chosen, BlockChoice.alwaysBlock);
    expect(find.text('Always block'), findsNothing);
  });

  testWidgets('goes away on its own and counts as blocking this time', (
    tester,
  ) async {
    final context = await pumpHost(tester);
    BlockChoice? chosen = BlockChoice.allowOnce;
    var answered = false;
    unawaited(
      showBlockedPrompt(context, message: 'Blocked a redirect to x.test').then((
        choice,
      ) {
        chosen = choice;
        answered = true;
      }),
    );
    await tester.pumpAndSettle();
    expect(find.text('Allow this time'), findsOneWidget);
    await tester.pump(blockedPromptDuration);
    await tester.pumpAndSettle();
    expect(find.text('Allow this time'), findsNothing);
    expect(answered, isTrue);
    expect(chosen, isNull);
  });
}
