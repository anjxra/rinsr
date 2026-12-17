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
    final c = AppColors.of(context);
    final (bg, border, fg) = switch (kind) {
      BannerKind.weather => (c.weatherBg, c.weatherBorder, c.weatherFg),
      BannerKind.error => (c.errorBg, c.errorBorder, c.errorFg),
      BannerKind.success => (c.successBg, c.successBorder, c.successFg),
      BannerKind.info => (c.infoBg, c.infoBorder, c.text),
    };
    final base = GoogleFonts.dmSans(fontSize: 13, color: fg, height: 1.35);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: bg,
        border: Border.all(color: border),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 20, color: fg),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (title != null)
                  Text(title!,
                      style: base.copyWith(
                          fontWeight: FontWeight.w800, fontSize: 13.5)),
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

