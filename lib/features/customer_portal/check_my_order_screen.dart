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

/// Screen 15: no login. The unique order number AND the mobile number are needed.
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

  Future<void> _pasteOrderNo() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim() ?? '';
    if (!mounted) return;
    if (text.isEmpty) {
      showMessage(context, 'Clipboard is empty.', error: true);
      return;
    }
    setState(() {
      _orderNo.text = text.replaceAll('#', '').trim().toUpperCase();
    });
    showMessage(context, 'Order number pasted.');
  }

  Future<void> _copyOrderNo(String orderNo) async {
    await Clipboard.setData(ClipboardData(text: orderNo));
    if (mounted) {
      showMessage(context, 'Order #$orderNo copied to clipboard.');
    }
  }

  Future<void> _check() async {
    if (_checking || !_formKey.currentState!.validate()) return;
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
    if (!_found!.isCompleted) {
      showMessage(
        context,
        'You can rate our service once your order is completed (picked up or delivered).',
        error: true,
      );
      return;
    }
    Navigator.pushNamed(context, Routes.rate, arguments: _found);
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final order = _found;
    final note = context.watch<SettingsProvider>().weatherNote;
    final canRate = order == null || order.isCompleted;

    return PageScaffold(
      title: 'Check my order',
      children: [
        Text(
          'Enter your unique order number and the mobile number used at drop-off.',
          style: GoogleFonts.dmSans(fontSize: 13, color: c.muted),
        ),
        const SizedBox(height: 12),
        Form(
          key: _formKey,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: AppTextField(
                  controller: _orderNo,
                  label: 'Order number',
                  hint: 'e.g. K7M4-1001',
                  textCapitalization: TextCapitalization.characters,
                  textInputAction: TextInputAction.next,
                  suffixIcon: IconButton(
                    tooltip: 'Paste order number',
                    constraints:
                        const BoxConstraints(minWidth: 36, minHeight: 36),
                    icon: Icon(Icons.content_paste_rounded,
                        size: 18, color: c.primary),
                    onPressed: _pasteOrderNo,
                  ),
                  validate: (v) =>
                      Validators.required(v, 'Enter your order number.'),
                ),
              ),
              const SizedBox(width: 10),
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
        const SizedBox(height: 12),
        PrimaryButton(
          label: _checking ? 'Checking…' : 'Check status',
          icon: Icons.search_rounded,
          onPressed: _checking ? null : _check,
        ),
        if (_error != null) ...[
          const SizedBox(height: 14),
          InfoBanner(
            kind: BannerKind.error,
            icon: Icons.error_outline,
            text: _error,
          ),
        ],
        if (order != null) ...[
          const SizedBox(height: 14),
          AppCard(
            padding: const EdgeInsets.all(15),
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
                          if (order.shopName.isNotEmpty) ...[
                            Text(
                              order.shopName,
                              style: GoogleFonts.dmSans(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: c.primary,
                              ),
                            ),
                            const SizedBox(height: 2),
                          ],
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'Order #${order.orderNo}',
                                style: GoogleFonts.dmSans(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: c.muted,
                                ),
                              ),
                              const SizedBox(width: 5),
                              InkWell(
                                borderRadius: BorderRadius.circular(6),
                                onTap: () => _copyOrderNo(order.orderNo),
                                child: Padding(
                                  padding: const EdgeInsets.all(3),
                                  child: Icon(Icons.copy_rounded,
                                      size: 14, color: c.primary),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 3),
                          Text(
                            '${kgText(order.weightKg)} kg · ${order.service.label}',
                            style: GoogleFonts.dmSans(
                              fontSize: 16.5,
                              fontWeight: FontWeight.w800,
                              color: c.text,
                            ),
                          ),
                          if (order.deliveryOption.isDelivery) ...[
                            const SizedBox(height: 3),
                            Text(
                              'Delivery (+${peso(order.deliveryFee > 0 ? order.deliveryFee : deliveryFeeForWeight(order.weightKg))})',
                              style: GoogleFonts.dmSans(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: c.navActive,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    StatusChip.status(
                      order.status,
                      label: order.isCompleted
                          ? order.completionLabel
                          : order.status.label,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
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
                const SizedBox(height: 14),
                StatusTimeline(
                  current: order.status,
                  labels: {
                    OrderStatus.ready: order.deliveryOption.isDelivery
                        ? 'Ready for delivery'
                        : 'Ready for pickup or delivery',
                    OrderStatus.pickedUp: order.completionLabel,
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          const InfoBanner(
            kind: BannerKind.info,
            icon: Icons.chat_bubble_outline,
            text:
                'We will text you when your laundry is ready for pickup or delivery.',
          ),
        ],
        const SizedBox(height: 20),
        PrimaryButton(
          label: 'Book a drop-off or pickup',
          icon: Icons.calendar_today_outlined,
          onPressed: () => Navigator.pushNamed(context, Routes.book),
        ),
        const SizedBox(height: 10),
        SecondaryButton(
          label: 'Rate our service',
          icon: Icons.star_outline_rounded,
          onPressed: canRate ? _rate : null,
        ),
        if (order != null && !order.isCompleted) ...[
          const SizedBox(height: 6),
          Text(
            'Rating unlocks once your order is completed (picked up or delivered).',
            textAlign: TextAlign.center,
            style: GoogleFonts.dmSans(fontSize: 12, color: c.muted),
          ),
        ],
      ],
    );
  }
}
