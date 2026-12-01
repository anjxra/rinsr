class WeatherInfo {
  const WeatherInfo({
    required this.available,
    this.condition = '',
    this.tempC = 0,
    this.rainExpected = false,
  });

  /// False when the weather API failed: use the normal estimate.
  final bool available;
  final String condition;
  final int tempC;
  final bool rainExpected;
}

