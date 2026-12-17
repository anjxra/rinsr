import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../theme/app_colors.dart';
import '../theme/theme_provider.dart';

/// Compact icon button that toggles between Light Mode and Dark Mode.
/// Renders nothing when [ThemeProvider] is absent (isolated widget tests).
class ThemeModeButton extends StatelessWidget {
  const ThemeModeButton({super.key, this.bordered = false});

  final bool bordered;

  @override
  Widget build(BuildContext context) {
    ThemeProvider? theme;
    try {
      theme = context.watch<ThemeProvider>();
    } on ProviderNotFoundException {
      return const SizedBox.shrink();
    }
    final c = AppColors.of(context);
    final isDark = theme.isDark;

    return IconButton(
      tooltip: isDark ? 'Switch to light mode' : 'Switch to dark mode',
      constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
      style: bordered
          ? IconButton.styleFrom(
              backgroundColor: c.surface,
              side: BorderSide(color: c.cardBorder),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(11),
              ),
            )
          : null,
      icon: Icon(
        isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
        size: 20,
        color: isDark ? c.star : c.muted,
      ),
      onPressed: theme.toggle,
    );
  }
}
