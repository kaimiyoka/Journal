import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

/// Simple current weather for Capas, Tarlac using Open-Meteo (no API key)
/// Docs: https://open-meteo.com/
class WeatherPage extends StatefulWidget {
  const WeatherPage({super.key});

  @override
  State<WeatherPage> createState() => _WeatherPageState();
}

class _WeatherPageState extends State<WeatherPage> {
  // Capas, Tarlac coordinates (approx)
  static const double _lat = 15.331;
  static const double _lon = 120.589;

  bool _loading = true;
  String? _error;
  _WeatherNow? _data;

  @override
  void initState() {
    super.initState();
    _fetch();
  }

  Future<void> _fetch() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      // Request current weather + hourly humidity to compute today's average
      final url = Uri.parse(
        'https://api.open-meteo.com/v1/forecast'
            '?latitude=$_lat'
            '&longitude=$_lon'
            '&current_weather=true'
            '&hourly=relativehumidity_2m'
            '&timezone=auto',
      );

      final res = await http.get(url);
      if (res.statusCode != 200) {
        throw Exception('HTTP ${res.statusCode}');
      }

      final json = jsonDecode(res.body) as Map<String, dynamic>;
      final current = json['current_weather'] as Map<String, dynamic>;
      final hourly = json['hourly'] as Map<String, dynamic>?;

      // --- compute today's average humidity (local) ---
      int? rhTodayAvg;
      if (hourly != null) {
        final times = (hourly['time'] as List).cast<String>();
        final rhs = (hourly['relativehumidity_2m'] as List).cast<num>();
        final nowLocal = DateTime.now();
        int sum = 0, count = 0;

        for (var i = 0; i < times.length; i++) {
          final dt = DateTime.parse(times[i]).toLocal();
          final sameDay =
              dt.year == nowLocal.year && dt.month == nowLocal.month && dt.day == nowLocal.day;
          if (sameDay) {
            sum += rhs[i].round();
            count++;
          }
        }
        if (count > 0) rhTodayAvg = (sum / count).round();
      }

      final data = _WeatherNow(
        temperatureC: (current['temperature'] as num).toDouble(),
        windKmh: (current['windspeed'] as num).toDouble(),
        weatherCode: current['weathercode'] as int,
        isDay: (current['is_day'] as num) == 1,
        time: DateTime.parse(current['time'] as String).toLocal(),
        humidity: rhTodayAvg, // today's average
      );

      if (!mounted) return;
      setState(() {
        _data = data;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Failed to load weather. ${e.toString()}';
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final topBg = const Color(0xFF2C2A23);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Weather – Capas, Tarlac'),
        backgroundColor: topBg,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: _loading ? null : _fetch,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Container(
        decoration: BoxDecoration(
          gradient: _data == null
              ? null
              : LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: _data!.isDay
                ? const [Color(0xFFFFF8E1), Color(0xFFE3F2FD)]
                : const [Color(0xFF1E1F3B), Color(0xFF3B4A84)],
          ),
          color: _data == null ? Colors.grey[100] : null,
        ),
        child: _buildBody(),
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, color: Colors.redAccent, size: 42),
              const SizedBox(height: 12),
              Text(_error!, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              ElevatedButton.icon(
                onPressed: _fetch,
                icon: const Icon(Icons.refresh),
                label: const Text('Try again'),
              )
            ],
          ),
        ),
      );
    }

    final w = _data!;
    final codeDesc = _weatherDescription(w.weatherCode);
    final icon = _weatherIcon(w.weatherCode, w.isDay);

    return RefreshIndicator(
      onRefresh: _fetch,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _HeroCard(
            isDay: w.isDay,
            largeText: '${w.temperatureC.toStringAsFixed(0)}°C',
            subtitle: codeDesc,
            icon: icon,
            time: w.time,
          ),
          const SizedBox(height: 12),
          _InfoRowCard(
            items: [
              _InfoItem(
                label: 'Feels like',
                value: '${w.temperatureC.toStringAsFixed(0)}°C', // proxy
                icon: Icons.thermostat_outlined,
              ),
              _InfoItem(
                label: 'Wind',
                value: '${w.windKmh.toStringAsFixed(0)} km/h',
                icon: Icons.air,
              ),
              _InfoItem(
                label: 'Humidity',
                value: w.humidity != null ? '${w.humidity}%' : '—',
                icon: Icons.water_drop_outlined,
              ),
            ],
          ),
          const SizedBox(height: 12),
          _LegendCard(),
        ],
      ),
    );
  }
}

/// ===== Models & helpers =====

class _WeatherNow {
  final double temperatureC;
  final double windKmh;
  final int weatherCode; // Open-Meteo weather code
  final bool isDay;
  final DateTime time;
  final int? humidity; // today's average

  _WeatherNow({
    required this.temperatureC,
    required this.windKmh,
    required this.weatherCode,
    required this.isDay,
    required this.time,
    this.humidity,
  });
}

/// Mapping based on Open-Meteo weather codes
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
  if (code == 45 || code == 48) return Icons.deblur; // fog
  if ({51, 53, 55, 61, 63, 65, 80, 81, 82}.contains(code)) return Icons.grain; // rain-ish
  if ({66, 67}.contains(code)) return Icons.ac_unit; // freezing rain
  if ({71, 73, 75, 77, 85, 86}.contains(code)) return Icons.ac_unit; // snow
  if (code == 95 || code == 96 || code == 99) return Icons.thunderstorm;
  return Icons.cloud_queue;
}

/// ===== UI pieces =====

class _HeroCard extends StatelessWidget {
  const _HeroCard({
    required this.isDay,
    required this.largeText,
    required this.subtitle,
    required this.icon,
    required this.time,
  });

  final bool isDay;
  final String largeText;
  final String subtitle;
  final IconData icon;
  final DateTime time;

  @override
  Widget build(BuildContext context) {
    final bg = isDay
        ? const [Color(0xFFFFF3E0), Color(0xFFE1F5FE)]
        : const [Color(0xFF283048), Color(0xFF859398)];

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: bg),
        borderRadius: BorderRadius.circular(18),
        boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 12)],
      ),
      padding: const EdgeInsets.all(18),
      child: Row(
        children: [
          Icon(icon, size: 64, color: Colors.black87),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(largeText,
                    style: const TextStyle(fontSize: 48, fontWeight: FontWeight.w800)),
                Text(subtitle, style: const TextStyle(fontSize: 16, color: Colors.black87)),
                const SizedBox(height: 6),
                Text('Updated: ${_fmt(time)}',
                    style: TextStyle(fontSize: 12, color: Colors.grey[700])),
                const SizedBox(height: 2),
                const Text('Capas, Tarlac, Philippines',
                    style: TextStyle(fontSize: 12, color: Colors.black87)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoItem {
  final String label;
  final String value;
  final IconData icon;
  _InfoItem({required this.label, required this.value, required this.icon});
}

class _InfoRowCard extends StatelessWidget {
  const _InfoRowCard({required this.items});
  final List<_InfoItem> items;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: items
          .map((e) => Expanded(
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 6),
          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 8)],
          ),
          child: Column(
            children: [
              Icon(e.icon),
              const SizedBox(height: 8),
              Text(
                e.value,
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
              ),
              const SizedBox(height: 4),
              Text(
                e.label,
                style: TextStyle(color: Colors.grey[700]),
              ),
            ],
          ),
        ),
      ))
          .toList(),
    );
  }
}

class _LegendCard extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 8)],
      ),
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('What you’re seeing', style: TextStyle(fontWeight: FontWeight.w700)),
          SizedBox(height: 6),
          Text('• Temperature (°C) is real-time from Open-Meteo.'),
          Text('• Wind speed (km/h).'),
          Text('• Humidity (%) is the average for today (local time).'),
          Text('• Description and icon are based on Open-Meteo codes.'),
        ],
      ),
    );
  }
}

String _fmt(DateTime dt) {
  // Example: Wed, Nov 5 • 3:26 PM
  final wdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  final months = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
  final h = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
  final m = dt.minute.toString().padLeft(2, '0');
  final ampm = dt.hour >= 12 ? 'PM' : 'AM';
  return '${wdays[dt.weekday - 1]}, ${months[dt.month - 1]} ${dt.day} • $h:$m $ampm';
}
