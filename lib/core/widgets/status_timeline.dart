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
    const steps = OrderStatus.values;
    return Column(
      children: [
        for (final step in steps)
          _row(
            step,
            isLast: step == steps.last,
          ),
      ],
    );
  }

  Widget _row(OrderStatus step, {required bool isLast}) {
    final done = step.index < current.index;
    final isCurrent = step == current;
    final upcoming = step.index > current.index;
    final hint = isCurrent ? currentHint : hints[step];
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 30,
            child: Column(
              children: [
                _dot(done: done, isCurrent: isCurrent),
                if (!isLast)
                  Expanded(
                    child: Container(
                      width: 2.5,
                      color: done ? AppColors.primary : AppColors.cardBorder,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: isLast ? 0 : 16, top: 3),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    labels[step] ?? step.label,
                    style: GoogleFonts.dmSans(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: upcoming ? AppColors.muted : AppColors.text,
                    ),
                  ),
                  if (hint != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        hint,
                        style: GoogleFonts.dmSans(
                          fontSize: 13,
                          fontWeight: isCurrent ? FontWeight.w700 : FontWeight.w400,
                          color: isCurrent ? AppColors.primary : AppColors.muted,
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

  Widget _dot({required bool done, required bool isCurrent}) {
    final filled = done || isCurrent;
    return Container(
      width: 30,
      height: 30,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: filled ? AppColors.primary : AppColors.surface,
        border: Border.all(
          color: filled ? AppColors.primary : AppColors.inputBorder,
          width: 2,
        ),
        boxShadow: isCurrent
            ? [
                BoxShadow(
                  color: AppColors.primary.withValues(alpha: 0.25),
                  blurRadius: 0,
                  spreadRadius: 4,
                ),
              ]
            : null,
      ),
      child: done
          ? const Icon(Icons.check, size: 17, color: Colors.white)
          : isCurrent
              ? Center(
                  child: Container(
                    width: 10,
                    height: 10,
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                    ),
                  ),
                )
              : null,
    );
  }
}
