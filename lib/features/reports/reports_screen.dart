import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:printing/printing.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/error_text.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/snackbars.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/primary_button.dart';
import '../../models/enums.dart';
import '../../models/order.dart';
import '../orders/orders_provider.dart';
import '../orders/widgets/orders_stream_builder.dart';
import '../settings/settings_provider.dart';
import 'report_pdf.dart';
import 'widgets/income_chart.dart';

enum ReportPeriod {
  day('Day', 'Income today', 1),
  week('Week', 'Income this week', 7),
  month('Month', 'Income this month', 30);

  const ReportPeriod(this.label, this.incomeLabel, this.days);
  final String label;
  final String incomeLabel;
  final int days;
}

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  ReportPeriod _period = ReportPeriod.day;
  bool _exporting = false;

  static const _shown = [
    OrderStatus.received,
    OrderStatus.washing,
    OrderStatus.drying,
    OrderStatus.ready,
  ];

  Future<void> _exportPdf(List<Order> allOrders) async {
    if (_exporting) return;
    setState(() => _exporting = true);
    final location = context.read<SettingsProvider>().settings.shopLocation;
    try {
      final bytes = await buildReportPdf(
        period: _period,
        orders: allOrders,
        shopLocation: location,
      );
      await Printing.layoutPdf(
        name: 'rinsr_${_period.name}_report.pdf',
        onLayout: (_) async => bytes,
      );
      if (mounted) {
        showMessage(context, 'PDF report ready.');
      }
    } catch (e) {
      if (mounted) {
        showMessage(context, friendlyError(e), error: true);
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return OrdersStreamBuilder(
      builder: (context, allOrders) {
        final counts = {
          for (final s in _shown)
            s: OrdersProvider.countForLastDays(allOrders, s, _period.days),
        };
        final total = counts.values.fold<int>(0, (a, b) => a + b);

        return ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 14, bottom: 10),
              child: Row(
                children: [
                  Text(
                    'Reports',
                    style: GoogleFonts.dmSans(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.primarySoft,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      'Owner only',
                      style: GoogleFonts.dmSans(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppColors.navActive,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            _PeriodSwitch(
              value: _period,
              onChanged: (p) => setState(() => _period = p),
            ),
            const SizedBox(height: 12),
            AppCard(
              padding: const EdgeInsets.all(18),
              child: Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: AppColors.primarySoft,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Icon(
                      Icons.account_balance_wallet_outlined,
                      color: AppColors.primary,
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _period.incomeLabel,
                          style: GoogleFonts.dmSans(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: AppColors.muted,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          peso(
                            OrdersProvider.incomeForLastDays(
                              allOrders,
                              _period.days,
                            ),
                          ),
                          style: GoogleFonts.dmSans(
                            fontSize: 30,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            AppCard(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Orders per status',
                    style: GoogleFonts.dmSans(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 14),
                  for (final s in _shown)
                    _StatusBar(
                      status: s,
                      count: counts[s]!,
                      fraction: total == 0 ? 0 : counts[s]! / total,
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            AppCard(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Daily income, last 7 days',
                    style: GoogleFonts.dmSans(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 18),
                  IncomeChart(days: OrdersProvider.dailyIncome(allOrders, 7)),
                ],
              ),
            ),
            const SizedBox(height: 14),
            SecondaryButton(
              label: _exporting ? 'Preparing PDF…' : 'Export as PDF',
              icon: Icons.file_download_outlined,
              onPressed: _exporting ? null : () => _exportPdf(allOrders),
            ),
          ],
        );
      },
    );
  }
}

class _PeriodSwitch extends StatelessWidget {
  const _PeriodSwitch({required this.value, required this.onChanged});

  final ReportPeriod value;
  final ValueChanged<ReportPeriod> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.primarySoft,
        border: Border.all(color: AppColors.cardBorder),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          for (final p in ReportPeriod.values)
            Expanded(
              child: Material(
                color: p == value ? AppColors.surface : Colors.transparent,
                borderRadius: BorderRadius.circular(12),
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => onChanged(p),
                  child: Container(
                    height: 44,
                    alignment: Alignment.center,
                    child: Text(
                      p.label,
                      style: GoogleFonts.dmSans(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: p == value
                            ? AppColors.navActive
                            : AppColors.muted,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _StatusBar extends StatelessWidget {
  const _StatusBar({
    required this.status,
    required this.count,
    required this.fraction,
  });

  final OrderStatus status;
  final int count;
  final double fraction;

  @override
  Widget build(BuildContext context) {
    final color = switch (status) {
      OrderStatus.received => AppColors.receivedFg,
      OrderStatus.washing => AppColors.primary,
      OrderStatus.drying => AppColors.dryingFg,
      OrderStatus.ready => AppColors.readyFg,
      OrderStatus.pickedUp => AppColors.primary,
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          SizedBox(
            width: 78,
            child: Text(
              status.label,
              style: GoogleFonts.dmSans(fontSize: 15, color: AppColors.muted),
            ),
          ),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: fraction,
                minHeight: 14,
                backgroundColor: AppColors.primarySoft,
                color: color,
              ),
            ),
          ),
          SizedBox(
            width: 36,
            child: Text(
              '$count',
              textAlign: TextAlign.end,
              style: GoogleFonts.dmSans(
                fontSize: 16,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
