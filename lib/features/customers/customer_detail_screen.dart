import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import '../../core/constants/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/error_text.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/snackbars.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/order_card.dart';
import '../../core/widgets/page_scaffold.dart';
import '../../core/widgets/primary_button.dart';
import '../../core/widgets/section_title.dart';
import '../../core/widgets/status_chip.dart';
import '../../models/customer.dart';
import '../../models/order.dart';
import '../orders/orders_provider.dart';
import '../orders/widgets/orders_stream_builder.dart';
import '../settings/settings_provider.dart';
import 'customer_form_sheet.dart';
import 'customers_provider.dart';

class CustomerDetailScreen extends StatefulWidget {
  const CustomerDetailScreen({super.key, this.initialMobile});

  final String? initialMobile;

  @override
  State<CustomerDetailScreen> createState() => _CustomerDetailScreenState();
}

class _CustomerDetailScreenState extends State<CustomerDetailScreen> {
  String _mobile = '';
  bool _loadedArgs = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_loadedArgs) return;
    _loadedArgs = true;
    final arg = ModalRoute.of(context)?.settings.arguments;
    final initial =
        widget.initialMobile ?? (arg is String ? arg : '');
    _mobile = initial.replaceAll(RegExp(r'\s'), '');
  }

  Future<void> _editCustomer(Customer customer) async {
    final result = await showCustomerFormSheet(context, existing: customer);
    if (result == null || !mounted) return;
    if (result.mobile != null && result.mobile!.isNotEmpty) {
      setState(() => _mobile = result.mobile!);
    }
    showMessage(context, result.message);
  }

  void _newOrderFor(Customer customer) {
    Navigator.pushNamed(
      context,
      Routes.newOrder,
      arguments: <String, String>{
        'name': customer.name,
        'mobile': customer.mobile,
        'email': customer.email,
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final customersProvider = context.read<CustomersProvider>();
    final stampsNeeded =
        context.watch<SettingsProvider>().settings.stampsForDiscount;

    return StreamBuilder<List<Customer>>(
      stream: customersProvider.stream,
      initialData: customersProvider.hasData ? customersProvider.customers : null,
      builder: (context, customerSnap) {
        if (customerSnap.hasError) {
          return PageScaffold(
            title: 'Customer details',
            children: [
              Center(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Text(
                    friendlyError(customerSnap.error!),
                    style: const TextStyle(color: AppColors.error),
                  ),
                ),
              ),
            ],
          );
        }
        if (!customerSnap.hasData) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        final matches = customerSnap.data!
            .where((c) => c.mobile.replaceAll(RegExp(r'\s'), '') == _mobile);
        final customer = matches.isEmpty ? null : matches.first;
        if (customer == null) {
          return const PageScaffold(
            title: 'Customer details',
            children: [
              Center(
                child: Padding(
                  padding: EdgeInsets.symmetric(vertical: 32),
                  child: Text('This customer record could not be found.'),
                ),
              ),
            ],
          );
        }

        final ratio = stampsNeeded <= 0
            ? 0.0
            : (customer.stamps / stampsNeeded).clamp(0.0, 1.0);
        final discountReady = customer.stamps >= stampsNeeded;

        return OrdersStreamBuilder(
          withScaffold: true,
          builder: (context, allOrders) {
            final history = OrdersProvider.forCustomer(allOrders, customer.mobile);
            final totalSpent = history.fold<double>(
              0,
              (sum, o) => sum + (o.paymentStatus.isPaid ? o.total : 0),
            );

            return PageScaffold(
              title: customer.name,
              trailing: IconButton(
                tooltip: 'Edit customer',
                constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                style: IconButton.styleFrom(
                  backgroundColor: AppColors.surface,
                  side: const BorderSide(color: AppColors.cardBorder),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: const Icon(Icons.edit_outlined, color: AppColors.primary),
                onPressed: () => _editCustomer(customer),
              ),
              bottom: PrimaryButton(
                label: 'New order for ${customer.name}',
                icon: Icons.add_rounded,
                onPressed: () => _newOrderFor(customer),
              ),
              children: [
                AppCard(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          CircleAvatar(
                            radius: 26,
                            backgroundColor: AppColors.primarySoft,
                            child: Text(
                              initials(customer.name),
                              style: GoogleFonts.dmSans(
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                                color: AppColors.navActive,
                              ),
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        customer.name,
                                        style: GoogleFonts.dmSans(
                                          fontSize: 19,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                    if (customer.archived) ...[
                                      const SizedBox(width: 8),
                                      const StatusChip(
                                        label: 'Archived',
                                        background: AppColors.receivedBg,
                                        foreground: AppColors.receivedFg,
                                      ),
                                    ],
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  customer.mobile,
                                  style: GoogleFonts.dmSans(
                                    fontSize: 14,
                                    color: AppColors.muted,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Text(
                                  customer.email.isEmpty
                                      ? 'No email on file'
                                      : customer.email,
                                  style: GoogleFonts.dmSans(
                                    fontSize: 13.5,
                                    color: AppColors.muted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            child: _StatPill(
                              label: 'Total orders',
                              value: '${history.length}',
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _StatPill(
                              label: 'Paid total',
                              value: peso(totalSpent),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Loyalty progress',
                            style: GoogleFonts.dmSans(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.muted,
                            ),
                          ),
                          Text(
                            discountReady
                                ? 'Discount ready! (${customer.stamps}/$stampsNeeded)'
                                : '${customer.stamps} of $stampsNeeded stamps',
                            style: GoogleFonts.dmSans(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: discountReady
                                  ? AppColors.readyFg
                                  : AppColors.navActive,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(5),
                        child: LinearProgressIndicator(
                          value: ratio,
                          minHeight: 8,
                          backgroundColor: AppColors.primarySoft,
                          color: discountReady
                              ? AppColors.readyFg
                              : AppColors.primary,
                        ),
                      ),
                      const SizedBox(height: 14),
                      SecondaryButton(
                        label: 'Edit customer details',
                        icon: Icons.edit_outlined,
                        onPressed: () => _editCustomer(customer),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                SectionTitle('Order history (${history.length})'),
                if (history.isEmpty)
                  AppCard(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 20),
                    child: Row(
                      children: [
                        const Icon(Icons.receipt_long_outlined,
                            color: AppColors.muted),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'No orders yet for ${customer.name}.',
                            style: GoogleFonts.dmSans(
                              fontSize: 14.5,
                              color: AppColors.muted,
                            ),
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  for (final Order order in history)
                    OrderCard(order: order, showCustomer: false),
              ],
            );
          },
        );
      },
    );
  }
}

class _StatPill extends StatelessWidget {
  const _StatPill({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.primarySoft,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: GoogleFonts.dmSans(fontSize: 12, color: AppColors.muted),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: GoogleFonts.dmSans(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: AppColors.text,
            ),
          ),
        ],
      ),
    );
  }
}
