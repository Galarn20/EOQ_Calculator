import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:webview_flutter/webview_flutter.dart';

// Entry point: loads saved history, any unfinished count and the settings from the phone, then starts the app.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await loadHistory();
  await loadInProgress();
  await loadSettings();
  runApp(const EndOfQueueApp());
}

// Link to the Google Form shown on the Feedback screen. Change it here if the form changes.
const String feedbackUrl =
    'https://docs.google.com/forms/d/e/1FAIpQLSfzprnyx3kPtx-0Ymb4rfDu-pm3AfexJo8EQyVvSTBoxgcZJQ/viewform';

// ---------- Settings (colour, background, text size) ----------
// Holds the three user settings: accent colour, light/dark/system background, text size.
class AppSettings {
  int accentIndex;
  int themeIndex; // 0 system, 1 light, 2 dark
  double textScale;
  AppSettings(this.accentIndex, this.themeIndex, this.textScale);
}

const List<Color> accentColors = [
  Color(0xFFFF9100),
  Color(0xFF448AFF),
  Color(0xFF00D9C0),
  Color(0xFF00E676),
  Color(0xFFD040FB),
  Color(0xFFFF5252),
  Color(0xFF607D8B),
  Color(0xFFFFEA00),
  Color(0xFFFF4081),
  Color(0xFFB07850),
  Color(0xFFD4AF37),
  Color(0xFFC0C0C0),
];
const List<String> themeNames = ['System', 'Light', 'Dark'];

final ValueNotifier<AppSettings> settings =
ValueNotifier(AppSettings(0, 0, 1.0));

// Writes the current settings to the phone so they survive closing the app.
Future<void> saveSettings() async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.setInt('set_accent', settings.value.accentIndex);
  await prefs.setInt('set_theme', settings.value.themeIndex);
  await prefs.setDouble('set_text', settings.value.textScale);
}

// Reads saved settings back from the phone at startup (defaults if none saved).
Future<void> loadSettings() async {
  final prefs = await SharedPreferences.getInstance();
  settings.value = AppSettings(
    prefs.getInt('set_accent') ?? 0,
    prefs.getInt('set_theme') ?? 0,
    prefs.getDouble('set_text') ?? 1.0,
  );
}

// The app shell: applies the saved accent colour, theme and text size to every screen.
class EndOfQueueApp extends StatelessWidget {
  const EndOfQueueApp({super.key});
  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<AppSettings>(
      valueListenable: settings,
      builder: (context, s, _) {
        final seed = accentColors[s.accentIndex];
        return MaterialApp(
          title: 'End of Queue Calculator',
          theme: ThemeData(
            useMaterial3: true,
            appBarTheme: const AppBarTheme(centerTitle: false, elevation: 0),
            filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            )),
            outlinedButtonTheme: OutlinedButtonThemeData(style: OutlinedButton.styleFrom(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              side: BorderSide(color: seed),
            )),
            inputDecorationTheme: InputDecorationTheme(
              filled: true,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
            colorScheme: ColorScheme.fromSeed(
              seedColor: seed,
            ).copyWith(
              primary: seed,
              primaryContainer: seed,
              secondary: seed,
              secondaryContainer: seed,
              onPrimary: Colors.black,
              onPrimaryContainer: Colors.black,
              onSecondary: Colors.black,
              onSecondaryContainer: Colors.black,
            ),
          ),
          darkTheme: ThemeData(
            useMaterial3: true,
            appBarTheme: const AppBarTheme(centerTitle: false, elevation: 0),
            filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            )),
            outlinedButtonTheme: OutlinedButtonThemeData(style: OutlinedButton.styleFrom(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              side: BorderSide(color: seed),
            )),
            inputDecorationTheme: InputDecorationTheme(
              filled: true,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
            colorScheme: ColorScheme.fromSeed(
              seedColor: seed,
              brightness: Brightness.dark,
            ).copyWith(
              primary: seed,
              primaryContainer: seed,
              secondary: seed,
              secondaryContainer: seed,
              onPrimary: Colors.black,
              onPrimaryContainer: Colors.black,
              onSecondary: Colors.black,
              onSecondaryContainer: Colors.black,
            ),
          ),
          themeMode: [
            ThemeMode.system,
            ThemeMode.light,
            ThemeMode.dark
          ][s.themeIndex],
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(s.textScale)),
            child: child!,
          ),
          home: const SplashScreen(),
        );
      },
    );
  }
}

// ---------- Constants from the Excel workbook (Single Rd- traffic count) ----------
const List<String> classNames = [
  'Car',
  'Car + trailer / Truck / Bus',
  'Articulated truck',
  'Road train / B-double',
  'Triple / Large combination',
];
const List<double> classLengths = [8.5, 22, 30.5, 39.5, 56.5];
const List<double> classClearSecs = [2.5, 15, 25, 35, 45];

// ---------- Data ----------
final List<CountRecord> history = [];

// One saved count: road, directions, duration, per-class counts, the calculator inputs and the result.
class CountRecord {
  final DateTime when;
  final String dirA;
  final String dirB;
  final int durationMins;
  final List<int> countsA;
  final List<int> countsB;
  String roadName;
  String stopText = '5';
  String lenText = '';
  String speedText = '';
  CalcResult? result;
  CountRecord(this.when, this.dirA, this.dirB, this.durationMins, this.countsA,
      this.countsB,
      {this.roadName = ''});
}

// The output of the queue calculation for one count.
class CalcResult {
  final double queueA, queueB, queueMax, clearSecs, totalClearSecs;
  final int overBySecs;
  CalcResult(this.queueA, this.queueB, this.queueMax, this.clearSecs,
      this.totalClearSecs, this.overBySecs);
}

// A count that has started but not finished, saved every tap
class InProgress {
  final String dirA, dirB, roadName;
  final int mins;
  final DateTime endsAt;
  final List<int> countsA, countsB;
  final List<List<int>> undoStack;
  InProgress(this.dirA, this.dirB, this.roadName, this.mins, this.endsAt,
      this.countsA, this.countsB, this.undoStack);
}

InProgress? inProgress;

// ---------- Saving ----------
const String historyKey = 'eoq_history_v1';
const String progressKey = 'eoq_progress_v1';

Map<String, dynamic> recordToMap(CountRecord r) => {
  'when': r.when.toIso8601String(),
  'dirA': r.dirA,
  'dirB': r.dirB,
  'road': r.roadName,
  'stop': r.stopText,
  'len': r.lenText,
  'speed': r.speedText,
  'mins': r.durationMins,
  'countsA': r.countsA,
  'countsB': r.countsB,
  'result': r.result == null
      ? null
      : {
    'qA': r.result!.queueA,
    'qB': r.result!.queueB,
    'qMax': r.result!.queueMax,
    'clear': r.result!.clearSecs,
    'total': r.result!.totalClearSecs,
    'over': r.result!.overBySecs,
  },
};

CountRecord recordFromMap(Map<String, dynamic> m) {
  final r = CountRecord(
    DateTime.parse(m['when']),
    m['dirA'],
    m['dirB'],
    m['mins'],
    List<int>.from(m['countsA']),
    List<int>.from(m['countsB']),
    roadName: (m['road'] ?? '') as String,
  );
  r.stopText = (m['stop'] ?? '5') as String;
  r.lenText = (m['len'] ?? '') as String;
  r.speedText = (m['speed'] ?? '') as String;
  final res = m['result'];
  if (res != null) {
    r.result = CalcResult(
      (res['qA'] as num).toDouble(),
      (res['qB'] as num).toDouble(),
      (res['qMax'] as num).toDouble(),
      (res['clear'] as num).toDouble(),
      (res['total'] as num).toDouble(),
      res['over'] as int,
    );
  }
  return r;
}

Future<void> saveHistory() async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.setString(
      historyKey, jsonEncode(history.map(recordToMap).toList()));
}

Future<void> loadHistory() async {
  final prefs = await SharedPreferences.getInstance();
  final raw = prefs.getString(historyKey);
  if (raw == null) return;
  history.clear();
  for (final item in jsonDecode(raw)) {
    history.add(recordFromMap(Map<String, dynamic>.from(item)));
  }
}

Future<void> saveInProgress(InProgress? p) async {
  inProgress = p;
  final prefs = await SharedPreferences.getInstance();
  if (p == null) {
    await prefs.remove(progressKey);
    return;
  }
  await prefs.setString(
      progressKey,
      jsonEncode({
        'dirA': p.dirA,
        'dirB': p.dirB,
        'road': p.roadName,
        'mins': p.mins,
        'endsAt': p.endsAt.toIso8601String(),
        'countsA': p.countsA,
        'countsB': p.countsB,
        'undo': p.undoStack,
      }));
}

Future<void> loadInProgress() async {
  final prefs = await SharedPreferences.getInstance();
  final raw = prefs.getString(progressKey);
  if (raw == null) return;
  final m = jsonDecode(raw);
  inProgress = InProgress(
    m['dirA'],
    m['dirB'],
    (m['road'] ?? '') as String,
    m['mins'],
    DateTime.parse(m['endsAt']),
    List<int>.from(m['countsA']),
    List<int>.from(m['countsB']),
    (m['undo'] as List).map((e) => List<int>.from(e)).toList(),
  );
}

double queueLength(List<int> counts, int countMins, int stopMins) {
  double total = 0;
  for (int i = 0; i < 5; i++) {
    total += (stopMins / countMins * counts[i]).ceil() * classLengths[i];
  }
  return max(0, total - 3);
}

double heavyAllowance(List<int> counts, int countMins, int stopMins) {
  double total = 0;
  for (int i = 0; i < 5; i++) {
    if ((stopMins / countMins * counts[i]).ceil() > 0) {
      total += classClearSecs[i];
    }
  }
  return total;
}

CalcResult calculate(
    CountRecord r, int stopMins, double worksiteLenM, double speedKmh) {
  final qA = queueLength(r.countsA, r.durationMins, stopMins);
  final qB = queueLength(r.countsB, r.durationMins, stopMins);
  final qMax = max(qA, qB);
  final allow = max(heavyAllowance(r.countsA, r.durationMins, stopMins),
      heavyAllowance(r.countsB, r.durationMins, stopMins));
  final clear = ((qMax + worksiteLenM) / (speedKmh / 3.6)) + allow;
  final total = clear * 2;
  final over = max(0, (total - stopMins * 60).ceil());
  return CalcResult(qA, qB, qMax, clear, total, over);
}

// ---------- Screen 1: setup ----------
class SetupScreen extends StatefulWidget {
  const SetupScreen({super.key});
  @override
  State<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends State<SetupScreen> {
  static const pairs = {
    'North / South': ['Northbound', 'Southbound'],
    'East / West': ['Eastbound', 'Westbound'],
  };
  String pair = 'North / South';
  int mins = 5;
  final roadCtl = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkResume());
  }

  Future<void> _checkResume() async {
    final p = inProgress;
    if (p == null || !mounted) return;
    final resume = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        title: const Text('Unfinished count found'),
        content: Text(
            '${p.dirA} / ${p.dirB}: this count was interrupted when the app closed, so it has a gap and cannot be used. Restart it from zero?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Discard')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Restart')),
        ],
      ),
    );
    await saveInProgress(null);
    if (!mounted) return;
    if (resume == true) {
      Navigator.push(
          context,
          MaterialPageRoute(
              builder: (_) => CountScreen(
                  dirA: p.dirA,
                  dirB: p.dirB,
                  road: p.roadName,
                  mins: p.mins)));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('End of Queue Calculator'), actions: [
        IconButton(
          icon: const Icon(Icons.settings),
          onPressed: () => Navigator.push(context,
              MaterialPageRoute(builder: (_) => const SettingsScreen())),
        ),
        IconButton(
          icon: const Icon(Icons.history),
          onPressed: () => Navigator.push(context,
              MaterialPageRoute(builder: (_) => const HistoryScreen())),
        ),
      ]),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        const _SectionBanner(icon: Icons.alt_route, title: 'Count setup', subtitle: 'Configure your road and counting directions'),
        const SizedBox(height: 16),
        const Text(
          'How to use: pick the two directions you are counting, choose the count '
              'time, then press Start. Tap the vehicle class each time a vehicle '
              'passes. Use Undo for mistakes. When time runs out the count locks, '
              'then you can calculate the end of queue.',
        ),
        const SizedBox(height: 16),
        TextField(
            controller: roadCtl,
            decoration: const InputDecoration(
                labelText: 'Road name (optional)',
                border: OutlineInputBorder())),
        const SizedBox(height: 16),
        const _SectionBanner(icon: Icons.swap_horiz, title: 'Directions', subtitle: 'Direction selection is for labelling purposes only and does not affect calculations.'),
        const SizedBox(height: 8),
        SegmentedButton<String>(
          segments: pairs.keys
              .map((k) => ButtonSegment(value: k, label: Text(k)))
              .toList(),
          selected: {pair},
          onSelectionChanged: (s) => setState(() => pair = s.first),
        ),
        const SizedBox(height: 16),
        Text('Count duration: $mins min'),
        Slider(
          value: mins.toDouble(),
          min: 1,
          max: 15,
          divisions: 14,
          label: '$mins min',
          onChanged: (v) => setState(() => mins = v.round()),
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => CountScreen(
                dirA: pairs[pair]![0],
                dirB: pairs[pair]![1],
                road: roadCtl.text.trim(),
                mins: mins,
              ),
            ),
          ),
          child: const Padding(
            padding: EdgeInsets.all(12),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [Icon(Icons.play_arrow_rounded), SizedBox(width: 8), Flexible(child: Text('Start', style: TextStyle(fontSize: 22)))]),
          ),
        ),
        const SizedBox(height: 12),
        OutlinedButton(
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => ManualEntryScreen(
                dirA: pairs[pair]![0],
                dirB: pairs[pair]![1],
                road: roadCtl.text.trim(),
              ),
            ),
          ),
          child: const Padding(
            padding: EdgeInsets.all(10),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [Icon(Icons.edit_note), SizedBox(width: 8), Flexible(child: Text('Enter counts manually', style: TextStyle(fontSize: 18)))]),
          ),
        ),
        const SizedBox(height: 12),
        OutlinedButton(
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => const DistanceMeasureScreen(),
            ),
          ),
          child: const Padding(
            padding: EdgeInsets.all(10),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [Icon(Icons.straighten), SizedBox(width: 8), Flexible(child: Text('Measure Distance', style: TextStyle(fontSize: 18)))]),
          ),
        ),
      ]),
    );
  }
}

// ---------- GPS Distance Calculator Logic ----------
class GpsDistanceTracker {
  double accumulatedDistance = 0.0;
  bool isMeasuring = false;
  Position? anchorPosition;
  Position? currentPosition;
  String statusMessage = 'GPS warming up...';

  static const double maxAllowedAccuracy = 20.0; // meters
  static const double maxSpeedMs = 50.0; // ~180 km/h teleport threshold

  void start(Position? currentFix) {
    isMeasuring = true;
    currentPosition = currentFix;
    if (currentFix != null && currentFix.accuracy <= maxAllowedAccuracy) {
      anchorPosition = currentFix;
      statusMessage = 'Measuring...';
    } else {
      anchorPosition = null;
      statusMessage = 'Acquiring GPS fix...';
    }
  }

  void stop() {
    isMeasuring = false;
    anchorPosition = null;
    statusMessage = accumulatedDistance > 0 ? 'Paused' : 'Ready to measure';
  }

  void reset() {
    accumulatedDistance = 0.0;
    if (isMeasuring) {
      if (currentPosition != null && currentPosition!.accuracy <= maxAllowedAccuracy) {
        anchorPosition = currentPosition;
        statusMessage = 'Measuring...';
      } else {
        anchorPosition = null;
        statusMessage = 'Acquiring GPS fix...';
      }
    } else {
      anchorPosition = null;
      statusMessage = 'Ready to measure';
    }
  }

  void processPosition(Position newPos) {
    currentPosition = newPos;

    if (newPos.accuracy > maxAllowedAccuracy) {
      if (isMeasuring && anchorPosition == null) {
        statusMessage = 'Acquiring GPS fix...';
      } else if (isMeasuring) {
        statusMessage = 'Poor GPS accuracy (±${newPos.accuracy.round()} m)';
      } else {
        statusMessage = 'GPS warming up...';
      }
      return;
    }

    if (!isMeasuring) {
      if (statusMessage == 'GPS warming up...' || statusMessage == 'Checking location services...' || statusMessage == 'Initializing GPS...') {
        statusMessage = 'GPS ready';
      }
      return;
    }

    if (anchorPosition == null) {
      anchorPosition = newPos;
      statusMessage = 'Measuring...';
      return;
    }

    statusMessage = 'Measuring...';

    final double d = Geolocator.distanceBetween(
      anchorPosition!.latitude,
      anchorPosition!.longitude,
      newPos.latitude,
      newPos.longitude,
    );

    final double timeDiff =
        newPos.timestamp.difference(anchorPosition!.timestamp).inMilliseconds / 1000.0;

    // Filter impossible teleportation jumps (> 50 m/s = 180 km/h)
    if (timeDiff > 0 && (d / timeDiff) > maxSpeedMs) {
      return;
    }

    // Stationary filter: ignore location updates where reported speed is very low (< 0.3 m/s),
    // or where movement between fixes (d) is smaller than the current horizontal accuracy.
    if (newPos.speed < 0.3 || d < newPos.accuracy) {
      return;
    }

    // Adaptive noise threshold based on GPS accuracy:
    // Requires movement of at least 2.0 meters or 35% of GPS accuracy (capped at 5m).
    final double minThreshold = max(2.0, min(newPos.accuracy * 0.35, 5.0));

    if (d >= minThreshold) {
      accumulatedDistance += d;
      anchorPosition = newPos;
    }
  }
}

// ---------- Distance Measurement Screen (GPS) ----------
class DistanceMeasureScreen extends StatefulWidget {
  const DistanceMeasureScreen({super.key});

  @override
  State<DistanceMeasureScreen> createState() => _DistanceMeasureScreenState();
}

class _DistanceMeasureScreenState extends State<DistanceMeasureScreen> {
  final GpsDistanceTracker _tracker = GpsDistanceTracker();
  StreamSubscription<Position>? _positionStreamSubscription;

  bool _serviceEnabled = false;
  LocationPermission _permission = LocationPermission.denied;
  bool _isInitializing = true;

  @override
  void initState() {
    super.initState();
    _initGps();
  }

  Future<void> _initGps() async {
    setState(() {
      _isInitializing = true;
      _tracker.statusMessage = 'Checking location services...';
    });

    _serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!_serviceEnabled) {
      if (!mounted) return;
      setState(() {
        _isInitializing = false;
        _tracker.statusMessage = 'Location services disabled';
      });
      return;
    }

    _permission = await Geolocator.checkPermission();
    if (_permission == LocationPermission.denied) {
      _permission = await Geolocator.requestPermission();
      if (_permission == LocationPermission.denied) {
        if (!mounted) return;
        setState(() {
          _isInitializing = false;
          _tracker.statusMessage = 'Location permission denied';
        });
        return;
      }
    }

    if (_permission == LocationPermission.deniedForever) {
      if (!mounted) return;
      setState(() {
        _isInitializing = false;
        _tracker.statusMessage = 'Location permission permanently denied';
      });
      return;
    }

    _startListening();
  }

  void _startListening() {
    _positionStreamSubscription?.cancel();

    late final LocationSettings locationSettings;
    if (defaultTargetPlatform == TargetPlatform.android) {
      locationSettings = AndroidSettings(
        accuracy: LocationAccuracy.best,
        distanceFilter: 0,
        intervalDuration: const Duration(seconds: 1),
      );
    } else if (defaultTargetPlatform == TargetPlatform.iOS || defaultTargetPlatform == TargetPlatform.macOS) {
      locationSettings = AppleSettings(
        accuracy: LocationAccuracy.best,
        distanceFilter: 0,
        activityType: ActivityType.fitness,
      );
    } else {
      locationSettings = const LocationSettings(
        accuracy: LocationAccuracy.best,
        distanceFilter: 0,
      );
    }

    setState(() {
      _isInitializing = false;
      if (!_tracker.isMeasuring) {
        _tracker.statusMessage = _tracker.currentPosition != null && _tracker.currentPosition!.accuracy <= 20.0
            ? 'GPS ready'
            : 'GPS warming up...';
      }
    });

    _positionStreamSubscription = Geolocator.getPositionStream(
      locationSettings: locationSettings,
    ).listen(
      (Position position) {
        if (!mounted) return;
        setState(() {
          _tracker.processPosition(position);
        });
      },
      onError: (error) {
        if (!mounted) return;
        setState(() {
          _tracker.statusMessage = 'GPS error: $error';
        });
      },
    );
  }

  void _stopListening() {
    _positionStreamSubscription?.cancel();
    _positionStreamSubscription = null;
  }

  void _startMeasurement() {
    if (!_serviceEnabled || _permission == LocationPermission.denied || _permission == LocationPermission.deniedForever) {
      _initGps();
      return;
    }
    if (_positionStreamSubscription == null) {
      _startListening();
    }
    setState(() {
      _tracker.start(_tracker.currentPosition);
    });
  }

  void _stopMeasurement() {
    setState(() {
      _tracker.stop();
      _stopListening();
    });
  }

  void _resetMeasurement() {
    setState(() {
      _tracker.reset();
    });
  }

  @override
  void dispose() {
    _stopListening();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final int roundedDistance = _tracker.accumulatedDistance.round();

    final bool hasPermissionError =
        !_serviceEnabled || _permission == LocationPermission.denied || _permission == LocationPermission.deniedForever;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Measure Distance'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const _SectionBanner(
            icon: Icons.straighten,
            title: 'GPS Distance Tool',
            subtitle: 'Measure cumulative distance travelled in real time',
          ),
          const SizedBox(height: 24),
          Card(
            elevation: 2,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            color: scheme.surfaceContainerHigh,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 16),
              child: Column(
                children: [
                  Text(
                    'DISTANCE TRAVELLED',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 1.2,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 8),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      '$roundedDistance m',
                      style: TextStyle(
                        fontSize: 64,
                        fontWeight: FontWeight.bold,
                        color: scheme.primary,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  // Text(
                  //   'Debug: GPS: ${_tracker.accumulatedDistance.toStringAsFixed(1)}m | Accuracy: ±${(_tracker.currentPosition?.accuracy ?? 0).round()}m | Speed: ${(_tracker.currentPosition?.speed ?? 0).toStringAsFixed(1)} m/s',
                  //   style: TextStyle(
                  //     fontSize: 11,
                  //     fontFamily: 'monospace',
                  //     color: scheme.onSurfaceVariant,
                  //   ),
                  //   textAlign: TextAlign.center,
                  // ),
                  // const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: scheme.surface,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: scheme.outlineVariant),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _tracker.currentPosition != null && _tracker.currentPosition!.accuracy <= 20.0
                              ? Icons.gps_fixed
                              : Icons.gps_not_fixed,
                          size: 16,
                          color: _tracker.currentPosition != null && _tracker.currentPosition!.accuracy <= 20.0
                              ? Colors.green
                              : Colors.orange,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          _tracker.currentPosition != null && _tracker.currentPosition!.accuracy <= 50.0
                              ? 'Accuracy: ±${_tracker.currentPosition!.accuracy.round()} m'
                              : 'Accuracy: Searching for GPS...',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                            color: scheme.onSurface,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Status: ${_tracker.statusMessage}',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: _tracker.isMeasuring
                          ? scheme.primary
                          : (_tracker.statusMessage == 'GPS ready' ? Colors.green : scheme.onSurfaceVariant),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
          if (hasPermissionError) ...[
            Card(
              color: scheme.errorContainer,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    Text(
                      _tracker.statusMessage,
                      style: TextStyle(color: scheme.onErrorContainer, fontWeight: FontWeight.bold),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: () async {
                        if (!_serviceEnabled) {
                          await Geolocator.openLocationSettings();
                        } else if (_permission == LocationPermission.deniedForever) {
                          await Geolocator.openAppSettings();
                        } else {
                          await _initGps();
                        }
                      },
                      child: Text(
                        !_serviceEnabled
                            ? 'Open Location Settings'
                            : _permission == LocationPermission.deniedForever
                                ? 'Open App Settings'
                                : 'Grant Location Permission',
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
          ],
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: _tracker.isMeasuring || hasPermissionError || _isInitializing
                      ? null
                      : _startMeasurement,
                  icon: const Icon(Icons.play_arrow_rounded, size: 28),
                  label: const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Text('Start', style: TextStyle(fontSize: 18)),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: !_tracker.isMeasuring ? null : _stopMeasurement,
                  icon: const Icon(Icons.pause_rounded, size: 28),
                  label: const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Text('Stop', style: TextStyle(fontSize: 18)),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: (_tracker.accumulatedDistance == 0 && !_tracker.isMeasuring)
                ? null
                : _resetMeasurement,
            icon: const Icon(Icons.refresh_rounded),
            label: const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Text('Reset', style: TextStyle(fontSize: 18)),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------- Settings screen ----------
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  void _update(void Function(AppSettings s) change) {
    final s = settings.value;
    change(s);
    settings.value = AppSettings(s.accentIndex, s.themeIndex, s.textScale);
    saveSettings();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<AppSettings>(
      valueListenable: settings,
      builder: (context, s, _) => Scaffold(
        appBar: AppBar(title: const Text('Settings')),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          const Text('Accent colour',
              style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Wrap(alignment: WrapAlignment.center, spacing: 12, runSpacing: 12, children: [
            for (int i = 0; i < accentColors.length; i++)
              GestureDetector(
                onTap: () => _update((x) => x.accentIndex = i),
                child: CircleAvatar(
                  radius: 22,
                  backgroundColor: accentColors[i],
                  child: s.accentIndex == i
                      ? const Icon(Icons.check, color: Colors.white)
                      : null,
                ),
              ),
          ]),
          const SizedBox(height: 24),
          const Text('Background',
              style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          SegmentedButton<int>(
            segments: [
              for (int i = 0; i < 3; i++)
                ButtonSegment(value: i, label: Text(themeNames[i])),
            ],
            selected: {s.themeIndex},
            onSelectionChanged: (v) => _update((x) => x.themeIndex = v.first),
          ),
          const SizedBox(height: 24),
          Text('Text size: ${(s.textScale * 100).round()}%',
              style: const TextStyle(fontWeight: FontWeight.bold)),
          Slider(
            value: s.textScale,
            min: 0.8,
            max: 1.5,
            divisions: 14,
            label: '${(s.textScale * 100).round()}%',
            onChanged: (v) => _update((x) => s.textScale = v),
          ),
          TextButton(
            onPressed: () => _update((x) {
              x.accentIndex = 0;
              x.themeIndex = 0;
              x.textScale = 1.0;
            }),
            child: const Text('Reset to defaults'),
          ),
          const Divider(height: 32),
          const Text('Feedback',
              style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            icon: const Icon(Icons.feedback_outlined),
            label: const Text('Send a suggestion or report a bug'),
            onPressed: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => const FeedbackScreen())),
          ),
        ]),
      ),
    );
  }
}

// ---------- Feedback screen ----------
class FeedbackScreen extends StatefulWidget {
  const FeedbackScreen({super.key});
  @override
  State<FeedbackScreen> createState() => _FeedbackScreenState();
}

class _FeedbackScreenState extends State<FeedbackScreen> {
  late final WebViewController controller;
  bool loading = true;
  bool failed = false;

  @override
  void initState() {
    super.initState();
    controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(NavigationDelegate(
        onPageFinished: (_) => setState(() => loading = false),
        onWebResourceError: (e) {
          if (e.isForMainFrame ?? true) {
            setState(() {
              failed = true;
              loading = false;
            });
          }
        },
      ))
      ..loadRequest(Uri.parse(feedbackUrl));
  }

  void _retry() {
    setState(() {
      failed = false;
      loading = true;
    });
    controller.loadRequest(Uri.parse(feedbackUrl));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Feedback')),
      body: failed
          ? Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                    'The feedback form needs an internet connection. Check your signal or Wi-Fi and try again.',
                    textAlign: TextAlign.center),
                const SizedBox(height: 16),
                FilledButton(
                    onPressed: _retry, child: const Text('Try again')),
              ]),
        ),
      )
          : Stack(children: [
        WebViewWidget(controller: controller),
        if (loading) const Center(child: CircularProgressIndicator()),
      ]),
    );
  }
}

// ---------- Screen 2: counting ----------
class CountScreen extends StatefulWidget {
  final String dirA, dirB, road;
  final int mins;
  final InProgress? resume;
  const CountScreen(
      {super.key,
        required this.dirA,
        required this.dirB,
        required this.road,
        required this.mins,
        this.resume});
  @override
  State<CountScreen> createState() => _CountScreenState();
}

class _CountScreenState extends State<CountScreen> {
  List<int> countsA = List<int>.filled(5, 0);
  List<int> countsB = List<int>.filled(5, 0);
  List<List<int>> undoStack = [];
  late DateTime endsAt;
  int remaining = 0;
  Timer? timer;
  bool locked = false;
  bool confirmingCancel = false;
  bool discarding = false;
  CountRecord? record;

  @override
  void initState() {
    super.initState();
    final r = widget.resume;
    if (r != null) {
      countsA = List.of(r.countsA);
      countsB = List.of(r.countsB);
      undoStack = r.undoStack.map((e) => List<int>.of(e)).toList();
      endsAt = r.endsAt;
    } else {
      endsAt = DateTime.now().add(Duration(minutes: widget.mins));
      _persist();
    }
    _tick();
    if (!locked) {
      timer = Timer.periodic(const Duration(seconds: 1), (t) => _tick());
    }
  }

  void _persist() {
    saveInProgress(InProgress(widget.dirA, widget.dirB, widget.road,
        widget.mins, endsAt, List.of(countsA), List.of(countsB),
        undoStack.map((e) => List<int>.of(e)).toList()));
  }

  void _tick() {
    final left = endsAt.difference(DateTime.now()).inSeconds;
    setState(() {
      remaining = max(0, left);
      if (left <= 0 && !locked) _lock();
    });
  }

  void _lock() {
    timer?.cancel();
    locked = true;
    remaining = 0;
    record = CountRecord(DateTime.now(), widget.dirA, widget.dirB, widget.mins,
        List.of(countsA), List.of(countsB),
        roadName: widget.road);
    history.add(record!);
    saveHistory();
    saveInProgress(null);
  }

  void _add(int dir, int cls) {
    if (locked || discarding) return;
    setState(() {
      (dir == 0 ? countsA : countsB)[cls]++;
      undoStack.add([dir, cls]);
    });
    _persist();
  }

  Future<void> _confirmCancel() async {
    if (locked || confirmingCancel || discarding) return;
    confirmingCancel = true;
    final discard = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Cancel vehicle count?'),
        content: const Text('Your current vehicle count will be lost if you exit.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Keep counting'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Discard count'),
          ),
        ],
      ),
    );
    confirmingCancel = false;
    if (!mounted || discard != true || locked) return;
    timer?.cancel();
    setState(() => discarding = true);
    await saveInProgress(null);
    if (mounted) Navigator.pop(context);
  }

  void _undo() {
    if (locked || discarding || undoStack.isEmpty) return;
    setState(() {
      final u = undoStack.removeLast();
      (u[0] == 0 ? countsA : countsB)[u[1]]--;
    });
    _persist();
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  Widget _column(String title, List<int> counts, int dir) {
    final scheme = Theme.of(context).colorScheme;
    final accent = scheme.primary;
    final enabled = !locked && !discarding;
    return Expanded(
      child: Column(children: [
        Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
        Text('Total: ${counts.reduce((a, b) => a + b)}',
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
        for (int i = 0; i < 5; i++)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: SizedBox(
              width: double.infinity,
              height: 80,
              child: OutlinedButton(
                onPressed: enabled ? () => _add(dir, i) : null,
                style: OutlinedButton.styleFrom(
                  backgroundColor: scheme.surfaceContainerHigh,
                  foregroundColor: scheme.onSurface,
                  disabledForegroundColor: scheme.onSurface.withValues(alpha: 0.45),
                  side: BorderSide(color: enabled ? accent : scheme.outlineVariant),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                  elevation: enabled ? 2 : 0,
                  shadowColor: Colors.black38,
                ),
                child: Column(
                  children: [
                    Expanded(
                      child: Row(children: [
                        Expanded(child: CustomPaint(
                          painter: VehicleSilhouette(i, enabled ? Color.alphaBlend(accent.withValues(alpha: 0.65), scheme.onSurface) : scheme.outline),
                          child: const SizedBox.expand(),
                        )),
                        const SizedBox(width: 8),
                        Flexible(child: FittedBox(fit: BoxFit.scaleDown,
                          child: Text('${counts[i]}', style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold)))),
                      ]),
                    ),
                    SizedBox(height: 23, child: FittedBox(fit: BoxFit.scaleDown,
                      child: Text(classNames[i], style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)))),
                  ],
                ),
              ),
            ),
          ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final m = (remaining ~/ 60).toString().padLeft(2, '0');
    final s = (remaining % 60).toString().padLeft(2, '0');
    return PopScope(
      canPop: locked,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _confirmCancel();
      },
      child: Scaffold(
        appBar: AppBar(title: Text(locked ? 'Count locked' : 'Counting  $m:$s')),
        body: Padding(
          padding: const EdgeInsets.all(8),
          child: Column(children: [
            Expanded(
              child: SingleChildScrollView(
                child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _column(widget.dirA, countsA, 0),
                      const SizedBox(width: 8),
                      _column(widget.dirB, countsB, 1),
                    ]),
              ),
            ),
            Row(children: [
              if (!locked) ...[
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(minimumSize: const Size(0, 60)),
                    onPressed: discarding ? null : _confirmCancel,
                    child: const Text('Cancel'),
                  ),
                ),
                const SizedBox(width: 8),
              ],
              if (!locked)
                Expanded(
                    child: OutlinedButton(
                        style: OutlinedButton.styleFrom(minimumSize: const Size(0, 60)),
                        onPressed: discarding || undoStack.isEmpty ? null : _undo,
                        child: const Text('Undo last'))),
              if (locked)
                Expanded(
                  child: FilledButton(
                    onPressed: () => Navigator.pushReplacement(
                      context,
                      MaterialPageRoute(
                          builder: (_) => ResultScreen(record: record!)),
                    ),
                    child: const Text('Calculate'),
                  ),
                ),
            ]),
          ]),
        ),
      ),
    );
  }
}

// ---------- Screen 3: results ----------
class ResultScreen extends StatefulWidget {
  final CountRecord record;
  const ResultScreen({super.key, required this.record});
  @override
  State<ResultScreen> createState() => _ResultScreenState();
}

class _ResultScreenState extends State<ResultScreen> {
  late final TextEditingController stopCtl =
  TextEditingController(text: widget.record.stopText);
  late final TextEditingController lenCtl =
  TextEditingController(text: widget.record.lenText);
  late final TextEditingController speedCtl =
  TextEditingController(text: widget.record.speedText);
  late final TextEditingController roadCtl =
  TextEditingController(text: widget.record.roadName);

  void _runCalc() {
    final stop = int.tryParse(stopCtl.text);
    final len = double.tryParse(lenCtl.text);
    final speed = double.tryParse(speedCtl.text);
    if (stop == null || stop <= 0 || len == null || speed == null || speed <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Enter stop time, worksite length and speed limit.')));
      return;
    }
    setState(() {
      widget.record.stopText = stopCtl.text;
      widget.record.lenText = lenCtl.text;
      widget.record.speedText = speedCtl.text;
      widget.record.result = calculate(widget.record, stop, len, speed);
    });
    saveHistory();
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.record;
    final res = r.result;
    final totalA = r.countsA.reduce((a, b) => a + b);
    final totalB = r.countsB.reduce((a, b) => a + b);
    return Scaffold(
      appBar: AppBar(title: const Text('Result')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        const _SectionBanner(icon: Icons.analytics_outlined, title: 'Count summary'),
        const SizedBox(height: 16),
        TextField(
          controller: roadCtl,
          decoration: const InputDecoration(
              labelText: 'Road name', border: OutlineInputBorder()),
          onChanged: (v) {
            widget.record.roadName = v.trim();
            saveHistory();
          },
        ),
        const SizedBox(height: 12),
        Text('${r.dirA}: $totalA vehicles    ${r.dirB}: $totalB vehicles',
            style: const TextStyle(fontSize: 18)),
        Text('Counted over ${r.durationMins} min'),
        const SizedBox(height: 8),
        Table(
          columnWidths: const {
            0: FlexColumnWidth(2.2),
            1: FlexColumnWidth(1.6),
            2: FlexColumnWidth(1.6),
          },
          children: [
            TableRow(children: [
              const Text('Class',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
              Text(r.dirA,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      fontWeight: FontWeight.bold, fontSize: 13)),
              Text(r.dirB,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      fontWeight: FontWeight.bold, fontSize: 13)),
            ]),
            for (int i = 0; i < 5; i++)
              TableRow(children: [
                Text(classNames[i]),
                Text('${r.countsA[i]}', textAlign: TextAlign.center),
                Text('${r.countsB[i]}', textAlign: TextAlign.center),
              ]),
          ],
        ),
        const SizedBox(height: 12),
        const _SectionBanner(icon: Icons.construction, title: 'Worksite details'),
        const SizedBox(height: 12),
        TextField(
            controller: stopCtl,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Stop time (mins)')),
        const SizedBox(height: 10),
        TextField(
            controller: lenCtl,
            keyboardType: TextInputType.number,
            decoration:
            const InputDecoration(labelText: 'Worksite length, TC to TC (m)')),
        const SizedBox(height: 10),
        TextField(
            controller: speedCtl,
            keyboardType: TextInputType.number,
            decoration:
            const InputDecoration(labelText: 'Worksite speed limit (km/h)')),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            onPressed: _runCalc,
            child: const Padding(
              padding: EdgeInsets.all(10),
              child: Text('Calculate', style: TextStyle(fontSize: 20)),
            ),
          ),
        ),
        if (res != null) ...[
          const Divider(height: 32),
          Text('Queue ${r.dirA}: ${res.queueA.toStringAsFixed(1)} m'),
          Text('Queue ${r.dirB}: ${res.queueB.toStringAsFixed(1)} m'),
          const SizedBox(height: 12),
          _SectionBanner(icon: Icons.straighten, title: '${res.queueMax.toStringAsFixed(1)} m', subtitle: 'Expected end of queue'),
          const SizedBox(height: 12),
          Text('Time to clear last vehicle: ${res.clearSecs.toStringAsFixed(0)} s'),
          Text('Total clearance, both approaches: ${res.totalClearSecs.toStringAsFixed(0)} s'),
          const SizedBox(height: 8),
          res.overBySecs > 0
              ? Text(
              'Total clearance exceeds the hold time by ${res.overBySecs} s',
              style: const TextStyle(
                  color: Colors.red, fontWeight: FontWeight.bold))
              : const Text('Queue clears within the hold time',
              style: TextStyle(
                  color: Colors.green, fontWeight: FontWeight.bold)),
        ],
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton(
            onPressed: () =>
                Navigator.of(context).popUntil((route) => route.isFirst),
            child: const Padding(
              padding: EdgeInsets.all(10),
              child: Text('Done', style: TextStyle(fontSize: 18)),
            ),
          ),
        ),
      ]),
    );
  }
}

// ---------- Screen 4: history ----------
class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});
  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  Future<void> _confirmDelete(CountRecord r) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Delete this count?'),
        content: const Text('This removes it from your history for good.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Delete')),
        ],
      ),
    );
    if (ok == true) {
      setState(() => history.remove(r));
      saveHistory();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('History')),
      body: history.isEmpty
          ? const Center(child: Text('No saved counts yet'))
          : ListView(
        children: history.reversed.map((r) {
          final a = r.countsA.reduce((x, y) => x + y);
          final b = r.countsB.reduce((x, y) => x + y);
          return ListTile(
            title: Text(
                '${r.roadName.isEmpty ? '' : '[${r.roadName}] '}${r.dirA} $a  /  ${r.dirB} $b'),
            subtitle: Text(
                '${r.when.toString().substring(0, 16)}  |  ${r.durationMins} min'
                    '${r.result != null ? '  |  queue ${r.result!.queueMax.toStringAsFixed(1)} m' : ''}'),
            trailing: IconButton(
              icon: const Icon(Icons.delete_outline),
              onPressed: () => _confirmDelete(r),
            ),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => ResultScreen(record: r)),
            ).then((_) => setState(() {})),
          );
        }).toList(),
      ),
    );
  }
}

// ---------- Screen 5: manual entry ----------
class ManualEntryScreen extends StatefulWidget {
  final String dirA, dirB, road;
  const ManualEntryScreen(
      {super.key,
        required this.dirA,
        required this.dirB,
        required this.road});
  @override
  State<ManualEntryScreen> createState() => _ManualEntryScreenState();
}

class _ManualEntryScreenState extends State<ManualEntryScreen> {
  final durCtl = TextEditingController(text: '5');
  late final TextEditingController nameA =
  TextEditingController(text: widget.dirA);
  late final TextEditingController nameB =
  TextEditingController(text: widget.dirB);
  final ctlA = List.generate(5, (_) => TextEditingController(text: '0'));
  final ctlB = List.generate(5, (_) => TextEditingController(text: '0'));

  void _submit() {
    final dur = int.tryParse(durCtl.text);
    if (dur == null || dur <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Enter a count duration in minutes.')));
      return;
    }
    final a = ctlA.map((c) => int.tryParse(c.text) ?? 0).toList();
    final b = ctlB.map((c) => int.tryParse(c.text) ?? 0).toList();
    final labelA = nameA.text.trim().isEmpty ? widget.dirA : nameA.text.trim();
    final labelB = nameB.text.trim().isEmpty ? widget.dirB : nameB.text.trim();
    final rec = CountRecord(DateTime.now(), labelA, labelB, dur, a, b,
        roadName: widget.road);
    history.add(rec);
    saveHistory();
    Navigator.pushReplacement(
        context, MaterialPageRoute(builder: (_) => ResultScreen(record: rec)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Enter counts')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        const _SectionBanner(icon: Icons.edit_note, title: 'Manual count', subtitle: 'Enter totals for each approach'),
        const SizedBox(height: 16),
        TextField(
            controller: durCtl,
            keyboardType: TextInputType.number,
            decoration:
            const InputDecoration(labelText: 'Count duration (mins)')),
        const SizedBox(height: 12),
        Row(children: [
          const Expanded(flex: 4, child: Text('Class')),
          const SizedBox(width: 8),
          Expanded(
              flex: 4,
              child: TextField(
                  controller: nameA,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      fontWeight: FontWeight.bold, fontSize: 12),
                  decoration: const InputDecoration(
                      isDense: true,
                      contentPadding:
                      EdgeInsets.symmetric(horizontal: 4, vertical: 10),
                      border: OutlineInputBorder()))),
          const SizedBox(width: 8),
          Expanded(
              flex: 4,
              child: TextField(
                  controller: nameB,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      fontWeight: FontWeight.bold, fontSize: 12),
                  decoration: const InputDecoration(
                      isDense: true,
                      contentPadding:
                      EdgeInsets.symmetric(horizontal: 4, vertical: 10),
                      border: OutlineInputBorder()))),
        ]),
        for (int i = 0; i < 5; i++)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(children: [
              Expanded(flex: 4, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [SizedBox(width: 68, height: 24, child: CustomPaint(painter: VehicleSilhouette(i, Theme.of(context).colorScheme.primary))), Text(classNames[i])])),
              const SizedBox(width: 8),
              Expanded(
                  flex: 4,
                  child: TextField(
                      controller: ctlA[i],
                      textAlign: TextAlign.center,
                      keyboardType: TextInputType.number)),
              const SizedBox(width: 8),
              Expanded(
                  flex: 4,
                  child: TextField(
                      controller: ctlB[i],
                      textAlign: TextAlign.center,
                      keyboardType: TextInputType.number)),
            ]),
          ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: _submit,
          child: const Padding(
            padding: EdgeInsets.all(10),
            child: Text('Continue to calculate', style: TextStyle(fontSize: 18)),
          ),
        ),
      ]),
    );
  }
}

// Vehicle silhouette painter
class VehicleSilhouette extends CustomPainter {
  final int vehicleClass;
  final Color color;
  const VehicleSilhouette(this.vehicleClass, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final scale = min(size.width / 120, size.height / 42);
    canvas.save();
    canvas.translate((size.width - 120 * scale) / 2, (size.height - 42 * scale) / 2);
    canvas.scale(scale);
    final p = Paint()..color = color;
    void body(double x, double y, double w, double h) {
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x,y,w,h), const Radius.circular(2)), p);
    }
    void wheel(double x) => canvas.drawCircle(Offset(x, 32), 4.5, p);
    void trailer(double x, double w) {
      body(x, 12, w, 15);
      body(x-3, 27, 4, 2);
      wheel(x+w-5);
      if (w > 24) wheel(x+w-15);
    }
    if (vehicleClass == 0) {
      body(27, 21, 66, 7);
      final roof = Path()..moveTo(37,21)..lineTo(48,11)..lineTo(72,11)..lineTo(85,21)..close();
      canvas.drawPath(roof,p);
      wheel(40); wheel(80);
    } else {
      final start = vehicleClass == 1 ? 20.0 : 4.0;
      body(start, 15, 17, 13);
      body(start+3, 10, 14, 9);
      wheel(start+6); wheel(start+15);
      if (vehicleClass == 1) {
        trailer(39, 60);
      } else if (vehicleClass == 2) {
        trailer(25, 88);
      } else if (vehicleClass == 3) {
        trailer(25, 41); trailer(71, 42);
      } else {
        trailer(25, 26); trailer(56, 26); trailer(87, 29);
      }
    }
    canvas.restore();
  }
  @override
  bool shouldRepaint(covariant VehicleSilhouette oldDelegate) =>
      oldDelegate.vehicleClass != vehicleClass || oldDelegate.color != color;
}

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});
  @override
  State<SplashScreen> createState() => _SplashScreenState();
}
class _SplashScreenState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(milliseconds: 1500), () {
      if (!mounted) return;
      Navigator.of(context).pushReplacement(PageRouteBuilder(
        pageBuilder: (context, anim, secAnim) => const SetupScreen(),
        transitionDuration: const Duration(milliseconds: 400),
        transitionsBuilder: (_, animation, _, child) => FadeTransition(opacity: animation, child: child),
      ));
    });
  }
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xFF101418),
    body: SizedBox.expand(child: Image.asset('assets/splash.png', fit: BoxFit.contain)),
  );
}

// Flat, non-interactive section heading.
class _SectionBanner extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  const _SectionBanner({required this.icon, required this.title, this.subtitle});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, color: scheme.primary, size: 24),
        const SizedBox(width: 10),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold, color: scheme.onSurface)),
          if (subtitle != null) ...[
            const SizedBox(height: 3),
            Text(subtitle!, style: TextStyle(color: scheme.onSurfaceVariant)),
          ],
        ])),
      ]),
    );
  }
}
