import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import '../../core/constants/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/error_text.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/snackbars.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/page_scaffold.dart';
import '../../core/widgets/selectable_chip.dart';
import '../../core/widgets/status_chip.dart';
import '../../models/customer.dart';
import '../settings/settings_provider.dart';
import 'customer_form_sheet.dart';
import 'customers_provider.dart';

class CustomersScreen extends StatefulWidget {
  const CustomersScreen({super.key});

  @override
  State<CustomersScreen> createState() => _CustomersScreenState();
}

class _CustomersScreenState extends State<CustomersScreen> {
  final _search = TextEditingController();
  String _query = '';
  bool _showArchived = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _openAddSheet() async {
    final result = await showCustomerFormSheet(context);
    if (result != null && mounted) {
      showMessage(context, result.message);
    }
  }

  void _openDetail(Customer customer) {
    Navigator.pushNamed(
      context,
      Routes.customerDetail,
      arguments: customer.mobile,
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.read<CustomersProvider>();
    final stampsNeeded =
        context.watch<SettingsProvider>().settings.stampsForDiscount;

    return CustomScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      slivers: [
        SliverToBoxAdapter(
          child: Column(
            children: [
              ScreenHeader(
                title: 'Customers',
                showBack: false,
                trailing: SizedBox(
                  height: 44,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(44, 44),
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed: _openAddSheet,
                    icon: const Icon(Icons.person_add_alt_1_outlined, size: 18),
                    label: const Text('Add customer'),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                child: TextField(
                  controller: _search,
                  onChanged: (v) => setState(() => _query = v),
                  decoration: InputDecoration(
                    hintText: 'Search by name or mobile number',
                    prefixIcon:
                        const Icon(Icons.search, color: AppColors.muted),
                    suffixIcon: _query.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Clear search',
                            icon:
                                const Icon(Icons.close, color: AppColors.muted),
                            onPressed: () {
                              _search.clear();
                              setState(() => _query = '');
                            },
                          ),
                  ),
                ),
              ),
            ],
          ),
        ),
        StreamBuilder<List<Customer>>(
          stream: provider.stream,
          initialData: provider.hasData ? provider.customers : null,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Text(
                      friendlyError(snapshot.error!),
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: AppColors.error),
                    ),
                  ),
                ),
              );
            }
            if (!snapshot.hasData) {
              return const SliverFillRemaining(
                hasScrollBody: false,
                child: Center(child: CircularProgressIndicator()),
              );
            }
            final all = snapshot.data!;
            final activeCount = all.where((c) => !c.archived).length;
            final archivedCount = all.where((c) => c.archived).length;
            final customers = CustomersProvider.search(
              all,
              _query,
              archivedOnly: _showArchived,
            );

            return SliverMainAxisGroup(
              slivers: [
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                    child: Row(
                      children: [
                        SelectableChip(
                          label: 'Active ($activeCount)',
                          selected: !_showArchived,
                          onTap: () => setState(() => _showArchived = false),
                        ),
                        const SizedBox(width: 8),
                        SelectableChip(
                          label: 'Archived ($archivedCount)',
                          selected: _showArchived,
                          onTap: () => setState(() => _showArchived = true),
                        ),
                      ],
                    ),
                  ),
                ),
                if (customers.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              _showArchived
                                  ? Icons.archive_outlined
                                  : Icons.people_outline,
                              size: 40,
                              color: AppColors.muted,
                            ),
                            const SizedBox(height: 10),
                            Text(
                              _query.isNotEmpty
                                  ? 'No customers match your search.'
                                  : _showArchived
                                      ? 'No archived customers.'
                                      : 'No customers yet.',
                              style: const TextStyle(color: AppColors.muted),
                            ),
                          ],
                        ),
                      ),
                    ),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                    sliver: SliverList.builder(
                      itemCount: customers.length,
                      itemBuilder: (_, i) => _CustomerTile(
                        customer: customers[i],
                        stampsNeeded: stampsNeeded,
                        onTap: () => _openDetail(customers[i]),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _CustomerTile extends StatelessWidget {
  const _CustomerTile({
    required this.customer,
    required this.stampsNeeded,
    required this.onTap,
  });

  final Customer customer;
  final int stampsNeeded;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ratio = stampsNeeded <= 0
        ? 0.0
        : (customer.stamps / stampsNeeded).clamp(0.0, 1.0);
    final discountReady = customer.stamps >= stampsNeeded;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: AppCard(
        onTap: onTap,
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            CircleAvatar(
              radius: 22,
              backgroundColor: AppColors.primarySoft,
              child: Text(
                initials(customer.name),
                style: GoogleFonts.dmSans(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: AppColors.navActive),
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
                        child: Text(customer.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.dmSans(
                                fontSize: 16.5, fontWeight: FontWeight.w800)),
                      ),
                      if (customer.archived) ...[
                        const SizedBox(width: 6),
                        const StatusChip(
                          label: 'Archived',
                          background: AppColors.receivedBg,
                          foreground: AppColors.receivedFg,
                        ),
                      ],
                    ],
                  ),
                  Text(customer.mobile,
                      style: GoogleFonts.dmSans(
                          fontSize: 13.5, color: AppColors.muted)),
                ],
              ),
            ),
            const SizedBox(width: 10),
            SizedBox(
              width: 104,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    discountReady
                        ? 'Discount ready!'
                        : '${customer.stamps} of $stampsNeeded stamps',
                    style: GoogleFonts.dmSans(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color:
                          discountReady ? AppColors.readyFg : AppColors.muted,
                    ),
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: ratio,
                      minHeight: 6,
                      backgroundColor: AppColors.primarySoft,
                      color: discountReady
                          ? AppColors.readyFg
                          : AppColors.primary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 4),
            const Icon(Icons.chevron_right, size: 20, color: AppColors.muted),
          ],
        ),
      ),
    );
  }
}
