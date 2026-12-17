import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../models/enums.dart';
import '../theme/app_colors.dart';

/// Vertical step list: completed steps with checkmarks, highlighted active
/// step, and upcoming steps.
class StatusTimeline extends StatelessWidget {
  const StatusTimeline({
    super.key,
    required this.current,
    this.labels = const {},
    this.hints = const {},
    this.currentHint,
  });

  final OrderStatus current;

  /// Optional replacement labels (e.g. Ready -> "Ready for pickup").
  final Map<OrderStatus, String> labels;

  /// Small text under a step.
  final Map<OrderStatus, String> hints;
  final String? currentHint;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    const steps = OrderStatus.values;
    return Column(
      children: [
        for (final step in steps)
          _row(
            c,
            step,
            isLast: step == steps.last,
          ),
      ],
    );
  }

  Widget _row(AppPalette c, OrderStatus step, {required bool isLast}) {
    final done = step.index < current.index;
    final isCurrent = step == current;
    final upcoming = step.index > current.index;
    final hint = isCurrent ? currentHint : hints[step];
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 26,
            child: Column(
              children: [
                _dot(c, done: done, isCurrent: isCurrent),
                if (!isLast)
                  Expanded(
                    child: Container(
                      width: 2.2,
                      color: done ? c.primary : c.cardBorder,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: isLast ? 0 : 14, top: 2),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    labels[step] ?? step.label,
                    style: GoogleFonts.dmSans(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: upcoming ? c.muted : c.text,
                    ),
                  ),
                  if (hint != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        hint,
                        style: GoogleFonts.dmSans(
                          fontSize: 12,
                          fontWeight:
                              isCurrent ? FontWeight.w700 : FontWeight.w400,
                          color: isCurrent ? c.primary : c.muted,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _dot(AppPalette c, {required bool done, required bool isCurrent}) {
    final filled = done || isCurrent;
    return Container(
      width: 26,
      height: 26,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: filled ? c.primary : c.surface,
        border: Border.all(
          color: filled ? c.primary : c.inputBorder,
          width: 2,
        ),
        boxShadow: isCurrent
            ? [
                BoxShadow(
                  color: c.primary.withValues(alpha: 0.25),
                  blurRadius: 0,
                  spreadRadius: 3.5,
                ),
              ]
            : null,
      ),
      child: done
          ? Icon(Icons.check, size: 15, color: c.onPrimary)
          : isCurrent
              ? Center(
                  child: Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: c.onPrimary,
                      shape: BoxShape.circle,
                    ),
                  ),
                )
              : null,
    );
  }
}
