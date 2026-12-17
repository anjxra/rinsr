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
    this.radius = 20,
    this.enabled = true,
    this.height = 38,
    this.fontSize = 13,
    this.horizontalPadding = 13,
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
    final c = AppColors.of(context);
    final fg = selected ? c.onPrimary : c.text;
    final bg = !enabled
        ? c.receivedBg
        : selected
            ? c.primary
            : c.surface;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(radius),
      side: BorderSide(
        color: selected ? c.primary : c.inputBorder,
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
                horizontal: horizontalPadding, vertical: 6),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (caption != null)
                  Text(
                    caption!,
                    style: GoogleFonts.dmSans(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: enabled ? fg : c.muted),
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
                            color: enabled ? fg : c.muted,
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
                          color: enabled ? fg : c.muted,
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

