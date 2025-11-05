import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

// Pages
import 'weather_page.dart';
import 'todo_list.dart';
import 'diary_page.dart';

class HomeContent extends StatefulWidget {
  const HomeContent({super.key});

  @override
  State<HomeContent> createState() => _HomeContentState();
}

class _HomeContentState extends State<HomeContent> {
  late final String _uid;
  late final CollectionReference _usersCol;
  late final CollectionReference _diaryDaysCol;
  late final DatabaseReference _todosRef;

  // Weather cache
  _WeatherNow? _weather;
  String? _weatherErr;
  bool _loadingWeather = true;

  @override
  void initState() {
    super.initState();
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      throw StateError('No authenticated user for HomeContent');
    }
    _uid = user.uid;
    _usersCol = FirebaseFirestore.instance.collection('users');
    _diaryDaysCol = FirebaseFirestore.instance
        .collection('diaries')
        .doc(_uid)
        .collection('days');
    _todosRef = FirebaseDatabase.instance.ref('todos/$_uid');

    _fetchWeather();
  }

  /// ===== Weather (Open-Meteo) =====
  static const double _latCapas = 15.331;
  static const double _lonCapas = 120.589;

  Future<void> _fetchWeather() async {
    setState(() {
      _loadingWeather = true;
      _weatherErr = null;
    });
    try {
      final url = Uri.parse(
        'https://api.open-meteo.com/v1/forecast'
            '?latitude=$_latCapas'
            '&longitude=$_lonCapas'
            '&current_weather=true'
            '&hourly=relativehumidity_2m'
            '&timezone=auto',
      );
      final res = await http.get(url);
      if (res.statusCode != 200) throw Exception('HTTP ${res.statusCode}');
      final data = jsonDecode(res.body) as Map<String, dynamic>;
      final current = data['current_weather'] as Map<String, dynamic>;
      final hourly = data['hourly'] as Map<String, dynamic>?;

      int? rh;
      if (hourly != null) {
        final times = (hourly['time'] as List).cast<String>();
        final rhs = (hourly['relativehumidity_2m'] as List).cast<num>();
        final nowIso = current['time'] as String;
        final idx = times.indexOf(nowIso);
        if (idx >= 0 && idx < rhs.length) rh = rhs[idx].round();
      }

      _weather = _WeatherNow(
        temperatureC: (current['temperature'] as num).toDouble(),
        windKmh: (current['windspeed'] as num).toDouble(),
        weatherCode: current['weathercode'] as int,
        isDay: (current['is_day'] as num) == 1,
        time: DateTime.parse(current['time'] as String).toLocal(),
        humidity: rh,
      );
    } catch (e) {
      _weatherErr = 'Failed to load weather.';
    } finally {
      if (mounted) setState(() => _loadingWeather = false);
    }
  }

  /// ===== To-Do (Realtime DB) =====
  String _yyyyMmDd(DateTime dt) =>
      '${dt.year.toString().padLeft(4, '0')}-'
          '${dt.month.toString().padLeft(2, '0')}-'
          '${dt.day.toString().padLeft(2, '0')}';

  int get _currentSlotIndex {
    final now = DateTime.now();
    final hm = now.hour * 60 + now.minute;
    if (hm < 5 * 60) return 0;     // Morning start
    if (hm < 12 * 60) return 0;    // 05:00–11:59
    if (hm < 18 * 60) return 1;    // 12:00–17:59
    return 2;                      // 18:00–23:59
  }

  String _slotName(int idx) => const ['Morning', 'Afternoon', 'Evening'][idx];

  Future<_UpcomingTask> _loadUpcomingTask() async {
    final today = _yyyyMmDd(DateTime.now());
    // search current slot first then forward
    for (var i = _currentSlotIndex; i < 3; i++) {
      final slotKey = const ['morning', 'afternoon', 'evening'][i];
      final snap = await _todosRef.child('$today/$slotKey').get();
      if (snap.exists && snap.value is Map) {
        final map = Map<String, dynamic>.from(snap.value as Map);
        // find first not-done (undone or missed)
        for (final entry in map.entries) {
          final task = Map<String, dynamic>.from(entry.value as Map);
          final status = (task['status'] ?? 'undone') as String;
          if (status != 'done') {
            return _UpcomingTask(
              title: (task['name'] ?? '') as String,
              slotIndex: i,
              status: status,
            );
          }
        }
      }
    }
    // No upcoming → maybe earlier missed?
    // Optionally search earlier slots for missed:
    for (var i = 0; i < _currentSlotIndex; i++) {
      final slotKey = const ['morning', 'afternoon', 'evening'][i];
      final snap = await _todosRef.child('$today/$slotKey').get();
      if (snap.exists && snap.value is Map) {
        final map = Map<String, dynamic>.from(snap.value as Map);
        for (final entry in map.entries) {
          final task = Map<String, dynamic>.from(entry.value as Map);
          final status = (task['status'] ?? 'undone') as String;
          if (status != 'done') {
            return _UpcomingTask(
              title: (task['name'] ?? '') as String,
              slotIndex: i,
              status: status, // likely 'missed' or 'undone'
            );
          }
        }
      }
    }
    return const _UpcomingTask.none();
  }

  /// ===== Diary (Firestore) – latest day doc =====
  Stream<String?> _latestDiaryDateStream() {
    return _diaryDaysCol
        .orderBy('date', descending: true)
        .limit(1)
        .snapshots()
        .map((snap) {
      if (snap.docs.isEmpty) return null;
      return (snap.docs.first.data() as Map<String, dynamic>)['date'] as String?;
    });
  }

  @override
  Widget build(BuildContext context) {
    final userDocStream =
    _usersCol.doc(_uid).snapshots(); // expecting {name, email...}

    return StreamBuilder<DocumentSnapshot>(
      stream: userDocStream,
      builder: (context, snap) {
        String greetName = 'there';
        final authUser = FirebaseAuth.instance.currentUser;
        if (snap.hasData && snap.data!.exists) {
          final data = snap.data!.data() as Map<String, dynamic>;
          final n = (data['name'] ?? '') as String;
          if (n.trim().isNotEmpty) greetName = n.trim();
        } else if (authUser?.email != null) {
          greetName = authUser!.email!;
        }

        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 120),
          children: [
            Text('Welcome,', style: TextStyle(fontSize: 18, color: Colors.grey[700])),
            Text(
              "What's up for today, $greetName?",
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 16),

            // Panels
            _WeatherPanel(
              loading: _loadingWeather,
              error: _weatherErr,
              weather: _weather,
              onRefresh: _fetchWeather,
              onTap: () => Navigator.push(
                  context, MaterialPageRoute(builder: (_) => const WeatherPage())),
            ),
            const SizedBox(height: 12),

            FutureBuilder<_UpcomingTask>(
              future: _loadUpcomingTask(),
              builder: (context, taskSnap) {
                final upcoming = taskSnap.data ?? const _UpcomingTask.none();
                return _TodoPanel(
                  upcoming: upcoming,
                  onTap: () => Navigator.push(
                      context, MaterialPageRoute(builder: (_) => const TodoListPage())),
                );
              },
            ),
            const SizedBox(height: 12),

            StreamBuilder<String?>(
              stream: _latestDiaryDateStream(),
              builder: (context, dSnap) {
                final date = dSnap.data;
                return _DiaryPanel(
                  latestDate: date,
                  onTap: () => Navigator.push(
                      context, MaterialPageRoute(builder: (_) => const DiaryPage())),
                );
              },
            ),
          ],
        );
      },
    );
  }
}

/// ===== Weather mini card =====
class _WeatherPanel extends StatelessWidget {
  const _WeatherPanel({
    required this.loading,
    required this.error,
    required this.weather,
    required this.onRefresh,
    required this.onTap,
  });

  final bool loading;
  final String? error;
  final _WeatherNow? weather;
  final VoidCallback onRefresh;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    Widget child;
    if (loading) {
      child = const Center(child: CircularProgressIndicator());
    } else if (error != null) {
      child = Row(
        children: [
          const Icon(Icons.error_outline, color: Colors.redAccent),
          const SizedBox(width: 8),
          Expanded(child: Text(error!)),
          IconButton(onPressed: onRefresh, icon: const Icon(Icons.refresh)),
        ],
      );
    } else {
      final w = weather!;
      child = Row(
        children: [
          Icon(_weatherIcon(w.weatherCode, w.isDay), size: 44, color: Colors.black87),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${w.temperatureC.toStringAsFixed(0)}°C',
                    style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w900)),
                Text(_weatherDescription(w.weatherCode),
                    style: const TextStyle(fontSize: 14)),
                const SizedBox(height: 4),
                Text(
                  'Updated: ${_fmt(w.time)}',
                  style: TextStyle(fontSize: 12, color: Colors.grey[700]),
                ),
                const Text(
                  'Capas, Tarlac, Philippines',
                  style: TextStyle(fontSize: 12),
                ),
              ],
            ),
          ),
        ],
      );
    }

    return _PanelShell(
      title: 'Weather',
      gradient: const LinearGradient(colors: [Color(0xFFFFF3E0), Color(0xFFE1F5FE)]),
      child: InkWell(onTap: onTap, child: Padding(padding: const EdgeInsets.all(8), child: child)),
    );
  }
}

/// ===== To-Do mini card =====
class _TodoPanel extends StatelessWidget {
  const _TodoPanel({required this.upcoming, required this.onTap});

  final _UpcomingTask upcoming;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final hasTask = upcoming.hasTask;
    final title = hasTask ? 'Next up (${const ['Morning','Afternoon','Evening'][upcoming.slotIndex!]})'
        : 'To-Do';
    final subtitle = hasTask
        ? upcoming.title!
        : 'All tasks done 🎉';

    final statusChip = hasTask
        ? Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: upcoming.status == 'missed'
            ? Colors.red[100]
            : (upcoming.status == 'undone' ? Colors.amber[100] : Colors.green[100]),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        upcoming.status!,
        style: TextStyle(
          color: upcoming.status == 'missed'
              ? Colors.red[800]
              : (upcoming.status == 'undone' ? Colors.orange[800] : Colors.green[800]),
          fontWeight: FontWeight.w700,
        ),
      ),
    )
        : const SizedBox();

    return _PanelShell(
      title: title,
      gradient: const LinearGradient(colors: [Color(0xFFE8F5E9), Color(0xFFDCEDC8)]),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              const Icon(Icons.check_circle_outline, size: 40),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  subtitle,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              statusChip,
            ],
          ),
        ),
      ),
    );
  }
}

/// ===== Diary mini card =====
class _DiaryPanel extends StatelessWidget {
  const _DiaryPanel({required this.latestDate, required this.onTap});
  final String? latestDate;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = latestDate ?? 'No diary yet';
    return _PanelShell(
      title: 'Diary',
      gradient: const LinearGradient(colors: [Color(0xFFE3F2FD), Color(0xFFE8EAF6)]),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              const Icon(Icons.book_outlined, size: 40),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  text,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
              ),
              const Icon(Icons.chevron_right),
            ],
          ),
        ),
      ),
    );
  }
}

/// ===== Reusable panel shell =====
class _PanelShell extends StatelessWidget {
  const _PanelShell({
    required this.title,
    required this.child,
    required this.gradient,
  });

  final String title;
  final Widget child;
  final Gradient gradient;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        gradient: gradient,
        borderRadius: BorderRadius.circular(18),
        boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 10)],
      ),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
            const Spacer(),
            const Icon(Icons.open_in_new, size: 16),
          ]),
          const SizedBox(height: 8),
          child,
        ],
      ),
    );
  }
}

/// ===== Simple models & helpers =====
class _UpcomingTask {
  final String? title;
  final int? slotIndex; // 0=morning,1=afternoon,2=evening
  final String? status; // undone | done | missed
  final bool hasTask;
  const _UpcomingTask({required this.title, required this.slotIndex, required this.status})
      : hasTask = true;
  const _UpcomingTask.none()
      : title = null,
        slotIndex = null,
        status = null,
        hasTask = false;
}

class _WeatherNow {
  final double temperatureC;
  final double windKmh;
  final int weatherCode; // Open-Meteo code
  final bool isDay;
  final DateTime time;
  final int? humidity;
  _WeatherNow({
    required this.temperatureC,
    required this.windKmh,
    required this.weatherCode,
    required this.isDay,
    required this.time,
    this.humidity,
  });
}

String _weatherDescription(int code) {
  if (code == 0) return 'Clear sky';
  if (code == 1 || code == 2) return 'Mostly clear';
  if (code == 3) return 'Overcast';
  if (code == 45 || code == 48) return 'Fog';
  if ({51, 53, 55}.contains(code)) return 'Drizzle';
  if ({61, 63, 65}.contains(code)) return 'Rain';
  if ({66, 67}.contains(code)) return 'Freezing rain';
  if ({71, 73, 75}.contains(code)) return 'Snow';
  if (code == 77) return 'Snow grains';
  if ({80, 81, 82}.contains(code)) return 'Rain showers';
  if ({85, 86}.contains(code)) return 'Snow showers';
  if (code == 95) return 'Thunderstorm';
  if (code == 96 || code == 99) return 'Thunderstorm w/ hail';
  return 'Weather';
}

IconData _weatherIcon(int code, bool isDay) {
  if (code == 0) return isDay ? Icons.wb_sunny : Icons.bedtime;
  if (code == 1 || code == 2) return isDay ? Icons.wb_sunny_outlined : Icons.nightlight_round;
  if (code == 3) return Icons.cloud;
  if (code == 45 || code == 48) return Icons.deblur;
  if ({51, 53, 55, 61, 63, 65, 80, 81, 82}.contains(code)) return Icons.grain;
  if ({66, 67}.contains(code)) return Icons.ac_unit;
  if ({71, 73, 75, 77, 85, 86}.contains(code)) return Icons.ac_unit;
  if (code == 95 || code == 96 || code == 99) return Icons.thunderstorm;
  return Icons.cloud_queue;
}

String _fmt(DateTime dt) {
  final wdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  final months = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
  final h = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
  final m = dt.minute.toString().padLeft(2, '0');
  final ampm = dt.hour >= 12 ? 'PM' : 'AM';
  return '${wdays[dt.weekday - 1]}, ${months[dt.month - 1]} ${dt.day} • $h:$m $ampm';
}
