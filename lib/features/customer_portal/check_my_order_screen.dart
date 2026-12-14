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
import '../../core/widgets/status_chip.dart';
import '../../core/widgets/status_timeline.dart';
import '../../models/enums.dart';
import '../../models/order_lookup.dart';
import '../orders/orders_provider.dart';
import '../settings/settings_provider.dart';
import '../shop/shop_code_banner.dart';
import '../shop/shop_provider.dart';

/// Screen 15: no login. The order number AND the mobile number are needed.
class CheckMyOrderScreen extends StatefulWidget {
  const CheckMyOrderScreen({super.key});

  @override
  State<CheckMyOrderScreen> createState() => _CheckMyOrderScreenState();
}

class _CheckMyOrderScreenState extends State<CheckMyOrderScreen> {
  final _formKey = GlobalKey<FormState>();
  final _orderNo = TextEditingController();
  final _mobile = TextEditingController();
  OrderLookup? _found;
  String? _error;
  bool _checking = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<SettingsProvider>().refreshWeather();
    });
  }

  @override
  void dispose() {
    _orderNo.dispose();
    _mobile.dispose();
    super.dispose();
  }

  Future<void> _check() async {
    if (_checking || !_formKey.currentState!.validate()) return;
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
    setState(() {
      _checking = true;
      _error = null;
    });
    try {
      final result = await context
          .read<OrdersProvider>()
          .lookup(_orderNo.text, _mobile.text);
      if (!mounted) return;
      setState(() {
        _checking = false;
        _found = result;
        _error = result == null
            ? 'We could not find an order with that order number and mobile number. Please check both and try again.'
            : null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _checking = false;
        _found = null;
        _error = friendlyError(e);
      });
    }
  }

  void _rate() {
    if (_found == null) {
      showMessage(
        context,
        'Check your order status first, so we know which order to rate.',
        error: true,
      );
      return;
    }
    Navigator.pushNamed(context, Routes.rate, arguments: _found);
  }

  @override
  Widget build(BuildContext context) {
    final order = _found;
    final note = context.watch<SettingsProvider>().weatherNote;

    return PageScaffold(
      title: 'Check my order',
      children: [
        const ShopConnectCard(compact: true),
        const SizedBox(height: 12),
        Text(
          'Enter your order number and the mobile number used at drop-off.',
          style: GoogleFonts.dmSans(fontSize: 14, color: AppColors.muted),
        ),
        const SizedBox(height: 14),
        Form(
          key: _formKey,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: AppTextField(
                  controller: _orderNo,
                  label: 'Order number',
                  hint: '#1001',
                  textInputAction: TextInputAction.next,
                  validate: (v) =>
                      Validators.required(v, 'Enter your order number.'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: AppTextField(
                  controller: _mobile,
                  label: 'Mobile number',
                  hint: '09XX XXX XXXX',
                  keyboardType: TextInputType.phone,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _check(),
                  validate: Validators.mobile,
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9 ]')),
                    LengthLimitingTextInputFormatter(14),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        PrimaryButton(
          label: _checking ? 'Checking…' : 'Check status',
          icon: Icons.search_rounded,
          onPressed: _checking ? null : _check,
        ),
        if (_error != null) ...[
          const SizedBox(height: 16),
          InfoBanner(
            kind: BannerKind.error,
            icon: Icons.error_outline,
            text: _error,
          ),
        ],
        if (order != null) ...[
          const SizedBox(height: 16),
          AppCard(
            padding: const EdgeInsets.all(18),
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
                          Text('Order #${order.orderNo}',
                              style: GoogleFonts.dmSans(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.muted)),
                          const SizedBox(height: 4),
                          Text(
                            '${kgText(order.weightKg)} kg · ${order.service.label}',
                            style: GoogleFonts.dmSans(
                                fontSize: 19, fontWeight: FontWeight.w800),
                          ),
                        ],
                      ),
                    ),
                    StatusChip.status(order.status),
                  ],
                ),
                const SizedBox(height: 14),
                InfoBanner(
                  kind: BannerKind.weather,
                  spans: [
                    TextSpan(
                      text:
                          'Estimated ready: ${longDate(order.estimatedReadyDate)}.',
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    if (note.isNotEmpty) TextSpan(text: ' $note'),
                  ],
                ),
                const SizedBox(height: 18),
                StatusTimeline(
                  current: order.status,
                  labels: const {OrderStatus.ready: 'Ready for pickup'},
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          const InfoBanner(
            kind: BannerKind.info,
            icon: Icons.chat_bubble_outline,
            text: 'We will text you when your laundry is ready for pickup.',
          ),
        ],
        const SizedBox(height: 24),
        PrimaryButton(
          label: 'Book a drop-off or pickup',
          icon: Icons.calendar_today_outlined,
          onPressed: () => Navigator.pushNamed(context, Routes.book),
        ),
        const SizedBox(height: 12),
        SecondaryButton(
          label: 'Rate our service',
          icon: Icons.star_outline_rounded,
          onPressed: _rate,
        ),
      ],
    );
  }
}
