import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/colorx.dart';
import '../../state/editor_controller.dart';
import '../glass.dart';
import '../l10n.dart';
import '../theme.dart';
import 'ibis_window.dart';

class ColorPanel extends StatefulWidget {
  const ColorPanel({
    super.key,
    required this.c,
    this.onClose,
    this.onDrag,
  });

  final EditorController c;
  final VoidCallback? onClose;
  final ValueChanged<Offset>? onDrag;

  @override
  State<ColorPanel> createState() => _ColorPanelState();
}

enum _WheelDrag { hue, sv }

class _ColorPanelState extends State<ColorPanel> {
  final TextEditingController _hexCtrl = TextEditingController();
  final FocusNode _hexFocus = FocusNode();
  late final Color _previousColor;
  double _h = 0;
  double _s = 0;
  double _v = 1;
  _WheelDrag? _drag;
  int _tab = 0; // 0 RGB, 1 HSV, 2 HEX
  Timer? _recentTimer;

  @override
  void initState() {
    super.initState();
    _previousColor = widget.c.color;
    _hexFocus.addListener(_onHexFocus);
    widget.c.addListener(_sync);
    _sync();
  }

  @override
  void dispose() {
    widget.c.removeListener(_sync);
    _recentTimer?.cancel();
    _hexFocus.removeListener(_onHexFocus);
    _hexCtrl.dispose();
    _hexFocus.dispose();
    super.dispose();
  }

  void _sync() {
    final col = widget.c.color;
    if (_drag == null) {
      final hsv = ColorX.rgbToHsv(
          (col.r * 255).round(), (col.g * 255).round(), (col.b * 255).round());
      // Achromatic colors carry no hue; keep the last chromatic hue instead.
      if (hsv[1] > 0.002) _h = hsv[0];
      _s = hsv[1];
      _v = hsv[2];
    }
    if (!_hexFocus.hasFocus) {
      final hex = ColorX.toHex(col);
      if (_hexCtrl.text != hex) _hexCtrl.text = hex;
    }
  }

  void _onHexFocus() {
    if (!_hexFocus.hasFocus) _commitHex();
  }

  // ---------- color changes ----------

  /// Live update: sets the color without touching the recent list. The
  /// recent list records the settled color (see [_queueRecent]).
  void _apply(Color col) {
    widget.c.color = col;
    widget.c.notify();
    _queueRecent();
  }

  void _queueRecent() {
    _recentTimer?.cancel();
    _recentTimer =
        Timer(const Duration(milliseconds: 500), _commitRecent);
  }

  void _commitRecent() {
    _recentTimer?.cancel();
    if (!mounted) return;
    widget.c.setColor(widget.c.color);
  }

  void _commitHex() {
    final parsed = ColorX.fromHex(_hexCtrl.text);
    if (parsed != null) {
      _apply(parsed.withValues(alpha: widget.c.color.a));
    }
    _hexCtrl.text = ColorX.toHex(widget.c.color);
  }

  void _pointer(Offset p, Size size, {required bool down}) {
    final g = _WheelGeom(size);
    if (down) {
      if (g.square.contains(p)) {
        _drag = _WheelDrag.sv;
      } else {
        final d = (p - g.center).distance;
        if (d >= g.innerR - 8 && d <= g.outerR + 8) {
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
    _apply(ColorX.fromHsv(_h, _s, _v, widget.c.color.a));
  }

  void _endWheelDrag() {
    _drag = null;
    _commitRecent();
  }

  Widget _wheel(double size, PxTokens t) {
    return SizedBox(
      width: size,
      height: size,
      child: LayoutBuilder(builder: (context, cc) {
        final s = Size(cc.maxWidth, cc.maxHeight);
        return MouseRegion(
          cursor: SystemMouseCursors.precise,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onPanDown: (d) => _pointer(d.localPosition, s, down: true),
            onPanUpdate: (d) => _pointer(d.localPosition, s, down: false),
            onPanEnd: (_) => _endWheelDrag(),
            onPanCancel: _endWheelDrag,
            child: CustomPaint(
              size: s,
              painter: _WheelPainter(_h, _s, _v, widget.c.color, t),
            ),
          ),
        );
      }),
    );
  }

  int _ch(double v) => (v * 255).round();

  Widget _channels(BuildContext context, PxTokens t) {
    final c = widget.c;
    final col = c.color;
    final r = _ch(col.r), g = _ch(col.g), b = _ch(col.b);
    final a = col.a;
    final alpha = (col.a * 255).round();
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PxSlider(
          value: r.toDouble(),
          min: 0,
          max: 255,
          label: 'R',
          format: (v) => v.round().toString(),
          onChanged: (v) => _apply(
              Color.fromARGB(alpha, v.round(), g, b)),
        ),
        const SizedBox(height: 8),
        PxSlider(
          value: g.toDouble(),
          min: 0,
          max: 255,
          label: 'G',
          format: (v) => v.round().toString(),
          onChanged: (v) => _apply(
              Color.fromARGB(alpha, r, v.round(), b)),
        ),
        const SizedBox(height: 8),
        PxSlider(
          value: b.toDouble(),
          min: 0,
          max: 255,
          label: 'B',
          format: (v) => v.round().toString(),
          onChanged: (v) => _apply(
              Color.fromARGB(alpha, r, g, v.round())),
        ),
        const SizedBox(height: 8),
        PxSlider(
          value: a,
          min: 0,
          max: 1,
          label: tr(context, 'Opacity'),
          format: (v) => '${(v * 100).round()}%',
          onChanged: (v) => _apply(col.withValues(alpha: v)),
        ),
      ],
    );
  }

  Widget _hsv(BuildContext context, PxTokens t) {
    final c = widget.c;
    final a = c.color.a;
    void set() => _apply(ColorX.fromHsv(_h, _s, _v, a));
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PxSlider(
          value: _h,
          min: 0,
          max: 360,
          label: tr(context, 'Hue'),
          format: (v) => '${v.round()}°',
          onChanged: (v) {
            _h = v;
            set();
          },
        ),
        const SizedBox(height: 8),
        PxSlider(
          value: _s,
          min: 0,
          max: 1,
          label: tr(context, 'Saturation'),
          format: (v) => '${(v * 100).round()}%',
          onChanged: (v) {
            _s = v;
            set();
          },
        ),
        const SizedBox(height: 8),
        PxSlider(
          value: _v,
          min: 0,
          max: 1,
          label: tr(context, 'Value'),
          format: (v) => '${(v * 100).round()}%',
          onChanged: (v) {
            _v = v;
            set();
          },
        ),
        const SizedBox(height: 8),
        PxSlider(
          value: a,
          min: 0,
          max: 1,
          label: tr(context, 'Opacity'),
          format: (v) => '${(v * 100).round()}%',
          onChanged: (v) => _apply(c.color.withValues(alpha: v)),
        ),
      ],
    );
  }

  Widget _hex(BuildContext context, PxTokens t) {
    final c = widget.c;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: c.color,
                border: Border.all(color: t.panelBorder),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextField(
                controller: _hexCtrl,
                focusNode: _hexFocus,
                onSubmitted: (_) => _commitHex(),
                style: Px.body(context, 14, weight: FontWeight.w600),
                cursorColor: t.accent,
                textCapitalization: TextCapitalization.characters,
                decoration: InputDecoration(
                  isDense: true,
                  labelText: tr(context, 'Hex'),
                  labelStyle: Px.body(context, 12, color: t.muted),
                  filled: true,
                  fillColor: t.well,
                  contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14, vertical: 12),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          tr(context, 'Type #RRGGBB and press Enter.'),
          style: Px.body(context, 11, color: t.muted),
        ),
      ],
    );
  }

  void _revertToPrevious() {
    _recentTimer?.cancel();
    _drag = null;
    widget.c.setColor(_previousColor);
  }

  double _normHue(double h) => ((h % 360) + 360) % 360;

  Color _contrastOn(Color c, PxTokens t) {
    final lum = c.computeLuminance();
    if (c.a < 0.45) return t.text;
    return lum > 0.48 ? const Color(0xFF171512) : const Color(0xFFF6F4F0);
  }

  Widget _compareAndSaveRow(BuildContext context, PxTokens t) {
    final cur = widget.c.color;
    final prevLabel = _contrastOn(_previousColor, t);
    final curLabel = _contrastOn(cur, t);
    final changed = cur.toARGB32() != _previousColor.toARGB32();
    final picking = widget.c.tool == ToolType.picker;
    return Row(
      children: [
        Expanded(
          child: Container(
            height: 44,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: t.panelBorder),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: Tooltip(
                    message: tr(context, 'Tap to revert to previous color'),
                    child: MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: _revertToPrevious,
                        child: CustomPaint(
                          painter: const CheckerPainter(cell: 6),
                          child: ColoredBox(
                            color: _previousColor,
                            child: Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 6),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  if (changed) ...[
                                    Icon(Icons.undo_rounded,
                                        size: 14, color: prevLabel),
                                    const SizedBox(width: 4),
                                  ],
                                  Flexible(
                                    child: Text(
                                      tr(context, 'Previous'),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: Px.body(context, 11,
                                          weight: FontWeight.w600,
                                          color: prevLabel),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Container(width: 1, color: t.panelBorder),
                Expanded(
                  child: CustomPaint(
                    painter: const CheckerPainter(cell: 6),
                    child: ColoredBox(
                      color: cur,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        child: Center(
                          child: Text(
                            tr(context, 'Current'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Px.body(context, 11,
                                weight: FontWeight.w700, color: curLabel),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 6),
        Tooltip(
          message: tr(context, 'Eyedropper'),
          child: Material(
            color: picking ? t.accent : t.well,
            borderRadius: BorderRadius.circular(14),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () {
                widget.c.tool = ToolType.picker;
                widget.c.notify();
                widget.onClose?.call();
              },
              child: Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                      color: picking ? t.accent : t.panelBorder),
                ),
                child: Icon(
                  Icons.colorize_rounded,
                  size: 20,
                  color: picking ? t.onAccent : t.text,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 6),
        Tooltip(
          message: tr(context, 'Add to palette'),
          child: Material(
            color: t.well,
            borderRadius: BorderRadius.circular(14),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: _addToPalette,
              child: Container(
                height: 44,
                constraints: const BoxConstraints(minWidth: 44),
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: t.panelBorder),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.add_rounded, size: 18, color: t.text),
                    const SizedBox(width: 4),
                    Text(
                      tr(context, 'Palette'),
                      style: Px.body(context, 12,
                          weight: FontWeight.w600, color: t.text),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _harmoniesRow(BuildContext context, PxTokens t) {
    final hs = _s < 0.05 ? 0.55 : _s;
    final hv = _v < 0.08 ? 0.65 : _v;
    final ha = widget.c.color.a;
    final harmonies = <(String, Color)>[
      (tr(context, 'Complementary'), ColorX.fromHsv(_normHue(_h + 180), hs, hv, ha)),
      (tr(context, 'Analogous'), ColorX.fromHsv(_normHue(_h - 30), hs, hv, ha)),
      (tr(context, 'Analogous'), ColorX.fromHsv(_normHue(_h + 30), hs, hv, ha)),
      (tr(context, 'Triadic'), ColorX.fromHsv(_normHue(_h + 120), hs, hv, ha)),
      (tr(context, 'Triadic'), ColorX.fromHsv(_normHue(_h + 240), hs, hv, ha)),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: Text(
                tr(context, 'Harmonies'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Px.body(context, 11,
                    weight: FontWeight.w600, color: t.muted),
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              flex: 2,
              child: Text(
                tr(context, 'Comp · Analog · Triad'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.end,
                style: Px.body(context, 10, color: t.muted),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (var i = 0; i < harmonies.length; i++) ...[
                if (i == 1 || i == 3)
                  Container(
                    width: 1,
                    height: 22,
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    color: t.panelBorder,
                  ),
                Tooltip(
                  message: harmonies[i].$1,
                  child: _swatch(
                    t,
                    harmonies[i].$2,
                    30,
                    onTap: () => widget.c.setColor(harmonies[i].$2),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _swatch(PxTokens t, Color color, double size,
      {VoidCallback? onTap, VoidCallback? onRemove}) {
    final selected = color.toARGB32() == widget.c.color.toARGB32();
    return _ColorSwatchButton(
      t: t,
      color: color,
      size: size,
      selected: selected,
      onTap: onTap,
      onRemove: onRemove,
    );
  }

  void _addToPalette() {
    final c = widget.c;
    final col = c.color.toARGB32();
    if (c.palette.any((p) => p.toARGB32() == col)) {
      c.toast(tr(context, 'Already in palette'));
      return;
    }
    c.setPalette([...c.palette, c.color]);
  }

  Future<void> _removeFromPalette(int index) async {
    final c = widget.c;
    final col = c.palette[index];
    final ok = await showPxDialog<bool>(
      context,
      Builder(builder: (ctx) {
        final t = Px.of(ctx);
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(tr(ctx, 'Remove from palette?'),
                style: Px.display(ctx, 16, weight: FontWeight.w600)),
            const SizedBox(height: 12),
            Row(
              children: [
                Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: col,
                    border: Border.all(color: t.panelBorder),
                  ),
                ),
                const SizedBox(width: 10),
                Text(ColorX.toHex(col),
                    style: Px.body(ctx, 13, weight: FontWeight.w600)),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                PxPill(
                  label: tr(ctx, 'Cancel'),
                  filled: false,
                  small: true,
                  onTap: () => Navigator.pop(ctx, false),
                ),
                const SizedBox(width: 8),
                PxPill(
                  label: tr(ctx, 'Remove'),
                  small: true,
                  onTap: () => Navigator.pop(ctx, true),
                ),
              ],
            ),
          ],
        );
      }),
      maxWidth: 360,
    );
    if (ok != true || !mounted) return;
    c.setPalette(List<Color>.of(c.palette)..removeAt(index));
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.c,
      builder: (context, _) {
        final t = Px.of(context);
        final c = widget.c;
        return LayoutBuilder(builder: (context, box) {
          final wheelSize = math.min(box.maxWidth.isFinite ? box.maxWidth : 260.0, 240.0);
          final Widget tabBody = switch (_tab) {
            0 => _channels(context, t),
            1 => _hsv(context, t),
            _ => _hex(context, t),
          };
          final content = Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(child: _wheel(wheelSize, t)),
              const SizedBox(height: 12),
              _compareAndSaveRow(context, t),
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.center,
                child: PxSegmented(
                  labels: const ['RGB', 'HSV', 'HEX'],
                  index: _tab,
                  onChanged: (i) => setState(() => _tab = i),
                ),
              ),
              const SizedBox(height: 12),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 180),
                child: KeyedSubtree(key: ValueKey(_tab), child: tabBody),
              ),
              const SizedBox(height: 14),
              _harmoniesRow(context, t),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: Text(
                      tr(context, 'Palette'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Px.body(context, 11,
                          weight: FontWeight.w600, color: t.muted),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    flex: 2,
                    child: Text(
                      tr(context, 'Long-press to remove'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.end,
                      style: Px.body(context, 10, color: t.muted),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 4,
                runSpacing: 4,
                children: [
                  for (var i = 0; i < c.palette.length; i++)
                    _swatch(t, c.palette[i], 30,
                        onTap: () => c.setColor(c.palette[i]),
                        onRemove: () => _removeFromPalette(i)),
                  Tooltip(
                    message: tr(context, 'Add to palette'),
                    child: MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: _addToPalette,
                        child: SizedBox(
                          width: 44,
                          height: 44,
                          child: Center(
                            child: Container(
                              width: 30,
                              height: 30,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: t.well,
                                border: Border.all(color: t.panelBorder),
                              ),
                              child: Icon(Icons.add, size: 16, color: t.muted),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Text(tr(context, 'Recent'),
                  style: Px.body(context, 11,
                      weight: FontWeight.w600, color: t.muted)),
              const SizedBox(height: 6),
              if (c.recent.isEmpty)
                Text(tr(context, 'Colors you pick appear here.'),
                    style: Px.body(context, 11, color: t.muted))
              else
                Wrap(
                  spacing: 4,
                  runSpacing: 4,
                  children: [
                    for (final color in c.recent)
                      _swatch(t, color, 26, onTap: () => c.setColor(color)),
                  ],
                ),
            ],
          );
          return IbisWindow(
            title: tr(context, 'Color'),
            onClose: widget.onClose,
            onDrag: widget.onDrag,
            trailing: Padding(
              padding: const EdgeInsets.only(right: 4),
              child: Text(ColorX.toHex(c.color),
                  style: Px.body(context, 12,
                      weight: FontWeight.w600, color: t.muted)),
            ),
            child: SingleChildScrollView(child: content),
          );
        });
      },
    );
  }
}

class _ColorSwatchButton extends StatefulWidget {
  const _ColorSwatchButton({
    required this.t,
    required this.color,
    required this.size,
    required this.selected,
    this.onTap,
    this.onRemove,
  });

  final PxTokens t;
  final Color color;
  final double size;
  final bool selected;
  final VoidCallback? onTap;
  final VoidCallback? onRemove;

  @override
  State<_ColorSwatchButton> createState() => _ColorSwatchButtonState();
}

class _ColorSwatchButtonState extends State<_ColorSwatchButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final t = widget.t;
    final hitSize = math.max(widget.size, 44.0);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        onLongPress: widget.onRemove,
        onSecondaryTap: widget.onRemove,
        child: SizedBox(
          width: hitSize,
          height: hitSize,
          child: Stack(
            alignment: Alignment.center,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOutCubic,
                width: widget.size,
                height: widget.size,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: widget.color,
                  border: Border.all(
                    color: widget.selected
                        ? t.text
                        : _hovered
                            ? t.accent
                            : t.panelBorder,
                    width: widget.selected ? 2 : 1,
                  ),
                ),
              ),
              if (_hovered && widget.onRemove != null)
                Positioned(
                  top: 2,
                  right: 2,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: widget.onRemove,
                    child: Container(
                      width: 16,
                      height: 16,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: t.panel,
                        border: Border.all(color: t.panelBorder),
                      ),
                      child: Icon(Icons.close, size: 10, color: t.text),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _WheelGeom {
  static const double ringWidth = 22.0;

  _WheelGeom(Size size)
      : center = size.center(Offset.zero),
        outerR = size.shortestSide / 2 - 1,
        midR = size.shortestSide / 2 - 1 - ringWidth / 2,
        innerR = size.shortestSide / 2 - 1 - ringWidth;

  final Offset center;
  final double outerR;
  final double midR;
  final double innerR;

  double get side => (innerR - 10) * math.sqrt(2);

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
        ..strokeWidth = _WheelGeom.ringWidth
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
        hp, 10.5, Paint()..color = Colors.black.withValues(alpha: 0.25));
    canvas.drawCircle(hp, 9, Paint()..color = Colors.white);
    canvas.drawCircle(hp, 6.5, Paint()..color = hueColor);
  }

  @override
  bool shouldRepaint(_WheelPainter old) =>
      old.h != h ||
      old.s != s ||
      old.v != v ||
      old.color != color ||
      old.t != t;
}
