import 'package:flutter/material.dart';

/// Screen 08: asks before the last step so it cannot happen by accident.
Future<bool?> showConfirmPickupDialog(
  BuildContext context, {
  bool isDelivery = false,
}) {
  final title = isDelivery ? 'Mark as Delivered?' : 'Mark as Picked up?';
  final confirmText = isDelivery ? 'Mark as delivered' : 'Mark as picked up';
  return showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      scrollable: true,
      title: Text(title),
      content: Text(
        isDelivery
            ? 'The laundry has been delivered to the customer. This is the last step, '
                'so please confirm to avoid an accidental change.'
            : 'The customer has received the laundry. This is the last step, '
                'so please confirm to avoid an accidental change.',
      ),
      actionsPadding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
      actions: [
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                    minimumSize: const Size(44, 46)),
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Cancel'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton(
                style: FilledButton.styleFrom(
                  minimumSize: const Size(44, 46),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                onPressed: () => Navigator.pop(dialogContext, true),
                child: FittedBox(child: Text(confirmText)),
              ),
            ),
          ],
        ),
      ],
    ),
  );
}
