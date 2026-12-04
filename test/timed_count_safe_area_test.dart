import 'package:eoq_calculator/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets(
    'Timed actions stay visible and tappable above bottom navigation',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 456);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetPadding);
      addTearDown(tester.view.resetViewPadding);

      await tester.pumpWidget(
        const MaterialApp(
          home: CountScreen(
            dirA: 'Northbound',
            dirB: 'Southbound',
            road: '',
            mins: 5,
          ),
        ),
      );

      final cancel = find.widgetWithText(OutlinedButton, 'Cancel');
      final undo = find.widgetWithText(OutlinedButton, 'Undo last');
      expect(tester.getRect(cancel).bottom, 456 - 40);
      expect(tester.getRect(undo).bottom, 456 - 40);

      const bottomInset = 48.0;
      tester.view.viewPadding = const FakeViewPadding(bottom: bottomInset);
      tester.view.padding = const FakeViewPadding(bottom: bottomInset);
      await tester.pump();

      final cancelRect = tester.getRect(cancel);
      final undoRect = tester.getRect(undo);
      expect(cancelRect.bottom, 456 - bottomInset - 8);
      expect(undoRect.bottom, cancelRect.bottom);
      expect(cancelRect.right, lessThan(undoRect.left));
      expect(cancelRect.height, greaterThanOrEqualTo(60));
      expect(undoRect.height, greaterThanOrEqualTo(60));

      final cyclist = find.text('Cyclist').first;
      await tester.ensureVisible(cyclist);
      await tester.tap(cyclist);
      await tester.pump();
      expect(inProgress!.cyclistsA, 1);
      expect(tester.getRect(undo), undoRect);

      await tester.tapAt(Offset(undoRect.center.dx, undoRect.bottom - 4));
      await tester.pump();
      expect(inProgress!.cyclistsA, 0);

      await tester.tapAt(Offset(cancelRect.center.dx, cancelRect.bottom - 4));
      await tester.pumpAndSettle();
      expect(find.text('Cancel vehicle count?'), findsOneWidget);
      await tester.tap(find.text('Keep counting'));
      await tester.pumpAndSettle();
      expect(cancel, findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
