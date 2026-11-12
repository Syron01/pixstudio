import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../state/editor_controller.dart';
import '../glass.dart';
import '../l10n.dart';
import '../theme.dart';

class ToolOptionsPanel extends StatefulWidget {
  const ToolOptionsPanel({super.key, required this.c});

  final EditorController c;

  @override
  State<ToolOptionsPanel> createState() => _ToolOptionsPanelState();
}

class _ToolOptionsPanelState extends State<ToolOptionsPanel> {
  double _feather = 8;

  EditorController get c => widget.c;

  @override
  Widget build(BuildContext context) {
    final desktop = MediaQuery.sizeOf(context).width >= 900;
    final panel = GlassPanel(
      radius: Px.radiusCard,
      child: AnimatedBuilder(
        animation: c,
        builder: (context, _) => AnimatedSwitcher(
          duration: const Duration(milliseconds: 200),
          child: SingleChildScrollView(
            key: ValueKey(c.tool),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: _body(context),
            ),
          ),
        ),
      ),
    );
    return desktop ? SizedBox(width: 300, child: panel) : panel;
  }

  List<Widget> _body(BuildContext context) {
    switch (c.tool) {
      case ToolType.fill:
        return [
          _header('Fill'),
          _slider('Tolerance', c.fillTolerance.toDouble(), 0, 128, (v) {
            c.fillTolerance = v.round();
            c.notify();
          }),
          _slider('Gap closing', c.fillGapClose.toDouble(), 0, 12, (v) {
            c.fillGapClose = v.round();
            c.notify();
          }),
          _segmented(
            ['Current layer', 'All layers'],
            [Icons.layers_outlined, Icons.layers],
            FillReference.values.indexOf(c.fillReference),
            (i) {
              c.fillReference = FillReference.values[i];
              c.notify();
            },
          ),
          _switch('Contiguous', c.fillContiguous, (v) {
            c.fillContiguous = v;
            c.notify();
          }),
          _switch('Antialias', c.fillAntialias, (v) {
            c.fillAntialias = v;
            c.notify();
          }),
        ];
      case ToolType.select:
        return [
          _header('Selection'),
          _segmented(
            ['Rectangle', 'Ellipse', 'Lasso', 'Magic wand'],
            [
              Icons.crop_square,
              Icons.circle_outlined,
              Icons.gesture,
              Icons.auto_fix_high,
            ],
            SelectShape.values.indexOf(c.selectShape),
            (i) {
              c.selectShape = SelectShape.values[i];
              c.notify();
            },
          ),
          if (c.selectShape == SelectShape.wand)
            _slider('Tolerance', c.wandTolerance.toDouble(), 0, 128, (v) {
              c.wandTolerance = v.round();
              c.notify();
            }),
          _pills([
            ('Select all', Icons.select_all, c.selectAll),
            ('Deselect', Icons.deselect, c.clearSelection),
            ('Invert', Icons.invert_colors, c.invertSelection),
            ('Delete pixels', Icons.delete_outline, c.deleteSelected),
          ]),
          const SizedBox(height: 14),
          _slider('Feather', _feather, 0, 32,
              (v) => setState(() => _feather = v)),
          Align(
            alignment: Alignment.centerLeft,
            child: _pill('Apply', Icons.check,
                () => c.featherSelection(_feather.round())),
          ),
        ];
      case ToolType.shape:
        return [
          _header('Shapes'),
          _segmented(
            ['Line', 'Rectangle', 'Ellipse', 'Star'],
            [
              Icons.horizontal_rule,
              Icons.crop_square,
              Icons.circle_outlined,
              Icons.star_outline,
            ],
            ShapeKind.values.indexOf(c.shapeKind),
            (i) {
              c.shapeKind = ShapeKind.values[i];
              c.notify();
            },
          ),
          _switch('Fill shape', c.shapeFill, (v) {
            c.shapeFill = v;
            c.notify();
          }),
          _slider('Stroke width', c.shapeWidth, 1, 64, (v) {
            c.shapeWidth = v;
            c.notify();
          }),
        ];
      case ToolType.brush:
      case ToolType.eraser:
        return [
          _header(c.tool == ToolType.eraser ? 'Eraser' : 'Brush'),
          _slider('Stabilizer', c.stabilizer.toDouble(), 0, 10, (v) {
            c.stabilizer = v.round();
            c.notify();
          }),
          _segmented(
            ['Real-time', 'Post-correction'],
            [Icons.bolt, Icons.tune],
            StabilizerMode.values.indexOf(c.stabilizerMode),
            (i) {
              c.stabilizerMode = StabilizerMode.values[i];
              c.notify();
            },
          ),
          _switch('Fade in', c.fadeIn, (v) {
            c.fadeIn = v;
            c.notify();
          }),
          _switch('Fade out', c.fadeOut, (v) {
            c.fadeOut = v;
            c.notify();
          }),
          const SizedBox(height: 6),
          _subheader('Ruler'),
          _rulerGrid(),
          ..._rulerControls(),
        ];
      case ToolType.transform:
        return [
          _header('Transform'),
          _hint('Drag the handles on the canvas to move, scale and rotate.'),
          const SizedBox(height: 14),
          _pills([
            ('Apply', Icons.check, c.commitTransform),
            ('Cancel', Icons.close, c.cancelTransform),
          ]),
        ];
      case ToolType.text:
        return [
          _header('Text'),
          _hint('Tap the canvas to place text.'),
        ];
      case ToolType.move:
        return [
          _header('Move'),
          _hint('Drag to move the active layer.'),
        ];
      case ToolType.picker:
        return [
          _header('Eyedropper'),
          _hint('Tap the canvas to pick a color. Long-press on any tool to sample without switching.'),
        ];
      case ToolType.hand:
        return [
          _header('Hand'),
          _hint('Drag to pan the canvas.'),
        ];
    }
  }

  static const _rulerOrder = [
    RulerKind.none,
    RulerKind.line,
    RulerKind.circle,
    RulerKind.ellipse,
    RulerKind.symmetry,
    RulerKind.mirror,
    RulerKind.kaleidoscope,
    RulerKind.vanishing,
  ];

  static String _rulerLabel(RulerKind k) => switch (k) {
        RulerKind.none => 'None',
        RulerKind.line => 'Line',
        RulerKind.circle => 'Circle',
        RulerKind.ellipse => 'Ellipse',
        RulerKind.symmetry => 'Radial',
        RulerKind.mirror => 'Mirror',
        RulerKind.kaleidoscope => 'Kaleido',
        RulerKind.vanishing => 'Perspective',
      };

  static IconData _rulerIcon(RulerKind k) => switch (k) {
        RulerKind.none => Icons.block,
        RulerKind.line => Icons.horizontal_rule,
        RulerKind.circle => Icons.radio_button_unchecked,
        RulerKind.ellipse => Icons.circle_outlined,
        RulerKind.symmetry => Icons.filter_vintage,
        RulerKind.mirror => Icons.flip,
        RulerKind.kaleidoscope => Icons.hexagon_outlined,
        RulerKind.vanishing => Icons.call_split,
      };

  /// Ruler picker: a wrapping grid so every kind is visible with its icon.
  Widget _rulerGrid() {
    final t = Px.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final k in _rulerOrder)
            Semantics(
              button: true,
              selected: c.ruler == k,
              label: tr(context, _rulerLabel(k)),
              child: GestureDetector(
                onTap: () {
                  c.ruler = k;
                  c.notify();
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  width: 64,
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  decoration: BoxDecoration(
                    color: c.ruler == k ? t.accent : t.panel,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: t.panelBorder),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(_rulerIcon(k),
                          size: 18,
                          color: c.ruler == k ? t.onAccent : t.muted),
                      const SizedBox(height: 4),
                      Text(
                        tr(context, _rulerLabel(k)),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Px.body(context, 10,
                            weight: FontWeight.w600,
                            color: c.ruler == k ? t.onAccent : t.muted),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// Controls that belong to the selected ruler kind.
  List<Widget> _rulerControls() {
    final out = <Widget>[];
    switch (c.ruler) {
      case RulerKind.none:
      case RulerKind.line:
        break;
      case RulerKind.symmetry:
      case RulerKind.kaleidoscope:
        out.add(_slider('Symmetry', c.symmetryAxes.toDouble(), 2, 12, (v) {
          c.symmetryAxes = v.round();
          c.notify();
        }));
      case RulerKind.mirror:
        out.add(_segmented(
          ['Vertical', 'Horizontal', 'Both'],
          [Icons.swap_horiz, Icons.swap_vert, Icons.apps],
          MirrorAxis.values.indexOf(c.rulerMirrorAxis),
          (i) {
            c.setRulerGeometry(mirrorAxis: MirrorAxis.values[i]);
          },
        ));
      case RulerKind.circle:
        final r = c.rulerRadii.width;
        out.add(_slider('Radius', r, 4, _maxRadius(), (v) {
          c.setRulerGeometry(radii: Size(v, v));
        }));
      case RulerKind.ellipse:
        final radii = c.rulerRadii;
        out.add(_slider('Radius X', radii.width, 4, _maxRadius(), (v) {
          c.setRulerGeometry(radii: Size(v, c.rulerRadii.height));
        }));
        out.add(_slider('Radius Y', radii.height, 4, _maxRadius(), (v) {
          c.setRulerGeometry(radii: Size(c.rulerRadii.width, v));
        }));
      case RulerKind.vanishing:
        out.add(_slider('Guides', c.vanishingGuides.toDouble(), 4, 48, (v) {
          c.setRulerGeometry(guides: v.round());
        }));
    }
    if (c.ruler != RulerKind.none && c.ruler != RulerKind.line) {
      out.add(_pills([
        ('Center on canvas', Icons.center_focus_strong,
            () => c.setRulerGeometry(resetCenter: true)),
      ]));
    }
    return out;
  }

  double _maxRadius() => math.max(
      8.0, math.max(c.doc.width, c.doc.height).toDouble());

  Widget _subheader(String label) => Padding(
        padding: const EdgeInsets.only(bottom: 8, top: 2),
        child: Text(tr(context, label),
            style: Px.body(context, 12, color: Px.of(context).muted)),
      );

  Widget _header(String label) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Text(tr(context, label),
            style: Px.display(context, 16, weight: FontWeight.w500)),
      );

  Widget _hint(String text) => Text(
        tr(context, text),
        style: Px.body(context, 12, color: Px.of(context).muted),
      );

  Widget _slider(String label, double value, double min, double max,
          ValueChanged<double> onChanged) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: PxSlider(
          label: tr(context, label),
          value: value,
          min: min,
          max: max,
          onChanged: onChanged,
        ),
      );

  Widget _switch(String label, bool value, ValueChanged<bool> onChanged) {
    final t = Px.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Tooltip(
        message: tr(context, label),
        child: Row(
          children: [
            Expanded(
              child: Text(tr(context, label), style: Px.body(context, 13)),
            ),
            Switch(
              value: value,
              onChanged: onChanged,
              activeThumbColor: t.pill,
              activeTrackColor: t.accent,
              inactiveThumbColor: t.muted,
              inactiveTrackColor: t.panel,
            ),
          ],
        ),
      ),
    );
  }

  Widget _segmented(List<String> labels, List<IconData> icons, int index,
          ValueChanged<int> onChanged) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: PxSegmented(
            labels: [for (final l in labels) tr(context, l)],
            icons: icons,
            index: index,
            onChanged: onChanged,
          ),
        ),
      );

  Widget _pill(String label, IconData icon, VoidCallback onTap) => Tooltip(
        message: tr(context, label),
        child: PxPill(
          label: tr(context, label),
          icon: icon,
          small: true,
          onTap: onTap,
        ),
      );

  Widget _pills(List<(String, IconData, VoidCallback)> items) => Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final (label, icon, onTap) in items) _pill(label, icon, onTap),
        ],
      );
}