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
import '../../core/widgets/confirm_delete_dialog.dart';
import '../../core/widgets/detail_row.dart';
import '../../core/widgets/info_banner.dart';
import '../../core/widgets/page_scaffold.dart';
import '../../core/widgets/primary_button.dart';
import '../../core/widgets/section_title.dart';
import '../../core/widgets/selectable_chip.dart';
import '../../core/widgets/status_chip.dart';
import '../../core/widgets/status_timeline.dart';
import '../../models/enums.dart';
import '../../models/order.dart';
import '../customers/customers_provider.dart';
import '../notifications/sms_provider.dart';
import 'orders_provider.dart';
import 'widgets/confirm_pickup_dialog.dart';
import 'widgets/orders_stream_builder.dart';

class OrderStatusScreen extends StatelessWidget {
  const OrderStatusScreen({super.key});

  Future<void> _copyOrderNo(BuildContext context, String orderNo) async {
    await Clipboard.setData(ClipboardData(text: orderNo));
    if (context.mounted) {
      showMessage(context, 'Order #$orderNo copied to clipboard.');
    }
  }

  Future<void> _editOrder(BuildContext context, Order order) async {
    final result = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.of(context).background,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _OrderEditSheet(order: order),
    );
    if (result != null && context.mounted) {
      showMessage(context, result);
    }
  }

  Future<void> _deleteOrder(BuildContext context, Order order) async {
    final confirmed = await showConfirmDeleteDialog(
      context,
      title: 'Delete order #${order.orderNo}?',
      message: 'This removes the order for ${order.customerName} permanently.',
    );
    if (!confirmed || !context.mounted) return;
    final navigator = Navigator.of(context);
    try {
      await context.read<OrdersProvider>().delete(order);
      if (!context.mounted) return;
      showMessage(context, 'Order #${order.orderNo} deleted.');
      navigator.popUntil(
        (r) =>
            r.settings.name != Routes.orderStatus &&
            r.settings.name != Routes.receipt &&
            r.settings.name != Routes.notifications,
      );
    } catch (e) {
      if (context.mounted) showMessage(context, friendlyError(e), error: true);
    }
  }

  Widget? _buildBottomAction(BuildContext context, Order order) {
    final next = order.status.next;
    if (next == null) return null;
    if (order.status == OrderStatus.ready && !order.receiptIssued) {
      return PrimaryButton(
        label: 'Issue receipt',
        icon: Icons.receipt_long_outlined,
        onPressed: () => Navigator.pushNamed(
          context,
          Routes.receipt,
          arguments: order.orderNo,
        ),
      );
    }
    final nextLabel = next == OrderStatus.pickedUp
        ? order.completionLabel
        : next.label;
    return PrimaryButton(
      label: 'Mark as $nextLabel',
      onPressed: () => advanceOrder(context, order),
    );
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
            title: 'Order',
            children: [Text('This order could not be found.')],
          );
        }

        final completion = order.completionLabel;
        final readyHint = order.status == OrderStatus.ready &&
                !order.receiptIssued
            ? 'SMS sent · Choose pickup/delivery & issue receipt to proceed to $completion'
            : order.receiptIssued
                ? 'Receipt issued · ready to mark as ${completion.toLowerCase()}'
                : 'SMS is sent to the customer';

        return PageScaffold(
          title: 'Order #${order.orderNo}',
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (order.status != OrderStatus.pickedUp) ...[
                IconButton(
                  tooltip: 'Edit order',
                  constraints:
                      const BoxConstraints(minWidth: 40, minHeight: 40),
                  style: IconButton.styleFrom(
                    backgroundColor: c.surface,
                    side: BorderSide(color: c.cardBorder),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(11),
                    ),
                  ),
                  icon: Icon(Icons.edit_outlined, size: 19, color: c.primary),
                  onPressed: () => _editOrder(context, order),
                ),
                const SizedBox(width: 6),
              ],
              IconButton(
                tooltip: 'Delete order',
                constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
                style: IconButton.styleFrom(
                  backgroundColor: c.surface,
                  side: BorderSide(color: c.cardBorder),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(11),
                  ),
                ),
                icon: Icon(Icons.delete_outline, size: 19, color: c.error),
                onPressed: () => _deleteOrder(context, order),
              ),
            ],
          ),
          bottom: _buildBottomAction(context, order),
          children: [
            _DetailsCard(
              order: order,
              onCopyOrderNo: () => _copyOrderNo(context, order.orderNo),
            ),
            if (order.status == OrderStatus.ready && !order.receiptIssued) ...[
              const SizedBox(height: 14),
              _FulfillmentOptionCard(order: order),
            ],
            const SizedBox(height: 16),
            const SectionTitle('Status'),
            AppCard(
              padding: const EdgeInsets.all(15),
              child: StatusTimeline(
                current: order.status,
                currentHint: 'Current status',
                labels: {
                  OrderStatus.pickedUp: order.completionLabel,
                },
                hints: {OrderStatus.ready: readyHint},
              ),
            ),
            const SizedBox(height: 14),
            if (order.status == OrderStatus.pickedUp)
              InfoBanner(
                kind: BannerKind.success,
                icon: Icons.check_circle_outline,
                title: 'Completed',
                text: order.deliveryOption.isDelivery
                    ? 'This order has been delivered and recorded.'
                    : 'This order has been picked up and recorded.',
              )
            else if (order.status == OrderStatus.ready &&
                !order.receiptIssued) ...[
              InfoBanner(
                kind: BannerKind.info,
                icon: Icons.receipt_long_outlined,
                title: 'Issue receipt required',
                text:
                    'Choose Pickup or Delivery, then issue the receipt (and confirm payment method if unpaid) before marking this order as $completion.',
              ),
              const SizedBox(height: 10),
              InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => Navigator.pushNamed(
                  context,
                  Routes.notifications,
                  arguments: order.orderNo,
                ),
                child: const InfoBanner(
                  kind: BannerKind.info,
                  icon: Icons.chat_bubble_outline,
                  text: 'Tap here to view SMS notification details.',
                ),
              ),
            ] else if (order.status == OrderStatus.ready &&
                order.receiptIssued) ...[
              InfoBanner(
                kind: BannerKind.success,
                icon: Icons.receipt_long_outlined,
                title: 'Receipt issued',
                text:
                    'You can now proceed to mark this order as $completion.',
              ),
              const SizedBox(height: 10),
              InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => Navigator.pushNamed(
                  context,
                  Routes.notifications,
                  arguments: order.orderNo,
                ),
                child: const InfoBanner(
                  kind: BannerKind.info,
                  icon: Icons.chat_bubble_outline,
                  text: 'Tap here to view SMS notification details.',
                ),
              ),
            ] else
              const InfoBanner(
                kind: BannerKind.info,
                icon: Icons.chat_bubble_outline,
                spans: [
                  TextSpan(text: 'Changing the status to '),
                  TextSpan(
                    text: 'Ready',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                  TextSpan(
                    text: ' sends an SMS and unlocks Pickup or Delivery options.',
                  ),
                ],
              ),
            const SizedBox(height: 14),
            SecondaryButton(
              label: order.receiptIssued
                  ? 'View receipt'
                  : 'Issue / View receipt',
              icon: Icons.receipt_long_outlined,
              onPressed: () => Navigator.pushNamed(
                context,
                Routes.receipt,
                arguments: order.orderNo,
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Moves an order to its next step. Ready sends the SIM SMS and
/// opens the notification screen; Picked up / Delivered requires receiptIssued first and confirmation.
Future<void> advanceOrder(BuildContext context, Order order) async {
  final orders = context.read<OrdersProvider>();
  final sms = context.read<SmsProvider>();
  final customers = context.read<CustomersProvider>();
  final navigator = Navigator.of(context);
  final next = order.status.next;
  if (next == null) return;

  if (next == OrderStatus.pickedUp) {
    final completion = order.completionLabel.toLowerCase();
    if (!order.receiptIssued) {
      showMessage(
        context,
        'Issue the receipt first before marking as $completion.',
        error: true,
      );
      navigator.pushNamed(Routes.receipt, arguments: order.orderNo);
      return;
    }
    final confirmed = await showConfirmPickupDialog(
      context,
      isDelivery: order.deliveryOption.isDelivery,
    );
    if (confirmed != true) return;
  }

  try {
    final updated = await orders.advance(order);
    if (updated == null || !context.mounted) return;

    if (updated.status == OrderStatus.ready) {
      final log = await sms.sendReadySms(updated);
      if (!context.mounted) return;
      if (log.success) {
        showMessage(context, 'Status changed to Ready. SMS sent.');
      } else {
        showMessage(
          context,
          'Status changed to Ready, but SMS could not be sent.',
          error: true,
        );
      }
      navigator.pushNamed(Routes.notifications, arguments: updated.orderNo);
    } else if (updated.status == OrderStatus.pickedUp) {
      final newStamps = await customers.addStamp(updated.mobile);
      await orders.syncStamps(updated.mobile, newStamps);
      final pickupSms = await sms.sendPickedUpSms(updated);
      if (!context.mounted) return;
      final doneText = updated.completionLabel.toLowerCase();
      showMessage(
        context,
        pickupSms.success
            ? 'Order #${updated.orderNo} marked as $doneText. SMS sent.'
            : 'Order #${updated.orderNo} marked as $doneText.',
      );
      navigator.popUntil(
        (r) =>
            r.settings.name != Routes.notifications &&
            r.settings.name != Routes.receipt,
      );
    } else {
      showMessage(context, 'Status changed to ${updated.status.label}.');
    }
  } catch (e) {
    if (context.mounted) showMessage(context, friendlyError(e), error: true);
  }
}

class _FulfillmentOptionCard extends StatefulWidget {
  const _FulfillmentOptionCard({required this.order});

  final Order order;

  @override
  State<_FulfillmentOptionCard> createState() => _FulfillmentOptionCardState();
}

class _FulfillmentOptionCardState extends State<_FulfillmentOptionCard> {
  late final TextEditingController _address =
      TextEditingController(text: widget.order.deliveryAddress);
  bool _saving = false;

  @override
  void didUpdateWidget(covariant _FulfillmentOptionCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.order.orderNo != widget.order.orderNo) {
      _address.text = widget.order.deliveryAddress;
    }
  }

  @override
  void dispose() {
    _address.dispose();
    super.dispose();
  }

  Future<void> _select(DeliveryOption option) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await context.read<OrdersProvider>().setDeliveryOption(
            widget.order,
            option: option,
            address: option.isDelivery ? _address.text.trim() : '',
          );
      if (mounted) {
        final fee = deliveryFeeForWeight(widget.order.weightKg);
        showMessage(
          context,
          option.isDelivery
              ? 'Delivery selected (+${peso(fee)} for ${deliveryTierLabel(widget.order.weightKg)}).'
              : 'Pickup selected (no delivery fee).',
        );
      }
    } catch (e) {
      if (mounted) showMessage(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _saveAddress() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await context.read<OrdersProvider>().setDeliveryOption(
            widget.order,
            option: DeliveryOption.delivery,
            address: _address.text.trim(),
          );
      if (mounted) showMessage(context, 'Delivery address saved.');
    } catch (e) {
      if (mounted) showMessage(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final order = widget.order;
    final fee = deliveryFeeForWeight(order.weightKg);
    final tier = deliveryTierLabel(order.weightKg);

    return AppCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.local_shipping_outlined, size: 18, color: c.primary),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  'Pickup or Delivery',
                  style: GoogleFonts.dmSans(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: c.text,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Delivery fees: 1–5 kg = ₱50 · 6–10 kg = ₱100 · 11+ kg = ₱150',
            style: GoogleFonts.dmSans(fontSize: 11.5, color: c.muted),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: SelectableChip(
                  label: 'Pickup (Free)',
                  selected: !order.deliveryOption.isDelivery,
                  enabled: !_saving,
                  radius: 12,
                  height: 42,
                  fontSize: 12.5,
                  horizontalPadding: 8,
                  singleLine: true,
                  onTap: () => _select(DeliveryOption.pickup),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: SelectableChip(
                  label: 'Delivery (+${peso(fee)})',
                  selected: order.deliveryOption.isDelivery,
                  enabled: !_saving,
                  radius: 12,
                  height: 42,
                  fontSize: 12.5,
                  horizontalPadding: 8,
                  singleLine: true,
                  onTap: () => _select(DeliveryOption.delivery),
                ),
              ),
            ],
          ),
          if (order.deliveryOption.isDelivery) ...[
            const SizedBox(height: 10),
            Text(
              'Weight: ${kgText(order.weightKg)} kg ($tier) → +${peso(fee)} delivery fee',
              style: GoogleFonts.dmSans(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: c.navActive,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: AppTextField(
                    controller: _address,
                    label: 'Delivery address (optional)',
                    hint: 'Street, barangay',
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _saveAddress(),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  height: 44,
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(64, 44),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                    ),
                    onPressed: _saving ? null : _saveAddress,
                    child: const Text('Save'),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _DetailsCard extends StatelessWidget {
  const _DetailsCard({
    required this.order,
    required this.onCopyOrderNo,
  });

  final Order order;
  final VoidCallback onCopyOrderNo;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return AppCard(
      padding: const EdgeInsets.fromLTRB(15, 12, 15, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              StatusChip.orderStatus(order),
              StatusChip.payment(order.paymentStatus),
              if (order.deliveryOption.isDelivery)
                const StatusChip.soft(label: 'Delivery'),
              if (order.receiptIssued)
                const StatusChip.soft(label: 'Receipt issued'),
              if (order.rush) const StatusChip.rush(),
              if (order.isUnclaimed) const StatusChip.unclaimed(),
            ],
          ),
          const SizedBox(height: 6),
          DetailRow(
            label: 'Order #',
            divider: true,
            valueWidget: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  order.orderNo,
                  style: GoogleFonts.dmSans(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: c.text,
                  ),
                ),
                const SizedBox(width: 6),
                Tooltip(
                  message: 'Copy order number',
                  child: InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: onCopyOrderNo,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 7, vertical: 3),
                      decoration: BoxDecoration(
                        color: c.primarySoft,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.copy_rounded, size: 12.5, color: c.primary),
                          const SizedBox(width: 3),
                          Text(
                            'Copy',
                            style: GoogleFonts.dmSans(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: c.navActive,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          DetailRow(
            label: 'Customer',
            value: order.customerName,
            divider: true,
          ),
          DetailRow(label: 'Mobile', value: order.mobile, divider: true),
          DetailRow(
            label: 'Service',
            value: '${order.service.label} · ${kgText(order.weightKg)} kg',
            divider: true,
          ),
          DetailRow(
            label: 'Fulfillment',
            value: order.deliveryOption.isDelivery
                ? 'Delivery (+${peso(order.effectiveDeliveryFee)})'
                : 'Pickup (Free)',
            divider: true,
          ),
          if (order.deliveryOption.isDelivery &&
              order.deliveryAddress.trim().isNotEmpty)
            DetailRow(
              label: 'Address',
              value: order.deliveryAddress.trim(),
              divider: true,
            ),
          DetailRow(
            label: 'Payment',
            value: order.paymentStatus.label,
            divider: true,
          ),
          DetailRow(
            label: 'Target date',
            value: longDate(order.pickupDate),
            divider: true,
          ),
          DetailRow(label: 'Total', value: peso(order.total), boldLabel: true),
        ],
      ),
    );
  }
}

class _OrderEditSheet extends StatefulWidget {
  const _OrderEditSheet({required this.order});

  final Order order;

  @override
  State<_OrderEditSheet> createState() => _OrderEditSheetState();
}

class _OrderEditSheetState extends State<_OrderEditSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _weight;
  late ServiceType _service;
  late bool _rush;
  late DateTime _pickupDate;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _weight = TextEditingController(text: kgText(widget.order.weightKg));
    _service = widget.order.service;
    _rush = widget.order.rush;
    _pickupDate = widget.order.pickupDate;
  }

  @override
  void dispose() {
    _weight.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final today = dateOnly(DateTime.now());
    final picked = await showDatePicker(
      context: context,
      initialDate: _pickupDate.isBefore(today) ? today : _pickupDate,
      firstDate: today,
      lastDate: today.add(const Duration(days: 365)),
    );
    if (picked != null) {
      setState(() => _pickupDate = picked);
    }
  }

  Future<void> _save() async {
    if (_saving || !_formKey.currentState!.validate()) return;
    final parsedWeight = double.tryParse(_weight.text.trim());
    if (parsedWeight == null || parsedWeight <= 0) return;

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final updated = widget.order.copyWith(
        service: _service,
        weightKg: parsedWeight,
        rush: _rush,
        pickupDate: _pickupDate,
      );
      await context.read<OrdersProvider>().updateDetails(updated);
      if (mounted) {
        Navigator.pop(context, 'Order #${widget.order.orderNo} updated.');
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = friendlyError(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final kg = double.tryParse(_weight.text.trim()) ?? 0;
    final deliveryAdd = widget.order.deliveryOption.isDelivery
        ? deliveryFeeForWeight(kg)
        : 0.0;
    final total =
        kg * widget.order.pricePerKg + (_rush ? widget.order.rushFee : 0) + deliveryAdd;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        20,
        20,
        20 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Edit Order #${widget.order.orderNo}',
                style: GoogleFonts.dmSans(
                    fontSize: 18, fontWeight: FontWeight.w800, color: c.text),
              ),
              const SizedBox(height: 14),
              if (_error != null) ...[
                InfoBanner(
                  kind: BannerKind.error,
                  icon: Icons.error_outline,
                  text: _error,
                ),
                const SizedBox(height: 14),
              ],
              AppDropdown<ServiceType>(
                label: 'Service',
                value: _service,
                items: ServiceType.values,
                itemLabel: (s) => s.label,
                onChanged: (v) => setState(() => _service = v),
              ),
              const SizedBox(height: 14),
              AppTextField(
                controller: _weight,
                label: 'Weight (kg)',
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                validate: Validators.weight,
                onChanged: (_) => setState(() {}),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                ],
              ),
              const SizedBox(height: 14),
              AppCard(
                onTap: _pickDate,
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                child: Row(
                  children: [
                    Icon(Icons.calendar_today_outlined,
                        color: c.primary, size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Pickup date',
                            style: GoogleFonts.dmSans(
                              fontSize: 12,
                              color: c.muted,
                            ),
                          ),
                          Text(
                            longDate(_pickupDate),
                            style: GoogleFonts.dmSans(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: c.text,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Icon(Icons.edit_calendar_outlined, color: c.muted),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  'Rush service (+${peso(widget.order.rushFee)})',
                  style: GoogleFonts.dmSans(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: c.text,
                  ),
                ),
                value: _rush,
                onChanged: (v) => setState(() => _rush = v),
              ),
              const SizedBox(height: 8),
              Text(
                'Updated total: ${peso(total)}',
                style: GoogleFonts.dmSans(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: c.text,
                ),
              ),
              const SizedBox(height: 16),
              PrimaryButton(
                label: _saving ? 'Saving…' : 'Save order',
                onPressed: _saving ? null : _save,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
