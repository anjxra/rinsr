import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/utils/formatters.dart';
import '../../data/repositories/repositories.dart';
import '../../models/shop_settings.dart';
import '../../models/weather_info.dart';

class SettingsProvider extends ChangeNotifier {
  SettingsProvider(this._settingsRepo, this._weatherRepo);

  final SettingsRepository _settingsRepo;
  final WeatherRepository _weatherRepo;

  StreamSubscription<ShopSettings>? _sub;
  ShopSettings settings = ShopSettings.defaults;
  WeatherInfo weather = const WeatherInfo(available: false);

  Future<void> startWatching() async {
    _sub ??= _settingsRepo.watch().listen(
      (updated) async {
        final weatherInputsChanged =
            updated.shopLocation != settings.shopLocation ||
                updated.normalTurnaroundDays != settings.normalTurnaroundDays;
        settings = updated;
        notifyListeners();
        if (weatherInputsChanged) {
          await refreshWeather();
        }
      },
      onError: (_) {
        // Keep defaults if settings cannot be loaded yet.
      },
    );
    await refreshWeather();
  }

  void stopWatching() {
    _sub?.cancel();
    _sub = null;
    settings = ShopSettings.defaults;
    notifyListeners();
  }

  Future<void> restartWatching() async {
    stopWatching();
    await startWatching();
  }

  Future<void> refreshWeather() async {
    try {
      weather = await _weatherRepo.fetch(
        settings.shopLocation,
        turnaroundDays: settings.normalTurnaroundDays,
      );
    } catch (_) {
      weather = const WeatherInfo(available: false);
    }
    notifyListeners();
  }

  Future<void> save(ShopSettings updated) async {
    final weatherInputsChanged =
        updated.shopLocation.trim() != settings.shopLocation.trim() ||
            updated.normalTurnaroundDays != settings.normalTurnaroundDays;
    await _settingsRepo.save(updated);
    settings = updated;
    notifyListeners();
    if (weatherInputsChanged) {
      await refreshWeather();
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  bool get rainAddsDay => weather.available && weather.rainExpected;

  /// Order date + normal turnaround (+1 day if rain is forecast).
  DateTime estimatedReady(DateTime orderDate) => dateOnly(orderDate).add(
        Duration(
          days: settings.normalTurnaroundDays + (rainAddsDay ? 1 : 0),
        ),
      );

  String get weatherNote => !weather.available
      ? 'Weather unavailable'
      : weather.rainExpected
          ? 'Rain expected, 1 extra drying day added.'
          : '';
}
