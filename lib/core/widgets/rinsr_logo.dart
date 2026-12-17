import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../theme/app_colors.dart';

/// Vector Rinsr brand mark: aqua squircle, laundry drum swirl, water droplet,
/// and floating bubble. Paired with the lowercase "rinsr" wordmark.
class RinsrLogo extends StatelessWidget {
  const RinsrLogo({
    super.key,
    this.markSize = 54,
    this.inline = false,
    this.showWordmark = true,
  });

  const RinsrLogo.compact({super.key})
      : markSize = 28,
        inline = true,
        showWordmark = true;

  final double markSize;
  final bool inline;
  final bool showWordmark;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final mark = RinsrMark(size: markSize);
    if (!showWordmark) return mark;

    final wordmark = Text(
      'rinsr',
      style: GoogleFonts.dmSans(
        fontSize: inline ? markSize * 0.66 : markSize * 0.44,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.6,
        color: c.text,
        height: 1,
      ),
    );

    if (inline) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          mark,
          SizedBox(width: markSize * 0.28),
          wordmark,
        ],
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        mark,
        const SizedBox(height: 10),
        wordmark,
      ],
    );
  }
}

class RinsrMark extends StatelessWidget {
  const RinsrMark({super.key, this.size = 64});

  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _RinsrMarkPainter()),
    );
  }
}

class _RinsrMarkPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(rect, Radius.circular(s * 0.26));

    final bgPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [AppColors.primary, AppColors.primaryBright],
      ).createShader(rect);
    canvas.drawRRect(rrect, bgPaint);

    final cx = s * 0.50;
    final cy = s * 0.51;
    final ringR = s * 0.29;

    final ringPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.068
      ..strokeCap = StrokeCap.round;

    const startRad = -25 * math.pi / 180;
    const sweepRad = 265 * math.pi / 180;
    canvas.drawArc(
      Rect.fromCircle(center: Offset(cx, cy), radius: ringR),
      startRad,
      sweepRad,
      false,
      ringPaint,
    );

    // Droplet in soft ice-white inside the drum ring.
    final topY = cy - s * 0.18;
    final botY = cy + s * 0.16;
    final dropW = s * 0.145;
    final drop = Path()
      ..moveTo(cx, topY)
      ..cubicTo(
        cx + dropW * 1.45,
        cy - s * 0.01,
        cx + dropW * 1.15,
        botY,
        cx,
        botY,
      )
      ..cubicTo(
        cx - dropW * 1.15,
        botY,
        cx - dropW * 1.45,
        cy - s * 0.01,
        cx,
        topY,
      )
      ..close();
    canvas.drawPath(
      drop,
      Paint()..color = const Color(0xFFF0FCFF),
    );

    // Floating bubble in the top-right ring gap.
    const bubbleAngle = -64 * math.pi / 180;
    final bx = cx + ringR * math.cos(bubbleAngle);
    final by = cy + ringR * math.sin(bubbleAngle);
    canvas.drawCircle(
      Offset(bx, by),
      s * 0.052,
      Paint()..color = Colors.white,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
