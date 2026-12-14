import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../models/weather_info.dart';
import '../repositories/repositories.dart';
import 'openweather_weather_repository.dart';

/// Free, no-API-key weather forecast repository backed by Open-Meteo
/// (`geocoding-api.open-meteo.com` + `api.open-meteo.com`).
///
/// Caches successful forecasts in memory for 1 hour per `location + turnaroundDays`.
/// Returns `WeatherInfo(available: false)` cleanly when offline or when a city
/// cannot be resolved.
class OpenMeteoWeatherRepository implements WeatherRepository {
  OpenMeteoWeatherRepository({
    http.Client? client,
    DateTime Function()? now,
    this.cacheDuration = const Duration(hours: 1),
  })  : _client = client ?? http.Client(),
        _now = now ?? DateTime.now;

  final http.Client _client;
  final DateTime Function() _now;
  final Duration cacheDuration;

  _CachedMeteo? _cache;

  @override
  Future<WeatherInfo> fetch(
    String shopLocation, {
    int turnaroundDays = 1,
  }) async {
    final location = shopLocation.trim();
    if (location.isEmpty) {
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
      final coords = await _geocode(location);
      if (coords == null) {
        return const WeatherInfo(available: false);
      }

      final forecastUri = Uri.https('api.open-meteo.com', '/v1/forecast', {
        'latitude': coords.latitude.toString(),
        'longitude': coords.longitude.toString(),
        'current': 'temperature_2m,weather_code',
        'hourly': 'precipitation_probability,precipitation,weather_code',
        'forecast_days': '${(days + 1).clamp(2, 7)}',
        'timezone': 'auto',
      });
      final response =
          await _client.get(forecastUri).timeout(const Duration(seconds: 8));
      if (response.statusCode != 200) {
        return const WeatherInfo(available: false);
      }

      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) {
        return const WeatherInfo(available: false);
      }

      final current = decoded['current'];
      if (current is! Map<String, dynamic>) {
        return const WeatherInfo(available: false);
      }

      final tempC = (current['temperature_2m'] as num?)?.round() ?? 0;
      final currentCode = (current['weather_code'] as num?)?.toInt() ?? 0;
      final condition = _wmoCondition(currentCode);

      var rainExpected = _isRainWmoCode(currentCode);
      final hourly = decoded['hourly'];
      if (!rainExpected && hourly is Map<String, dynamic>) {
        final times = hourly['time'];
        final pops = hourly['precipitation_probability'];
        final precips = hourly['precipitation'];
        final codes = hourly['weather_code'];
        final currentTimeStr = current['time'] as String?;

        var startIndex = 0;
        if (times is List && currentTimeStr != null && currentTimeStr.length >= 13) {
          final currentHourPrefix = currentTimeStr.substring(0, 13);
          for (var i = 0; i < times.length; i++) {
            final t = times[i];
            if (t is String && t.startsWith(currentHourPrefix)) {
              startIndex = i;
              break;
            }
          }
        }

        final windowHours = days * 24;
        final totalLen = times is List ? times.length : windowHours;
        final endIndex = (startIndex + windowHours).clamp(0, totalLen);

        for (var i = startIndex; i < endIndex; i++) {
          final pop = (pops is List && i < pops.length) ? pops[i] : null;
          final precip =
              (precips is List && i < precips.length) ? precips[i] : null;
          final code = (codes is List && i < codes.length) ? codes[i] : null;

          if ((pop is num && pop >= 50) ||
              (precip is num && precip > 0) ||
              (code is num && _isRainWmoCode(code.toInt()))) {
            rainExpected = true;
            break;
          }
        }
      }

      final info = WeatherInfo(
        available: true,
        condition: condition,
        tempC: tempC,
        rainExpected: rainExpected,
      );
      _cache = _CachedMeteo(key: cacheKey, info: info, fetchedAt: _now());
      return info;
    } catch (_) {
      return const WeatherInfo(available: false);
    }
  }

  Future<_Coords?> _geocode(String location) async {
    final uri = Uri.https('geocoding-api.open-meteo.com', '/v1/search', {
      'name': location,
      'count': '1',
      'language': 'en',
      'format': 'json',
    });
    final res = await _client.get(uri).timeout(const Duration(seconds: 8));
    if (res.statusCode != 200) return null;
    final decoded = jsonDecode(res.body);
    if (decoded is! Map<String, dynamic>) return null;
    final results = decoded['results'];
    if (results is! List || results.isEmpty) return null;
    final first = results.first;
    if (first is! Map<String, dynamic>) return null;
    final lat = first['latitude'];
    final lon = first['longitude'];
    if (lat is! num || lon is! num) return null;
    return _Coords(lat.toDouble(), lon.toDouble());
  }

  static bool _isRainWmoCode(int code) {
    // WMO rain, drizzle, freezing rain, showers, and thunderstorm codes.
    return (code >= 51 && code <= 67) ||
        (code >= 80 && code <= 82) ||
        (code >= 95 && code <= 99);
  }

  static String _wmoCondition(int code) {
    if (code == 0) return 'Clear';
    if (code == 1 || code == 2) return 'Partly cloudy';
    if (code == 3) return 'Cloudy';
    if (code == 45 || code == 48) return 'Foggy';
    if (code >= 51 && code <= 57) return 'Drizzle';
    if (code >= 61 && code <= 67) return 'Rain';
    if (code >= 71 && code <= 77) return 'Snow';
    if (code >= 80 && code <= 82) return 'Rain showers';
    if (code >= 95 && code <= 99) return 'Thunderstorm';
    return 'Clear';
  }
}

/// Uses OpenWeatherMap when `OPENWEATHER_API_KEY` is supplied at build time,
/// and automatically falls back to Open-Meteo (no API key needed) otherwise.
class LiveWeatherRepository implements WeatherRepository {
  LiveWeatherRepository({
    WeatherRepository? primary,
    WeatherRepository? fallback,
  })  : _primary = primary ?? OpenWeatherWeatherRepository(),
        _fallback = fallback ?? OpenMeteoWeatherRepository();

  final WeatherRepository _primary;
  final WeatherRepository _fallback;

  @override
  Future<WeatherInfo> fetch(
    String shopLocation, {
    int turnaroundDays = 1,
  }) async {
    final primaryResult = await _primary.fetch(
      shopLocation,
      turnaroundDays: turnaroundDays,
    );
    if (primaryResult.available) return primaryResult;
    return _fallback.fetch(
      shopLocation,
      turnaroundDays: turnaroundDays,
    );
  }
}

class _Coords {
  const _Coords(this.latitude, this.longitude);
  final double latitude;
  final double longitude;
}

class _CachedMeteo {
  const _CachedMeteo({
    required this.key,
    required this.info,
    required this.fetchedAt,
  });

  final String key;
  final WeatherInfo info;
  final DateTime fetchedAt;
}
