import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../core/raster.dart';
import '../../core/stroke.dart';
import '../../engine/brush.dart';
import '../../engine/dabs.dart';
import '../../state/editor_controller.dart';
import '../glass.dart';
import '../l10n.dart';
import '../theme.dart';

String _pct(double v) => '${(v * 100).round()}%';

class BrushPanel extends StatefulWidget {
  const BrushPanel({super.key, required this.c});

  final EditorController c;

  @override
  State<BrushPanel> createState() => _BrushPanelState();
}

class _BrushPanelState extends State<BrushPanel> {
  final Map<String, Future<ui.Image>> _previews = {};
  late BrushCategory _category;
  bool _advancedOpen = false;

  @override
  void initState() {
    super.initState();
    _category = widget.c.brush.category;
  }

  @override
  void dispose() {
    for (final f in _previews.values) {
      f.then((img) => img.dispose());
    }
    _previews.clear();
    super.dispose();
  }

  String _categoryLabel(BuildContext context, BrushCategory cat) {
    final en = switch (cat) {
      BrushCategory.pen => 'Pen',
      BrushCategory.pencil => 'Pencil',
      BrushCategory.airbrush => 'Airbrush',
      BrushCategory.marker => 'Marker',
      BrushCategory.watercolor => 'Watercolor',
      BrushCategory.oil => 'Oil',
      BrushCategory.calligraphy => 'Calligraphy',
      BrushCategory.sketch => 'Sketch',
      BrushCategory.effect => 'Effects',
      BrushCategory.smudge => 'Smudge',
      BrushCategory.blur => 'Blur',
      BrushCategory.eraser => 'Erasers',
    };
    return tr(context, en);
  }

  Future<ui.Image> _previewFuture(BrushDef b) {
    final color = widget.c.color;
    final key = '${b.id}:${color.toARGB32()}:${Object.hash(
      b.spacing,
      b.hardness,
      b.opacity,
      b.scatter,
      b.sizeJitter,
      b.opacityJitter,
      b.angleJitter,
      b.texture,
      b.textureScale,
      b.aspect,
      b.angle,
      b.minSizeRatio,
      b.edgeDarken,
      b.smudge,
      b.blurAmount,
    )}';
    final hit = _previews[key];
    if (hit != null) return hit;
    final f = _renderPreview(b, color);
    _previews[key] = f;
    if (_previews.length > 160) _previews.remove(_previews.keys.first);
    return f;
  }

  Future<ui.Image> _renderPreview(BrushDef b, Color color) async {
    final raster = Raster(120, 48);
    final pts = <StrokePoint>[
      for (var i = 0; i <= 48; i++)
        StrokePoint(
          12 + i / 48 * 96,
          24 + math.sin(i / 48 * math.pi * 2) * 8,
          0.3 + 0.7 * math.sin(i / 48 * math.pi),
        ),
    ];
    // Erase/smudge/blur act on existing pixels; give them a substrate.
    if (b.erase || b.smudge > 0 || b.blurAmount > 0) {
      for (var i = 0; i < raster.bytes.length; i += 4) {
        raster.bytes[i] = 0x8A;
        raster.bytes[i + 1] = 0x83;
        raster.bytes[i + 2] = 0x78;
        raster.bytes[i + 3] = 255;
      }
    }
    if (b.smudge > 0 || b.blurAmount > 0) {
      final base = brushById('dip_hard');
      stampDabs(
          raster,
          generateDabs(pts, base, 14, 1, color.toARGB32(), seed: 7),
          base);
    }
    final dabs = generateDabs(pts, b, 14, 1, color.toARGB32(), seed: 7);
    stampDabs(raster, dabs, b);
    return raster.toUiImage();
  }

  Widget _card(BuildContext context, BrushDef b, PxTokens t) {
    final c = widget.c;
    final selected = c.brush.id == b.id;
    return Tooltip(
      message: tr(context, b.name),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(Px.radiusCard),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          borderRadius: BorderRadius.circular(Px.radiusCard),
          onTap: () => c.setBrush(b),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: selected ? t.accent.withValues(alpha: 0.1) : t.panel,
              borderRadius: BorderRadius.circular(Px.radiusCard),
              border: Border.all(
                  color: selected ? t.accent : t.panelBorder,
                  width: selected ? 1.5 : 1),
              boxShadow: selected
                  ? [
                      BoxShadow(
                          color: t.glow.withValues(alpha: 0.25),
                          blurRadius: 16),
                    ]
                  : null,
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                SizedBox(
                  height: 48,
                  child: FutureBuilder<ui.Image>(
                    future: _previewFuture(b),
                    builder: (context, snap) {
                      final img = snap.data;
                      if (img == null) return const SizedBox.shrink();
                      return FittedBox(
                        fit: BoxFit.contain,
                        child: RawImage(image: img),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  tr(context, b.name),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Px.body(context, 11,
                      weight: FontWeight.w600,
                      color: selected ? t.text : t.muted),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _advanced(BuildContext context, PxTokens t) {
    final c = widget.c;
    final b = c.brush;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => setState(() => _advancedOpen = !_advancedOpen),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
              child: Row(
                children: [
                  Icon(Icons.tune, size: 16, color: t.muted),
                  const SizedBox(width: 8),
                  Text(tr(context, 'Advanced'),
                      style:
                          Px.body(context, 13, weight: FontWeight.w600)),
                  const Spacer(),
                  AnimatedRotation(
                    turns: _advancedOpen ? 0.5 : 0,
                    duration: const Duration(milliseconds: 200),
                    child: Icon(Icons.expand_more, size: 18, color: t.muted),
                  ),
                ],
              ),
            ),
          ),
        ),
        AnimatedCrossFade(
          duration: const Duration(milliseconds: 220),
          sizeCurve: Curves.easeOutCubic,
          crossFadeState: _advancedOpen
              ? CrossFadeState.showSecond
              : CrossFadeState.showFirst,
          firstChild: const SizedBox.shrink(),
          secondChild: Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PxSlider(
                  value: b.spacing,
                  min: 0.02,
                  max: 1,
                  label: tr(context, 'Spacing'),
                  format: (v) => v.toStringAsFixed(2),
                  onChanged: (v) => c.setBrush(b.copyWith(spacing: v)),
                ),
                const SizedBox(height: 6),
                PxSlider(
                  value: b.hardness,
                  min: 0,
                  max: 1,
                  label: tr(context, 'Hardness'),
                  format: _pct,
                  onChanged: (v) => c.setBrush(b.copyWith(hardness: v)),
                ),
                const SizedBox(height: 6),
                PxSlider(
                  value: b.scatter,
                  min: 0,
                  max: 1,
                  label: tr(context, 'Scatter'),
                  format: _pct,
                  onChanged: (v) => c.setBrush(b.copyWith(scatter: v)),
                ),
                const SizedBox(height: 6),
                PxSlider(
                  value: b.sizeJitter,
                  min: 0,
                  max: 1,
                  label: tr(context, 'Size jitter'),
                  format: _pct,
                  onChanged: (v) => c.setBrush(b.copyWith(sizeJitter: v)),
                ),
                const SizedBox(height: 6),
                PxSlider(
                  value: b.opacityJitter,
                  min: 0,
                  max: 1,
                  label: tr(context, 'Opacity jitter'),
                  format: _pct,
                  onChanged: (v) => c.setBrush(b.copyWith(opacityJitter: v)),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _controls(BuildContext context, PxTokens t) {
    final c = widget.c;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PxSlider(
          value: c.brushSize.clamp(1, 400),
          min: 1,
          max: 400,
          label: tr(context, 'Size'),
          format: (v) => '${v.round()} px',
          onChanged: (v) {
            c.brushSize = v;
            c.notify();
          },
        ),
        const SizedBox(height: 6),
        PxSlider(
          value: c.brushOpacity.clamp(0, 1),
          min: 0,
          max: 1,
          label: tr(context, 'Opacity'),
          format: _pct,
          onChanged: (v) {
            c.brushOpacity = v;
            c.notify();
          },
        ),
        const SizedBox(height: 6),
        PxSlider(
          value: c.stabilizer.toDouble().clamp(0, 10),
          min: 0,
          max: 10,
          label: tr(context, 'Stabilizer'),
          format: (v) => v.round().toString(),
          onChanged: (v) {
            c.stabilizer = v.round();
            c.notify();
          },
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            Expanded(
              child: Text(tr(context, 'Pressure'),
                  style: Px.body(context, 13, weight: FontWeight.w600)),
            ),
            Tooltip(
              message: tr(context, 'Pressure'),
              child: Switch(
                value: c.pressureEnabled,
                activeTrackColor: t.accent,
                thumbColor: WidgetStatePropertyAll<Color>(t.text),
                onChanged: (v) {
                  c.pressureEnabled = v;
                  c.notify();
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        _advanced(context, t),
      ],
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
          final brushes =
              kBrushCatalog.where((b) => b.category == _category).toList();
          final header = Row(
            children: [
              Text(tr(context, 'Brushes'),
                  style: Px.display(context, 18, weight: FontWeight.w600)),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  tr(context, c.brush.name),
                  textAlign: TextAlign.end,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Px.body(context, 11, color: t.muted),
                ),
              ),
            ],
          );
          final chips = SizedBox(
            height: 36,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: EdgeInsets.zero,
              children: [
                for (final cat in BrushCategory.values)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Center(
                      child: Tooltip(
                        message: _categoryLabel(context, cat),
                        child: PxPill(
                          label: _categoryLabel(context, cat),
                          small: true,
                          selected: _category == cat,
                          onTap: () => setState(() => _category = cat),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          );
          final grid = GridView.count(
            crossAxisCount: 2,
            shrinkWrap: compact,
            physics: compact ? const NeverScrollableScrollPhysics() : null,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 1.45,
            padding: EdgeInsets.zero,
            children: [
              for (final b in brushes) _card(context, b, t),
            ],
          );
          final controls = _controls(context, t);
          final Widget body;
          if (compact) {
            body = ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: math.min(box.maxHeight,
                    MediaQuery.sizeOf(context).height * 0.7),
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    header,
                    const SizedBox(height: 12),
                    chips,
                    const SizedBox(height: 12),
                    grid,
                    const SizedBox(height: 16),
                    controls,
                  ],
                ),
              ),
            );
          } else {
            body = Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                header,
                const SizedBox(height: 12),
                chips,
                const SizedBox(height: 12),
                Expanded(child: grid),
                const SizedBox(height: 12),
                controls,
              ],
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