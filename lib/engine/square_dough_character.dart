import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Pou-style Square Dough Character colors
enum DoughColor { red, blue, yellow, green }

/// Available attachable accessories
enum DoughAccessory {
  fez,
  moustache,
  glasses,
  pirateHat,
  crown,
  scaryMask,
  cape,
  bunnyEars,
  cowboyHat,
  giantNose,
}

/// Dynamic character animations
enum DoughAnimation {
  idle,
  walk,
  jump,
  land,
  scared,
  monsterAlert,
  dance,
  joy,
  exploded,
}

/// Complete Flutter Custom Painter & Widget for Square Dough Characters
class SquareDoughCharacterWidget extends StatefulWidget {
  final DoughColor color;
  final Set<DoughAccessory> accessories;
  final DoughAnimation animation;
  final double size;

  const SquareDoughCharacterWidget({
    super.key,
    this.color = DoughColor.red,
    this.accessories = const {DoughAccessory.fez, DoughAccessory.moustache},
    this.animation = DoughAnimation.idle,
    this.size = 180,
  });

  @override
  State<SquareDoughCharacterWidget> createState() =>
      _SquareDoughCharacterWidgetState();
}

class _SquareDoughCharacterWidgetState extends State<SquareDoughCharacterWidget>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return CustomPaint(
          size: Size(widget.size, widget.size),
          painter: _SquareDoughPainter(
            time: _controller.value * 2 * math.pi,
            color: widget.color,
            accessories: widget.accessories,
            animation: widget.animation,
          ),
        );
      },
    );
  }
}

class _SquareDoughPainter extends CustomPainter {
  final double time;
  final DoughColor color;
  final Set<DoughAccessory> accessories;
  final DoughAnimation animation;

  _SquareDoughPainter({
    required this.time,
    required this.color,
    required this.accessories,
    required this.animation,
  });

  (Color, Color, Color, Color) _getPalette() {
    switch (color) {
      case DoughColor.red:
        return (
          const Color(0xFFFF7070),
          const Color(0xFFE63232),
          const Color(0xFFA81414),
          const Color(0xFFB01010),
        );
      case DoughColor.blue:
        return (
          const Color(0xFF70AAFF),
          const Color(0xFF2255E6),
          const Color(0xFF0A2AA8),
          const Color(0xFF0A30A0),
        );
      case DoughColor.yellow:
        return (
          const Color(0xFFFFE870),
          const Color(0xFFF5C800),
          const Color(0xFF8B6600),
          const Color(0xFFB88A00),
        );
      case DoughColor.green:
        return (
          const Color(0xFF70DD80),
          const Color(0xFF22AA38),
          const Color(0xFF0A6818),
          const Color(0xFF0A6818),
        );
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final (lightColor, baseColor, shadowColor, footColor) = _getPalette();

    final cx = size.width / 2;
    final cy = size.height * 0.65;

    // Deformation matrix
    double scaleX = 1.0;
    double scaleY = 1.0;
    double rot = 0.0;
    double jx = 0.0;
    double jy = 0.0;
    double eyeScale = 1.0;

    switch (animation) {
      case DoughAnimation.idle:
        scaleX = 1.0 + math.sin(time * 1.5) * 0.03;
        scaleY = 1.0 - math.sin(time * 1.5) * 0.03;
        break;
      case DoughAnimation.walk:
        rot = math.sin(time * 4) * 0.12;
        scaleX = 1.0 + (math.sin(time * 4).abs()) * 0.08;
        scaleY = 1.0 - (math.sin(time * 4).abs()) * 0.06;
        break;
      case DoughAnimation.jump:
        scaleX = 0.82;
        scaleY = 1.25;
        jy = -15;
        break;
      case DoughAnimation.land:
        scaleX = 1.35;
        scaleY = 0.70;
        break;
      case DoughAnimation.scared:
        jx = (math.Random().nextDouble() - 0.5) * 6;
        jy = (math.Random().nextDouble() - 0.5) * 6;
        eyeScale = 0.6;
        break;
      case DoughAnimation.monsterAlert:
        scaleX = 0.88;
        scaleY = 1.15;
        eyeScale = 2.2;
        break;
      case DoughAnimation.dance:
        rot = math.sin(time * 4) * 0.20;
        scaleX = 1.0 + math.sin(time * 8) * 0.08;
        scaleY = 1.0 - math.sin(time * 8) * 0.06;
        break;
      case DoughAnimation.joy:
        final hop = math.sin(time * 3).abs();
        jy = -hop * 20;
        scaleX = 0.95 + (1 - hop) * 0.1;
        scaleY = 1.1 - (1 - hop) * 0.1;
        break;
      case DoughAnimation.exploded:
        return; // Handled by particles in game loop
    }

    canvas.save();
    canvas.translate(cx + jx, cy + jy);
    canvas.rotate(rot);
    canvas.scale(scaleX, scaleY);

    const bodyW = 86.0;
    const bodyH = 92.0;
    const bodyR = 26.0;

    // Ground Shadow
    final shadowPaint = Paint()..color = Colors.black.withValues(alpha: 0.25);
    canvas.drawOval(
      Rect.fromCenter(
        center: const Offset(0, 4),
        width: bodyW + 16,
        height: 16,
      ),
      shadowPaint,
    );

    // Cape (behind body)
    if (accessories.contains(DoughAccessory.cape)) {
      final capePaint = Paint()..color = const Color(0xFF660A22);
      final capePath = Path()
        ..moveTo(-bodyW * 0.3, -bodyH * 0.7)
        ..lineTo(bodyW * 0.3, -bodyH * 0.7)
        ..lineTo(bodyW * 0.45, 6)
        ..lineTo(-bodyW * 0.45, 6)
        ..close();
      canvas.drawPath(capePath, capePaint);
    }

    // Legs
    final legPaint = Paint()..color = footColor;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-26, -14, 18, 22),
        const Radius.circular(9),
      ),
      legPaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(8, -14, 18, 22),
        const Radius.circular(9),
      ),
      legPaint,
    );

    // Arms
    final armPaint = Paint()..color = baseColor;
    canvas.save();
    canvas.translate(-bodyW * 0.45, -bodyH * 0.45);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-22, -6, 24, 14),
        const Radius.circular(7),
      ),
      armPaint,
    );
    canvas.restore();

    canvas.save();
    canvas.translate(bodyW * 0.45, -bodyH * 0.45);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-2, -6, 24, 14),
        const Radius.circular(7),
      ),
      armPaint,
    );
    canvas.restore();

    // Body (Squircle with clay radial gradient)
    final bodyRect = Rect.fromLTWH(-bodyW / 2, -bodyH, bodyW, bodyH);
    final bodyPaint = Paint()
      ..shader = RadialGradient(
        center: const Alignment(-0.3, -0.4),
        radius: 0.8,
        colors: [lightColor, baseColor, shadowColor],
        stops: const [0.0, 0.5, 1.0],
      ).createShader(bodyRect);

    canvas.drawRRect(
      RRect.fromRectAndRadius(bodyRect, const Radius.circular(bodyR)),
      bodyPaint,
    );

    // Blush
    final blushPaint = Paint()..color = Colors.pinkAccent.withValues(alpha: 0.3);
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(-bodyW * 0.32, -bodyH * 0.35),
        width: 18,
        height: 10,
      ),
      blushPaint,
    );
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(bodyW * 0.32, -bodyH * 0.35),
        width: 18,
        height: 10,
      ),
      blushPaint,
    );

    // Eyes
    final eyeY = -bodyH * 0.52;
    final eyeR = 11.0 * eyeScale;
    final pupilR = 6.0 * (animation == DoughAnimation.scared ? 0.5 : 1.0);

    final whitePaint = Paint()..color = Colors.white;
    final pupilPaint = Paint()..color = const Color(0xFF111111);

    // Left Eye
    canvas.drawOval(
      Rect.fromCenter(center: Offset(-18, eyeY), width: eyeR * 2, height: eyeR * 2.2),
      whitePaint,
    );
    canvas.drawCircle(Offset(-17, eyeY + 1), pupilR, pupilPaint);
    canvas.drawCircle(Offset(-19, eyeY - 2), pupilR * 0.4, whitePaint);

    // Right Eye
    canvas.drawOval(
      Rect.fromCenter(center: Offset(18, eyeY), width: eyeR * 2, height: eyeR * 2.2),
      whitePaint,
    );
    canvas.drawCircle(Offset(19, eyeY + 1), pupilR, pupilPaint);
    canvas.drawCircle(Offset(17, eyeY - 2), pupilR * 0.4, whitePaint);

    // Mouth
    final mouthPaint = Paint()
      ..color = shadowColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.8
      ..strokeCap = StrokeCap.round;

    final mouthY = -bodyH * 0.3;
    final mouthPath = Path();
    if (animation == DoughAnimation.scared) {
      mouthPath.moveTo(-8, mouthY);
      mouthPath.lineTo(8, mouthY);
    } else {
      mouthPath.moveTo(-12, mouthY);
      mouthPath.quadraticBezierTo(0, mouthY + 10, 12, mouthY);
    }
    canvas.drawPath(mouthPath, mouthPaint);

    // Head Accessories
    final headY = -bodyH + 2;

    if (accessories.contains(DoughAccessory.fez)) {
      final fezPaint = Paint()..color = const Color(0xFFD41414);
      final fezPath = Path()
        ..moveTo(-15, headY + 2)
        ..lineTo(-11, headY - 26)
        ..quadraticBezierTo(0, headY - 30, 11, headY - 26)
        ..lineTo(15, headY + 2)
        ..close();
      canvas.drawPath(fezPath, fezPaint);

      // Tassel
      final tasselPaint = Paint()
        ..color = Colors.black
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2;
      canvas.drawLine(Offset(0, headY - 28), Offset(14, headY - 6), tasselPaint);
      canvas.drawCircle(Offset(14, headY - 6), 3, Paint()..color = Colors.black);
    }

    if (accessories.contains(DoughAccessory.crown)) {
      final crownPaint = Paint()..color = const Color(0xFFFFD700);
      final crownPath = Path()
        ..moveTo(-22, headY + 2)
        ..lineTo(-22, headY - 18)
        ..lineTo(-11, headY - 8)
        ..lineTo(0, headY - 22)
        ..lineTo(11, headY - 8)
        ..lineTo(22, headY - 18)
        ..lineTo(22, headY + 2)
        ..close();
      canvas.drawPath(crownPath, crownPaint);
    }

    if (accessories.contains(DoughAccessory.moustache)) {
      final moustPaint = Paint()..color = const Color(0xFF141416);
      final moustPath = Path()
        ..moveTo(0, mouthY - 4)
        ..cubicTo(-14, mouthY - 14, -36, mouthY - 6, -40, mouthY + 4)
        ..cubicTo(-36, mouthY + 14, -18, mouthY + 8, 0, mouthY)
        ..cubicTo(18, mouthY + 8, 36, mouthY + 14, 40, mouthY + 4)
        ..cubicTo(36, mouthY - 6, 14, mouthY - 14, 0, mouthY - 4)
        ..close();
      canvas.drawPath(moustPath, moustPaint);
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _SquareDoughPainter oldDelegate) => true;
}
