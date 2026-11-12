import 'package:flutter/material.dart';

import '../../core/colorx.dart';
import '../../engine/filters.dart';
import '../../state/editor_controller.dart';
import '../glass.dart';
import '../l10n.dart';
import '../theme.dart';

class FiltersPanel extends StatefulWidget {
  const FiltersPanel({super.key, required this.c});

  final EditorController c;

  @override
  State<FiltersPanel> createState() => _FiltersPanelState();
}

class _Param {
  const _Param(this.key, this.label, this.min, this.max, this.def,
      {this.integer = false});

  final String key;
  final String label;
  final double min;
  final double max;
  final double def;
  final bool integer;
}

/// Filter groups, in the order they are shown. Every entry in [kFilterNames]
/// appears in exactly one group (9 + 9 + 6 + 10 + 5 = 39).
const List<(String, List<String>)> _groups = [
  (
    'Adjust',
    [
      'brightness',
      'contrast',
      'levels',
      'auto_levels',
      'sharpen',
      'unsharp_mask',
      'remove_white',
      'threshold',
      'posterize',
    ]
  ),
  (
    'Color',
    [
      'saturation',
      'hue',
      'temperature',
      'color_balance',
      'gradient_map',
      'channel_shift',
      'invert',
      'grayscale',
      'sepia',
    ]
  ),
  (
    'Blur',
    [
      'blur',
      'gaussian_blur',
      'motion_blur',
      'radial_blur',
      'soft_glow',
      'bloom',
    ]
  ),
  (
    'Stylize',
    [
      'noise',
      'mosaic',
      'vignette',
      'chromatic',
      'pixel_grid',
      'halftone',
      'emboss',
      'edge_detect',
      'solarize',
      'dither',
    ]
  ),
  (
    'Artistic',
    [
      'oil_paint',
      'watercolor',
      'lineart',
      'cartoon',
      'crosshatch',
    ]
  ),
];

const Map<String, String> _labels = {
  'brightness': 'Brightness',
  'contrast': 'Contrast',
  'saturation': 'Saturation',
  'hue': 'Hue shift',
  'temperature': 'Temperature',
  'color_balance': 'Color balance',
  'levels': 'Levels',
  'invert': 'Invert',
  'grayscale': 'Grayscale',
  'sepia': 'Sepia',
  'gradient_map': 'Gradient map',
  'blur': 'Blur',
  'sharpen': 'Sharpen',
  'noise': 'Noise',
  'mosaic': 'Mosaic',
  'vignette': 'Vignette',
  'chromatic': 'Chromatic aberration',
  'bloom': 'Bloom',
  'posterize': 'Posterize',
  'threshold': 'Threshold',
  'gaussian_blur': 'Gaussian blur', 'motion_blur': 'Motion blur',
  'radial_blur': 'Radial blur', 'unsharp_mask': 'Unsharp mask',
  'emboss': 'Emboss', 'edge_detect': 'Edge detect', 'soft_glow': 'Soft glow',
  'halftone': 'Halftone', 'pixel_grid': 'Pixel grid', 'oil_paint': 'Oil paint',
  'watercolor': 'Watercolor', 'lineart': 'Line art',
  'remove_white': 'Remove white', 'channel_shift': 'Channel shift',
  'solarize': 'Solarize', 'auto_levels': 'Auto levels', 'cartoon': 'Cartoon',
  'crosshatch': 'Crosshatch', 'dither': 'Dither',
};

const Set<String> _instant = {'invert', 'grayscale', 'sepia'};

const Map<String, List<_Param>> _schema = {
  'brightness': [_Param('value', 'Value', -1, 1, 0)],
  'contrast': [_Param('value', 'Value', -1, 1, 0)],
  'saturation': [_Param('value', 'Value', -1, 1, 0)],
  'hue': [_Param('value', 'Value', -180, 180, 0, integer: true)],
  'temperature': [_Param('value', 'Value', -1, 1, 0)],
  'color_balance': [
    _Param('r', 'Red', -0.5, 0.5, 0),
    _Param('g', 'Green', -0.5, 0.5, 0),
    _Param('b', 'Blue', -0.5, 0.5, 0),
  ],
  'levels': [
    _Param('black', 'Black', 0, 128, 0, integer: true),
    _Param('white', 'White', 128, 255, 255, integer: true),
    _Param('gamma', 'Gamma', 0.2, 3, 1),
  ],
  'gradient_map': [],
  'blur': [_Param('radius', 'Radius', 1, 32, 4, integer: true)],
  'sharpen': [_Param('amount', 'Amount', 0, 1, 0.5)],
  'noise': [_Param('amount', 'Amount', 0, 1, 0.2)],
  'mosaic': [_Param('size', 'Size', 2, 32, 8, integer: true)],
  'vignette': [_Param('amount', 'Amount', 0, 1, 0.6)],
  'chromatic': [_Param('shift', 'Shift', 1, 12, 3, integer: true)],
  'bloom': [_Param('amount', 'Amount', 0, 1, 0.5)],
  'posterize': [_Param('levels', 'Levels', 2, 12, 4, integer: true)],
  'threshold': [_Param('value', 'Value', 0, 255, 128, integer: true)],
  'gaussian_blur': [_Param('radius', 'Radius', 0.5, 32, 3)],
  'motion_blur': [
    _Param('length', 'Length', 1, 64, 12, integer: true),
    _Param('angle', 'Angle', -180, 180, 0, integer: true),
  ],
  'radial_blur': [_Param('amount', 'Amount', 0, 1, 0.3)],
  'unsharp_mask': [
    _Param('radius', 'Radius', 0.5, 16, 2),
    _Param('amount', 'Amount', 0, 4, 1),
  ],
  'emboss': [_Param('strength', 'Strength', 0.1, 4, 1)],
  'edge_detect': [_Param('strength', 'Strength', 0.1, 6, 1)],
  'soft_glow': [
    _Param('radius', 'Radius', 1, 32, 8),
    _Param('amount', 'Amount', 0, 1, 0.5),
  ],
  'halftone': [_Param('cell', 'Cell size', 3, 16, 6, integer: true)],
  'pixel_grid': [
    _Param('size', 'Size', 2, 48, 8, integer: true),
    _Param('line', 'Line', 0, 1, 0.35),
  ],
  'oil_paint': [_Param('radius', 'Radius', 1, 5, 3, integer: true)],
  'watercolor': [_Param('radius', 'Radius', 0.5, 6, 2)],
  'lineart': [_Param('threshold', 'Threshold', 0, 200, 32, integer: true)],
  'remove_white': [_Param('tolerance', 'Tolerance', 0, 0.9, 0)],
  'channel_shift': [
    _Param('dx', 'Shift X', -32, 32, 4, integer: true),
    _Param('dy', 'Shift Y', -32, 32, 0, integer: true),
  ],
  'solarize': [_Param('threshold', 'Threshold', 0, 255, 128, integer: true)],
  'cartoon': [
    _Param('levels', 'Levels', 2, 12, 6, integer: true),
    _Param('edge', 'Edge', 0, 1, 0.8),
  ],
  'crosshatch': [_Param('spacing', 'Spacing', 3, 16, 6, integer: true)],
  'dither': [_Param('levels', 'Levels', 2, 8, 2, integer: true)],
};

class _FiltersPanelState extends State<FiltersPanel> {
  String? _selected;
  final Map<String, Map<String, double>> _params = {};

  Map<String, double> _paramsFor(String name) =>
      _params.putIfAbsent(name, () {
        final m = <String, double>{};
        for (final p in _schema[name] ?? const <_Param>[]) {
          m[p.key] = p.def;
        }
        if (name == 'gradient_map') {
          m['color1'] = 0xFF2B1B3D.toDouble();
          m['color2'] = 0xFFF6C9D4.toDouble();
        }
        return m;
      });

  void _tap(String name) {
    if (_instant.contains(name)) {
      widget.c.applyFilter(name, const {});
      return;
    }
    setState(() => _selected = _selected == name ? null : name);
  }

  void _cancel() {
    final name = _selected;
    if (name != null) _params.remove(name); // back to the defaults
    setState(() => _selected = null);
  }

  void _apply() {
    final name = _selected;
    if (name == null) return;
    widget.c.applyFilter(name, Map.of(_paramsFor(name)));
    setState(() => _selected = null);
  }

  @override
  Widget build(BuildContext context) {
    final t = Px.of(context);
    final desktop = MediaQuery.sizeOf(context).width >= 900;
    final panel = GlassPanel(
      radius: Px.radiusCard,
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(tr(context, 'Filters'),
                style: Px.display(context, 16, weight: FontWeight.w500)),
            const SizedBox(height: 12),
            AnimatedSize(
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: _selected == null
                  ? const SizedBox.shrink()
                  : _settings(context, t, _selected!),
            ),
            for (final (group, names) in _groups) ...[
              const SizedBox(height: 14),
              Text(tr(context, group),
                  style: Px.body(context, 11,
                      weight: FontWeight.w600, color: t.muted)),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final name in names)
                    Tooltip(
                      message: tr(context, _labels[name]!),
                      child: PxPill(
                        label: tr(context, _labels[name]!),
                        small: true,
                        selected: _selected == name,
                        onTap: () => _tap(name),
                      ),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
    return desktop ? SizedBox(width: 300, child: panel) : panel;
  }

  /// Settings card shown above the list so it stays in view for long lists.
  Widget _settings(BuildContext context, PxTokens t, String name) {
    final params = _paramsFor(name);
    final specs = _schema[name] ?? const <_Param>[];
    return Container(
      key: ValueKey(name),
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      margin: const EdgeInsets.only(bottom: 2),
      decoration: BoxDecoration(
        color: t.accent.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: t.accent.withValues(alpha: 0.6)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(tr(context, _labels[name]!),
              style: Px.display(context, 14, weight: FontWeight.w600)),
          const SizedBox(height: 10),
          if (name == 'gradient_map')
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                children: [
                  _colorPill(context, 'color1', params),
                  const SizedBox(width: 8),
                  _colorPill(context, 'color2', params),
                ],
              ),
            ),
          for (final p in specs)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: PxSlider(
                label: tr(context, p.label),
                value: params[p.key]!,
                min: p.min,
                max: p.max,
                format: p.integer
                    ? (v) => v.round().toString()
                    : (v) => v.toStringAsFixed(2),
                onChanged: (v) => setState(
                    () => params[p.key] = p.integer ? v.roundToDouble() : v),
              ),
            ),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              PxPill(
                label: tr(context, 'Cancel'),
                filled: false,
                small: true,
                onTap: _cancel,
              ),
              const SizedBox(width: 8),
              PxPill(
                label: tr(context, 'Apply'),
                icon: Icons.check,
                small: true,
                onTap: _apply,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _colorPill(
      BuildContext context, String key, Map<String, double> params) {
    final t = Px.of(context);
    final color = Color(params[key]!.round());
    final hex = ColorX.toHex(color);
    return Tooltip(
      message: hex,
      child: Material(
        color: t.panel,
        borderRadius: BorderRadius.circular(999),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _pickHue(context, key, params),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: t.panelBorder),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 16,
                  height: 16,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: color,
                    border: Border.all(color: t.panelBorder),
                  ),
                ),
                const SizedBox(width: 8),
                Text(hex,
                    style: Px.body(context, 12, weight: FontWeight.w600)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _pickHue(
      BuildContext context, String key, Map<String, double> params) async {
    final initial = Color(params[key]!.round());
    final hsv = ColorX.rgbToHsv((initial.r * 255).round(),
        (initial.g * 255).round(), (initial.b * 255).round());
    var hue = hsv[0];
    final result = await showPxDialog<Color>(
      context,
      StatefulBuilder(
        builder: (context, setDialogState) {
          final t = Px.of(context);
          final preview = ColorX.fromHsv(hue, hsv[1], hsv[2]);
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(tr(context, 'Hue'),
                  style: Px.display(context, 16, weight: FontWeight.w500)),
              const SizedBox(height: 12),
              Container(
                height: 44,
                width: double.infinity,
                decoration: BoxDecoration(
                  color: preview,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: t.panelBorder),
                ),
              ),
              const SizedBox(height: 12),
              PxSlider(
                label: tr(context, 'Hue'),
                value: hue,
                min: 0,
                max: 360,
                format: (v) => '${v.round()}°',
                onChanged: (v) => setDialogState(() => hue = v),
              ),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  PxPill(
                    label: tr(context, 'Cancel'),
                    small: true,
                    filled: false,
                    onTap: () => Navigator.of(context).pop(),
                  ),
                  const SizedBox(width: 8),
                  PxPill(
                    label: tr(context, 'Apply'),
                    small: true,
                    onTap: () => Navigator.of(context)
                        .pop(ColorX.fromHsv(hue, hsv[1], hsv[2])),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
    if (result != null && mounted) {
      setState(() => params[key] = result.toARGB32().toDouble());
    }
  }
}
