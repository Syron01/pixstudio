import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../state/editor_controller.dart';
import '../glass.dart';
import '../l10n.dart';
import '../theme.dart';

/// Desktop: horizontal size / opacity / stabilizer dock.
class SliderDock extends StatelessWidget {
  const SliderDock({super.key, required this.c});

  final EditorController c;

  @override
  Widget build(BuildContext context) {
    return GlassPanel(
      radius: 24,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: SizedBox(
        width: 288,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PxSlider(
                label: tr(context, 'Size'),
                value: c.brushSize,
                min: 1,
                max: 400,
                onChanged: (v) {
                  c.brushSize = v;
                  c.notify();
                },
              ),
              const SizedBox(height: 8),
              PxSlider(
                label: tr(context, 'Opacity'),
                value: c.brushOpacity,
                min: 0.01,
                max: 1,
                format: (v) => '${(v * 100).round()}%',
                onChanged: (v) {
                  c.brushOpacity = v;
                  c.notify();
                },
              ),
              const SizedBox(height: 8),
              PxSlider(
                label: tr(context, 'Stabilizer'),
                value: c.stabilizer.toDouble(),
                min: 0,
                max: 10,
                step: 1,
                onChanged: (v) {
                  c.stabilizer = v.round();
                  c.notify();
                },
              ),
              const SizedBox(height: 8),
              PxSegmented(
                expand: true,
                labels: [
                  tr(context, 'Real-time'),
                  tr(context, 'Post-correction'),
                  tr(context, 'Lazy Rope'),
                ],
                index: StabilizerMode.values.indexOf(c.stabilizerMode),
                onChanged: (i) {
                  c.stabilizerMode = StabilizerMode.values[i];
                  c.notify();
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Phone: vertical brush size and opacity sliders stacked in a single 48dp
/// column on the left edge so each track gets a full >=44dp hit width.
/// Size is mapped logarithmically so small brushes stay reachable.
class QuickSliders extends StatelessWidget {
  const QuickSliders({super.key, required this.c});

  final EditorController c;

  static const double _maxSize = 400;

  static double _sizeToT(double s) =>
      (math.log(s.clamp(1, _maxSize)) / math.log(_maxSize)).clamp(0.0, 1.0);

  static double _tToSize(double t) =>
      math.pow(_maxSize, t.clamp(0.0, 1.0)).toDouble().clamp(1.0, _maxSize);

  @override
  Widget build(BuildContext context) {
    final t = Px.of(context);
    final size = c.brushSize.toDouble();
    final sizeSlider = _VSlider(
      value: _sizeToT(size),
      onChanged: (v) {
        c.brushSize = _tToSize(v);
        c.notify();
      },
    );
    final opacitySlider = _VSlider(
      value: c.brushOpacity.clamp(0.01, 1.0),
      onChanged: (v) {
        c.brushOpacity = v.clamp(0.01, 1.0);
        c.notify();
      },
    );
    return SizedBox(
      width: 48,
      child: GlassPanel(
        radius: 24,
        padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 10),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final bounded = constraints.hasBoundedHeight;
            return Column(
              mainAxisSize: bounded ? MainAxisSize.max : MainAxisSize.min,
              children: [
                Tooltip(
                  message: tr(context, 'Size'),
                  child: Icon(Icons.circle, size: 10, color: t.muted),
                ),
                const SizedBox(height: 2),
                Text(
                  '${size.round()}',
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  style: Px.body(context, 10, color: t.muted),
                ),
                const SizedBox(height: 6),
                if (bounded)
                  Expanded(child: sizeSlider)
                else
                  SizedBox(height: 120, child: sizeSlider),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  child: Divider(height: 1, thickness: 1, color: t.panelBorder),
                ),
                Text(
                  '${(c.brushOpacity * 100).round()}%',
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  style: Px.body(context, 10, color: t.muted),
                ),
                const SizedBox(height: 6),
                if (bounded)
                  Expanded(child: opacitySlider)
                else
                  SizedBox(height: 120, child: opacitySlider),
                const SizedBox(height: 4),
                Tooltip(
                  message: tr(context, 'Opacity'),
                  child: Icon(Icons.opacity_rounded, size: 14, color: t.muted),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Flat vertical slider: thin track, accent fill up to a round knob.
class _VSlider extends StatelessWidget {
  const _VSlider({required this.value, required this.onChanged});

  final double value; // 0..1, bottom is 0
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final t = Px.of(context);
    return LayoutBuilder(
      builder: (context, cs) {
        final h = cs.maxHeight;
        final w = cs.maxWidth.clamp(44.0, double.infinity);
        void set(double dy) {
          if (h <= 0) return;
          onChanged((1 - dy / h).clamp(0.0, 1.0));
        }

        return MouseRegion(
          cursor: SystemMouseCursors.grab,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onVerticalDragStart: (d) => set(d.localPosition.dy),
            onVerticalDragUpdate: (d) => set(d.localPosition.dy),
            onTapDown: (d) => set(d.localPosition.dy),
            child: CustomPaint(
              size: Size(w, h),
              painter: _VSliderPainter(value: value, tokens: t),
            ),
          ),
        );
      },
    );
  }
}

class _VSliderPainter extends CustomPainter {
  _VSliderPainter({required this.value, required this.tokens});

  final double value;
  final PxTokens tokens;

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    const knobR = 9.0;
    final top = knobR;
    final bottom = size.height - knobR;
    final ky = bottom - (bottom - top) * value;
    final track = Paint()
      ..color = tokens.panelBorder
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(cx, top), Offset(cx, bottom), track);
    final active = Paint()
      ..color = tokens.accent
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(cx, ky), Offset(cx, bottom), active);
    canvas.drawCircle(Offset(cx, ky), knobR, Paint()..color = tokens.pill);
    canvas.drawCircle(
      Offset(cx, ky),
      knobR,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = tokens.accent,
    );
  }

  @override
  bool shouldRepaint(_VSliderPainter old) =>
      old.value != value || old.tokens != tokens;
}
