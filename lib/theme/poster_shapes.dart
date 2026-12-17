import 'dart:math' as math;
import 'package:flutter/material.dart';

/// 1. IBM Punch-Card Cut Corner: rectangle with a diagonal top-right cut.
class PunchCardShapeBorder extends ShapeBorder {
  final Color borderColor;
  final double cutSize;
  final double strokeWidth;

  const PunchCardShapeBorder({
    required this.borderColor,
    this.cutSize = 20.0,
    this.strokeWidth = 1.8,
  });

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.all(strokeWidth);

  @override
  ShapeBorder scale(double t) => PunchCardShapeBorder(
        borderColor: borderColor,
        cutSize: cutSize * t,
        strokeWidth: strokeWidth * t,
      );

  Path _buildPath(Rect rect) {
    final c = math.min(cutSize, math.min(rect.width, rect.height) * 0.45);
    return Path()
      ..moveTo(rect.left, rect.top)
      ..lineTo(rect.right - c, rect.top)
      ..lineTo(rect.right, rect.top + c)
      ..lineTo(rect.right, rect.bottom)
      ..lineTo(rect.left, rect.bottom)
      ..close();
  }

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      _buildPath(rect.deflate(strokeWidth));

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) => _buildPath(rect);

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    final paint = Paint()
      ..color = borderColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeJoin = StrokeJoin.miter;
    canvas.drawPath(_buildPath(rect.deflate(strokeWidth / 2)), paint);
  }
}

/// 2. Notched Ticket Stub: rounded rectangle with semicircular bite-notches
/// punched out of the left and right edges at [notchY].
class TicketStubShapeBorder extends ShapeBorder {
  final Color borderColor;
  final double notchY;
  final double notchRadius;
  final double cornerRadius;
  final double strokeWidth;

  const TicketStubShapeBorder({
    required this.borderColor,
    this.notchY = 36.0,
    this.notchRadius = 7.0,
    this.cornerRadius = 8.0,
    this.strokeWidth = 1.8,
  });

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.all(strokeWidth);

  @override
  ShapeBorder scale(double t) => TicketStubShapeBorder(
        borderColor: borderColor,
        notchY: notchY * t,
        notchRadius: notchRadius * t,
        cornerRadius: cornerRadius * t,
        strokeWidth: strokeWidth * t,
      );

  Path _buildPath(Rect rect) {
    final r = math.min(cornerRadius, math.min(rect.width, rect.height) * 0.25);
    final nr = math.min(notchRadius, rect.height * 0.2);
    final ny = (rect.top + notchY).clamp(rect.top + r + nr + 2, rect.bottom - r - nr - 2);

    return Path()
      ..moveTo(rect.left + r, rect.top)
      ..lineTo(rect.right - r, rect.top)
      ..quadraticBezierTo(rect.right, rect.top, rect.right, rect.top + r)
      ..lineTo(rect.right, ny - nr)
      ..arcToPoint(
        Offset(rect.right, ny + nr),
        radius: Radius.circular(nr),
        clockwise: false,
      )
      ..lineTo(rect.right, rect.bottom - r)
      ..quadraticBezierTo(rect.right, rect.bottom, rect.right - r, rect.bottom)
      ..lineTo(rect.left + r, rect.bottom)
      ..quadraticBezierTo(rect.left, rect.bottom, rect.left, rect.bottom - r)
      ..lineTo(rect.left, ny + nr)
      ..arcToPoint(
        Offset(rect.left, ny - nr),
        radius: Radius.circular(nr),
        clockwise: false,
      )
      ..lineTo(rect.left, rect.top + r)
      ..quadraticBezierTo(rect.left, rect.top, rect.left + r, rect.top)
      ..close();
  }

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      _buildPath(rect.deflate(strokeWidth));

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) => _buildPath(rect);

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    final paint = Paint()
      ..color = borderColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;
    canvas.drawPath(_buildPath(rect.deflate(strokeWidth / 2)), paint);
  }
}

/// 3. Concave-Corner Marquee Plaque: four inward-curved scalloped corners
/// with a crisp inner accent trim line.
class ConcavePlaqueShapeBorder extends ShapeBorder {
  final Color borderColor;
  final Color innerRuleColor;
  final double cornerRadius;
  final double strokeWidth;

  const ConcavePlaqueShapeBorder({
    required this.borderColor,
    required this.innerRuleColor,
    this.cornerRadius = 15.0,
    this.strokeWidth = 2.0,
  });

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.all(strokeWidth);

  @override
  ShapeBorder scale(double t) => ConcavePlaqueShapeBorder(
        borderColor: borderColor,
        innerRuleColor: innerRuleColor,
        cornerRadius: cornerRadius * t,
        strokeWidth: strokeWidth * t,
      );

  Path _buildPath(Rect rect, double cr) {
    final c = math.min(cr, math.min(rect.width, rect.height) * 0.3);
    return Path()
      ..moveTo(rect.left + c, rect.top)
      ..lineTo(rect.right - c, rect.top)
      ..arcToPoint(Offset(rect.right, rect.top + c), radius: Radius.circular(c), clockwise: false)
      ..lineTo(rect.right, rect.bottom - c)
      ..arcToPoint(Offset(rect.right - c, rect.bottom), radius: Radius.circular(c), clockwise: false)
      ..lineTo(rect.left + c, rect.bottom)
      ..arcToPoint(Offset(rect.left, rect.bottom - c), radius: Radius.circular(c), clockwise: false)
      ..lineTo(rect.left, rect.top + c)
      ..arcToPoint(Offset(rect.left + c, rect.top), radius: Radius.circular(c), clockwise: false)
      ..close();
  }

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      _buildPath(rect.deflate(strokeWidth), cornerRadius);

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) =>
      _buildPath(rect, cornerRadius);

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    final outerPaint = Paint()
      ..color = borderColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;
    canvas.drawPath(_buildPath(rect.deflate(strokeWidth / 2), cornerRadius), outerPaint);

    final innerRect = rect.deflate(strokeWidth + 4.0);
    if (innerRect.width > 24 && innerRect.height > 24) {
      final innerPaint = Paint()
        ..color = innerRuleColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2;
      canvas.drawPath(_buildPath(innerRect, math.max(6.0, cornerRadius - 3.0)), innerPaint);
    }
  }
}

/// 4. Tapered Trapezoid Folder Tab: angled 1950s filing-cabinet divider tab.
class TrapezoidTabShapeBorder extends ShapeBorder {
  final Color borderColor;
  final double slant;
  final double strokeWidth;

  const TrapezoidTabShapeBorder({
    required this.borderColor,
    this.slant = 10.0,
    this.strokeWidth = 1.5,
  });

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.zero;

  @override
  ShapeBorder scale(double t) => TrapezoidTabShapeBorder(
        borderColor: borderColor,
        slant: slant * t,
        strokeWidth: strokeWidth * t,
      );

  Path _buildPath(Rect rect) {
    final s = math.min(slant, rect.width * 0.25);
    return Path()
      ..moveTo(rect.left + s, rect.top)
      ..lineTo(rect.right - s, rect.top)
      ..lineTo(rect.right, rect.bottom)
      ..lineTo(rect.left, rect.bottom)
      ..close();
  }

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) => _buildPath(rect);

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) => _buildPath(rect);

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    final paint = Paint()
      ..color = borderColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;
    canvas.drawPath(_buildPath(rect.deflate(strokeWidth / 2)), paint);
  }
}

/// 5. Googie / Tailfin Pennant Badge: horizontal badge with a slanted right edge.
class GoogiePennantShapeBorder extends OutlinedBorder {
  final double slant;

  const GoogiePennantShapeBorder({super.side, this.slant = 9.0});

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.all(side.width);

  @override
  OutlinedBorder copyWith({BorderSide? side}) =>
      GoogiePennantShapeBorder(side: side ?? this.side, slant: slant);

  @override
  ShapeBorder scale(double t) =>
      GoogiePennantShapeBorder(side: side.scale(t), slant: slant * t);

  Path _buildPath(Rect rect) {
    final s = math.min(slant, rect.width * 0.3);
    return Path()
      ..moveTo(rect.left, rect.top)
      ..lineTo(rect.right, rect.top)
      ..lineTo(rect.right - s, rect.bottom)
      ..lineTo(rect.left, rect.bottom)
      ..close();
  }

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      _buildPath(rect.deflate(side.strokeInset));

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) => _buildPath(rect);

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    if (side == BorderSide.none || side.style == BorderStyle.none) return;
    final paint = side.toPaint();
    canvas.drawPath(_buildPath(rect.deflate(side.strokeInset / 2)), paint);
  }
}

/// 6. Scalloped Price-Seal Medallion: 16-lobe vintage sticker seal.
class ScallopedSealShapeBorder extends ShapeBorder {
  final Color borderColor;
  final int lobes;
  final double strokeWidth;

  const ScallopedSealShapeBorder({
    required this.borderColor,
    this.lobes = 16,
    this.strokeWidth = 1.6,
  });

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.all(strokeWidth);

  @override
  ShapeBorder scale(double t) => ScallopedSealShapeBorder(
        borderColor: borderColor,
        lobes: lobes,
        strokeWidth: strokeWidth * t,
      );

  Path _buildPath(Rect rect) {
    final center = rect.center;
    final outerR = math.min(rect.width, rect.height) / 2;
    final innerR = outerR * 0.84;
    final total = lobes * 2;
    final path = Path();
    for (var i = 0; i < total; i++) {
      final angle = (i * math.pi * 2 / total) - (math.pi / 2);
      final r = i.isEven ? outerR : innerR;
      final pt = Offset(
        center.dx + math.cos(angle) * r,
        center.dy + math.sin(angle) * r,
      );
      if (i == 0) {
        path.moveTo(pt.dx, pt.dy);
      } else {
        path.lineTo(pt.dx, pt.dy);
      }
    }
    return path..close();
  }

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      _buildPath(rect.deflate(strokeWidth));

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) => _buildPath(rect);

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    final paint = Paint()
      ..color = borderColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;
    canvas.drawPath(_buildPath(rect.deflate(strokeWidth / 2)), paint);
  }
}
