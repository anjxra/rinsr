import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import '../../core/constants/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/formatters.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/detail_row.dart';
import '../../core/widgets/info_banner.dart';
import '../../core/widgets/primary_button.dart';
import '../../models/booking.dart';
import '../notifications/sms_provider.dart';
import 'bookings_provider.dart';

/// Screen 17.
class BookingConfirmedScreen extends StatelessWidget {
  const BookingConfirmedScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final booking = context.read<BookingsProvider>().lastBooking;
    SmsProvider? sms;
    try {
      sms = context.watch<SmsProvider>();
    } on ProviderNotFoundException {
      sms = null;
    }

    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 40, 20, 20),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: math.max(0.0, constraints.maxHeight - 60),
              ),
              child: IntrinsicHeight(
                child: Column(
                  children: [
                    Container(
                      width: 80,
                      height: 80,
                      decoration: const BoxDecoration(
                        color: AppColors.readyBg,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.check_rounded,
                          size: 44, color: AppColors.readyFg),
                    ),
                    const SizedBox(height: 20),
                    Text('Booking confirmed',
                        style: GoogleFonts.dmSans(
                            fontSize: 25, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 8),
                    Text(
                      'We send your booking confirmation SMS automatically inside the app.',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.dmSans(
                          fontSize: 15.5, color: AppColors.muted, height: 1.4),
                    ),
                    const SizedBox(height: 22),
                    if (booking != null)
                      AppCard(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 18, vertical: 6),
                        child: Column(
                          children: [
                            DetailRow(
                                label: 'Booking ID',
                                value: booking.id,
                                divider: true),
                            DetailRow(
                                label: 'Service type',
                                value: booking.type.label,
                                divider: true),
                            DetailRow(
                                label: 'Date',
                                value: longDate(booking.date),
                                divider: true),
                            DetailRow(
                                label: 'Time slot',
                                value: booking.slot,
                                divider: true),
                            DetailRow(
                                label: 'Name',
                                value: booking.name,
                                divider: true),
                            DetailRow(label: 'Mobile', value: booking.mobile),
                          ],
                        ),
                      ),
                    const SizedBox(height: 16),
                    _BookingSmsStatus(booking: booking, sms: sms),
                    const Spacer(),
                    const SizedBox(height: 20),
                    PrimaryButton(
                      label: 'Check my order',
                      onPressed: () => Navigator.pushReplacementNamed(
                          context, Routes.checkOrder),
                    ),
                    const SizedBox(height: 12),
                    SecondaryButton(
                      label: 'Back to start',
                      onPressed: () =>
                          Navigator.popUntil(context, (r) => r.isFirst),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BookingSmsStatus extends StatelessWidget {
  const _BookingSmsStatus({required this.booking, required this.sms});

  final Booking? booking;
  final SmsProvider? sms;

  @override
  Widget build(BuildContext context) {
    final sending = sms?.sendingBookingSms ?? false;
    final log = sms?.lastBookingLog;

    if (sending) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          color: AppColors.infoBg,
          borderRadius: BorderRadius.circular(24),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            const SizedBox(width: 8),
            Text(
              'Sending SMS to ${booking?.mobile ?? ''}…',
              style: GoogleFonts.dmSans(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: AppColors.navActive,
              ),
            ),
          ],
        ),
      );
    }

    if (log != null && !log.success && booking != null && sms != null) {
      return Column(
        children: [
          InfoBanner(
            kind: BannerKind.weather,
            icon: Icons.sms_failed_outlined,
            title: 'SMS queued for shop phone',
            text: log.error.isEmpty
                ? 'Could not send directly from this device.'
                : log.error,
          ),
          const SizedBox(height: 10),
          SecondaryButton(
            label: 'Retry SMS now',
            icon: Icons.refresh_rounded,
            onPressed: () => sms!.sendBookingReminder(booking!),
          ),
        ],
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.readyBg,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.chat_bubble_outline,
              size: 18, color: AppColors.readyFg),
          const SizedBox(width: 8),
          Text(
            log?.success == true
                ? 'SMS sent to ${booking?.mobile ?? log!.mobile}'
                : 'SMS reminder scheduled',
            style: GoogleFonts.dmSans(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: AppColors.readyFg),
          ),
        ],
      ),
    );
  }
}
