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
          _switch('Contiguous', c.fillContiguous, (v) {
            c.fillContiguous = v;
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
          _segmented(
            ['None', 'Line', 'Symmetry'],
            [Icons.block, Icons.horizontal_rule, Icons.flip],
            RulerKind.values.indexOf(c.ruler),
            (i) {
              c.ruler = RulerKind.values[i];
              c.notify();
            },
          ),
          if (c.ruler == RulerKind.symmetry)
            _slider('Symmetry', c.symmetryAxes.toDouble(), 2, 12, (v) {
              c.symmetryAxes = v.round();
              c.notify();
            }),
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
          _hint('Tap the canvas to pick a color.'),
        ];
      case ToolType.hand:
        return [
          _header('Hand'),
          _hint('Drag to pan the canvas.'),
        ];
    }
  }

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