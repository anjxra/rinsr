import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../models/booking.dart';
import '../../models/enums.dart';
import '../theme/app_colors.dart';

class StatusChip extends StatelessWidget {
  const StatusChip({
    super.key,
    required this.label,
    required this.background,
    required this.foreground,
  });

  factory StatusChip.status(OrderStatus status, {Key? key}) {
    final (bg, fg) = switch (status) {
      OrderStatus.received => (AppColors.receivedBg, AppColors.receivedFg),
      OrderStatus.washing => (AppColors.washingBg, AppColors.washingFg),
      OrderStatus.drying => (AppColors.dryingBg, AppColors.dryingFg),
      OrderStatus.ready => (AppColors.readyBg, AppColors.readyFg),
      OrderStatus.pickedUp => (AppColors.receivedBg, AppColors.receivedFg),
    };
    return StatusChip(
        key: key, label: status.label, background: bg, foreground: fg);
  }

  const StatusChip.rush({super.key})
      : label = 'Rush',
        background = AppColors.rushBg,
        foreground = AppColors.rushFg;

  const StatusChip.unclaimed({super.key})
      : label = 'Unclaimed',
        background = AppColors.dryingBg,
        foreground = AppColors.dryingFg;

  factory StatusChip.payment(PaymentStatus status, {Key? key}) {
    return status.isPaid
        ? StatusChip(
            key: key,
            label: 'Paid',
            background: AppColors.readyBg,
            foreground: AppColors.readyFg)
        : StatusChip(
            key: key,
            label: 'Unpaid',
            background: AppColors.dryingBg,
            foreground: AppColors.dryingFg);
  }

  factory StatusChip.booking(Booking booking, {Key? key}) {
    final (bg, fg) = switch (booking.status) {
      BookingStatus.scheduled => (AppColors.washingBg, AppColors.washingFg),
      BookingStatus.droppedOff => (AppColors.readyBg, AppColors.readyFg),
      BookingStatus.pickedUp => (AppColors.readyBg, AppColors.readyFg),
    };
    return StatusChip(
      key: key,
      label: booking.statusLabel,
      background: bg,
      foreground: fg,
    );
  }

  final String label;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        label,
        style: GoogleFonts.dmSans(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: foreground,
        ),
      ),
    );
  }
}

