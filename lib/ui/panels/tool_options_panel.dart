import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../engine/liquify.dart';
import '../../state/editor_controller.dart';
import '../glass.dart';
import '../l10n.dart';
import '../theme.dart';

class ToolOptionsPanel extends StatefulWidget {
  const ToolOptionsPanel({super.key, required this.c, this.onClose});

  final EditorController c;
  final VoidCallback? onClose;

  @override
  State<ToolOptionsPanel> createState() => _ToolOptionsPanelState();
}

class _ToolOptionsPanelState extends State<ToolOptionsPanel> {
  double _feather = 8;
  double _expand = 4;
  double _nudgeStep = 1;

  EditorController get c => widget.c;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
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
    );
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
          _slider(
            'Expansion',
            c.fillExpansion.toDouble(),
            -10,
            10,
            (v) {
              c.fillExpansion = v.round().clamp(-10, 10);
              c.notify();
            },
            step: 1,
            format: (v) {
              final r = v.round();
              return r > 0 ? '+$r px' : '$r px';
            },
          ),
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
          _switch('Fill outside', c.fillOutside, (v) {
            c.fillOutside = v;
            c.notify();
          }),
          _switch('Erase fill', c.fillErase, (v) {
            c.fillErase = v;
            c.notify();
          }),
        ];
      case ToolType.select:
        final hasSelection = c.selection != null;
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
          if (c.selectShape == SelectShape.wand) ...[
            _slider('Tolerance', c.wandTolerance.toDouble(), 0, 128, (v) {
              c.wandTolerance = v.round();
              c.notify();
            }),
            _switch('Global', c.wandContiguous == false, (v) {
              c.wandContiguous = !v;
              c.notify();
            }),
          ],
          _pills([
            ('Select all', Icons.select_all, c.selectAll),
            ('Deselect', Icons.deselect, hasSelection ? c.clearSelection : null),
            ('Invert', Icons.invert_colors, hasSelection ? c.invertSelection : null),
            (
              'Delete pixels',
              Icons.delete_outline,
              hasSelection ? c.deleteSelected : null,
            ),
          ]),
          const SizedBox(height: 14),
          _subheader('Copy & Paste'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _optChip(
                context,
                'Copy',
                Icons.content_copy,
                hasSelection
                    ? () {
                        if (c.copySelection()) c.toast(tr(context, 'Copied'));
                      }
                    : null,
                filled: false,
              ),
              _optChip(
                context,
                'Cut',
                Icons.content_cut,
                hasSelection ? c.cutSelection : null,
                filled: false,
              ),
              _optChip(
                context,
                'Paste',
                Icons.content_paste,
                () {
                  if (c.pasteClipboard(enterTransform: true)) {
                    c.toast(tr(context, 'Pasted'));
                  }
                },
                enabled: c.hasClipboard,
                filled: false,
              ),
              _optChip(
                context,
                'Duplicate',
                Icons.copy_all,
                hasSelection
                    ? () => c.duplicateSelection(enterTransform: true)
                    : null,
                filled: false,
              ),
              _optChip(
                context,
                'Transform',
                Icons.transform,
                hasSelection ? () => c.setTool(ToolType.transform) : null,
                filled: false,
              ),
            ],
          ),
          const SizedBox(height: 14),
          _slider('Feather', _feather, 0, 32,
              (v) => setState(() => _feather = v)),
          Align(
            alignment: Alignment.centerLeft,
            child: _pill(
              'Apply',
              Icons.check,
              hasSelection ? () => c.featherSelection(_feather.round()) : null,
            ),
          ),
          const SizedBox(height: 14),
          _subheader('Expand / contract'),
          _slider('Expand / contract', _expand, -20, 20,
              (v) => setState(() => _expand = v), step: 1),
          Align(
            alignment: Alignment.centerLeft,
            child: _pill(
              'Apply',
              Icons.open_in_full,
              hasSelection ? () => c.expandSelection(_expand.round()) : null,
            ),
          ),
        ];
      case ToolType.shape:
        return [
          _header('Shapes'),
          _segmented(
            [
              'Line',
              'Rectangle',
              'Ellipse',
              'Star',
              'Polygon',
              'Rounded rect',
              'Arrow',
              'Speech bubble',
            ],
            [
              Icons.horizontal_rule,
              Icons.crop_square,
              Icons.circle_outlined,
              Icons.star_outline,
              Icons.hexagon_outlined,
              Icons.rounded_corner,
              Icons.arrow_forward,
              Icons.chat_bubble_outline,
            ],
            ShapeKind.values.indexOf(c.shapeKind),
            (i) {
              c.shapeKind = ShapeKind.values[i];
              c.notify();
            },
          ),
          if (c.shapeKind == ShapeKind.polygon)
            _slider('Sides', c.polygonSides.toDouble(), 3, 12, (v) {
              c.polygonSides = v.round();
              c.notify();
            }, step: 1),
          if (c.shapeKind == ShapeKind.roundedRect)
            _slider('Corner', c.shapeCorner, 0, 80, (v) {
              c.shapeCorner = v;
              c.notify();
            }),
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
      case ToolType.smudge:
      case ToolType.eraser:
        return [
          _header(c.tool == ToolType.eraser
              ? 'Eraser'
              : (c.tool == ToolType.smudge ? 'Smudge' : 'Brush')),
          _slider('Stabilizer', c.stabilizer.toDouble(), 0, 10, (v) {
            c.stabilizer = v.round();
            c.notify();
          }),
          _segmented(
            ['Real-time', 'Post-correction', 'Lazy Rope'],
            [Icons.bolt, Icons.tune, Icons.gesture_rounded],
            StabilizerMode.values.indexOf(c.stabilizerMode),
            (i) {
              c.stabilizerMode = StabilizerMode.values[i];
              c.notify();
            },
          ),
          _slider(
            'Pressure sensitivity',
            c.pressureGamma.clamp(0.3, 2.5),
            0.3,
            2.5,
            (v) {
              c.pressureGamma = v;
              c.notify();
            },
            step: 0.05,
            format: (v) => v.toStringAsFixed(2),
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
          _subheader('Assist'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _optChip(
                context,
                'QuickShape',
                Icons.auto_awesome,
                () {
                  c.quickShapeEnabled = !c.quickShapeEnabled;
                  c.notify();
                },
                filled: false,
                selected: c.quickShapeEnabled,
              ),
              _optChip(
                context,
                'Snap',
                Icons.grid_goldenratio,
                () {
                  c.snapEnabled = !c.snapEnabled;
                  c.notify();
                },
                filled: false,
                selected: c.snapEnabled,
              ),
            ],
          ),
          const SizedBox(height: 12),
          _subheader('Paper'),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final (tmpl, label, icon) in const [
                (PaperTemplate.none, 'None', Icons.block),
                (PaperTemplate.ruled, 'Ruled', Icons.view_headline),
                (PaperTemplate.grid, 'Grid', Icons.grid_on),
                (PaperTemplate.dotted, 'Dotted', Icons.grain),
                (PaperTemplate.cornell, 'Cornell', Icons.view_sidebar_outlined),
                (PaperTemplate.isometric, 'Iso', Icons.hexagon_outlined),
              ])
                _optChip(
                  context,
                  label,
                  icon,
                  () => c.setPaperTemplate(tmpl),
                  filled: false,
                  selected: c.paperTemplate == tmpl,
                ),
            ],
          ),
          const SizedBox(height: 8),
          _switch(
            'Warm paper',
            c.paperWarmTint,
            (v) => c.setPaperTemplate(c.paperTemplate, warmTint: v),
          ),
          const SizedBox(height: 6),
          _subheader('Ruler'),
          RulerPicker(c: c),
        ];
      case ToolType.transform:
        return [
          _header('Transform'),
          _hint('Drag the handles on the canvas to move, scale and rotate.'),
          const SizedBox(height: 12),
          _segmented(
            ['Uniform', 'Freeform'],
            [Icons.aspect_ratio, Icons.open_in_full],
            c.transformUniform ? 0 : 1,
            (i) {
              c.transformUniform = i == 0;
              c.notify();
            },
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _optChip(
                context,
                'Flip H',
                Icons.flip,
                c.transformFlipH,
                filled: false,
              ),
              _optChip(
                context,
                'Flip V',
                Icons.unfold_more,
                c.transformFlipV,
                filled: false,
              ),
              _optChip(
                context,
                'Rotate 90°',
                Icons.rotate_right,
                () => c.transformRotate90(),
                filled: false,
              ),
              _optChip(
                context,
                'Center',
                Icons.center_focus_strong,
                c.transformCenter,
                filled: false,
              ),
              _optChip(
                context,
                'Fit canvas',
                Icons.fit_screen,
                c.transformFitToCanvas,
                filled: false,
              ),
              _optChip(
                context,
                'Snap',
                Icons.grid_goldenratio,
                () {
                  c.snapEnabled = !c.snapEnabled;
                  c.notify();
                },
                filled: false,
                selected: c.snapEnabled,
              ),
              _optChip(
                context,
                'Reset',
                Icons.refresh,
                c.resetTransform,
                filled: false,
              ),
            ],
          ),
          const SizedBox(height: 12),
          _subheader('Nudge'),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _optChip(
                context,
                '±1px',
                Icons.looks_one_outlined,
                () => setState(() => _nudgeStep = 1),
                filled: false,
                selected: _nudgeStep == 1,
              ),
              _optChip(
                context,
                '±10px',
                Icons.fast_forward,
                () => setState(() => _nudgeStep = 10),
                filled: false,
                selected: _nudgeStep == 10,
              ),
              _nudgeBtn(
                Icons.arrow_back,
                '${tr(context, 'Left')} (${_nudgeStep.round()} px)',
                () => c.transformNudge(-_nudgeStep, 0),
              ),
              _nudgeBtn(
                Icons.arrow_upward,
                '${tr(context, 'Top')} (${_nudgeStep.round()} px)',
                () => c.transformNudge(0, -_nudgeStep),
              ),
              _nudgeBtn(
                Icons.arrow_downward,
                '${tr(context, 'Bottom')} (${_nudgeStep.round()} px)',
                () => c.transformNudge(0, _nudgeStep),
              ),
              _nudgeBtn(
                Icons.arrow_forward,
                '${tr(context, 'Right')} (${_nudgeStep.round()} px)',
                () => c.transformNudge(_nudgeStep, 0),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _optChip(
                context,
                'Apply',
                Icons.check,
                c.commitTransform,
              ),
              _optChip(
                context,
                'Cancel',
                Icons.close,
                c.cancelTransform,
                filled: false,
              ),
            ],
          ),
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
      case ToolType.lassoFill:
      case ToolType.lassoEraser:
        return [
          _header(c.tool == ToolType.lassoFill ? 'Lasso fill' : 'Lasso eraser'),
          _hint(c.tool == ToolType.lassoFill
              ? 'Draw a loop; the enclosed area is filled with the current color.'
              : 'Draw a loop; the enclosed area is erased.'),
        ];
      case ToolType.liquify:
        return [
          _header('Liquify pen'),
          _segmented(
            ['Push', 'Twirl', 'Pinch', 'Bloat'],
            [Icons.west, Icons.rotate_right, Icons.compress, Icons.zoom_out_map],
            LiquifyMode.values.indexOf(c.liquifyMode),
            (i) {
              c.liquifyMode = LiquifyMode.values[i];
              c.notify();
            },
          ),
          _slider('Size', c.brushSize, 8, 300, (v) {
            c.brushSize = v;
            c.notify();
          }),
          _slider('Strength', c.liquifyStrength, 0.1, 1, (v) {
            c.liquifyStrength = v;
            c.notify();
          }),
          _hint('Drag on the canvas to warp the active layer.'),
        ];
    }
  }

  Widget _subheader(String label) => Padding(
        padding: const EdgeInsets.only(bottom: 8, top: 2),
        child: Text(tr(context, label),
            style: Px.body(context, 12, color: Px.of(context).muted)),
      );

  Widget _header(String label) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Row(
          children: [
            Expanded(
              child: Text(
                tr(context, label),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Px.display(context, 16, weight: FontWeight.w500),
              ),
            ),
            if (widget.onClose != null)
              Tooltip(
                message: tr(context, 'Close'),
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: IconButton(
                    icon: Icon(Icons.close, size: 18, color: Px.of(context).muted),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                    onPressed: widget.onClose,
                  ),
                ),
              ),
          ],
        ),
      );

  Widget _hint(String text) => Text(
        tr(context, text),
        style: Px.body(context, 12, color: Px.of(context).muted),
      );

  Widget _slider(
    String label,
    double value,
    double min,
    double max,
    ValueChanged<double> onChanged, {
    double? step,
    String Function(double)? format,
  }) =>
      _optSlider(context, label, value, min, max, onChanged,
          step: step, format: format);

  Widget _switch(String label, bool value, ValueChanged<bool> onChanged) {
    final t = Px.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Tooltip(
        message: tr(context, label),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          clipBehavior: Clip.antiAlias,
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            child: InkWell(
              onTap: () => onChanged(!value),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 44),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          tr(context, label),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Px.body(context, 13),
                        ),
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
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _nudgeBtn(IconData icon, String tooltip, VoidCallback onTap) {
    final t = Px.of(context);
    return Tooltip(
      message: tooltip,
      child: Material(
        color: t.well,
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: InkWell(
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
              child: Icon(icon, size: 18, color: t.text),
            ),
          ),
        ),
      ),
    );
  }

  Widget _segmented(List<String> labels, List<IconData> icons, int index,
          ValueChanged<int> onChanged) =>
      _optSegmented(context, labels, icons, index, onChanged);

  Widget _pill(String label, IconData icon, VoidCallback? onTap) =>
      _optPill(context, label, icon, onTap);

  Widget _pills(List<(String, IconData, VoidCallback?)> items) =>
      _optPills(context, items);
}

/// Ruler kind grid plus the controls for the active kind. Used both inline in
/// the brush/eraser options and in the ruler popover under the top chips.
class RulerPicker extends StatelessWidget {
  const RulerPicker({super.key, required this.c});

  final EditorController c;

  static const _order = [
    RulerKind.none,
    RulerKind.line,
    RulerKind.circle,
    RulerKind.ellipse,
    RulerKind.symmetry,
    RulerKind.mirror,
    RulerKind.kaleidoscope,
    RulerKind.vanishing,
  ];

  static String _label(RulerKind k) => switch (k) {
        RulerKind.none => 'None',
        RulerKind.line => 'Line',
        RulerKind.circle => 'Circle',
        RulerKind.ellipse => 'Ellipse',
        RulerKind.symmetry => 'Radial',
        RulerKind.mirror => 'Mirror',
        RulerKind.kaleidoscope => 'Kaleido',
        RulerKind.vanishing => 'Perspective',
      };

  static IconData _icon(RulerKind k) => switch (k) {
        RulerKind.none => Icons.block,
        RulerKind.line => Icons.horizontal_rule,
        RulerKind.circle => Icons.radio_button_unchecked,
        RulerKind.ellipse => Icons.circle_outlined,
        RulerKind.symmetry => Icons.filter_vintage,
        RulerKind.mirror => Icons.flip,
        RulerKind.kaleidoscope => Icons.hexagon_outlined,
        RulerKind.vanishing => Icons.call_split,
      };

  double _maxRadius() =>
      math.max(8.0, math.max(c.doc.width, c.doc.height).toDouble());

  @override
  Widget build(BuildContext context) {
    final t = Px.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final k in _order)
                Semantics(
                  button: true,
                  selected: c.ruler == k,
                  label: tr(context, _label(k)),
                  child: Tooltip(
                    message: tr(context, _label(k)),
                    child: MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: GestureDetector(
                        onTap: () {
                          c.ruler = k;
                          c.notify();
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 150),
                          width: 64,
                          constraints: const BoxConstraints(minHeight: 44),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 4, vertical: 8),
                          decoration: BoxDecoration(
                            color: c.ruler == k ? t.accent : t.panel,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: t.panelBorder),
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(_icon(k),
                                  size: 18,
                                  color: c.ruler == k ? t.onAccent : t.muted),
                              const SizedBox(height: 4),
                              Text(
                                tr(context, _label(k)),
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
                  ),
                ),
            ],
          ),
        ),
        ..._controls(context),
      ],
    );
  }

  List<Widget> _controls(BuildContext context) {
    final out = <Widget>[];
    switch (c.ruler) {
      case RulerKind.none:
      case RulerKind.line:
        break;
      case RulerKind.symmetry:
      case RulerKind.kaleidoscope:
        out.add(_optSlider(context, 'Symmetry', c.symmetryAxes.toDouble(), 2, 12,
            (v) {
          c.symmetryAxes = v.round();
          c.notify();
        }));
      case RulerKind.mirror:
        out.add(_optSegmented(
          context,
          ['Vertical', 'Horizontal', 'Both'],
          [Icons.swap_horiz, Icons.swap_vert, Icons.apps],
          MirrorAxis.values.indexOf(c.rulerMirrorAxis),
          (i) {
            c.setRulerGeometry(mirrorAxis: MirrorAxis.values[i]);
          },
        ));
      case RulerKind.circle:
        final r = c.rulerRadii.width;
        out.add(_optSlider(context, 'Radius', r, 4, _maxRadius(), (v) {
          c.setRulerGeometry(radii: Size(v, v));
        }));
      case RulerKind.ellipse:
        final radii = c.rulerRadii;
        out.add(_optSlider(context, 'Radius X', radii.width, 4, _maxRadius(),
            (v) {
          c.setRulerGeometry(radii: Size(v, c.rulerRadii.height));
        }));
        out.add(_optSlider(context, 'Radius Y', radii.height, 4, _maxRadius(),
            (v) {
          c.setRulerGeometry(radii: Size(c.rulerRadii.width, v));
        }));
      case RulerKind.vanishing:
        out.add(_optSlider(context, 'Guides', c.vanishingGuides.toDouble(), 4, 48,
            (v) {
          c.setRulerGeometry(guides: v.round());
        }));
    }
    if (c.ruler != RulerKind.none && c.ruler != RulerKind.line) {
      out.add(_optPills(context, [
        ('Center on canvas', Icons.center_focus_strong,
            () => c.setRulerGeometry(resetCenter: true)),
      ]));
    }
    return out;
  }
}

// ---------- shared option widgets ----------

Widget _optSlider(
  BuildContext context,
  String label,
  double value,
  double min,
  double max,
  ValueChanged<double> onChanged, {
  double? step,
  String Function(double)? format,
}) =>
    Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: PxSlider(
        label: tr(context, label),
        value: value,
        min: min,
        max: max,
        step: step,
        format: format,
        onChanged: onChanged,
      ),
    );

Widget _optSegmented(BuildContext context, List<String> labels,
        List<IconData> icons, int index, ValueChanged<int> onChanged) =>
    Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: PxSegmented(
            labels: [for (final l in labels) tr(context, l)],
            icons: icons,
            index: index,
            onChanged: onChanged,
          ),
        ),
      ),
    );

Widget _optChip(
  BuildContext context,
  String label,
  IconData icon,
  VoidCallback? onTap, {
  bool enabled = true,
  bool filled = true,
  bool selected = false,
}) {
  final active = enabled && onTap != null;
  return Tooltip(
    message: tr(context, label),
    child: MouseRegion(
      cursor: active ? SystemMouseCursors.click : SystemMouseCursors.basic,
      child: Opacity(
        opacity: active ? 1.0 : 0.4,
        child: PxPill(
          label: tr(context, label),
          icon: icon,
          small: true,
          filled: filled,
          selected: selected,
          onTap: active ? onTap : null,
        ),
      ),
    ),
  );
}

Widget _optPill(
        BuildContext context, String label, IconData icon, VoidCallback? onTap) =>
    _optChip(context, label, icon, onTap);

Widget _optPills(BuildContext context,
        List<(String, IconData, VoidCallback?)> items) =>
    Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final (label, icon, onTap) in items)
          _optPill(context, label, icon, onTap),
      ],
    );