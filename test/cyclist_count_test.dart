import 'dart:ui' as ui;

import 'package:eoq_calculator/main.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

List<num> resultValues(CalcResult result) => [
  result.queueA,
  result.queueB,
  result.queueMax,
  result.clearSecs,
  result.totalClearSecs,
  result.overBySecs,
];

Future<void> openScreen(WidgetTester tester, Widget screen) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pumpWidget(MaterialApp(home: screen));
  await tester.pump();
}

Future<void> enterAndCalculate(WidgetTester tester) async {
  final length = find.byWidgetPredicate(
    (widget) =>
        widget is TextField &&
        widget.decoration?.labelText == 'Worksite length, TC to TC (m)',
  );
  await tester.ensureVisible(length);
  await tester.enterText(length, '250');
  final calculateButton = find.text('Calculate');
  await tester.ensureVisible(calculateButton);
  await tester.tap(calculateButton);
  await tester.pumpAndSettle();
  expect(history.last.result, isNotNull);
}

Finder manualField(String label, int direction) {
  final row = find
      .ancestor(of: find.text(label), matching: find.byType(Row))
      .first;
  return find
      .descendant(of: row, matching: find.byType(TextField))
      .at(direction);
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    history.clear();
    inProgress = null;
  });

  testWidgets(
    'Timed cyclists persist, undo by direction, and leave results unchanged',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(800, 1500));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      Future<CountRecord> runCount({required bool cyclists}) async {
        CountScreen screen([InProgress? resume]) => CountScreen(
          dirA: 'Northbound',
          dirB: 'Southbound',
          road: '',
          mins: 5,
          resume: resume,
        );
        await openScreen(tester, screen());
        await tester.tap(find.text('Car').first);
        await tester.tap(find.text('Articulated truck').last);
        await tester.pump();
        if (cyclists) {
          await tester.tap(find.text('Cyclist').first);
          await tester.tap(find.text('Cyclist').last);
          await tester.tap(find.text('Cyclist').last);
          await tester.pump();

          await loadInProgress();
          expect(inProgress!.cyclistsA, 1);
          expect(inProgress!.cyclistsB, 2);
          await openScreen(tester, screen(inProgress));
          await tester.tap(find.text('Undo last'));
          await tester.pump();
          expect(inProgress!.cyclistsA, 1);
          expect(inProgress!.cyclistsB, 1);
        }
        expect(find.text('Total: 1'), findsNWidgets(2));
        final saved = inProgress!;

        // Resume an elapsed count without waiting five minutes of wall time.
        await openScreen(
          tester,
          screen(
            InProgress(
              saved.dirA,
              saved.dirB,
              saved.roadName,
              saved.mins,
              DateTime.now().subtract(const Duration(seconds: 1)),
              saved.countsA,
              saved.countsB,
              saved.undoStack,
              cyclistsA: saved.cyclistsA,
              cyclistsB: saved.cyclistsB,
            ),
          ),
        );
        await tester.tap(find.text('Calculate'));
        await tester.pumpAndSettle();
        await enterAndCalculate(tester);
        expect(find.text('Cyclists (informational)'), findsOneWidget);
        return history.last;
      }

      final baseline = await runCount(cyclists: false);
      final withCyclists = await runCount(cyclists: true);
      expect(withCyclists.countsA, baseline.countsA);
      expect(withCyclists.countsB, baseline.countsB);
      expect([withCyclists.cyclistsA, withCyclists.cyclistsB], [1, 1]);
      expect(resultValues(baseline.result!).take(3), [5.5, 27.5, 27.5]);
      expect(
        resultValues(withCyclists.result!),
        resultValues(baseline.result!),
      );
      await loadHistory();
      expect([history.last.cyclistsA, history.last.cyclistsB], [1, 1]);
    },
  );

  testWidgets('Manual cyclists are editable and leave results unchanged', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(800, 1500));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    ManualEntryScreen screen([CountRecord? existing]) => ManualEntryScreen(
      dirA: 'Northbound',
      dirB: 'Southbound',
      road: '',
      existingRecord: existing,
    );

    Future<CountRecord> enterManualCount({required bool cyclists}) async {
      await openScreen(tester, screen());
      await tester.enterText(manualField('Car', 0), '8');
      await tester.enterText(manualField('Road train / B-double', 1), '3');
      if (cyclists) {
        await tester.enterText(manualField('Cyclist', 0), '12');
        await tester.enterText(manualField('Cyclist', 1), '4');
      }
      await tester.tap(find.text('Continue to calculate'));
      await tester.pumpAndSettle();
      await enterAndCalculate(tester);
      return history.last;
    }

    final baseline = await enterManualCount(cyclists: false);
    final record = await enterManualCount(cyclists: true);
    expect([baseline.cyclistsA, baseline.cyclistsB], [0, 0]);
    expect([record.cyclistsA, record.cyclistsB], [12, 4]);
    expect(record.countsA, baseline.countsA);
    expect(record.countsB, baseline.countsB);
    expect(resultValues(baseline.result!).take(3), [65, 115.5, 115.5]);
    expect(resultValues(record.result!), resultValues(baseline.result!));
    final summary = find.text('Cyclists (informational)');
    expect(summary, findsOneWidget);
    final exportBoundary = find.ancestor(
      of: summary,
      matching: find.byWidgetPredicate(
        (widget) =>
            widget is RepaintBoundary &&
            widget.key is GlobalKey &&
            widget.child is Container,
      ),
    );
    final boundary = tester.renderObject<RenderRepaintBoundary>(exportBoundary);
    final png = await tester.runAsync(() async {
      final image = await boundary.toImage();
      try {
        return await image.toByteData(format: ui.ImageByteFormat.png);
      } finally {
        image.dispose();
      }
    });
    expect(png?.getUint32(0), 0x89504e47);

    await openScreen(tester, screen(record));
    expect(
      tester.widget<TextField>(manualField('Cyclist', 0)).controller!.text,
      '12',
    );
    expect(
      tester.widget<TextField>(manualField('Cyclist', 1)).controller!.text,
      '4',
    );
    await tester.enterText(manualField('Cyclist', 1), '7');
    await tester.tap(find.text('Continue to calculate'));
    await tester.pumpAndSettle();
    expect([record.cyclistsA, record.cyclistsB], [12, 7]);
    expect(resultValues(record.result!), resultValues(baseline.result!));
  });

  test('Older history records default each cyclist tally to zero', () {
    final record = CountRecord(
      DateTime(2026),
      'North',
      'South',
      5,
      [1, 0, 0, 0, 0],
      [0, 0, 0, 0, 0],
    );
    final legacy = recordToMap(record);
    expect(legacy.containsKey('cyclistsA'), isFalse);
    final restored = recordFromMap(legacy);
    expect([restored.cyclistsA, restored.cyclistsB], [0, 0]);
    expect(restored.countsA, record.countsA);
  });
}
