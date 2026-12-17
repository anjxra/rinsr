import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../models/booking.dart';
import '../../models/enums.dart';
import '../../models/order.dart';
import '../theme/app_colors.dart';

enum _ChipTone {
  custom,
  received,
  washing,
  drying,
  ready,
  rush,
  primarySoft,
}

class StatusChip extends StatelessWidget {
  const StatusChip({
    super.key,
    required this.label,
    required Color this.background,
    required Color this.foreground,
  }) : _tone = _ChipTone.custom;

  const StatusChip._toned({
    super.key,
    required this.label,
    required this._tone,
  })  : background = null,
        foreground = null;

  factory StatusChip.status(OrderStatus status, {Key? key, String? label}) {
    final tone = switch (status) {
      OrderStatus.received => _ChipTone.received,
      OrderStatus.washing => _ChipTone.washing,
      OrderStatus.drying => _ChipTone.drying,
      OrderStatus.ready => _ChipTone.ready,
      OrderStatus.pickedUp => _ChipTone.received,
    };
    return StatusChip._toned(
      key: key,
      label: label ?? status.label,
      tone: tone,
    );
  }

  factory StatusChip.orderStatus(Order order, {Key? key}) => StatusChip.status(
        order.status,
        key: key,
        label: order.statusLabel,
      );

  const StatusChip.rush({super.key})
      : label = 'Rush',
        _tone = _ChipTone.rush,
        background = null,
        foreground = null;

  const StatusChip.unclaimed({super.key})
      : label = 'Unclaimed',
        _tone = _ChipTone.drying,
        background = null,
        foreground = null;

  const StatusChip.soft({super.key, required this.label})
      : _tone = _ChipTone.primarySoft,
        background = null,
        foreground = null;

  factory StatusChip.payment(PaymentStatus status, {Key? key}) {
    return status.isPaid
        ? StatusChip._toned(key: key, label: 'Paid', tone: _ChipTone.ready)
        : StatusChip._toned(key: key, label: 'Unpaid', tone: _ChipTone.drying);
  }

  factory StatusChip.booking(Booking booking, {Key? key}) {
    final tone = switch (booking.status) {
      BookingStatus.scheduled => _ChipTone.washing,
      BookingStatus.droppedOff => _ChipTone.ready,
      BookingStatus.pickedUp => _ChipTone.ready,
    };
    return StatusChip._toned(
      key: key,
      label: booking.statusLabel,
      tone: tone,
    );
  }

  final String label;
  final Color? background;
  final Color? foreground;
  final _ChipTone _tone;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final (bg, fg) = switch (_tone) {
      _ChipTone.custom => (background!, foreground!),
      _ChipTone.received => (c.receivedBg, c.receivedFg),
      _ChipTone.washing => (c.washingBg, c.washingFg),
      _ChipTone.drying => (c.dryingBg, c.dryingFg),
      _ChipTone.ready => (c.readyBg, c.readyFg),
      _ChipTone.rush => (c.rushBg, c.rushFg),
      _ChipTone.primarySoft => (c.primarySoft, c.navActive),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        label,
        style: GoogleFonts.dmSans(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          color: fg,
        ),
      ),
    );
  }
}
