import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:material_ui/material_ui.dart';
import 'package:eoq_calculator/main.dart';

Position createPos(double lat, double lng, double accuracy, double speed, {DateTime? time}) {
  return Position(
    latitude: lat,
    longitude: lng,
    timestamp: time ?? DateTime.now(),
    accuracy: accuracy,
    altitude: 0.0,
    altitudeAccuracy: 0.0,
    heading: 0.0,
    headingAccuracy: 0.0,
    speed: speed,
    speedAccuracy: 0.0,
  );
}

void main() {
  testWidgets('SetupScreen renders count setup', (WidgetTester tester) async {
    await tester.pumpWidget(const MaterialApp(home: SetupScreen()));
    expect(find.text('Count setup'), findsOneWidget);
  });

  group('GpsDistanceTracker unit tests', () {
    test('Short distance walking accumulates correctly', () {
      final tracker = GpsDistanceTracker();
      final baseTime = DateTime(2025, 1, 1, 12, 0, 0);

      final pos0 = createPos(0.0, 0.0, 3.0, 1.2, time: baseTime);
      tracker.start(pos0);

      double currentLat = 0.0;
      for (int i = 1; i <= 10; i++) {
        currentLat += 0.000027; // ~3m step
        final pos = createPos(currentLat, 0.0, 3.0, 1.2, time: baseTime.add(Duration(seconds: i * 2)));
        tracker.processPosition(pos);
      }

      expect(tracker.accumulatedDistance, greaterThan(25.0));
      expect(tracker.accumulatedDistance, lessThan(35.0));
      expect(tracker.statusMessage, equals('Measuring...'));
    });

    test('Stationary drift and shaking are filtered out by speed and accuracy', () {
      final tracker = GpsDistanceTracker();
      final baseTime = DateTime(2025, 1, 1, 12, 0, 0);

      final pos0 = createPos(0.0, 0.0, 5.0, 1.2, time: baseTime);
      tracker.start(pos0);

      for (int i = 1; i <= 20; i++) {
        final pos = createPos(0.00001, 0.0, 5.0, 0.1, time: baseTime.add(Duration(seconds: i)));
        tracker.processPosition(pos);
      }

      expect(tracker.accumulatedDistance, equals(0.0));
    });
  });
}
