import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../theme/app_colors.dart';

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.muted = false});

  final String text;
  final bool muted;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 10),
      child: Text(
        text,
        style: GoogleFonts.dmSans(
          fontSize: muted ? 14 : 16,
          fontWeight: FontWeight.w800,
          color: muted ? AppColors.muted : AppColors.text,
        ),
      ),
    );
  }
}

