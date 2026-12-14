import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/error_text.dart';
import '../../core/utils/snackbars.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_text_field.dart';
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
    final args = ModalRoute.of(context)?.settings.arguments;
    final order = args is OrderLookup ? args : null;
    final needed =
        context.watch<SettingsProvider>().settings.stampsForDiscount;
    final stamps = order?.stamps ?? 0;
    final remaining = needed - stamps;

    return PageScaffold(
      title: 'Rate our service',
      children: [
        AppCard(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('How was your laundry?',
                  style: GoogleFonts.dmSans(
                      fontSize: 19, fontWeight: FontWeight.w800)),
              const SizedBox(height: 10),
              Center(
                child: StarRating(
                  rating: _rating,
                  size: 40,
                  onChanged: (v) => setState(() {
                    _rating = v;
                    _ratingError = null;
                  }),
                ),
              ),
              Center(
                child: Text(
                  _ratingLabels[_rating.clamp(0, 5)],
                  style: GoogleFonts.dmSans(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: _rating > 0 ? AppColors.star : AppColors.muted,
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
          onPressed: order == null || _submitting ? null : () => _submit(order),
        ),
        const SizedBox(height: 16),
        AppCard(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Loyalty stamps',
                      style: GoogleFonts.dmSans(
                          fontSize: 19, fontWeight: FontWeight.w800)),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppColors.primarySoft,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text('$stamps of $needed',
                        style: GoogleFonts.dmSans(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.navActive)),
                  ),
                ],
              ),
              const SizedBox(height: 14),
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
              const SizedBox(height: 12),
              Text(
                remaining <= 0
                    ? 'You earned a discount on your next order!'
                    : '$remaining more order${remaining == 1 ? '' : 's'} and you get a discount on your next one.',
                style: GoogleFonts.dmSans(
                    fontSize: 14.5,
                    fontWeight:
                        remaining <= 0 ? FontWeight.w700 : FontWeight.w400,
                    color: remaining <= 0 ? AppColors.readyFg : AppColors.muted,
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
    return SizedBox(
      width: width,
      height: 44,
      child: filled
          ? DecoratedBox(
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [AppColors.primary, AppColors.primaryBright],
                ),
                borderRadius: BorderRadius.circular(22),
              ),
              child: const Icon(Icons.check, color: Colors.white, size: 20),
            )
          : CustomPaint(painter: _DashedPillPainter()),
    );
  }
}

class _DashedPillPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = AppColors.inputBorder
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
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
