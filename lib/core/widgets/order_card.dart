import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../models/order.dart';
import '../constants/routes.dart';
import '../theme/app_colors.dart';
import '../utils/formatters.dart';
import 'app_card.dart';
import 'status_chip.dart';

class OrderCard extends StatelessWidget {
  const OrderCard({
    super.key,
    required this.order,
    this.showDue = true,
    this.showCustomer = true,
  });

  final Order order;
  final bool showDue;
  final bool showCustomer;

  @override
  Widget build(BuildContext context) {
    final parts = <String>[
      if (showDue) 'Due ${shortDate(order.pickupDate)}',
      '${kgText(order.weightKg)} kg',
      order.service.label,
    ];
    final heading = showCustomer
        ? '#${order.orderNo} · ${order.customerName}'
        : '#${order.orderNo} · ${shortDate(order.createdAt)}';
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: AppCard(
        onTap: () => Navigator.pushNamed(
          context,
          Routes.orderStatus,
          arguments: order.orderNo,
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    heading,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.dmSans(
                        fontSize: 16, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    parts.join(' · '),
                    style: GoogleFonts.dmSans(
                        fontSize: 13.5, color: AppColors.muted),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${peso(order.total)} · ${order.paymentStatus.label}',
                    style: GoogleFonts.dmSans(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: order.paymentStatus.isPaid
                          ? AppColors.readyFg
                          : AppColors.dryingFg,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  alignment: WrapAlignment.end,
                  children: [
                    if (order.rush) const StatusChip.rush(),
                    if (order.isUnclaimed) const StatusChip.unclaimed(),
                    StatusChip.status(order.status),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
