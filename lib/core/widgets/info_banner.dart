import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../theme/app_colors.dart';

enum BannerKind { weather, error, success, info }

/// Colored note box used for weather notes, errors, SMS results and hints.
class InfoBanner extends StatelessWidget {
  const InfoBanner({
    super.key,
    required this.kind,
    this.title,
    this.text,
    this.spans,
    this.icon,
  });

  final BannerKind kind;
  final String? title;
  final String? text;

  /// Rich text alternative to [text].
  final List<InlineSpan>? spans;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final (bg, border, fg) = switch (kind) {
      BannerKind.weather => (
          AppColors.weatherBg,
          AppColors.weatherBorder,
          AppColors.weatherFg
        ),
      BannerKind.error => (
          AppColors.errorBg,
          AppColors.errorBorder,
          AppColors.errorFg
        ),
      BannerKind.success => (
          AppColors.successBg,
          AppColors.successBorder,
          AppColors.successFg
        ),
      BannerKind.info => (
          AppColors.infoBg,
          AppColors.infoBorder,
          AppColors.text
        ),
    };
    final base = GoogleFonts.dmSans(fontSize: 15, color: fg, height: 1.35);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: bg,
        border: Border.all(color: border),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 24, color: fg),
            const SizedBox(width: 14),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (title != null)
                  Text(title!,
                      style: base.copyWith(
                          fontWeight: FontWeight.w800, fontSize: 16)),
                if (spans != null)
                  Text.rich(TextSpan(style: base, children: spans))
                else if (text != null)
                  Text(text!, style: base),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

