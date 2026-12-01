import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../models/weather_info.dart';
import '../repositories/repositories.dart';

/// Fetches the OpenWeatherMap 5-day / 3-hour forecast for the shop location
/// and caches successful lookups in memory for one hour.
class OpenWeatherWeatherRepository implements WeatherRepository {
  OpenWeatherWeatherRepository({
    String? apiKey,
    http.Client? client,
    DateTime Function()? now,
    this.cacheDuration = const Duration(hours: 1),
  })  : _apiKey = apiKey ?? _envApiKey,
        _client = client ?? http.Client(),
        _now = now ?? DateTime.now;

  static const String _envApiKey = String.fromEnvironment('OPENWEATHER_API_KEY');

  final String _apiKey;
  final http.Client _client;
  final DateTime Function() _now;
  final Duration cacheDuration;

  _CachedWeather? _cache;

  @override
  Future<WeatherInfo> fetch(
    String shopLocation, {
    int turnaroundDays = 1,
  }) async {
    final location = shopLocation.trim();
    if (_apiKey.trim().isEmpty || location.isEmpty) {
      return const WeatherInfo(available: false);
    }

    final days = turnaroundDays.clamp(1, 5);
    final cacheKey = '${location.toLowerCase()}|$days';
    final cached = _cache;
    if (cached != null &&
        cached.key == cacheKey &&
        _now().difference(cached.fetchedAt) < cacheDuration) {
      return cached.info;
    }

    try {
      final uri = Uri.https('api.openweathermap.org', '/data/2.5/forecast', {
        'q': location,
        'units': 'metric',
        'appid': _apiKey.trim(),
      });
      final response =
          await _client.get(uri).timeout(const Duration(seconds: 8));
      if (response.statusCode != 200) {
        return const WeatherInfo(available: false);
      }

      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) {
        return const WeatherInfo(available: false);
      }

      final list = decoded['list'];
      if (list is! List || list.isEmpty) {
        return const WeatherInfo(available: false);
      }

      final first = list.first;
      if (first is! Map<String, dynamic>) {
        return const WeatherInfo(available: false);
      }

      final temp = (first['main'] is Map)
          ? ((first['main']['temp'] as num?)?.round() ?? 0)
          : 0;
      final firstWeather = _firstWeather(first);
      final condition = (firstWeather?['main'] as String?) ?? '';

      // 8 slots per 24 hours (3-hour forecast intervals).
      final slots = list.take(days * 8);
      var rainExpected = false;
      for (final slot in slots) {
        if (slot is Map<String, dynamic> && _slotHasRain(slot)) {
          rainExpected = true;
          break;
        }
      }

      final info = WeatherInfo(
        available: true,
        condition: condition.isEmpty ? 'Clear' : condition,
        tempC: temp,
        rainExpected: rainExpected,
      );
      _cache = _CachedWeather(key: cacheKey, info: info, fetchedAt: _now());
      return info;
    } catch (_) {
      return const WeatherInfo(available: false);
    }
  }

  static Map<String, dynamic>? _firstWeather(Map<String, dynamic> slot) {
    final weather = slot['weather'];
    if (weather is List && weather.isNotEmpty && weather.first is Map) {
      return Map<String, dynamic>.from(weather.first as Map);
    }
    return null;
  }

  static bool _slotHasRain(Map<String, dynamic> slot) {
    final w = _firstWeather(slot);
    final id = w?['id'];
    if (id is num && id >= 200 && id < 600) {
      return true;
    }
    final pop = slot['pop'];
    if (pop is num && pop >= 0.5) {
      return true;
    }
    final rain = slot['rain'];
    if (rain is Map && rain['3h'] is num && (rain['3h'] as num) > 0) {
      return true;
    }
    return false;
  }
}

class _CachedWeather {
  const _CachedWeather({
    required this.key,
    required this.info,
    required this.fetchedAt,
  });

  final String key;
  final WeatherInfo info;
  final DateTime fetchedAt;
}
