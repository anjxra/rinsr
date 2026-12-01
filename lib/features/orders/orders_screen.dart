import 'package:flutter/material.dart';

import '../../core/constants/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/order_card.dart';
import '../../core/widgets/page_scaffold.dart';
import '../../core/widgets/selectable_chip.dart';
import '../../models/enums.dart';
import 'orders_provider.dart';
import 'widgets/orders_stream_builder.dart';

class OrdersScreen extends StatefulWidget {
  const OrdersScreen({
    super.key,
    this.initialStatus,
    this.filterRequestSeq = 0,
  });

  final OrderStatus? initialStatus;
  final int filterRequestSeq;

  @override
  State<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends State<OrdersScreen> {
  final _search = TextEditingController();
  String _query = '';
  late OrderStatus? _status = widget.initialStatus;

  @override
  void didUpdateWidget(covariant OrdersScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.filterRequestSeq != oldWidget.filterRequestSeq) {
      _status = widget.initialStatus;
    }
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _clearFilters() {
    _search.clear();
    setState(() {
      _query = '';
      _status = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    return CustomScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      slivers: [
        SliverToBoxAdapter(
          child: Column(
            children: [
              ScreenHeader(
                title: 'Orders',
                showBack: false,
                subtitle: 'Sorted by promised date',
                trailing: SizedBox(
                  height: 44,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(44, 44),
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed: () =>
                        Navigator.pushNamed(context, Routes.newOrder),
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('New order'),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                child: TextField(
                  controller: _search,
                  onChanged: (v) => setState(() => _query = v),
                  decoration: InputDecoration(
                    hintText: 'Search by name or order number',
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
        OrdersStreamBuilder(
          asSliver: true,
          builder: (_, allOrders) {
            final orders = OrdersProvider.filtered(
              allOrders,
              query: _query,
              status: _status,
            );
            return SliverMainAxisGroup(
              slivers: [
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: SizedBox(
                      height: 44,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        children: [
                          SelectableChip(
                            label: 'All (${allOrders.length})',
                            selected: _status == null,
                            onTap: () => setState(() => _status = null),
                          ),
                          for (final s in OrderStatus.values) ...[
                            const SizedBox(width: 8),
                            SelectableChip(
                              label: s.label,
                              selected: _status == s,
                              onTap: () => setState(() => _status = s),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
                if (orders.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.receipt_long_outlined,
                                size: 40, color: AppColors.muted),
                            const SizedBox(height: 10),
                            const Text(
                              'No orders match your search.',
                              style: TextStyle(color: AppColors.muted),
                            ),
                            if (_query.isNotEmpty || _status != null) ...[
                              const SizedBox(height: 8),
                              TextButton(
                                onPressed: _clearFilters,
                                child: const Text('Clear filters'),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                    sliver: SliverList.builder(
                      itemCount: orders.length,
                      itemBuilder: (_, i) => OrderCard(order: orders[i]),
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
