import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../theme/app_colors.dart';

/// Pill or rounded tile that can be selected (filters, service type,
/// date chips, time slots). A disabled tile is drawn as "Full".
class SelectableChip extends StatelessWidget {
  const SelectableChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.caption,
    this.radius = 22,
    this.enabled = true,
    this.height = 44,
    this.fontSize = 15,
    this.horizontalPadding = 16,
    this.singleLine = false,
  });

  final String label;
  final String? caption;
  final bool selected;
  final VoidCallback? onTap;
  final double radius;
  final bool enabled;
  final double height;
  final double fontSize;
  final double horizontalPadding;
  final bool singleLine;

  @override
  Widget build(BuildContext context) {
    final fg = selected ? AppColors.onPrimary : AppColors.text;
    final bg = !enabled
        ? AppColors.receivedBg
        : selected
            ? AppColors.primary
            : AppColors.surface;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(radius),
      side: BorderSide(
        color: selected ? AppColors.primary : AppColors.inputBorder,
      ),
    );
    return Material(
      color: bg,
      shape: shape,
      child: InkWell(
        customBorder: shape,
        onTap: enabled ? onTap : null,
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: height, minWidth: 44),
          child: Padding(
            padding: EdgeInsets.symmetric(
                horizontal: horizontalPadding, vertical: 8),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (caption != null)
                  Text(
                    caption!,
                    style: GoogleFonts.dmSans(
                        fontSize: 13, fontWeight: FontWeight.w500, color: fg),
                  ),
                singleLine
                    ? FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          label,
                          maxLines: 1,
                          textAlign: TextAlign.center,
                          style: GoogleFonts.dmSans(
                            fontSize: fontSize,
                            fontWeight: FontWeight.w700,
                            color: enabled ? fg : AppColors.muted,
                            decoration:
                                enabled ? null : TextDecoration.lineThrough,
                          ),
                        ),
                      )
                    : Text(
                        label,
                        textAlign: TextAlign.center,
                        style: GoogleFonts.dmSans(
                          fontSize: fontSize,
                          fontWeight: FontWeight.w700,
                          color: enabled ? fg : AppColors.muted,
                          decoration:
                              enabled ? null : TextDecoration.lineThrough,
                        ),
                      ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

