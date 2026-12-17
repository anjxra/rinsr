import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/constants/app_constants.dart';
import '../../core/constants/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/error_text.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/snackbars.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/confirm_delete_dialog.dart';
import '../../core/widgets/page_scaffold.dart';
import '../../core/widgets/selectable_chip.dart';
import '../../core/widgets/status_chip.dart';
import '../../models/booking.dart';
import '../../models/enums.dart';
import '../../models/order.dart';
import '../orders/orders_provider.dart';
import '../settings/settings_provider.dart';
import 'bookings_provider.dart';

/// Screen 12: staff and owner see all bookings by date and time slot.
class BookingScheduleScreen extends StatefulWidget {
  const BookingScheduleScreen({super.key});

  @override
  State<BookingScheduleScreen> createState() => _BookingScheduleScreenState();
}

class _BookingScheduleScreenState extends State<BookingScheduleScreen> {
  DateTime _date = dateOnly(DateTime.now());
  late final Stream<List<Booking>> _stream =
      context.read<BookingsProvider>().watchAll();

  void _shift(int days) {
    setState(() => _date = _date.add(Duration(days: days)));
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2024),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (picked != null) {
      setState(() => _date = dateOnly(picked));
    }
  }

  DateTime _bookingDay(Booking b) {
    if (b.slotKey.contains('_')) {
      final parsed = DateTime.tryParse(b.slotKey.split('_').first);
      if (parsed != null) return dateOnly(parsed);
    }
    return dateOnly(b.date);
  }

  Future<void> _markFulfilled(Booking booking) async {
    try {
      await context.read<BookingsProvider>().markFulfilled(booking);
      if (mounted) {
        showMessage(context, '${booking.name} marked as ${booking.fulfilledStatus.label}.');
      }
    } catch (e) {
      if (mounted) showMessage(context, friendlyError(e), error: true);
    }
  }

  Future<void> _deleteBooking(Booking booking) async {
    final confirmed = await showConfirmDeleteDialog(
      context,
      title: 'Remove booking?',
      message: 'Cancel ${booking.name}’s booking for ${booking.slot}?',
      confirmLabel: 'Remove',
    );
    if (!confirmed || !mounted) return;
    try {
      await context.read<BookingsProvider>().delete(booking);
      if (mounted) showMessage(context, 'Booking removed.');
    } catch (e) {
      if (mounted) showMessage(context, friendlyError(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final limit = context.watch<SettingsProvider>().settings.bookingsPerSlot;
    final selectedKey = DateFormat('yyyy-MM-dd').format(_date);
    OrdersProvider? ordersProvider;
    try {
      ordersProvider = context.read<OrdersProvider>();
    } on ProviderNotFoundException {
      ordersProvider = null;
    }

    return PageScaffold(
      title: 'Bookings',
      children: [
        AppCard(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          child: Row(
            children: [
              IconButton(
                tooltip: 'Previous day',
                constraints: const BoxConstraints(minWidth: 42, minHeight: 42),
                icon: const Icon(Icons.chevron_left, size: 24),
                onPressed: () => _shift(-1),
              ),
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: _pickDate,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Text(
                      longDate(_date),
                      textAlign: TextAlign.center,
                      style: GoogleFonts.dmSans(
                          fontSize: 16.5, fontWeight: FontWeight.w800),
                    ),
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Next day',
                constraints: const BoxConstraints(minWidth: 42, minHeight: 42),
                icon: const Icon(Icons.chevron_right, size: 24),
                onPressed: () => _shift(1),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        StreamBuilder<List<Booking>>(
          stream: _stream,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Center(
                  child: Text(
                    friendlyError(snapshot.error!),
                    style: const TextStyle(color: AppColors.error),
                  ),
                ),
              );
            }
            if (!snapshot.hasData) {
              return const Padding(
                padding: EdgeInsets.symmetric(vertical: 32),
                child: Center(child: CircularProgressIndicator()),
              );
            }
            final allBookings = snapshot.data!;
            final countsByDay = <DateTime, int>{};
            for (final b in allBookings) {
              final day = _bookingDay(b);
              countsByDay[day] = (countsByDay[day] ?? 0) + 1;
            }
            final bookedDays = countsByDay.keys.toList()..sort();

            final dayBookings = allBookings
                .where((b) =>
                    (b.slotKey.isNotEmpty &&
                        b.slotKey.startsWith('${selectedKey}_')) ||
                    sameDay(_bookingDay(b), _date))
                .toList();

            final knownSlots = kTimeSlots.toSet();
            final otherSlotBookings = dayBookings
                .where((b) => !knownSlots.contains(b.slot))
                .toList();

            Widget buildSchedule(List<Order> allOrders) {
              final matchedOrders =
                  OrdersProvider.matchOrdersToBookings(allBookings, allOrders);
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (bookedDays.isNotEmpty) ...[
                    SizedBox(
                      height: 38,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        children: [
                          for (final day in bookedDays) ...[
                            SelectableChip(
                              label: '${shortDate(day)} (${countsByDay[day]})',
                              selected: sameDay(day, _date),
                              height: 36,
                              fontSize: 12,
                              horizontalPadding: 12,
                              onTap: () => setState(() => _date = day),
                            ),
                            const SizedBox(width: 8),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  for (final slot in kTimeSlots)
                    _SlotSection(
                      slot: slot,
                      bookings:
                          dayBookings.where((b) => b.slot == slot).toList(),
                      matchedOrders: matchedOrders,
                      limit: limit,
                      onMarkFulfilled: _markFulfilled,
                      onDelete: _deleteBooking,
                    ),
                  if (otherSlotBookings.isNotEmpty)
                    _SlotSection(
                      slot: 'Other time slots',
                      bookings: otherSlotBookings,
                      matchedOrders: matchedOrders,
                      limit: limit,
                      onMarkFulfilled: _markFulfilled,
                      onDelete: _deleteBooking,
                    ),
                ],
              );
            }

            if (ordersProvider == null) {
              return buildSchedule(const []);
            }
            return StreamBuilder<List<Order>>(
              stream: ordersProvider.stream,
              initialData: ordersProvider.hasData ? ordersProvider.orders : null,
              builder: (_, orderSnap) => buildSchedule(orderSnap.data ?? const []),
            );
          },
        ),
      ],
    );
  }
}

class _SlotSection extends StatelessWidget {
  const _SlotSection({
    required this.slot,
    required this.bookings,
    required this.matchedOrders,
    required this.limit,
    required this.onMarkFulfilled,
    required this.onDelete,
  });

  final String slot;
  final List<Booking> bookings;
  final Map<String, Order> matchedOrders;
  final int limit;
  final ValueChanged<Booking> onMarkFulfilled;
  final ValueChanged<Booking> onDelete;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final full = bookings.length >= limit;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  slot,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.dmSans(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: c.text,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: full ? c.dryingBg : c.readyBg,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  full ? 'Full' : '${bookings.length} of $limit booked',
                  style: GoogleFonts.dmSans(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: full ? c.dryingFg : c.readyFg,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (bookings.isEmpty)
            Text('No bookings yet for this time slot.',
                style: GoogleFonts.dmSans(fontSize: 13, color: c.muted)),
          for (final b in bookings)
            _BookingTile(
              booking: b,
              matchedOrder: matchedOrders[b.docId ?? b.id],
              onMarkFulfilled: () => onMarkFulfilled(b),
              onDelete: () => onDelete(b),
            ),
        ],
      ),
    );
  }
}

class _BookingTile extends StatelessWidget {
  const _BookingTile({
    required this.booking,
    this.matchedOrder,
    required this.onMarkFulfilled,
    required this.onDelete,
  });

  final Booking booking;
  final Order? matchedOrder;
  final VoidCallback onMarkFulfilled;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final actionLabel = booking.type == BookingType.pickup
        ? 'Mark picked up'
        : 'Mark dropped off';
    final effectiveOrderNo = booking.hasOrder
        ? booking.orderNo
        : (matchedOrder?.orderNo ?? '');
    final hasOrder = effectiveOrderNo.isNotEmpty;
    final orderDone = matchedOrder?.status == OrderStatus.pickedUp;
    final displayBooking =
        hasOrder && !booking.status.isCompleted
            ? booking.copyWith(status: booking.fulfilledStatus)
            : booking;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: AppCard(
        padding: const EdgeInsets.all(13),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            booking.name,
                            style: GoogleFonts.dmSans(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: c.text,
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(
                              color: c.primarySoft,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              booking.type.shortLabel,
                              style: GoogleFonts.dmSans(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: c.navActive,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 5),
                      Row(
                        children: [
                          Icon(Icons.phone_outlined,
                              size: 13.5, color: c.muted),
                          const SizedBox(width: 5),
                          Expanded(
                            child: Text(
                              booking.mobile,
                              style: GoogleFonts.dmSans(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: c.muted,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (booking.type == BookingType.pickup &&
                          booking.address.trim().isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(top: 1),
                              child: Icon(Icons.location_on_outlined,
                                  size: 13.5, color: c.muted),
                            ),
                            const SizedBox(width: 5),
                            Expanded(
                              child: Text(
                                booking.address,
                                style: GoogleFonts.dmSans(
                                  fontSize: 12.5,
                                  color: c.muted,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 4),
                IconButton(
                  tooltip: 'Remove booking',
                  constraints:
                      const BoxConstraints(minWidth: 38, minHeight: 38),
                  padding: EdgeInsets.zero,
                  icon: Icon(Icons.delete_outline, size: 19, color: c.muted),
                  onPressed: onDelete,
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                StatusChip.booking(displayBooking),
                if (hasOrder)
                  StatusChip(
                    label: matchedOrder == null
                        ? 'Order #$effectiveOrderNo'
                        : 'Order #$effectiveOrderNo · ${matchedOrder!.statusLabel}',
                    background: orderDone ? c.readyBg : c.primarySoft,
                    foreground: orderDone ? c.readyFg : c.navActive,
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (orderDone)
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(40, 38),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10)),
                      textStyle: GoogleFonts.dmSans(
                          fontSize: 12.5, fontWeight: FontWeight.w700),
                    ),
                    onPressed: null,
                    icon: const Icon(Icons.check_circle_outline, size: 16),
                    label: Text('Done · Order #$effectiveOrderNo'),
                  )
                else if (hasOrder)
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(40, 38),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10)),
                      textStyle: GoogleFonts.dmSans(
                          fontSize: 12.5, fontWeight: FontWeight.w700),
                    ),
                    onPressed: () => Navigator.pushNamed(
                      context,
                      Routes.orderStatus,
                      arguments: effectiveOrderNo,
                    ),
                    icon: const Icon(Icons.receipt_long_outlined, size: 16),
                    label: Text('View order #$effectiveOrderNo'),
                  )
                else if (!booking.status.isCompleted)
                  // Handover required first: customer's laundry must be dropped off
                  // or picked up before Create order becomes available.
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(40, 38),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10)),
                      textStyle: GoogleFonts.dmSans(
                          fontSize: 12.5, fontWeight: FontWeight.w700),
                    ),
                    onPressed: onMarkFulfilled,
                    icon: const Icon(Icons.check_circle_outline, size: 16),
                    label: Text(actionLabel),
                  )
                else
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(40, 38),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10)),
                      textStyle: GoogleFonts.dmSans(
                          fontSize: 12.5, fontWeight: FontWeight.w700),
                    ),
                    onPressed: () => Navigator.pushNamed(
                      context,
                      Routes.newOrder,
                      arguments: <String, String>{
                        'name': booking.name,
                        'mobile': booking.mobile,
                        'bookingId': booking.docId ?? booking.id,
                        'bookingType': booking.type.shortLabel,
                        'address': booking.address,
                      },
                    ),
                    icon: const Icon(Icons.add_rounded, size: 16),
                    label: const Text('Create order'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
