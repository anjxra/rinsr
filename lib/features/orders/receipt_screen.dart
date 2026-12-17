import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/error_text.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/snackbars.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/detail_row.dart';
import '../../core/widgets/info_banner.dart';
import '../../core/widgets/page_scaffold.dart';
import '../../core/widgets/primary_button.dart';
import '../../core/widgets/rinsr_logo.dart';
import '../../core/widgets/selectable_chip.dart';
import '../../core/widgets/status_chip.dart';
import '../../models/enums.dart';
import '../../models/order.dart';
import '../notifications/sms_provider.dart';
import '../settings/settings_provider.dart';
import '../shop/shop_provider.dart';
import 'order_status_screen.dart';
import 'orders_provider.dart';
import 'widgets/orders_stream_builder.dart';

class ReceiptScreen extends StatefulWidget {
  const ReceiptScreen({super.key});

  @override
  State<ReceiptScreen> createState() => _ReceiptScreenState();
}

class _ReceiptScreenState extends State<ReceiptScreen> {
  PaymentStatus _selectedMethod = PaymentStatus.paidGcash;
  DeliveryOption? _selectedDelivery;
  bool _busy = false;

  Future<void> _copyOrderNo(String orderNo) async {
    await Clipboard.setData(ClipboardData(text: orderNo));
    if (mounted) {
      showMessage(context, 'Order #$orderNo copied to clipboard.');
    }
  }

  Future<void> _setDelivery(Order order, DeliveryOption option) async {
    if (_busy || order.receiptIssued) return;
    setState(() {
      _selectedDelivery = option;
      _busy = true;
    });
    try {
      await context.read<OrdersProvider>().setDeliveryOption(
            order,
            option: option,
          );
    } catch (e) {
      if (mounted) showMessage(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _markPaid(Order order) async {
    if (_busy || order.paymentStatus.isPaid) return;
    setState(() => _busy = true);
    try {
      await context.read<OrdersProvider>().markPaid(order, _selectedMethod);
      if (mounted) {
        showMessage(
          context,
          'Order #${order.orderNo} marked as paid (${_selectedMethod.method}).',
        );
      }
    } catch (e) {
      if (mounted) showMessage(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _issueReceipt(Order order) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final orders = context.read<OrdersProvider>();
      final sms = context.read<SmsProvider>();
      final updated = await orders.issueReceipt(
        order,
        paymentMethod: order.paymentStatus.isPaid ? null : _selectedMethod,
        deliveryOption: _selectedDelivery ?? order.deliveryOption,
      );
      var emailSent = false;
      if (updated.email.isNotEmpty) {
        final log = await sms.sendEmailReceipt(updated);
        emailSent = log.success;
      }
      if (mounted) {
        showMessage(
          context,
          emailSent
              ? 'Receipt issued and emailed to ${updated.email}.'
              : 'Receipt issued for Order #${order.orderNo}.',
        );
      }
    } catch (e) {
      if (mounted) showMessage(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final orderNo = ModalRoute.of(context)!.settings.arguments as String;
    return OrdersStreamBuilder(
      withScaffold: true,
      builder: (context, allOrders) {
        final order = OrdersProvider.byNo(allOrders, orderNo);
        if (order == null) {
          return const PageScaffold(
            title: 'Receipt',
            children: [Text('This order could not be found.')],
          );
        }
        final paid = order.paymentStatus.isPaid;
        final delivery = _selectedDelivery ?? order.deliveryOption;
        final deliveryFee = delivery.isDelivery
            ? deliveryFeeForWeight(order.weightKg)
            : 0.0;
        final previewOrder = order.copyWith(
          deliveryOption: delivery,
          deliveryFee: deliveryFee,
        );
        final completion = previewOrder.completionLabel;

        String shopName = '';
        try {
          shopName = context.watch<SettingsProvider>().settings.shopName.trim();
        } on ProviderNotFoundException {
          shopName = '';
        }
        try {
          final scopeName = context.watch<ShopProvider>().activeShopName.trim();
          if (shopName.isEmpty || shopName == 'My Laundry Shop') {
            if (scopeName.isNotEmpty) shopName = scopeName;
          }
        } on ProviderNotFoundException {
          // Optional in isolated widget tests.
        }

        return PageScaffold(
          title: 'Receipt',
          children: [
            AppCard(
              padding: const EdgeInsets.fromLTRB(18, 18, 18, 10),
              child: Column(
                children: [
                  if (shopName.isNotEmpty) ...[
                    Text(
                      shopName,
                      textAlign: TextAlign.center,
                      style: GoogleFonts.dmSans(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: c.primary,
                      ),
                    ),
                    const SizedBox(height: 4),
                  ] else ...[
                    const RinsrLogo.compact(),
                    const SizedBox(height: 6),
                  ],
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        'Order #${order.orderNo} · ${longDate(order.createdAt)}',
                        style: GoogleFonts.dmSans(fontSize: 13, color: c.muted),
                      ),
                      const SizedBox(width: 6),
                      InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: () => _copyOrderNo(order.orderNo),
                        child: Padding(
                          padding: const EdgeInsets.all(4),
                          child: Icon(Icons.copy_rounded,
                              size: 15, color: c.primary),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  const _DashedLine(),
                  const SizedBox(height: 4),
                  DetailRow(
                      label: 'Customer',
                      value: order.customerName,
                      divider: true),
                  DetailRow(
                      label: 'Service',
                      value: order.service.label,
                      divider: true),
                  DetailRow(
                      label: 'Weight',
                      value: '${kgText(order.weightKg)} kg',
                      divider: true),
                  DetailRow(
                      label: 'Price per kilo',
                      value: peso(order.pricePerKg),
                      divider: true),
                  DetailRow(
                      label: 'Rush fee',
                      value: peso(order.rush ? order.rushFee : 0),
                      divider: true),
                  DetailRow(
                    label: delivery.isDelivery
                        ? 'Delivery (${deliveryTierLabel(order.weightKg)})'
                        : 'Fulfillment',
                    value: delivery.isDelivery
                        ? peso(deliveryFee)
                        : 'Pickup (Free)',
                    divider: true,
                  ),
                  DetailRow(
                    label: 'Total',
                    value: peso(previewOrder.total),
                    bigValue: true,
                    boldLabel: true,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            AppCard(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  DetailRow(
                    label: 'Payment status',
                    divider: true,
                    valueWidget: Align(
                      alignment: Alignment.centerRight,
                      child: StatusChip.payment(order.paymentStatus),
                    ),
                  ),
                  DetailRow(
                    label: 'Payment method',
                    value: order.paymentStatus.method,
                    divider: true,
                  ),
                  DetailRow(
                    label: 'Receipt status',
                    valueWidget: Align(
                      alignment: Alignment.centerRight,
                      child: StatusChip(
                        label: order.receiptIssued ? 'Issued' : 'Not issued',
                        background:
                            order.receiptIssued ? c.readyBg : c.dryingBg,
                        foreground:
                            order.receiptIssued ? c.readyFg : c.dryingFg,
                      ),
                    ),
                  ),
                  if (!order.receiptIssued) ...[
                    Divider(height: 20, color: c.cardBorder),
                    Text(
                      'Pickup or Delivery',
                      style: GoogleFonts.dmSans(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: c.text,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '1–5 kg: ₱50 · 6–10 kg: ₱100 · 11+ kg: ₱150',
                      style: GoogleFonts.dmSans(fontSize: 11.5, color: c.muted),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: SelectableChip(
                            label: 'Pickup (Free)',
                            selected: !delivery.isDelivery,
                            enabled: !_busy,
                            radius: 12,
                            height: 40,
                            fontSize: 12.5,
                            horizontalPadding: 8,
                            singleLine: true,
                            onTap: () =>
                                _setDelivery(order, DeliveryOption.pickup),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: SelectableChip(
                            label:
                                'Delivery (+${peso(deliveryFeeForWeight(order.weightKg))})',
                            selected: delivery.isDelivery,
                            enabled: !_busy,
                            radius: 12,
                            height: 40,
                            fontSize: 12.5,
                            horizontalPadding: 8,
                            singleLine: true,
                            onTap: () =>
                                _setDelivery(order, DeliveryOption.delivery),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                  ],
                  if (!paid) ...[
                    Divider(height: 20, color: c.cardBorder),
                    Text(
                      'Choose payment method',
                      style: GoogleFonts.dmSans(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: c.text,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final method in PaymentStatus.paidOptions)
                          SelectableChip(
                            label: method.method,
                            selected: _selectedMethod == method,
                            onTap: () =>
                                setState(() => _selectedMethod = method),
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 16),
            if (order.receiptIssued) ...[
              InfoBanner(
                kind: BannerKind.success,
                icon: Icons.check_circle_outline,
                title: 'Receipt issued',
                text:
                    'This receipt is recorded and ready for ${completion.toLowerCase()} completion.',
              ),
              const SizedBox(height: 12),
            ],
            if (!order.receiptIssued) ...[
              PrimaryButton(
                label: _busy
                    ? 'Issuing receipt…'
                    : paid
                        ? 'Issue receipt'
                        : 'Issue receipt (${_selectedMethod.method})',
                icon: Icons.receipt_long_outlined,
                onPressed: _busy ? null : () => _issueReceipt(order),
              ),
              if (!paid) ...[
                const SizedBox(height: 10),
                SecondaryButton(
                  label: 'Mark as paid only (${_selectedMethod.method})',
                  icon: Icons.payments_outlined,
                  onPressed: _busy ? null : () => _markPaid(order),
                ),
              ],
            ] else if (order.canMarkPickedUp) ...[
              PrimaryButton(
                label: 'Mark as $completion',
                icon: Icons.check_circle_outline,
                onPressed: _busy ? null : () => advanceOrder(context, order),
              ),
            ] else if (!paid) ...[
              PrimaryButton(
                label: 'Mark as paid (${_selectedMethod.method})',
                icon: Icons.payments_outlined,
                onPressed: _busy ? null : () => _markPaid(order),
              ),
            ],
            const SizedBox(height: 10),
            SecondaryButton(
              label: 'Send receipt by email',
              icon: Icons.mail_outline,
              onPressed: () async {
                if (order.email.isEmpty) {
                  showMessage(
                    context,
                    'This customer has no email address, so the receipt was not sent.',
                    error: true,
                  );
                  return;
                }
                final log =
                    await context.read<SmsProvider>().sendEmailReceipt(order);
                if (!context.mounted) return;
                if (log.success) {
                  showMessage(context, 'Receipt sent to ${order.email}.');
                } else {
                  showMessage(
                    context,
                    log.error.isEmpty
                        ? 'Could not send receipt email.'
                        : log.error,
                    error: true,
                  );
                }
              },
            ),
          ],
        );
      },
    );
  }
}

class _DashedLine extends StatelessWidget {
  const _DashedLine();

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final count = (constraints.maxWidth / 8).floor();
        return Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: List.generate(
            count,
            (_) => Container(width: 4, height: 1, color: c.inputBorder),
          ),
        );
      },
    );
  }
}
