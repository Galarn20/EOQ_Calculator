import 'dart:io';

import 'package:eoq_calculator/main.dart' as app;
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('EOQ opens and calculates a manual count', (tester) async {
    await app.main();
    await tester.pump();
    // The splash timer can be pending even when no frame is scheduled.
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();

    Future<void> tapLabel(String label) async {
      final target = find.text(label);
      if (target.evaluate().isEmpty) {
        await tester.scrollUntilVisible(target, 150);
      }
      await tester.ensureVisible(target);
      await tester.tap(target);
      await tester.pumpAndSettle();
    }

    if (find.text('I Understand & Agree').evaluate().isNotEmpty) {
      await tapLabel('I Understand & Agree');
    }
    expect(find.text('Count setup'), findsOneWidget);
    await tapLabel('Enter counts manually');
    expect(find.text('Manual count'), findsOneWidget);

    Future<Finder> rowField(String label, int direction) async {
      final title = find.text(label);
      if (title.evaluate().isEmpty) {
        await tester.scrollUntilVisible(title, 150);
      }
      final row = find
          .ancestor(of: find.text(label), matching: find.byType(Row))
          .first;
      return find
          .descendant(of: row, matching: find.byType(TextField))
          .at(direction);
    }

    Future<void> enter(Finder field, String value) async {
      if (field.evaluate().isEmpty) {
        await tester.scrollUntilVisible(field, 150);
      }
      await tester.ensureVisible(field);
      await tester.enterText(field, value);
      await tester.pumpAndSettle();
    }

    await enter(await rowField('Car', 0), '8');
    await enter(await rowField('Road train / B-double', 1), '3');
    await enter(await rowField('Cyclist', 1), '4');
    await tapLabel('Continue to calculate');
    await enter(
      find.byWidgetPredicate(
        (widget) =>
            widget is TextField &&
            widget.decoration?.labelText == 'Worksite length, TC to TC (m)',
      ),
      '250',
    );
    await tapLabel('Calculate');
    final record = app.history.last;
    expect(record.cyclistsB, 4);
    expect(record.result?.queueMax, 115.5);
    final queue = find.text('115.5 m');
    if (queue.evaluate().isEmpty) {
      await tester.scrollUntilVisible(queue, 150);
    }
    await tester.ensureVisible(queue.first);
    await tester.pumpAndSettle();
    expect(queue, findsWidgets);
    expect(tester.takeException(), isNull);
    final screenshot = await binding.takeScreenshot('eoq-results');
    await File('/eoq-results.png').writeAsBytes(screenshot);
  });
}
