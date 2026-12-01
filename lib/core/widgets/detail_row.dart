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
    return Container(
      constraints: const BoxConstraints(minHeight: 44),
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: divider
          ? const BoxDecoration(
              border: Border(bottom: BorderSide(color: AppColors.cardBorder)),
            )
          : null,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: GoogleFonts.dmSans(
              fontSize: 16,
              fontWeight: boldLabel ? FontWeight.w800 : FontWeight.w400,
              color: boldLabel ? AppColors.text : AppColors.muted,
            ),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: valueWidget ??
                Text(
                  value ?? '',
                  textAlign: TextAlign.end,
                  style: GoogleFonts.dmSans(
                    fontSize: bigValue ? 28 : 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
          ),
        ],
      ),
    );
  }
}

