import 'package:flutter/material.dart';

/// Fresh water, aqua, and clean linen palette for Rinsr (Light & Dark modes).
class AppPalette extends ThemeExtension<AppPalette> {
  const AppPalette({
    required this.primary,
    required this.primaryBright,
    required this.primarySoft,
    required this.onPrimary,
    required this.navActive,
    required this.background,
    required this.surface,
    required this.cardBorder,
    required this.text,
    required this.muted,
    required this.inputBorder,
    required this.receivedBg,
    required this.receivedFg,
    required this.washingBg,
    required this.washingFg,
    required this.dryingBg,
    required this.dryingFg,
    required this.readyBg,
    required this.readyFg,
    required this.rushBg,
    required this.rushFg,
    required this.weatherBg,
    required this.weatherBorder,
    required this.weatherFg,
    required this.weatherIconBg,
    required this.error,
    required this.errorBg,
    required this.errorBorder,
    required this.errorFg,
    required this.successBg,
    required this.successBorder,
    required this.successFg,
    required this.infoBg,
    required this.infoBorder,
    required this.star,
    required this.starOff,
    required this.rushCardBg,
  });

  final Color primary;
  final Color primaryBright;
  final Color primarySoft;
  final Color onPrimary;
  final Color navActive;
  final Color background;
  final Color surface;
  final Color cardBorder;
  final Color text;
  final Color muted;
  final Color inputBorder;

  final Color receivedBg;
  final Color receivedFg;
  final Color washingBg;
  final Color washingFg;
  final Color dryingBg;
  final Color dryingFg;
  final Color readyBg;
  final Color readyFg;
  final Color rushBg;
  final Color rushFg;

  final Color weatherBg;
  final Color weatherBorder;
  final Color weatherFg;
  final Color weatherIconBg;

  final Color error;
  final Color errorBg;
  final Color errorBorder;
  final Color errorFg;

  final Color successBg;
  final Color successBorder;
  final Color successFg;

  final Color infoBg;
  final Color infoBorder;

  final Color star;
  final Color starOff;
  final Color rushCardBg;

  static const light = AppPalette(
    primary: Color(0xFF0B7A96),
    primaryBright: Color(0xFF1DB3C9),
    primarySoft: Color(0xFFE4F4F7),
    onPrimary: Color(0xFFFFFFFF),
    navActive: Color(0xFF08586E),
    background: Color(0xFFF3F9FA),
    surface: Color(0xFFFFFFFF),
    cardBorder: Color(0xFFD5E6EA),
    text: Color(0xFF0E2630),
    muted: Color(0xFF476672),
    inputBorder: Color(0xFF9BB7BE),
    receivedBg: Color(0xFFE6EEF1),
    receivedFg: Color(0xFF1E3A47),
    washingBg: Color(0xFFD8EEFA),
    washingFg: Color(0xFF0A4A6E),
    dryingBg: Color(0xFFFEF0C7),
    dryingFg: Color(0xFF854D0E),
    readyBg: Color(0xFFDCFCE7),
    readyFg: Color(0xFF166534),
    rushBg: Color(0xFFFFE4D6),
    rushFg: Color(0xFF9A3412),
    weatherBg: Color(0xFFFFF7E0),
    weatherBorder: Color(0xFFF0D78E),
    weatherFg: Color(0xFF543800),
    weatherIconBg: Color(0xFFFFE599),
    error: Color(0xFFB3261E),
    errorBg: Color(0xFFFCE8E6),
    errorBorder: Color(0xFFE8B4AE),
    errorFg: Color(0xFF7A1410),
    successBg: Color(0xFFDCFCE7),
    successBorder: Color(0xFFA7DFBC),
    successFg: Color(0xFF166534),
    infoBg: Color(0xFFE5F2F6),
    infoBorder: Color(0xFFBBD8E0),
    star: Color(0xFFC27208),
    starOff: Color(0xFF9CB3BA),
    rushCardBg: Color(0xFFFFF6F2),
  );

  static const dark = AppPalette(
    primary: Color(0xFF22B8CF),
    primaryBright: Color(0xFF3BC9DB),
    primarySoft: Color(0xFF15303A),
    onPrimary: Color(0xFF051C22),
    navActive: Color(0xFF66E2F5),
    background: Color(0xFF0B1519),
    surface: Color(0xFF132229),
    cardBorder: Color(0xFF233A44),
    text: Color(0xFFEAF4F7),
    muted: Color(0xFF96B0BA),
    inputBorder: Color(0xFF355360),
    receivedBg: Color(0xFF1E323B),
    receivedFg: Color(0xFFB8D2DC),
    washingBg: Color(0xFF123247),
    washingFg: Color(0xFF73CCF8),
    dryingBg: Color(0xFF3A2C10),
    dryingFg: Color(0xFFF6CB70),
    readyBg: Color(0xFF113322),
    readyFg: Color(0xFF6EE49E),
    rushBg: Color(0xFF3D2016),
    rushFg: Color(0xFFFCA580),
    weatherBg: Color(0xFF2B2412),
    weatherBorder: Color(0xFF5E4B1E),
    weatherFg: Color(0xFFF8D88B),
    weatherIconBg: Color(0xFF473A18),
    error: Color(0xFFF28B82),
    errorBg: Color(0xFF3A191A),
    errorBorder: Color(0xFF6E2C2E),
    errorFg: Color(0xFFF8B4AE),
    successBg: Color(0xFF113322),
    successBorder: Color(0xFF255B3D),
    successFg: Color(0xFF6EE49E),
    infoBg: Color(0xFF142D37),
    infoBorder: Color(0xFF284F5E),
    star: Color(0xFFFBBF24),
    starOff: Color(0xFF445D68),
    rushCardBg: Color(0xFF2B1B17),
  );

  static AppPalette of(BuildContext context) {
    final theme = Theme.of(context);
    return theme.extension<AppPalette>() ??
        (theme.brightness == Brightness.dark ? dark : light);
  }

  @override
  AppPalette copyWith({
    Color? primary,
    Color? primaryBright,
    Color? primarySoft,
    Color? onPrimary,
    Color? navActive,
    Color? background,
    Color? surface,
    Color? cardBorder,
    Color? text,
    Color? muted,
    Color? inputBorder,
    Color? receivedBg,
    Color? receivedFg,
    Color? washingBg,
    Color? washingFg,
    Color? dryingBg,
    Color? dryingFg,
    Color? readyBg,
    Color? readyFg,
    Color? rushBg,
    Color? rushFg,
    Color? weatherBg,
    Color? weatherBorder,
    Color? weatherFg,
    Color? weatherIconBg,
    Color? error,
    Color? errorBg,
    Color? errorBorder,
    Color? errorFg,
    Color? successBg,
    Color? successBorder,
    Color? successFg,
    Color? infoBg,
    Color? infoBorder,
    Color? star,
    Color? starOff,
    Color? rushCardBg,
  }) {
    return AppPalette(
      primary: primary ?? this.primary,
      primaryBright: primaryBright ?? this.primaryBright,
      primarySoft: primarySoft ?? this.primarySoft,
      onPrimary: onPrimary ?? this.onPrimary,
      navActive: navActive ?? this.navActive,
      background: background ?? this.background,
      surface: surface ?? this.surface,
      cardBorder: cardBorder ?? this.cardBorder,
      text: text ?? this.text,
      muted: muted ?? this.muted,
      inputBorder: inputBorder ?? this.inputBorder,
      receivedBg: receivedBg ?? this.receivedBg,
      receivedFg: receivedFg ?? this.receivedFg,
      washingBg: washingBg ?? this.washingBg,
      washingFg: washingFg ?? this.washingFg,
      dryingBg: dryingBg ?? this.dryingBg,
      dryingFg: dryingFg ?? this.dryingFg,
      readyBg: readyBg ?? this.readyBg,
      readyFg: readyFg ?? this.readyFg,
      rushBg: rushBg ?? this.rushBg,
      rushFg: rushFg ?? this.rushFg,
      weatherBg: weatherBg ?? this.weatherBg,
      weatherBorder: weatherBorder ?? this.weatherBorder,
      weatherFg: weatherFg ?? this.weatherFg,
      weatherIconBg: weatherIconBg ?? this.weatherIconBg,
      error: error ?? this.error,
      errorBg: errorBg ?? this.errorBg,
      errorBorder: errorBorder ?? this.errorBorder,
      errorFg: errorFg ?? this.errorFg,
      successBg: successBg ?? this.successBg,
      successBorder: successBorder ?? this.successBorder,
      successFg: successFg ?? this.successFg,
      infoBg: infoBg ?? this.infoBg,
      infoBorder: infoBorder ?? this.infoBorder,
      star: star ?? this.star,
      starOff: starOff ?? this.starOff,
      rushCardBg: rushCardBg ?? this.rushCardBg,
    );
  }

  @override
  AppPalette lerp(ThemeExtension<AppPalette>? other, double t) {
    if (other is! AppPalette) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t) ?? a;
    return AppPalette(
      primary: l(primary, other.primary),
      primaryBright: l(primaryBright, other.primaryBright),
      primarySoft: l(primarySoft, other.primarySoft),
      onPrimary: l(onPrimary, other.onPrimary),
      navActive: l(navActive, other.navActive),
      background: l(background, other.background),
      surface: l(surface, other.surface),
      cardBorder: l(cardBorder, other.cardBorder),
      text: l(text, other.text),
      muted: l(muted, other.muted),
      inputBorder: l(inputBorder, other.inputBorder),
      receivedBg: l(receivedBg, other.receivedBg),
      receivedFg: l(receivedFg, other.receivedFg),
      washingBg: l(washingBg, other.washingBg),
      washingFg: l(washingFg, other.washingFg),
      dryingBg: l(dryingBg, other.dryingBg),
      dryingFg: l(dryingFg, other.dryingFg),
      readyBg: l(readyBg, other.readyBg),
      readyFg: l(readyFg, other.readyFg),
      rushBg: l(rushBg, other.rushBg),
      rushFg: l(rushFg, other.rushFg),
      weatherBg: l(weatherBg, other.weatherBg),
      weatherBorder: l(weatherBorder, other.weatherBorder),
      weatherFg: l(weatherFg, other.weatherFg),
      weatherIconBg: l(weatherIconBg, other.weatherIconBg),
      error: l(error, other.error),
      errorBg: l(errorBg, other.errorBg),
      errorBorder: l(errorBorder, other.errorBorder),
      errorFg: l(errorFg, other.errorFg),
      successBg: l(successBg, other.successBg),
      successBorder: l(successBorder, other.successBorder),
      successFg: l(successFg, other.successFg),
      infoBg: l(infoBg, other.infoBg),
      infoBorder: l(infoBorder, other.infoBorder),
      star: l(star, other.star),
      starOff: l(starOff, other.starOff),
      rushCardBg: l(rushCardBg, other.rushCardBg),
    );
  }
}

/// Static light defaults + [AppColors.of] helper for theme-aware colors.
class AppColors {
  AppColors._();

  static AppPalette of(BuildContext context) => AppPalette.of(context);

  static const primary = Color(0xFF0B7A96);
  static const primaryBright = Color(0xFF1DB3C9);
  static const primarySoft = Color(0xFFE4F4F7);
  static const onPrimary = Color(0xFFFFFFFF);
  static const navActive = Color(0xFF08586E);
  static const background = Color(0xFFF3F9FA);
  static const surface = Color(0xFFFFFFFF);
  static const cardBorder = Color(0xFFD5E6EA);
  static const text = Color(0xFF0E2630);
  static const muted = Color(0xFF476672);
  static const inputBorder = Color(0xFF9BB7BE);

  static const receivedBg = Color(0xFFE6EEF1);
  static const receivedFg = Color(0xFF1E3A47);
  static const washingBg = Color(0xFFD8EEFA);
  static const washingFg = Color(0xFF0A4A6E);
  static const dryingBg = Color(0xFFFEF0C7);
  static const dryingFg = Color(0xFF854D0E);
  static const readyBg = Color(0xFFDCFCE7);
  static const readyFg = Color(0xFF166534);
  static const rushBg = Color(0xFFFFE4D6);
  static const rushFg = Color(0xFF9A3412);

  static const weatherBg = Color(0xFFFFF7E0);
  static const weatherBorder = Color(0xFFF0D78E);
  static const weatherFg = Color(0xFF543800);

  static const error = Color(0xFFB3261E);
  static const errorBg = Color(0xFFFCE8E6);
  static const errorBorder = Color(0xFFE8B4AE);
  static const errorFg = Color(0xFF7A1410);

  static const successBg = Color(0xFFDCFCE7);
  static const successBorder = Color(0xFFA7DFBC);
  static const successFg = Color(0xFF166534);

  static const infoBg = Color(0xFFE5F2F6);
  static const infoBorder = Color(0xFFBBD8E0);

  static const star = Color(0xFFC27208);
  static const starOff = Color(0xFF9CB3BA);
}
