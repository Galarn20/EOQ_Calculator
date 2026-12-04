import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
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
const String contactUrl =
    'https://docs.google.com/forms/d/e/1FAIpQLSd9HMkuLtbmE5gfSCD2HP01a4zQFeHIJPQYkqfPcArVL3A0kg/viewform?usp=publish-editor';
const String privacyPolicyUrl =
    'https://docs.google.com/document/d/1oUAvQ-iaJZ6HSLPSzSKDRWTeovLDZYCaQOkqUCc6AgM/edit?usp=sharing';
const String appVersion = 'v1.0.1m';
const String appVersionDisplay = 'V1.0.1m';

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
const List<String> themeNames = ['System', 'Light', 'Dark', 'Dark Gray'];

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
        final isDarkGray = s.themeIndex == 3;
        return MaterialApp(
          title: 'EoQ Calculator',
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
            scaffoldBackgroundColor: isDarkGray ? const Color(0xFF21262D) : null,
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
              surface: isDarkGray ? const Color(0xFF2D333B) : null,
              surfaceContainerHigh: isDarkGray ? const Color(0xFF373E47) : null,
            ),
          ),
          themeMode: [
            ThemeMode.system,
            ThemeMode.light,
            ThemeMode.dark,
            ThemeMode.dark,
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
  DateTime when;
  String dirA;
  String dirB;
  int durationMins;
  List<int> countsA;
  List<int> countsB;
  int cyclistsA;
  int cyclistsB;
  String roadName;
  String stopText = '5';
  String lenText = '';
  String speedText = '';
  CalcResult? result;
  bool isManual;

  CountRecord(this.when, this.dirA, this.dirB, this.durationMins, this.countsA,
      this.countsB,
      {this.roadName = '', this.isManual = false,
        this.cyclistsA = 0, this.cyclistsB = 0});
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
  final int cyclistsA, cyclistsB;
  final List<List<int>> undoStack;
  InProgress(this.dirA, this.dirB, this.roadName, this.mins, this.endsAt,
      this.countsA, this.countsB, this.undoStack,
      {this.cyclistsA = 0, this.cyclistsB = 0});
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
  if (r.cyclistsA != 0) 'cyclistsA': r.cyclistsA,
  if (r.cyclistsB != 0) 'cyclistsB': r.cyclistsB,
  'isManual': r.isManual,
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
    isManual: (m['isManual'] ?? false) as bool,
    cyclistsA: (m['cyclistsA'] as int?) ?? 0,
    cyclistsB: (m['cyclistsB'] as int?) ?? 0,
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
        'cyclistsA': p.cyclistsA,
        'cyclistsB': p.cyclistsB,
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
    cyclistsA: (m['cyclistsA'] as int?) ?? 0,
    cyclistsB: (m['cyclistsB'] as int?) ?? 0,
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
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _checkFirstLaunchDisclaimer();
      if (mounted) await _checkResume();
      if (mounted) await _checkForUpdate();
    });
  }

  Future<void> _checkForUpdate() async {
    try {
      final info = await PackageInfo.fromPlatform();
      final currentVersion = info.version;

      final response = await http.get(Uri.parse('https://raw.githubusercontent.com/galarn/eoq_calculator/main/version.json'))
          .timeout(const Duration(seconds: 4));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final remoteVersion = data['version'] as String?;
        if (remoteVersion != null && remoteVersion != currentVersion) {
          final prefs = await SharedPreferences.getInstance();
          final dismissedVersion = prefs.getString('dismissed_update_version');
          if (dismissedVersion == remoteVersion) return;

          if (!mounted) return;
          await showDialog<void>(
            context: context,
            barrierDismissible: true,
            builder: (context) => AlertDialog(
              title: const Text('Update Available'),
              content: Text('A new version ($remoteVersion) of EoQ Calculator is available!'),
              actions: [
                TextButton(
                  onPressed: () async {
                    final p = await SharedPreferences.getInstance();
                    await p.setString('dismissed_update_version', remoteVersion);
                    if (context.mounted) Navigator.pop(context);
                  },
                  child: const Text('Dismiss'),
                ),
                FilledButton(
                  onPressed: () async {
                    final p = await SharedPreferences.getInstance();
                    await p.setString('dismissed_update_version', remoteVersion);
                    if (context.mounted) Navigator.pop(context);
                  },
                  child: const Text('OK'),
                ),
              ],
            ),
          );
        }
      }
    } catch (_) {
      // Offline or network error - ignore gracefully so app works completely offline
    }
  }

  Future<void> _checkFirstLaunchDisclaimer() async {
    if (!kReleaseMode) return;
    final prefs = await SharedPreferences.getInstance();
    final accepted = prefs.getBool('disclaimer_accepted') ?? false;
    if (accepted || !mounted) return;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: const Text('Disclaimer'),
        content: const SingleChildScrollView(
          child: Text(
            'This application was designed for Western Australia; rules and requirements may be different elsewhere. '
            'Calculations provide estimations based on user-entered traffic data and mathematical queue formulas for general reference and operational guidance only. '
            'This app and its developers take no responsibility for the information provided in this app or any decisions made using it. '
            'Always ensure site-specific compliance with local traffic management guidelines, regulations, and official engineering assessments.',
            style: TextStyle(fontSize: 14, height: 1.3),
          ),
        ),
        actions: [
          FilledButton(
            onPressed: () async {
              await prefs.setBool('disclaimer_accepted', true);
              if (context.mounted) Navigator.pop(context);
            },
            child: const Text('I Understand & Agree'),
          ),
        ],
      ),
    );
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
      appBar: AppBar(
        title: const Text(
          'End of Queue Calculator',
          maxLines: 2,
          softWrap: true,
          overflow: TextOverflow.ellipsis,
        ),
        toolbarHeight: 86,
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 112,
                  height: 35,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 0),
                      visualDensity: VisualDensity.compact,
                    ),
                    icon: const Icon(Icons.settings, size: 16),
                    label: const Text('Settings', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                    onPressed: () => Navigator.push(context,
                        MaterialPageRoute(builder: (_) => const SettingsScreen())),
                  ),
                ),
                const SizedBox(height: 5),
                SizedBox(
                  width: 112,
                  height: 35,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 0),
                      visualDensity: VisualDensity.compact,
                    ),
                    icon: const Icon(Icons.history, size: 16),
                    label: const Text('History', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                    onPressed: () => Navigator.push(context,
                        MaterialPageRoute(builder: (_) => const HistoryScreen())),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        const _SectionBanner(icon: Icons.alt_route, title: 'Count setup', subtitle: 'Configure your road and counting directions'),
        const SizedBox(height: 16),
        const Text(
          'How to use: pick the two directions you are counting, choose the count '
              'time, then press Start. Tap the vehicle class each time a vehicle '
              'passes. Use Undo for mistakes. When time runs out the count locks, '
              'then you can calculate the end of queue.',
          style: TextStyle(fontSize: 16, height: 1.3),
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
        Text(
          'Count duration: $mins min',
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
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

  Future<void> _confirmReset() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Reset distance?'),
        content: const Text('Are you sure you want to reset the measured distance?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Reset'),
          ),
        ],
      ),
    );

    if (confirm == true && mounted) {
      _resetMeasurement();
    }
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
                : _confirmReset,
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

  Future<void> _exportBackup(BuildContext context) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final rawHistory = prefs.getString(historyKey) ?? '[]';
      final backupData = jsonEncode({
        'version': 1,
        'exported_at': DateTime.now().toIso8601String(),
        'history': jsonDecode(rawHistory),
      });

      final now = DateTime.now();
      final dateStr = '${now.day.toString().padLeft(2, '0')}-${now.month.toString().padLeft(2, '0')}-${now.year}';

      String? outputFile = await FilePicker.platform.saveFile(
        dialogTitle: 'Save History Backup',
        fileName: 'eoq_history_backup_$dateStr.json',
        bytes: utf8.encode(backupData),
      );

      if (outputFile != null) {
        // The mobile picker writes the bytes through the selected storage provider.
        if (!Platform.isAndroid && !Platform.isIOS) {
          await File(outputFile).writeAsString(backupData);
        }
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('History backup saved successfully!')),
        );
      }
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to save backup: $e')),
      );
    }
  }

  Future<void> _restoreBackup(BuildContext context) async {
    try {
      FilePickerResult? result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['json'],
      );

      if (result != null && result.files.single.path != null) {
        final file = File(result.files.single.path!);
        final content = await file.readAsString();
        final decoded = jsonDecode(content.trim());
        List<dynamic> list = [];
        if (decoded is List) {
          list = decoded;
        } else if (decoded is Map && decoded['history'] is List) {
          list = decoded['history'];
        } else {
          throw Exception('Invalid backup format');
        }

        final restored = list
            .map((item) => recordFromMap(Map<String, dynamic>.from(item)))
            .toList();
        final prefs = await SharedPreferences.getInstance();
        final merged = List<CountRecord>.of(history);
        final existing = history
            .map((record) => jsonEncode(recordToMap(record)))
            .toSet();
        for (final record in restored) {
          if (existing.add(jsonEncode(recordToMap(record)))) {
            merged.add(record);
          }
        }
        merged.sort((a, b) => b.when.compareTo(a.when));
        final saved = await prefs.setString(
          historyKey,
          jsonEncode(merged.map(recordToMap).toList()),
        );
        if (!saved) throw StateError('Could not save restored history');
        history
          ..clear()
          ..addAll(merged);
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('History restored successfully from file!')),
        );
      }
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to restore: $e')),
      );
    }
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
            showSelectedIcon: false,
            segments: [
              for (int i = 0; i < 4; i++)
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
            onChanged: (v) => _update((x) => x.textScale = v),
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
          const Text('Data Management',
              style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.upload_file),
                  label: const Text('Backup'),
                  onPressed: () => _exportBackup(context),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.download),
                  label: const Text('Restore'),
                  onPressed: () => _restoreBackup(context),
                ),
              ),
            ],
          ),
          const Divider(height: 32),
          const Text('Support & Legal',
              style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            icon: const Icon(Icons.feedback_outlined),
            label: const Text('Send a suggestion or report a bug'),
            onPressed: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => const FeedbackScreen())),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            icon: const Icon(Icons.support_agent_outlined),
            label: const Text('Contact Us'),
            onPressed: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => const ContactScreen())),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            icon: const Icon(Icons.privacy_tip_outlined),
            label: const Text('Privacy Policy'),
            onPressed: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => const PrivacyPolicyScreen())),
          ),
          const SizedBox(height: 16),
          const Text('About & Version',
              style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Text(
            'EoQ Calculator $appVersion',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Theme.of(context).colorScheme.primary),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            icon: const Icon(Icons.history_edu),
            label: const Text('View Changelog'),
            onPressed: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => const ChangelogScreen())),
          ),
          const Divider(height: 32),
          const Text('Disclaimer',
              style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Text(
            'This application was designed for Western Australia; rules and requirements may be different elsewhere. Calculations provide estimations based on user-entered traffic data and mathematical queue formulas for general reference and operational guidance only. This app and its developers take no responsibility for the information provided in this app or any decisions made using it. Always ensure site-specific compliance with local traffic management guidelines, regulations, and official engineering assessments.',
            style: TextStyle(fontSize: 13, height: 1.3, color: Theme.of(context).colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: 16),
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
  // Keep the existing persisted undo format. A cyclist is a separate tally.
  static const _cyclistTap = -1;
  List<int> countsA = List<int>.filled(5, 0);
  List<int> countsB = List<int>.filled(5, 0);
  final cyclists = [0, 0];
  List<List<int>> undoStack = [];
  late DateTime startTime;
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
      cyclists[0] = r.cyclistsA;
      cyclists[1] = r.cyclistsB;
      undoStack = r.undoStack.map((e) => List<int>.of(e)).toList();
      endsAt = r.endsAt;
      startTime = endsAt.subtract(Duration(minutes: widget.mins));
    } else {
      startTime = DateTime.now();
      endsAt = startTime.add(Duration(minutes: widget.mins));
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
        undoStack.map((e) => List<int>.of(e)).toList(),
        cyclistsA: cyclists[0], cyclistsB: cyclists[1]));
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
    record = CountRecord(startTime, widget.dirA, widget.dirB, widget.mins,
        List.of(countsA), List.of(countsB),
        roadName: widget.road, isManual: false,
        cyclistsA: cyclists[0], cyclistsB: cyclists[1]);
    history.add(record!);
    saveHistory();
    saveInProgress(null);
  }

  void _add(int dir, int cls) {
    if (locked || discarding) return;
    setState(() {
      _changeCount(dir, cls, 1);
      undoStack.add([dir, cls]);
    });
    _persist();
  }

  void _changeCount(int dir, int cls, int delta) {
    if (cls == _cyclistTap) {
      cyclists[dir] += delta;
    } else {
      (dir == 0 ? countsA : countsB)[cls] += delta;
    }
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
      _changeCount(u[0], u[1], -1);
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
        for (final i in [...List.generate(classNames.length, (i) => i), _cyclistTap])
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
                        if (i == _cyclistTap)
                          const Expanded(child: Icon(Icons.pedal_bike, size: 32))
                        else
                          Expanded(child: CustomPaint(
                          painter: VehicleSilhouette(i, enabled ? Color.alphaBlend(accent.withValues(alpha: 0.65), scheme.onSurface) : scheme.outline),
                          child: const SizedBox.expand(),
                        )),
                        const SizedBox(width: 8),
                        Flexible(child: FittedBox(fit: BoxFit.scaleDown,
                          child: Text('${i == _cyclistTap ? cyclists[dir] : counts[i]}', style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold)))),
                      ]),
                    ),
                    SizedBox(height: 23, child: FittedBox(fit: BoxFit.scaleDown,
                      child: Text(i == _cyclistTap ? 'Cyclist' : classNames[i], style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)))),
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
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    // Keep the original spacing when there is no system navigation inset.
    final bottomPadding = locked || bottomInset == 0 ? 40.0 : bottomInset + 8.0;
    return PopScope(
      canPop: locked,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _confirmCancel();
      },
      child: Scaffold(
        appBar: AppBar(title: Text(locked ? 'Count locked' : 'Counting  $m:$s')),
        body: Padding(
          padding: EdgeInsets.fromLTRB(8, 8, 8, bottomPadding),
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
            const SizedBox(height: 8),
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
                    style: FilledButton.styleFrom(minimumSize: const Size(0, 64)),
                    onPressed: () => Navigator.pushReplacement(
                      context,
                      MaterialPageRoute(
                          builder: (_) => ResultScreen(record: record!)),
                    ),
                    child: const Text('Calculate', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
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

  int speedMode = 0; // 0 for 40, 1 for 60, 2 for editable
  final GlobalKey _repaintBoundaryKey = GlobalKey();
  bool _capturingFullResult = false;

  @override
  void initState() {
    super.initState();
    final val = speedCtl.text.trim();
    if (val == '40') {
      speedMode = 0;
    } else if (val == '60') {
      speedMode = 1;
    } else {
      speedMode = 2;
      if (val.isEmpty) {
        speedCtl.text = '40';
        speedMode = 0;
      }
    }
  }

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

  Future<void> _shareAsImage() async {
    if (_capturingFullResult || !mounted) return;

    try {
      FocusManager.instance.primaryFocus?.unfocus();
      setState(() => _capturingFullResult = true);

      late Uint8List pngBytes;

      for (int attempt = 0; attempt < 3; attempt++) {
        try {
          if (attempt > 0) {
            await Future<void>.delayed(
              Duration(milliseconds: 250 * attempt),
            );
            if (!mounted) return;
            setState(() {});
          }

          await WidgetsBinding.instance.endOfFrame;
          if (!mounted) return;

          final boundary = _repaintBoundaryKey
              .currentContext?.findRenderObject();

          if (boundary is! RenderRepaintBoundary ||
              !boundary.hasSize) {
            throw StateError('Full result is not ready.');
          }

          if (boundary.size.isEmpty) {
            throw StateError('Empty result size.');
          }

          final ratio = min(
            2.0,
            4096.0 / max(
              boundary.size.width,
              boundary.size.height,
            ),
          );

          final image = await boundary.toImage(
            pixelRatio: ratio,
          );

          try {
            final pixels = await image.toByteData(
              format: ui.ImageByteFormat.rawRgba,
            );

            if (pixels == null) {
              throw StateError('Could not read image pixels.');
            }

            final rgba = pixels.buffer.asUint8List(
              pixels.offsetInBytes,
              pixels.lengthInBytes,
            );

            bool hasVisiblePixels = false;

            for (int i = 3; i < rgba.length; i += 4) {
              if (rgba[i] != 0) {
                hasVisiblePixels = true;
                break;
              }
            }

            if (!hasVisiblePixels) {
              throw StateError('Result image is blank.');
            }

            final data = await image.toByteData(
              format: ui.ImageByteFormat.png,
            );

            if (data == null) {
              throw StateError('PNG encoding failed.');
            }

            pngBytes = data.buffer.asUint8List(
              data.offsetInBytes,
              data.lengthInBytes,
            );
          } finally {
            image.dispose();
          }

          break;
        } catch (error) {
          debugPrint(
            'EOQ image attempt ${attempt + 1}/3: $error',
          );

          if (attempt == 2) rethrow;
        }
      }

      if (!mounted) return;

      setState(() => _capturingFullResult = false);
      await WidgetsBinding.instance.endOfFrame;

      final tempDir = await getTemporaryDirectory();

      final file = File(
        '${tempDir.path}/eoq_result_'
            '${DateTime.now().millisecondsSinceEpoch}.png',
      );

      await file.writeAsBytes(pngBytes, flush: true);

      if (mounted) {
        await Share.shareXFiles([
          XFile(file.path, mimeType: 'image/png'),
        ]);
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Could not share full result: $error',
            ),
          ),
        );
      }
    } finally {
      if (mounted && _capturingFullResult) {
        setState(() => _capturingFullResult = false);
      }
    }
  }

  Future<void> _shareAsText() async {
    final r = widget.record;
    final res = r.result;
    final totalA = r.countsA.reduce((a, b) => a + b);
    final totalB = r.countsB.reduce((a, b) => a + b);

    final buffer = StringBuffer();
    buffer.writeln('=== End of Queue Calculator Result ===');
    if (r.roadName.isNotEmpty) buffer.writeln('Road: ${r.roadName}');
    buffer.writeln('Date: ${r.when.toString().substring(0, 16)}');
    buffer.writeln('Duration: ${r.durationMins} mins');
    buffer.writeln('Count type: ${r.isManual ? 'Counts entered manually' : 'Counts timed in the app'}');
    buffer.writeln('${r.dirA}: $totalA vehicles');
    for (int i = 0; i < 5; i++) {
      buffer.writeln('   ${classNames[i]}: ${r.countsA[i]}');
    }
    buffer.writeln('   Cyclists (informational): ${r.cyclistsA}');
    buffer.writeln('${r.dirB}: $totalB vehicles');
    for (int i = 0; i < 5; i++) {
      buffer.writeln('   ${classNames[i]}: ${r.countsB[i]}');
    }
    buffer.writeln('   Cyclists (informational): ${r.cyclistsB}');
    buffer.writeln('------------------------------------');
    if (res != null) {
      buffer.writeln('Expected End of Queue: ${res.queueMax.toStringAsFixed(1)} m');
      buffer.writeln('Queue (${r.dirA}): ${res.queueA.toStringAsFixed(1)} m');
      buffer.writeln('Queue (${r.dirB}): ${res.queueB.toStringAsFixed(1)} m');
      buffer.writeln('Clearance Status: ${res.overBySecs > 0 ? 'Exceeds hold time by ${res.overBySecs} s' : 'Clears safely within hold time'}');
      buffer.writeln('Last vehicle clearance: ${res.clearSecs.toStringAsFixed(0)} s');
      buffer.writeln('Total clearance (both approaches): ${res.totalClearSecs.toStringAsFixed(0)} s');
    }
    await Share.share(buffer.toString());
  }

  void _showShareOptions() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Export / Share Result',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 16),
              ListTile(
                leading: const Icon(Icons.image_outlined, size: 28),
                title: const Text('Share as Image (Screenshot)', style: TextStyle(fontWeight: FontWeight.w600)),
                subtitle: const Text('Export result view as a high-resolution PNG image'),
                onTap: () {
                  Navigator.pop(context);
                  Future<void>.delayed(const Duration(milliseconds: 400), () async {
                    if (mounted) await _shareAsImage();
                  });
                },
              ),
              const Divider(),
              ListTile(
                leading: const Icon(Icons.text_snippet_outlined, size: 28),
                title: const Text('Share as Text Summary', style: TextStyle(fontWeight: FontWeight.w600)),
                subtitle: const Text('Export formatted details and counts as text'),
                onTap: () {
                  Navigator.pop(context);
                  _shareAsText();
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final r = widget.record;
    final res = r.result;
    final totalA = r.countsA.reduce((a, b) => a + b);
    final totalB = r.countsB.reduce((a, b) => a + b);
    final resultContent = RepaintBoundary(
          key: _repaintBoundaryKey,
          child: Container(
            color: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF101418) : Colors.white,
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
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
        Text(
          'Count Date & Time: ${r.when.day.toString().padLeft(2, '0')}/${r.when.month.toString().padLeft(2, '0')}/${r.when.year} at ${r.when.hour.toString().padLeft(2, '0')}:${r.when.minute.toString().padLeft(2, '0')}',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: scheme.primary,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Counted over ${r.durationMins} min',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w500,
            color: scheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          r.isManual ? 'Counts added manually' : 'Counts timed in the app',
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            color: r.isManual ? Colors.orange.shade700 : scheme.primary,
          ),
        ),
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
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              Text(r.dirA,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      fontWeight: FontWeight.bold, fontSize: 16)),
              Text(r.dirB,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      fontWeight: FontWeight.bold, fontSize: 16)),
            ]),
            for (int i = 0; i < 5; i++)
              TableRow(children: [
                Text(classNames[i], style: const TextStyle(fontSize: 15)),
                Text('${r.countsA[i]}', textAlign: TextAlign.center, style: const TextStyle(fontSize: 15)),
                Text('${r.countsB[i]}', textAlign: TextAlign.center, style: const TextStyle(fontSize: 15)),
              ]),
            TableRow(children: [
              Divider(color: scheme.outlineVariant, thickness: 1.5, height: 16),
              Divider(color: scheme.outlineVariant, thickness: 1.5, height: 16),
              Divider(color: scheme.outlineVariant, thickness: 1.5, height: 16),
            ]),
            TableRow(children: [
              const Text('Vehicle total',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
              Text('$totalA',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      fontWeight: FontWeight.bold, fontSize: 17)),
              Text('$totalB',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      fontWeight: FontWeight.bold, fontSize: 17)),
            ]),
            TableRow(children: [
              const Text('Cyclists (informational)', style: TextStyle(fontSize: 15)),
              Text('${r.cyclistsA}', textAlign: TextAlign.center, style: const TextStyle(fontSize: 15)),
              Text('${r.cyclistsB}', textAlign: TextAlign.center, style: const TextStyle(fontSize: 15)),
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
        const SizedBox(height: 12),
        const Text('Worksite speed limit', style: TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        SizedBox(
          width: double.infinity,
          child: SegmentedButton<int>(
            style: ButtonStyle(
              minimumSize: WidgetStateProperty.all(const Size(0, 64)),
              padding: WidgetStateProperty.all(const EdgeInsets.symmetric(vertical: 18, horizontal: 16)),
            ),
            segments: const [
              ButtonSegment(value: 0, label: Text('40 km/h', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold))),
              ButtonSegment(value: 1, label: Text('60 km/h', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold))),
              ButtonSegment(value: 2, label: Text('Other', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold))),
            ],
            selected: {speedMode},
            onSelectionChanged: (v) {
              setState(() {
                speedMode = v.first;
                if (speedMode == 0) speedCtl.text = '40';
                if (speedMode == 1) speedCtl.text = '60';
              });
            },
          ),
        ),
        if (speedMode == 2) ...[
          const SizedBox(height: 10),
          TextField(
              controller: speedCtl,
              keyboardType: TextInputType.number,
              decoration:
              const InputDecoration(labelText: 'Custom speed limit (km/h)')),
        ],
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
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                res.overBySecs > 0 ? Icons.warning_rounded : Icons.check_circle_rounded,
                color: res.overBySecs > 0 ? Colors.red : Colors.green,
                size: 26,
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  'EXPECTED END OF QUEUE',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1.2,
                    color: scheme.onSurface,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Card(
            elevation: 4,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(
                color: res.overBySecs > 0 ? Colors.red.shade400 : Colors.green.shade400,
                width: 1.5,
              ),
            ),
            color: res.overBySecs > 0
                ? (Theme.of(context).brightness == Brightness.dark ? Colors.red.shade900.withValues(alpha: 0.35) : Colors.red.shade50)
                : (Theme.of(context).brightness == Brightness.dark ? Colors.green.shade900.withValues(alpha: 0.35) : Colors.green.shade50),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      '${res.queueMax.toStringAsFixed(1)} m',
                      style: TextStyle(
                        fontSize: 48,
                        fontWeight: FontWeight.w600,
                        color: res.overBySecs > 0
                            ? (Theme.of(context).brightness == Brightness.dark ? Colors.red.shade200 : Colors.red.shade900)
                            : (Theme.of(context).brightness == Brightness.dark ? Colors.green.shade200 : Colors.green.shade900),
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    res.overBySecs > 0
                        ? 'Exceeds hold time by ${res.overBySecs} seconds!'
                        : 'Queue clears within hold time',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: res.overBySecs > 0
                          ? (Theme.of(context).brightness == Brightness.dark ? Colors.red.shade300 : Colors.red.shade700)
                          : (Theme.of(context).brightness == Brightness.dark ? Colors.green.shade300 : Colors.green.shade700),
                    ),
                  ),
                  const Divider(height: 24, thickness: 1.5),
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      Text('Queue (${r.dirA}):', style: const TextStyle(fontWeight: FontWeight.w500)),
                      Text('${res.queueA.toStringAsFixed(1)} m', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      Text('Queue (${r.dirB}):', style: const TextStyle(fontWeight: FontWeight.w500)),
                      Text('${res.queueB.toStringAsFixed(1)} m', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  const Divider(height: 16),
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      const Text('Time to clear last vehicle:', style: TextStyle(fontWeight: FontWeight.w500, fontSize: 15)),
                      Text('${res.clearSecs.toStringAsFixed(0)} s', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      const Text('Total clearance (both approaches):', style: TextStyle(fontWeight: FontWeight.w500, fontSize: 15)),
                      Text('${res.totalClearSecs.toStringAsFixed(0)} s', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
        if (res != null) ...[
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: _showShareOptions,
              icon: const Icon(Icons.share_rounded),
              label: const Padding(
                padding: EdgeInsets.all(10),
                child: Text('Share / Export Result', style: TextStyle(fontSize: 18)),
              ),
            ),
          ),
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
              ],
            ),
          ),
        );
    return Scaffold(
      appBar: AppBar(title: const Text('Result')),
      body: _capturingFullResult
          ? LayoutBuilder(
              builder: (context, constraints) => OverflowBox(
                  alignment: Alignment.topCenter,
                  minWidth: max(0.0, constraints.maxWidth - 32),
                  maxWidth: max(0.0, constraints.maxWidth - 32),
                  minHeight: 0,
                  maxHeight: double.infinity,
                  child: resultContent,
              ),
            )
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: resultContent,
            ),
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
                '${r.when.toString().substring(0, 16)}  |  ${r.durationMins} min  |  ${r.isManual ? 'Manual' : 'Timed'}'
                    '${r.result != null ? '  |  queue ${r.result!.queueMax.toStringAsFixed(1)} m' : ''}'
                    '${r.cyclistsA != 0 || r.cyclistsB != 0 ? '\nCyclists: ${r.dirA} ${r.cyclistsA} / ${r.dirB} ${r.cyclistsB}' : ''}'),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (r.isManual)
                  IconButton(
                    icon: const Icon(Icons.edit_outlined),
                    tooltip: 'Edit Manual Entry',
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => ManualEntryScreen(
                          dirA: r.dirA,
                          dirB: r.dirB,
                          road: r.roadName,
                          existingRecord: r,
                        ),
                      ),
                    ).then((_) => setState(() {})),
                  ),
                IconButton(
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => _confirmDelete(r),
                ),
              ],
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
  final CountRecord? existingRecord;
  const ManualEntryScreen(
      {super.key,
        required this.dirA,
        required this.dirB,
        required this.road,
        this.existingRecord});
  @override
  State<ManualEntryScreen> createState() => _ManualEntryScreenState();
}

class _ManualEntryScreenState extends State<ManualEntryScreen> {
  late final TextEditingController durCtl;
  late final TextEditingController nameA;
  late final TextEditingController nameB;
  late final List<TextEditingController> ctlA;
  late final List<TextEditingController> ctlB;
  late final TextEditingController cyclistsCtlA;
  late final TextEditingController cyclistsCtlB;
  late DateTime selectedDateTime;

  @override
  void initState() {
    super.initState();
    final rec = widget.existingRecord;
    cyclistsCtlA = TextEditingController(text: '${rec?.cyclistsA ?? 0}');
    cyclistsCtlB = TextEditingController(text: '${rec?.cyclistsB ?? 0}');
    if (rec != null) {
      durCtl = TextEditingController(text: rec.durationMins.toString());
      nameA = TextEditingController(text: rec.dirA);
      nameB = TextEditingController(text: rec.dirB);
      ctlA = List.generate(5, (i) => TextEditingController(text: rec.countsA[i].toString()));
      ctlB = List.generate(5, (i) => TextEditingController(text: rec.countsB[i].toString()));
      selectedDateTime = rec.when;
    } else {
      durCtl = TextEditingController(text: '5');
      nameA = TextEditingController(text: widget.dirA);
      nameB = TextEditingController(text: widget.dirB);
      ctlA = List.generate(5, (_) => TextEditingController(text: '0'));
      ctlB = List.generate(5, (_) => TextEditingController(text: '0'));
      selectedDateTime = DateTime.now();
    }
  }

  @override
  void dispose() {
    cyclistsCtlA.dispose();
    cyclistsCtlB.dispose();
    super.dispose();
  }

  Future<void> _pickDateTime() async {
    final pickedDate = await showDatePicker(
      context: context,
      initialDate: selectedDateTime,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (pickedDate == null || !mounted) return;

    final pickedTime = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(selectedDateTime),
    );
    if (pickedTime == null || !mounted) return;

    setState(() {
      selectedDateTime = DateTime(
        pickedDate.year,
        pickedDate.month,
        pickedDate.day,
        pickedTime.hour,
        pickedTime.minute,
      );
    });
  }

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

    final rec = widget.existingRecord ??
        CountRecord(selectedDateTime, labelA, labelB, dur, a, b,
            roadName: widget.road, isManual: true);
    rec.cyclistsA = max(0, int.tryParse(cyclistsCtlA.text) ?? 0);
    rec.cyclistsB = max(0, int.tryParse(cyclistsCtlB.text) ?? 0);

    if (widget.existingRecord != null) {
      rec.when = selectedDateTime;
      rec.dirA = labelA;
      rec.dirB = labelB;
      rec.durationMins = dur;
      rec.countsA = a;
      rec.countsB = b;
      rec.roadName = widget.road;
      rec.isManual = true;
      final stop = int.tryParse(rec.stopText);
      final len = double.tryParse(rec.lenText);
      final speed = double.tryParse(rec.speedText);
      if (stop != null && stop > 0 && len != null && speed != null && speed > 0) {
        rec.result = calculate(rec, stop, len, speed);
      }
    } else {
      history.add(rec);
    }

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
        OutlinedButton.icon(
          onPressed: _pickDateTime,
          icon: const Icon(Icons.calendar_today),
          label: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(
              'Date & Time: ${selectedDateTime.day.toString().padLeft(2, '0')}/${selectedDateTime.month.toString().padLeft(2, '0')}/${selectedDateTime.year} ${selectedDateTime.hour.toString().padLeft(2, '0')}:${selectedDateTime.minute.toString().padLeft(2, '0')}',
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
            ),
          ),
        ),
        const SizedBox(height: 12),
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
        for (int i = 0; i <= classNames.length; i++)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(children: [
              Expanded(flex: 4, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (i == classNames.length)
                  Icon(Icons.pedal_bike, size: 24, color: Theme.of(context).colorScheme.primary)
                else
                  SizedBox(width: 68, height: 24, child: CustomPaint(painter: VehicleSilhouette(i, Theme.of(context).colorScheme.primary))),
                Text(i == classNames.length ? 'Cyclist' : classNames[i]),
              ])),
              const SizedBox(width: 8),
              Expanded(
                  flex: 4,
                  child: TextField(
                      controller: i == classNames.length ? cyclistsCtlA : ctlA[i],
                      textAlign: TextAlign.center,
                      keyboardType: TextInputType.number)),
              const SizedBox(width: 8),
              Expanded(
                  flex: 4,
                  child: TextField(
                      controller: i == classNames.length ? cyclistsCtlB : ctlB[i],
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

class ChangelogScreen extends StatelessWidget {
  const ChangelogScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Changelog')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const _SectionBanner(icon: Icons.update, title: 'Version $appVersionDisplay', subtitle: 'Current release'),
          const SizedBox(height: 12),
          const Text(
            '• Added history backup and restore feature in Settings.\n'
            '• Added reset confirmation dialog to the GPS distance measuring tool.\n'
            '• Added Contact Us & Privacy Policy support links in Settings.\n'
            '• Added separate cyclist counts for each direction in timed and manual counts.\n'
            '• Timed cyclist taps can be undone with Undo last.\n',

            style: TextStyle(fontSize: 15, height: 1.4),
          ),
          const Divider(height: 32),
          const _SectionBanner(icon: Icons.history, title: 'Version 1.0.0', subtitle: 'Initial release'),
          const SizedBox(height: 12),
          const Text(
            'First release: EoQ Calculator.\n'
            '• Count vehicles by class.\n'
            '• Estimate queue distance from worksite details and speed limits.\n'
            '• Measure distance with GPS and stationary filtering.\n'
            '• View colour-coded results and calculation breakdown.\n'
            '• Choose an accent colour.\n'
            '• Save, edit and revisit history with custom date and time.\n'
            '• Share results as an image or text.\n'
            '• Choose 40 km/h, 60 km/h or a custom speed limit.\n'
            '• Optional dark gray theme.',
            style: TextStyle(fontSize: 15, height: 1.4),
          ),
        ],
      ),
    );
  }
}

class PrivacyPolicyScreen extends StatefulWidget {
  const PrivacyPolicyScreen({super.key});
  @override
  State<PrivacyPolicyScreen> createState() => _PrivacyPolicyScreenState();
}

class _PrivacyPolicyScreenState extends State<PrivacyPolicyScreen> {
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
      ..loadRequest(Uri.parse(privacyPolicyUrl));
  }

  void _retry() {
    setState(() {
      failed = false;
      loading = true;
    });
    controller.loadRequest(Uri.parse(privacyPolicyUrl));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Privacy Policy')),
      body: failed
          ? Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                    'The privacy policy needs an internet connection. Check your signal or Wi-Fi and try again.',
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

class ContactScreen extends StatefulWidget {
  const ContactScreen({super.key});
  @override
  State<ContactScreen> createState() => _ContactScreenState();
}

class _ContactScreenState extends State<ContactScreen> {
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
      ..loadRequest(Uri.parse(contactUrl));
  }

  void _retry() {
    setState(() {
      failed = false;
      loading = true;
    });
    controller.loadRequest(Uri.parse(contactUrl));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Contact Us')),
      body: failed
          ? Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                    'The contact page needs an internet connection. Check your signal or Wi-Fi and try again.',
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
