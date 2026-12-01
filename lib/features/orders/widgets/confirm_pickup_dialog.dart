import 'package:flutter/material.dart';

/// Screen 08: asks before the last step so it cannot happen by accident.
Future<bool?> showConfirmPickupDialog(BuildContext context) {
  return showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      scrollable: true,
      title: const Text('Mark as Picked up?'),
      content: const Text(
        'The customer has received the laundry. This is the last step, '
        'so please confirm to avoid an accidental change.',
      ),
      actionsPadding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
      actions: [
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(minimumSize: const Size(44, 48)),
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Cancel'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton(
                style: FilledButton.styleFrom(
                  minimumSize: const Size(44, 48),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const FittedBox(child: Text('Mark as picked up')),
              ),
            ),
          ],
        ),
      ],
    ),
  );
}

