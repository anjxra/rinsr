import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../theme/app_colors.dart';

/// "Label ........ value" row used in order, receipt and booking cards.
class DetailRow extends StatelessWidget {
  const DetailRow({
    super.key,
    required this.label,
    this.value,
    this.valueWidget,
    this.divider = false,
    this.bigValue = false,
    this.boldLabel = false,
  });

  final String label;
  final String? value;
  final Widget? valueWidget;
  final bool divider;
  final bool bigValue;
  final bool boldLabel;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Container(
      constraints: const BoxConstraints(minHeight: 38),
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: divider
          ? BoxDecoration(
              border: Border(bottom: BorderSide(color: c.cardBorder)),
            )
          : null,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: GoogleFonts.dmSans(
              fontSize: 13.5,
              fontWeight: boldLabel ? FontWeight.w800 : FontWeight.w500,
              color: boldLabel ? c.text : c.muted,
            ),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: valueWidget ??
                Text(
                  value ?? '',
                  textAlign: TextAlign.end,
                  style: GoogleFonts.dmSans(
                    fontSize: bigValue ? 21 : 13.5,
                    fontWeight: FontWeight.w800,
                    color: c.text,
                  ),
                ),
          ),
        ],
      ),
    );
  }
}

