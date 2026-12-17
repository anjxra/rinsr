import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import '../../core/constants/app_constants.dart';
import '../../core/constants/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/error_text.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/snackbars.dart';
import '../../core/utils/validators.dart';
import '../../core/widgets/app_text_field.dart';
import '../../core/widgets/page_scaffold.dart';
import '../../core/widgets/primary_button.dart';
import '../../core/widgets/selectable_chip.dart';
import '../../data/repositories/repositories.dart';
import '../../models/enums.dart';
import '../notifications/sms_provider.dart';
import '../settings/settings_provider.dart';
import '../shop/shop_code_banner.dart';
import '../shop/shop_provider.dart';
import 'bookings_provider.dart';

/// Screen 16: customer books a drop-off or doorstep pickup.
class BookScreen extends StatefulWidget {
  const BookScreen({super.key});

  @override
  State<BookScreen> createState() => _BookScreenState();
}

class _BookScreenState extends State<BookScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _mobile = TextEditingController();
  final _address = TextEditingController();

  late final Stream<Map<String, int>> _countsStream =
      context.read<BookingsProvider>().watchSlotCounts();

  BookingType _type = BookingType.dropOff;
  late DateTime _date = _initialDate();
  String? _slot;
  String? _slotError;
  bool _saving = false;

  static DateTime _initialDate() {
    final now = DateTime.now();
    final today = dateOnly(now);
    final anyOpenToday = kTimeSlots.any(
      (s) => !BookingsProvider.isSlotPast(today, s, now: now),
    );
    return anyOpenToday ? today : today.add(const Duration(days: 1));
  }

  @override
  void dispose() {
    _name.dispose();
    _mobile.dispose();
    _address.dispose();
    super.dispose();
  }

  Future<void> _confirm() async {
    if (_saving) return;
    ShopProvider? shop;
    try {
      shop = context.read<ShopProvider>();
    } on ProviderNotFoundException {
      shop = null;
    }
    if (shop != null && !shop.hasShop) {
      final connected = await showShopCodeDialog(context);
      if (connected == null || !mounted) return;
    }
    final valid = _formKey.currentState!.validate();
    final slotMissing = _slot == null;
    setState(() => _slotError = slotMissing ? 'Please choose a time slot.' : null);
    if (!valid || slotMissing) return;

    if (BookingsProvider.isSlotPast(_date, _slot!)) {
      setState(() {
        _slot = null;
        _slotError =
            'That time slot has already passed. Please choose an upcoming slot.';
      });
      return;
    }

    setState(() => _saving = true);
    final bookings = context.read<BookingsProvider>();
    final sms = context.read<SmsProvider>();
    final navigator = Navigator.of(context);

    try {
      final created = await bookings.book(
        type: _type,
        date: _date,
        slot: _slot!,
        name: _name.text,
        mobile: _mobile.text,
        address: _address.text,
      );
      unawaited(sms.sendBookingReminder(created));
      if (!mounted) return;
      navigator.pushReplacementNamed(Routes.bookingConfirmed);
    } on SlotFullException catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _slot = null;
      });
      showMessage(context, friendlyError(e), error: true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      showMessage(context, friendlyError(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final limit = context.watch<SettingsProvider>().settings.bookingsPerSlot;
    final today = dateOnly(DateTime.now());
    final days = [for (var i = 0; i < 5; i++) today.add(Duration(days: i))];
    ShopProvider? shop;
    try {
      shop = context.watch<ShopProvider>();
    } on ProviderNotFoundException {
      shop = null;
    }

    return PageScaffold(
      title: 'Book a service',
      bottom: PrimaryButton(
        label: _saving ? 'Confirming…' : 'Confirm booking',
        onPressed: _saving ? null : _confirm,
      ),
      children: [
        if (shop != null && shop.hasShop) ...[
          Row(
            children: [
              Icon(Icons.storefront_outlined, size: 15, color: c.primary),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  shop.activeShopName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.dmSans(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: c.navActive,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
        ],
        Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Service type', style: fieldLabelStyle(context)),
              const SizedBox(height: 8),
              Row(
                children: [
                  for (final t in BookingType.values) ...[
                    Expanded(
                      child: _ServiceTypeTile(
                        type: t,
                        selected: _type == t,
                        onTap: () => setState(() => _type = t),
                      ),
                    ),
                    if (t != BookingType.values.last) const SizedBox(width: 10),
                  ],
                ],
              ),
              const SizedBox(height: 16),
              Text('Date', style: fieldLabelStyle(context)),
              const SizedBox(height: 8),
              Row(
                children: [
                  for (final d in days) ...[
                    Expanded(
                      child: SelectableChip(
                        caption: weekdayShort(d),
                        label: '${d.day}',
                        selected: sameDay(d, _date),
                        radius: 12,
                        height: 54,
                        fontSize: 16,
                        horizontalPadding: 6,
                        onTap: () => setState(() {
                          _date = d;
                          _slot = null;
                        }),
                      ),
                    ),
                    if (d != days.last) const SizedBox(width: 6),
                  ],
                ],
              ),
              const SizedBox(height: 16),
              Text('Time slot', style: fieldLabelStyle(context)),
              const SizedBox(height: 8),
              StreamBuilder<Map<String, int>>(
                stream: _countsStream,
                builder: (context, snapshot) {
                  final counts = snapshot.data ?? const <String, int>{};
                  return LayoutBuilder(
                    builder: (context, constraints) {
                      final width = (constraints.maxWidth - 10) / 2;
                      return Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          for (final slot in kTimeSlots)
                            SizedBox(
                              width: width,
                              child: _slotChip(
                                slot,
                                BookingsProvider.isSlotFull(
                                  counts,
                                  _date,
                                  slot,
                                  limit,
                                ),
                              ),
                            ),
                        ],
                      );
                    },
                  );
                },
              ),
              if (_slotError != null) FieldError(_slotError!),
              const SizedBox(height: 8),
              Text(
                'Slots that are full or already past their start time cannot be booked.',
                style: GoogleFonts.dmSans(fontSize: 12, color: c.muted),
              ),
              const SizedBox(height: 16),
              AppTextField(
                controller: _name,
                label: 'Your name',
                hint: 'e.g. Maria Santos',
                textInputAction: TextInputAction.next,
                validate: Validators.yourName,
                textCapitalization: TextCapitalization.words,
              ),
              const SizedBox(height: 16),
              AppTextField(
                controller: _mobile,
                label: 'Mobile number',
                hint: '09XX XXX XXXX',
                keyboardType: TextInputType.phone,
                textInputAction: _type == BookingType.pickup
                    ? TextInputAction.next
                    : TextInputAction.done,
                validate: Validators.mobile,
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9 ]')),
                  LengthLimitingTextInputFormatter(14),
                ],
              ),
              if (_type == BookingType.pickup) ...[
                const SizedBox(height: 16),
                AppTextField(
                  controller: _address,
                  label: 'Pickup address (for doorstep pickup)',
                  hint: 'Street, barangay',
                  textInputAction: TextInputAction.done,
                  validate: (v) =>
                      Validators.required(v, 'Please enter the pickup address.'),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _slotChip(String slot, bool full) {
    final past = BookingsProvider.isSlotPast(_date, slot);
    final disabled = full || past;
    return SelectableChip(
      caption: past ? 'Past' : (full ? 'Full' : null),
      label: slot,
      selected: _slot == slot && !disabled,
      enabled: !disabled,
      radius: 12,
      height: 46,
      fontSize: 13,
      horizontalPadding: 10,
      singleLine: true,
      onTap: () => setState(() {
        _slot = slot;
        _slotError = null;
      }),
    );
  }
}

class _ServiceTypeTile extends StatelessWidget {
  const _ServiceTypeTile({
    required this.type,
    required this.selected,
    required this.onTap,
  });

  final BookingType type;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final fg = selected ? c.onPrimary : c.text;
    final icon = type == BookingType.dropOff
        ? Icons.storefront_outlined
        : Icons.local_shipping_outlined;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
      side: BorderSide(
        color: selected ? c.primary : c.inputBorder,
      ),
    );
    return Material(
      color: selected ? c.primary : c.surface,
      shape: shape,
      child: InkWell(
        customBorder: shape,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 17, color: fg),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  type.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.dmSans(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: fg,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
