import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/obsidian_tokens.dart';

/// The printed dot screen of the vintage poster style, as on the website: a
/// halftone that is densest in one corner of the page and fades out towards
/// the middle. It is drawn over the app at low strength and never takes touches,
/// so it reads as ink on paper without covering anything.
class PosterPrintOverlay extends StatelessWidget {
  final Widget child;

  const PosterPrintOverlay({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    if (!ObsidianTokens.isPoster) return child;
    // Status bar icons sit on the masthead: light on the soda print's green,
    // dark on the sheet-music paper.
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: (ObsidianTokens.isPosterSoda || ObsidianTokens.isPosterDark)
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
      child: _withHalftone(),
    );
  }

  Widget _withHalftone() {
    return Stack(
      fit: StackFit.expand,
      children: [
        child,
        IgnorePointer(
          child: RepaintBoundary(
            child: CustomPaint(
              painter: _HalftonePainter(
                color: ObsidianTokens.posterDotColor,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _HalftonePainter extends CustomPainter {
  final Color color;

  const _HalftonePainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    const step = 9.0;
    const maxRadius = 2.1;
    // Dots grow towards the bottom-right corner, away from the title bar.
    final corner = Offset(size.width, size.height);
    final reach = math.min(size.width, size.height) * 0.75;
    final paint = Paint()..color = color.withValues(alpha: 0.08);

    final startX = math.max(0.0, size.width - reach);
    final startY = math.max(0.0, size.height - reach);
    for (var y = startY - (startY % step); y <= size.height; y += step) {
      final rowOffset = ((y / step).round().isOdd) ? step / 2 : 0.0;
      for (var x = startX - (startX % step) + rowOffset; x <= size.width; x += step) {
        final d = (Offset(x, y) - corner).distance;
        final k = 1.0 - d / reach;
        if (k <= 0) continue;
        canvas.drawCircle(Offset(x, y), maxRadius * k, paint);
      }
    }
  }

  @override
  bool shouldRepaint(_HalftonePainter oldDelegate) => oldDelegate.color != color;
}
