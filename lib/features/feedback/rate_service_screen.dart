import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/error_text.dart';
import '../../core/utils/snackbars.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_text_field.dart';
import '../../core/widgets/info_banner.dart';
import '../../core/widgets/page_scaffold.dart';
import '../../core/widgets/primary_button.dart';
import '../../core/widgets/star_rating.dart';
import '../../models/order_lookup.dart';
import '../settings/settings_provider.dart';
import 'feedback_provider.dart';

/// Screen 18: stars, a private comment and the loyalty stamps.
class RateServiceScreen extends StatefulWidget {
  const RateServiceScreen({super.key});

  @override
  State<RateServiceScreen> createState() => _RateServiceScreenState();
}

class _RateServiceScreenState extends State<RateServiceScreen> {
  final _comment = TextEditingController();
  int _rating = 0;
  String? _ratingError;
  bool _submitting = false;

  static const _ratingLabels = [
    'Tap a star to rate',
    'Needs work',
    'Fair',
    'Good',
    'Very good',
    'Excellent!',
  ];

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  Future<void> _submit(OrderLookup order) async {
    if (_submitting) return;
    if (!order.isCompleted) {
      showMessage(
        context,
        'You can rate our service once this order is completed (picked up or delivered).',
        error: true,
      );
      return;
    }
    if (_rating == 0) {
      setState(() => _ratingError = 'Please choose 1 to 5 stars.');
      return;
    }
    setState(() => _submitting = true);
    try {
      await context.read<FeedbackProvider>().submit(
            orderNo: order.orderNo,
            customerName: order.customerName,
            mobile: order.mobile,
            rating: _rating,
            comment: _comment.text,
          );
      if (!mounted) return;
      showMessage(context, 'Thank you! Your rating and review were saved.');
      setState(() {
        _submitting = false;
        _rating = 0;
        _ratingError = null;
        _comment.clear();
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _submitting = false);
      showMessage(context, friendlyError(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final args = ModalRoute.of(context)?.settings.arguments;
    final order = args is OrderLookup ? args : null;
    final orderCompleted = order != null && order.isCompleted;
    final needed =
        context.watch<SettingsProvider>().settings.stampsForDiscount;
    final stamps = order?.stamps ?? 0;
    final remaining = needed - stamps;

    return PageScaffold(
      title: 'Rate our service',
      children: [
        if (order != null && !orderCompleted) ...[
          const InfoBanner(
            kind: BannerKind.info,
            icon: Icons.info_outline,
            title: 'Order still in progress',
            text:
                'You can submit a rating once this order is completed (picked up or delivered).',
          ),
          const SizedBox(height: 12),
        ],
        AppCard(
          padding: const EdgeInsets.all(15),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('How was your laundry?',
                  style: GoogleFonts.dmSans(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: c.text)),
              const SizedBox(height: 8),
              Center(
                child: StarRating(
                  rating: _rating,
                  size: 34,
                  onChanged: orderCompleted
                      ? (v) => setState(() {
                            _rating = v;
                            _ratingError = null;
                          })
                      : null,
                ),
              ),
              Center(
                child: Text(
                  _ratingLabels[_rating.clamp(0, 5)],
                  style: GoogleFonts.dmSans(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: _rating > 0 ? c.star : c.muted,
                  ),
                ),
              ),
              if (_ratingError != null) FieldError(_ratingError!),
              const SizedBox(height: 16),
              AppTextField(
                controller: _comment,
                label: 'Review comment (name is masked publicly)',
                hint: 'Tell us how we did or what we can improve',
                maxLines: 5,
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        PrimaryButton(
          label: _submitting ? 'Submitting…' : 'Submit feedback',
          onPressed:
              !orderCompleted || _submitting ? null : () => _submit(order),
        ),
        const SizedBox(height: 16),
        AppCard(
          padding: const EdgeInsets.all(15),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Loyalty stamps',
                      style: GoogleFonts.dmSans(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: c.text)),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                    decoration: BoxDecoration(
                      color: c.primarySoft,
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Text('$stamps of $needed',
                        style: GoogleFonts.dmSans(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: c.navActive)),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              LayoutBuilder(
                builder: (context, constraints) {
                  final width = (constraints.maxWidth - 8 * 4) / 5;
                  return Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (var i = 0; i < needed; i++)
                        _StampPill(width: width, filled: i < stamps),
                    ],
                  );
                },
              ),
              const SizedBox(height: 10),
              Text(
                remaining <= 0
                    ? 'You earned a discount on your next order!'
                    : '$remaining more order${remaining == 1 ? '' : 's'} and you get a discount on your next one.',
                style: GoogleFonts.dmSans(
                    fontSize: 13,
                    fontWeight:
                        remaining <= 0 ? FontWeight.w700 : FontWeight.w400,
                    color: remaining <= 0 ? c.readyFg : c.muted,
                    height: 1.4),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _StampPill extends StatelessWidget {
  const _StampPill({required this.width, required this.filled});

  final double width;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return SizedBox(
      width: width,
      height: 44,
      child: filled
          ? DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [c.primary, c.primaryBright],
                ),
                borderRadius: BorderRadius.circular(22),
              ),
              child: Icon(Icons.check, color: c.onPrimary, size: 20),
            )
          : CustomPaint(painter: _DashedPillPainter(c.inputBorder)),
    );
  }
}

class _DashedPillPainter extends CustomPainter {
  _DashedPillPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final path = Path()
      ..addRRect(RRect.fromRectAndRadius(
        Offset.zero & size,
        Radius.circular(size.height / 2),
      ));
    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        canvas.drawPath(metric.extractPath(distance, distance + 5), paint);
        distance += 9;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedPillPainter oldDelegate) =>
      oldDelegate.color != color;
}
