import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// Row of 5 stars. Tap a star to set the rating (if [onChanged] is given).
class StarRating extends StatelessWidget {
  const StarRating({
    super.key,
    required this.rating,
    this.onChanged,
    this.size = 28,
  });

  final int rating;
  final ValueChanged<int>? onChanged;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 1; i <= 5; i++)
          if (onChanged == null)
            Icon(
              i <= rating ? Icons.star : Icons.star_border,
              size: size,
              color: c.star,
            )
          else
            IconButton(
              tooltip: '$i star${i == 1 ? '' : 's'}',
              constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
              padding: EdgeInsets.zero,
              iconSize: size,
              onPressed: () => onChanged!(i),
              icon: Icon(
                Icons.star,
                color: i <= rating ? c.star : c.starOff,
              ),
            ),
      ],
    );
  }
}

