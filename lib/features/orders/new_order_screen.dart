import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import '../../core/constants/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/error_text.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/snackbars.dart';
import '../../core/utils/validators.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_text_field.dart';
import '../../core/widgets/info_banner.dart';
import '../../core/widgets/page_scaffold.dart';
import '../../core/widgets/primary_button.dart';
import '../../models/enums.dart';
import '../../data/repositories/repositories.dart';
import '../bookings/bookings_provider.dart';
import '../customers/customers_provider.dart';
import '../notifications/sms_provider.dart';
import '../settings/settings_provider.dart';
import 'orders_provider.dart';

class NewOrderScreen extends StatefulWidget {
  const NewOrderScreen({super.key});

  @override
  State<NewOrderScreen> createState() => _NewOrderScreenState();
}

class _NewOrderScreenState extends State<NewOrderScreen> {
  final _formKey = GlobalKey<FormState>();
  final _scroll = ScrollController();
  final _name = TextEditingController();
  final _mobile = TextEditingController();
  final _email = TextEditingController();
  final _weight = TextEditingController();
  final _pickup = TextEditingController();

  ServiceType _service = ServiceType.washFold;
  PaymentStatus _payment = PaymentStatus.unpaid;
  bool _rush = false;
  DateTime? _pickupDate;
  String? _bookingId;
  String? _bookingType;
  String _bookingAddress = '';
  bool _showBanner = false;
  bool _prefilled = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<SettingsProvider>().refreshWeather();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // A booking can open this screen with the customer already filled in.
    if (_prefilled) return;
    _prefilled = true;
    final args = ModalRoute.of(context)?.settings.arguments;
    if (args is Map<String, String>) {
      _name.text = args['name'] ?? '';
      _mobile.text = args['mobile'] ?? '';
      _email.text = args['email'] ?? '';
      _bookingId = args['bookingId'];
      _bookingType = args['bookingType'];
      _bookingAddress = args['address'] ?? '';
      if (_email.text.isEmpty && _mobile.text.isNotEmpty) {
        try {
          final existing =
              context.read<CustomersProvider>().byMobile(_mobile.text);
          if (existing != null && existing.email.isNotEmpty) {
            _email.text = existing.email;
          }
        } on ProviderNotFoundException {
          // Optional in isolated widget tests.
        }
      }
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    _name.dispose();
    _mobile.dispose();
    _email.dispose();
    _weight.dispose();
    _pickup.dispose();
    super.dispose();
  }

  double get _weightValue => double.tryParse(_weight.text.trim()) ?? 0;

  Future<void> _choosePickupDate() async {
    final today = dateOnly(DateTime.now());
    final picked = await showDatePicker(
      context: context,
      initialDate: _pickupDate ?? today,
      firstDate: today,
      lastDate: today.add(const Duration(days: 365)),
    );
    if (picked != null) {
      setState(() {
        _pickupDate = picked;
        _pickup.text = inputDate(picked);
      });
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    final valid = _formKey.currentState!.validate();
    setState(() => _showBanner = !valid);
    if (!valid) {
      if (_scroll.hasClients) {
        _scroll.animateTo(
          0,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
      return;
    }

    setState(() => _saving = true);
    final settingsProvider = context.read<SettingsProvider>();
    final settings = settingsProvider.settings;
    final estimated = settingsProvider.estimatedReady(DateTime.now());
    final orders = context.read<OrdersProvider>();
    final customers = context.read<CustomersProvider>();
    BookingsProvider? bookings;
    try {
      bookings = context.read<BookingsProvider>();
    } on ProviderNotFoundException {
      bookings = null;
    }
    SmsProvider? sms;
    try {
      sms = context.read<SmsProvider>();
    } on ProviderNotFoundException {
      sms = null;
    }
    final navigator = Navigator.of(context);

    try {
      if (_bookingId != null && _bookingId!.isNotEmpty && bookings != null) {
        final existingBooking = await bookings.byId(_bookingId!);
        if (existingBooking != null && existingBooking.hasOrder) {
          throw BookingAlreadyOrderedException(existingBooking.orderNo);
        }
      }
      final stamps = await customers.ensure(
        _name.text,
        _mobile.text,
        _email.text,
      );
      final order = await orders.create(
        customerName: _name.text,
        mobile: _mobile.text,
        email: _email.text,
        service: _service,
        weightKg: _weightValue,
        pricePerKg: settings.pricePerKg,
        rush: _rush,
        rushFee: settings.rushFee,
        paymentStatus: _payment,
        pickupDate: _pickupDate ?? estimated,
        estimatedReadyDate: estimated,
        customerStamps: stamps,
        deliveryAddress: _bookingAddress,
      );
      if (_bookingId != null && _bookingId!.isNotEmpty && bookings != null) {
        await bookings.attachOrder(_bookingId!, order.orderNo);
      } else if (bookings != null) {
        final matchingBooking =
            bookings.findPendingBookingForMobile(order.mobile);
        if (matchingBooking != null) {
          await bookings.attachOrder(
            matchingBooking.docId ?? matchingBooking.id,
            order.orderNo,
          );
        }
      }
      final smsLog = await sms?.sendOrderCreatedSms(order);

      if (!mounted) return;
      if (smsLog == null) {
        showMessage(context, 'Order #${order.orderNo} created.');
      } else if (smsLog.success) {
        showMessage(context, 'Order #${order.orderNo} created. SMS sent.');
      } else {
        showMessage(
          context,
          'Order #${order.orderNo} created, but SMS could not be sent.',
          error: true,
        );
      }
      navigator.pushReplacementNamed(Routes.orderStatus,
          arguments: order.orderNo);
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        showMessage(context, friendlyError(e), error: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final settingsProvider = context.watch<SettingsProvider>();
    final settings = settingsProvider.settings;
    final weather = settingsProvider.weather;
    final estimated = settingsProvider.estimatedReady(DateTime.now());
    final total =
        _weightValue * settings.pricePerKg + (_rush ? settings.rushFee : 0);
    final note = settingsProvider.weatherNote;
    final weatherIcon = !weather.available
        ? Icons.cloud_off_outlined
        : weather.rainExpected
            ? Icons.umbrella_outlined
            : Icons.wb_sunny_outlined;
    final breakdown = _weightValue > 0
        ? '${kgText(_weightValue)} kg × ${peso(settings.pricePerKg)}'
            '${_rush ? ' + ${peso(settings.rushFee)}' : ''}'
        : 'Total';

    return PageScaffold(
      title: 'New order',
      scrollController: _scroll,
      bottom: Row(
        children: [
          Expanded(
            flex: 4,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(breakdown,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.dmSans(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: c.muted)),
                Text(peso(total),
                    style: GoogleFonts.dmSans(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: c.text)),
              ],
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            flex: 5,
            child: PrimaryButton(
              label: _saving ? 'Creating…' : 'Create order',
              onPressed: _saving ? null : _save,
            ),
          ),
        ],
      ),
      children: [
        Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (_showBanner) ...[
                const InfoBanner(
                  kind: BannerKind.error,
                  icon: Icons.error_outline,
                  text: 'Please fix the highlighted fields before saving.',
                ),
                const SizedBox(height: 16),
              ],
              if (_bookingId != null && _bookingId!.isNotEmpty) ...[
                InfoBanner(
                  kind: BannerKind.info,
                  icon: Icons.event_available_outlined,
                  text:
                      'Creating order from ${_bookingType ?? 'booking'}. This booking will be marked complete once saved.',
                ),
                const SizedBox(height: 16),
              ],
              AppTextField(
                controller: _name,
                label: 'Customer name',
                hint: 'e.g. Maria Santos',
                textInputAction: TextInputAction.next,
                validate: Validators.name,
                textCapitalization: TextCapitalization.words,
              ),
              const SizedBox(height: 16),
              AppTextField(
                controller: _mobile,
                label: 'Mobile number (for the SMS)',
                hint: '09XX XXX XXXX',
                keyboardType: TextInputType.phone,
                textInputAction: TextInputAction.next,
                validate: Validators.mobile,
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9 ]')),
                  LengthLimitingTextInputFormatter(14),
                ],
              ),
              const SizedBox(height: 16),
              AppTextField(
                controller: _email,
                label: 'Email (optional, for the receipt)',
                hint: 'name@example.com',
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                validate: Validators.optionalEmail,
              ),
              const SizedBox(height: 16),
              AppDropdown<ServiceType>(
                label: 'Service',
                value: _service,
                items: ServiceType.values,
                itemLabel: (s) => s.label,
                onChanged: (v) => setState(() => _service = v),
              ),
              const SizedBox(height: 16),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: AppTextField(
                      controller: _weight,
                      label: 'Weight (kg)',
                      hint: '0.0',
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      textInputAction: TextInputAction.done,
                      validate: Validators.weight,
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                      ],
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _ReadOnlyField(
                      label: 'Price per kg',
                      value: peso(settings.pricePerKg),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              AppTextField(
                controller: _pickup,
                label: 'Pickup date',
                hint: 'mm/dd/yyyy (optional — defaults to ready date)',
                readOnly: true,
                onTap: _choosePickupDate,
                suffixIcon: IconButton(
                  tooltip: 'Choose date',
                  icon: const Icon(Icons.calendar_today_outlined, size: 20),
                  onPressed: _choosePickupDate,
                ),
              ),
              const SizedBox(height: 16),
              InfoBanner(
                kind: BannerKind.weather,
                icon: weatherIcon,
                spans: [
                  TextSpan(
                    text: 'Estimated ready: ${longDate(estimated)}',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  if (note.isNotEmpty) TextSpan(text: '\n$note'),
                ],
              ),
              const SizedBox(height: 16),
              AppCard(
                color: _rush ? c.rushCardBg : c.surface,
                borderColor: _rush ? c.rushBg : c.cardBorder,
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                onTap: () => setState(() => _rush = !_rush),
                child: Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: _rush ? c.rushBg : c.primarySoft,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        Icons.bolt_rounded,
                        color: _rush ? c.rushFg : c.primary,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Rush service',
                              style: GoogleFonts.dmSans(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                  color: c.text)),
                          Text(
                            'Done sooner, +${peso(settings.rushFee)} extra fee',
                            style: GoogleFonts.dmSans(
                                fontSize: 12, color: c.muted),
                          ),
                        ],
                      ),
                    ),
                    Switch(
                      value: _rush,
                      onChanged: (v) => setState(() => _rush = v),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              AppDropdown<PaymentStatus>(
                label: 'Payment status & method',
                value: _payment,
                items: PaymentStatus.values,
                itemLabel: (s) => s.label,
                onChanged: (v) => setState(() => _payment = v),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ReadOnlyField extends StatelessWidget {
  const _ReadOnlyField({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: fieldLabelStyle(context)),
        const SizedBox(height: 5),
        Container(
          height: 44,
          width: double.infinity,
          alignment: Alignment.centerLeft,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: c.primarySoft,
            border: Border.all(color: c.cardBorder),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(value,
              style: GoogleFonts.dmSans(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: c.text)),
        ),
      ],
    );
  }
}
