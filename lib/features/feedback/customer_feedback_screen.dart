import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_colors.dart';
import '../../core/utils/error_text.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/snackbars.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/confirm_delete_dialog.dart';
import '../../core/widgets/page_scaffold.dart';
import '../../core/widgets/star_rating.dart';
import '../../models/feedback_entry.dart';
import 'feedback_provider.dart';

/// Screen 13 (owner only): private comments from customers.
class CustomerFeedbackScreen extends StatefulWidget {
  const CustomerFeedbackScreen({super.key});

  @override
  State<CustomerFeedbackScreen> createState() => _CustomerFeedbackScreenState();
}

class _CustomerFeedbackScreenState extends State<CustomerFeedbackScreen> {
  late final Stream<List<FeedbackEntry>> _stream =
      context.read<FeedbackProvider>().watchAll();

  Future<void> _deleteEntry(FeedbackEntry entry) async {
    final confirmed = await showConfirmDeleteDialog(
      context,
      title: 'Delete feedback?',
      message: 'Remove the review for Order #${entry.orderNo}?',
    );
    if (!confirmed || !mounted) return;
    try {
      await context.read<FeedbackProvider>().delete(entry);
      if (mounted) showMessage(context, 'Feedback deleted.');
    } catch (e) {
      if (mounted) showMessage(context, friendlyError(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return PageScaffold(
      title: 'Customer feedback',
      children: [
        StreamBuilder<List<FeedbackEntry>>(
          stream: _stream,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Center(
                  child: Text(
                    friendlyError(snapshot.error!),
                    style: const TextStyle(color: AppColors.error),
                  ),
                ),
              );
            }
            if (!snapshot.hasData) {
              return const Padding(
                padding: EdgeInsets.symmetric(vertical: 32),
                child: Center(child: CircularProgressIndicator()),
              );
            }
            final entries = snapshot.data!;
            final avg = FeedbackProvider.average(entries);

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppCard(
                  color: c.weatherBg,
                  borderColor: c.weatherBorder,
                  padding: const EdgeInsets.all(15),
                  child: Row(
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(Icons.star_rounded, size: 28, color: c.star),
                          Text(
                            entries.isEmpty ? '–' : avg.toStringAsFixed(1),
                            style: GoogleFonts.dmSans(
                                fontSize: 28,
                                fontWeight: FontWeight.w800,
                                color: c.text),
                          ),
                        ],
                      ),
                      const SizedBox(width: 20),
                      Expanded(
                        child: Text(
                          'Average rating from ${entries.length} '
                          'review${entries.length == 1 ? '' : 's'}. '
                          'Customer names are masked publicly.',
                          style: GoogleFonts.dmSans(
                              fontSize: 13,
                              color: c.weatherFg,
                              height: 1.4),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                if (entries.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    child: Center(
                      child: Column(
                        children: [
                          const Icon(Icons.rate_review_outlined,
                              size: 40, color: AppColors.muted),
                          const SizedBox(height: 8),
                          Text(
                            'No customer feedback yet.',
                            style: GoogleFonts.dmSans(
                                fontSize: 15, color: AppColors.muted),
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  for (final e in entries)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: AppCard(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                CircleAvatar(
                                  radius: 15,
                                  backgroundColor: c.primarySoft,
                                  child: Text(
                                    initials(e.customerName),
                                    style: GoogleFonts.dmSans(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w800,
                                        color: c.navActive),
                                  ),
                                ),
                                const SizedBox(width: 9),
                                Expanded(
                                  child: Text(e.customerName,
                                      style: GoogleFonts.dmSans(
                                          fontSize: 14.5,
                                          fontWeight: FontWeight.w800,
                                          color: c.text)),
                                ),
                                StarRating(rating: e.rating, size: 17),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              e.comment.isEmpty ? 'No comment.' : e.comment,
                              style: GoogleFonts.dmSans(
                                  fontSize: 13.5, height: 1.4, color: c.text),
                            ),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    'Order #${e.orderNo} · ${shortDate(e.createdAt)}',
                                    style: GoogleFonts.dmSans(
                                        fontSize: 12, color: c.muted),
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Delete feedback',
                                  constraints: const BoxConstraints(
                                      minWidth: 40, minHeight: 40),
                                  icon: Icon(Icons.delete_outline,
                                      size: 19, color: c.muted),
                                  onPressed: () => _deleteEntry(e),
                                ),
                              ],
                            ),
                          ],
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
