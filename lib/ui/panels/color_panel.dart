import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/colorx.dart';
import '../../state/editor_controller.dart';
import '../glass.dart';
import '../l10n.dart';
import '../theme.dart';

class ColorPanel extends StatefulWidget {
  const ColorPanel({super.key, required this.c});

  final EditorController c;

  @override
  State<ColorPanel> createState() => _ColorPanelState();
}

enum _WheelDrag { hue, sv }

class _ColorPanelState extends State<ColorPanel> {
  late final TextEditingController _hexCtrl;
  late final FocusNode _hexFocus;
  double _h = 0;
  double _s = 0;
  double _v = 1;
  _WheelDrag? _drag;

  @override
  void initState() {
    super.initState();
    _hexCtrl = TextEditingController();
    _hexFocus = FocusNode();
    _hexFocus.addListener(_onFocus);
    widget.c.addListener(_sync);
    _sync();
  }

  @override
  void dispose() {
    widget.c.removeListener(_sync);
    _hexFocus.removeListener(_onFocus);
    _hexCtrl.dispose();
    _hexFocus.dispose();
    super.dispose();
  }

  void _onFocus() {
    if (!_hexFocus.hasFocus) _syncHex();
  }

  void _sync() {
    final col = widget.c.color;
    if (_drag == null) {
      final hsv = ColorX.rgbToHsv((col.r * 255).round(),
          (col.g * 255).round(), (col.b * 255).round());
      // Achromatic colors carry no hue; keep the last chromatic hue instead.
      if (hsv[1] > 0.002) _h = hsv[0];
      _s = hsv[1];
      _v = hsv[2];
    }
    _syncHex();
  }

  void _syncHex() {
    if (_hexFocus.hasFocus) return;
    final hex = ColorX.toHex(widget.c.color);
    if (_hexCtrl.text != hex) _hexCtrl.text = hex;
  }

  void _submitHex(String v) {
    final parsed = ColorX.fromHex(v);
    if (parsed != null) widget.c.setColor(parsed);
    _hexCtrl.text = ColorX.toHex(widget.c.color);
  }

  void _pointer(Offset p, Size size, {required bool down}) {
    final g = _WheelGeom(size);
    if (down) {
      if (g.square.contains(p)) {
        _drag = _WheelDrag.sv;
      } else {
        final d = (p - g.center).distance;
        if (d >= g.innerR - 4 && d <= g.outerR + 4) {
          _drag = _WheelDrag.hue;
        } else {
          return;
        }
      }
    }
    if (_drag == _WheelDrag.hue) {
      final a = math.atan2(p.dy - g.center.dy, p.dx - g.center.dx);
      _h = (a * 180 / math.pi + 360) % 360;
    } else if (_drag == _WheelDrag.sv) {
      _s = ((p.dx - g.square.left) / g.side).clamp(0.0, 1.0).toDouble();
      _v = (1 - (p.dy - g.square.top) / g.side).clamp(0.0, 1.0).toDouble();
    } else {
      return;
    }
    widget.c.setColor(ColorX.fromHsv(_h, _s, _v, widget.c.color.a));
  }

  Widget _wheel(double size, PxTokens t) {
    return SizedBox(
      width: size,
      height: size,
      child: LayoutBuilder(builder: (context, cc) {
        final s = Size(cc.maxWidth, cc.maxHeight);
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onPanDown: (d) => _pointer(d.localPosition, s, down: true),
          onPanUpdate: (d) => _pointer(d.localPosition, s, down: false),
          onPanEnd: (_) => _drag = null,
          onPanCancel: () => _drag = null,
          child: CustomPaint(
            size: s,
            painter: _WheelPainter(_h, _s, _v, widget.c.color, t),
          ),
        );
      }),
    );
  }

  Widget _readout(BuildContext context, PxTokens t) {
    Widget cell(String label, String value) {
      return Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: t.panel,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: t.panelBorder),
          ),
          child: Column(
            children: [
              Text(label, style: Px.body(context, 10, color: t.muted)),
              const SizedBox(height: 2),
              Text(value,
                  style: Px.body(context, 13, weight: FontWeight.w700)),
            ],
          ),
        ),
      );
    }

    return Row(
      children: [
        cell(tr(context, 'Hue'), '${_h.round()}°'),
        const SizedBox(width: 8),
        cell(tr(context, 'Saturation'), '${(_s * 100).round()}%'),
        const SizedBox(width: 8),
        cell(tr(context, 'Value'), '${(_v * 100).round()}%'),
      ],
    );
  }

  Widget _swatch(BuildContext context, PxTokens t, Color color, double size) {
    final selected = color.toARGB32() == widget.c.color.toARGB32();
    return Tooltip(
      message: ColorX.toHex(color),
      child: GestureDetector(
        onTap: () => widget.c.setColor(color),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: color,
            border: Border.all(
                color: selected ? t.accent : t.panelBorder,
                width: selected ? 2 : 1),
            boxShadow: selected
                ? [
                    BoxShadow(
                        color: t.glow.withValues(alpha: 0.45), blurRadius: 10),
                  ]
                : null,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.c,
      builder: (context, _) {
        final t = Px.of(context);
        final c = widget.c;
        return LayoutBuilder(builder: (context, box) {
          final compact = MediaQuery.sizeOf(context).width < 600 ||
              !box.maxHeight.isFinite;
          final wheelSize = math.min(box.maxWidth, 280.0);
          final content = Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Text(tr(context, 'Color'),
                      style:
                          Px.display(context, 18, weight: FontWeight.w600)),
                  const Spacer(),
                  Text(ColorX.toHex(c.color),
                      style: Px.body(context, 11,
                          weight: FontWeight.w600, color: t.muted)),
                ],
              ),
              const SizedBox(height: 12),
              Center(child: _wheel(wheelSize, t)),
              const SizedBox(height: 12),
              PxSlider(
                value: c.color.a,
                min: 0,
                max: 1,
                label: tr(context, 'Opacity'),
                format: (v) => '${(v * 100).round()}%',
                onChanged: (v) => c.setColor(c.color.withValues(alpha: v)),
              ),
              const SizedBox(height: 10),
              _readout(context, t),
              const SizedBox(height: 12),
              Row(
                children: [
                  Tooltip(
                    message: ColorX.toHex(c.color),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      curve: Curves.easeOutCubic,
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: c.color,
                        border: Border.all(color: t.panelBorder),
                        boxShadow: [
                          BoxShadow(
                              color: t.glow.withValues(alpha: 0.4),
                              blurRadius: 18),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Focus(
                      focusNode: _hexFocus,
                      canRequestFocus: false,
                      child: PxField(
                        controller: _hexCtrl,
                        hint: tr(context, 'Hex'),
                        onSubmitted: _submitHex,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Text(tr(context, 'Palette'),
                  style: Px.body(context, 11,
                      weight: FontWeight.w600, color: t.muted)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final color in c.palette)
                    _swatch(context, t, color, 28),
                ],
              ),
              if (c.recent.isNotEmpty) ...[
                const SizedBox(height: 14),
                Text(tr(context, 'Recent'),
                    style: Px.body(context, 11,
                        weight: FontWeight.w600, color: t.muted)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final color in c.recent)
                      _swatch(context, t, color, 22),
                  ],
                ),
              ],
            ],
          );
          Widget body = SingleChildScrollView(child: content);
          if (compact) {
            body = ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: math.min(box.maxHeight,
                    MediaQuery.sizeOf(context).height * 0.7),
              ),
              child: body,
            );
          }
          return GlassPanel(
            padding: EdgeInsets.all(compact ? 12 : 16),
            child: body,
          );
        });
      },
    );
  }
}

class _WheelGeom {
  _WheelGeom(Size size)
      : center = size.center(Offset.zero),
        outerR = size.shortestSide / 2 - 1,
        midR = size.shortestSide / 2 - 8,
        innerR = size.shortestSide / 2 - 15;

  final Offset center;
  final double outerR;
  final double midR;
  final double innerR;

  double get side => (innerR - 8) * math.sqrt(2);

  Rect get square =>
      Rect.fromCenter(center: center, width: side, height: side);
}

class _WheelPainter extends CustomPainter {
  _WheelPainter(this.h, this.s, this.v, this.color, this.t);

  final double h;
  final double s;
  final double v;
  final Color color;
  final PxTokens t;

  @override
  void paint(Canvas canvas, Size size) {
    final g = _WheelGeom(size);
    final ringColors = [
      for (var i = 0; i <= 360; i += 15)
        ColorX.fromHsv((i % 360).toDouble(), 1, 1),
    ];
    canvas.drawCircle(
      g.center,
      g.midR,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 14
        ..shader = SweepGradient(colors: ringColors)
            .createShader(Rect.fromCircle(center: g.center, radius: g.midR)),
    );
    final hueColor = ColorX.fromHsv(h, 1, 1);
    final rrect = RRect.fromRectAndRadius(g.square, const Radius.circular(8));
    canvas.drawRRect(
      rrect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [Colors.white, hueColor],
        ).createShader(g.square),
    );
    canvas.drawRRect(
      rrect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.transparent, Colors.black],
        ).createShader(g.square),
    );
    canvas.drawRRect(
      rrect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = t.panelBorder,
    );
    final sv = Offset(
        g.square.left + s * g.side, g.square.top + (1 - v) * g.side);
    canvas.drawCircle(
        sv, 8, Paint()..color = Colors.black.withValues(alpha: 0.3));
    canvas.drawCircle(sv, 6.5, Paint()..color = color);
    canvas.drawCircle(
      sv,
      6.5,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = Colors.white,
    );
    final a = h * math.pi / 180;
    final hp = g.center + Offset(math.cos(a), math.sin(a)) * g.midR;
    canvas.drawCircle(
        hp, 9, Paint()..color = Colors.black.withValues(alpha: 0.25));
    canvas.drawCircle(hp, 7.5, Paint()..color = Colors.white);
    canvas.drawCircle(hp, 5.5, Paint()..color = hueColor);
  }

  @override
  bool shouldRepaint(_WheelPainter old) =>
      old.h != h ||
      old.s != s ||
      old.v != v ||
      old.color != color ||
      old.t != t;
}