import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/error_text.dart';
import '../../../models/order.dart';
import '../orders_provider.dart';

/// Connects a widget tree to the live orders stream using [StreamBuilder].
class OrdersStreamBuilder extends StatelessWidget {
  const OrdersStreamBuilder({
    super.key,
    required this.builder,
    this.withScaffold = false,
    this.asSliver = false,
  });

  final Widget Function(BuildContext context, List<Order> orders) builder;
  final bool withScaffold;
  final bool asSliver;

  @override
  Widget build(BuildContext context) {
    final provider = context.read<OrdersProvider>();
    return StreamBuilder<List<Order>>(
      stream: provider.stream,
      initialData: provider.hasData ? provider.orders : null,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          final errorWidget = Center(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Text(
                friendlyError(snapshot.error!),
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.error),
              ),
            ),
          );
          if (asSliver) {
            return SliverFillRemaining(hasScrollBody: false, child: errorWidget);
          }
          return withScaffold ? Scaffold(body: errorWidget) : errorWidget;
        }
        if (!snapshot.hasData) {
          const loading = Center(child: CircularProgressIndicator());
          if (asSliver) {
            return const SliverFillRemaining(
                hasScrollBody: false, child: loading);
          }
          return withScaffold ? const Scaffold(body: loading) : loading;
        }
        return builder(context, snapshot.data!);
      },
    );
  }
}
