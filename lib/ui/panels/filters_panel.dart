import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../core/colorx.dart';
import '../../core/raster.dart';
import '../../engine/filters.dart';
import '../../state/editor_controller.dart';
import '../glass.dart';
import '../l10n.dart';
import '../theme.dart';
import 'ibis_window.dart';

/// Height of the FX dock: header + category tabs + previews/params.
const double kFxDockHeight = 272;
const int _thumbSize = 76;

Raster _makeFilterSample(int size) {
  final r = Raster(size, size);
  final half = size / 2.0;
  for (var y = 0; y < size; y++) {
    final ty = y / size;
    for (var x = 0; x < size; x++) {
      final tx = x / size;
      final bgR = (50 + 170 * tx).round().clamp(0, 255);
      final bgG = (80 + 120 * ty).round().clamp(0, 255);
      final bgB = (220 - 130 * tx).round().clamp(0, 255);

      final dx = x - half;
      final dy = y - half;
      final dist = (dx * dx + dy * dy);
      final discR2 = (size * 0.32) * (size * 0.32);
      final isDisc = dist < discR2;
      final isSlash = (x - y).abs() < (size * 0.08) && dist < (size * 0.45) * (size * 0.45);

      final pr = isSlash ? 255 : (isDisc ? 250 : bgR);
      final pg = isSlash ? 255 : (isDisc ? 200 : bgG);
      final pb = isSlash ? 255 : (isDisc ? 60 : bgB);

      r.setPixel(x, y, pr, pg, pb, 255);
    }
  }
  return r;
}

/// Runs every preview job in one isolate hop so opening FX never janks.
List<Uint8List> _runBatch(List<FilterJob> jobs) =>
    [for (final j in jobs) runFilter(j)];

class FxDock extends StatefulWidget {
  const FxDock({super.key, required this.c, required this.onClose});

  final EditorController c;
  final VoidCallback onClose;

  @override
  State<FxDock> createState() => _FxDockState();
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
/// appears in exactly one group (10 + 9 + 6 + 10 + 5 = 40).
const List<(String, List<String>)> _groups = [
  (
    'Adjust',
    [
      'brightness',
      'contrast',
      'tone_curve',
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
  'tone_curve': 'Tone curve',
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

const Set<String> _instant = {'invert', 'grayscale', 'sepia', 'auto_levels'};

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
    _Param('black', 'Black', 0, 127, 0, integer: true),
    _Param('white', 'White', 129, 255, 255, integer: true),
    _Param('gamma', 'Gamma', 0.2, 3, 1),
  ],
  'tone_curve': [
    _Param('shadows', 'Shadows', -1, 1, 0),
    _Param('midtones', 'Midtones', -1, 1, 0),
    _Param('highlights', 'Highlights', -1, 1, 0),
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

class _FxDockState extends State<FxDock> {
  String? _selected;
  bool _applying = false;
  int _cat = 0;
  final Map<String, Map<String, double>> _params = {};
  final Map<int, List<ui.Image>> _catCache = {};

  List<ui.Image> _previews = [];
  bool _loading = true;
  int _genId = 0;

  @override
  void initState() {
    super.initState();
    _genPreviews();
  }

  @override
  void dispose() {
    final disposed = <ui.Image>{};
    for (final list in _catCache.values) {
      for (final img in list) {
        if (disposed.add(img)) img.dispose();
      }
    }
    _catCache.clear();
    for (final img in _previews) {
      if (disposed.add(img)) img.dispose();
    }
    super.dispose();
  }

  /// Default parameters, with a stronger value for the zero-default color
  /// adjustments so their preview thumbnails actually show an effect.
  Map<String, double> _defaultParams(String name) {
    final m = <String, double>{};
    for (final p in _schema[name] ?? const <_Param>[]) {
      m[p.key] = p.def;
    }
    if (name == 'gradient_map') {
      m['color1'] = 0xFF2B1B3D.toDouble();
      m['color2'] = 0xFFF6C9D4.toDouble();
    }
    switch (name) {
      case 'brightness':
        m['value'] = 0.25;
      case 'contrast':
        m['value'] = 0.35;
      case 'saturation':
        m['value'] = 0.5;
      case 'hue':
        m['value'] = 90;
      case 'temperature':
        m['value'] = 0.5;
    }
    return m;
  }

  Future<void> _genPreviews() async {
    final cat = _cat;
    final cached = _catCache[cat];
    if (cached != null) {
      setState(() {
        _previews = cached;
        _loading = false;
      });
      return;
    }
    final id = ++_genId;
    setState(() {
      _previews = [];
      _loading = true;
    });
    Raster small = compositeScaled(
      [
        for (final l in widget.c.doc.layers)
          (
            raster: l.raster,
            opacity: l.opacity,
            mode: l.blend,
            visible: l.visible,
            clipped: l.clipped,
          ),
      ],
      _thumbSize,
      _thumbSize,
      white: true,
    );
    int nonWhite = 0;
    for (var i = 0; i < small.bytes.length; i += 4) {
      final r = small.bytes[i];
      final g = small.bytes[i + 1];
      final b = small.bytes[i + 2];
      if ((r - 255).abs() > 20 || (g - 255).abs() > 20 || (b - 255).abs() > 20) {
        nonWhite++;
      }
    }
    if (nonWhite < (_thumbSize * _thumbSize * 0.05)) {
      small = _makeFilterSample(_thumbSize);
    }
    final names = _groups[cat].$2;
    final jobs = [
      for (final n in names)
        FilterJob(Uint8List.fromList(small.bytes), small.width, small.height, n,
            _defaultParams(n)),
    ];
    try {
      final results = await compute(_runBatch, jobs);
      if (!mounted) return;
      final imgs = <ui.Image>[];
      for (final r in results) {
        imgs.add(await Raster.fromBytes(small.width, small.height, r).toUiImage());
      }
      if (!mounted) {
        for (final img in imgs) {
          img.dispose();
        }
        return;
      }
      _catCache[cat] = imgs;
      if (id != _genId) return;
      setState(() {
        _previews = imgs;
        _loading = false;
      });
    } catch (_) {
      // Previews are a nicety; if the isolate hop fails the dock still lists
      // every filter and applies them on tap.
      if (mounted && id == _genId) setState(() => _loading = false);
    }
  }

  void _pickCat(int i) {
    if (i == _cat) return;
    setState(() {
      _cat = i;
      _selected = null;
    });
    _genPreviews();
  }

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

  void _resetParams(String name) {
    setState(() => _params.remove(name));
  }

  void _cancel() {
    final name = _selected;
    if (name != null) _params.remove(name); // back to the defaults
    setState(() => _selected = null);
  }

  Future<void> _apply() async {
    final name = _selected;
    if (name == null || _applying) return;
    setState(() => _applying = true);
    try {
      await widget.c.applyFilter(name, Map.of(_paramsFor(name)));
    } finally {
      if (mounted) {
        setState(() {
          _applying = false;
          _selected = null;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Px.of(context);
    final screen = MediaQuery.sizeOf(context);
    final isOpen = _selected != null;
    final dockHeight = math.min(
      isOpen ? 340.0 : kFxDockHeight,
      screen.height * 0.48,
    );
    final isDesktop = screen.width >= 800;
    return Material(
      type: MaterialType.transparency,
      child: Align(
        alignment: Alignment.bottomCenter,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: isDesktop ? 680 : double.infinity,
          ),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOut,
            height: dockHeight,
            decoration: BoxDecoration(
              color: t.panel,
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(18)),
              border: Border.all(color: t.panelBorder),
              boxShadow: const [
                BoxShadow(
                    color: Color(0x44000000),
                    blurRadius: 12,
                    offset: Offset(0, -3)),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _header(t),
                _tabs(t),
                Expanded(
                  child: !isOpen
                      ? _previewsRow(t)
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(
                              child: SingleChildScrollView(
                                physics: const BouncingScrollPhysics(),
                                padding:
                                    const EdgeInsets.fromLTRB(12, 6, 12, 8),
                                child: _settings(context, t, _selected!),
                              ),
                            ),
                            Padding(
                              padding:
                                  const EdgeInsets.fromLTRB(12, 6, 12, 10),
                              child: Wrap(
                                alignment: WrapAlignment.end,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  if (_applying)
                                    SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: t.accent,
                                      ),
                                    ),
                                  PxPill(
                                    label: tr(context, 'Cancel'),
                                    filled: false,
                                    onTap: _applying ? null : _cancel,
                                  ),
                                  PxPill(
                                    label: tr(context, 'Apply'),
                                    icon: Icons.check,
                                    onTap: _applying ? null : _apply,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _header(PxTokens t) {
    final name = _selected;
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 4, 4, 0),
      child: SizedBox(
        height: 44,
        child: Row(
          children: [
            if (name != null)
              IconButton(
                tooltip: tr(context, 'Back'),
                icon: Icon(Icons.arrow_back_rounded, color: t.text),
                onPressed: () => setState(() => _selected = null),
              )
            else
              Padding(
                padding: const EdgeInsets.only(left: 8, right: 4),
                child: Icon(Icons.auto_awesome_rounded, color: t.accent, size: 22),
              ),
            const SizedBox(width: 4),
            Expanded(
              child: Text(
                name == null ? tr(context, 'Filters') : tr(context, _labels[name]!),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Px.body(context, 17, weight: FontWeight.w700, color: t.text),
              ),
            ),
            IconButton(
              tooltip: tr(context, 'Close'),
              icon: Icon(Icons.close, color: t.text),
              onPressed: widget.onClose,
            ),
          ],
        ),
      ),
    );
  }

  Widget _tabs(PxTokens t) {
    return SizedBox(
      height: 44,
      child: ListView(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 10),
        children: [
          for (var i = 0; i < _groups.length; i++)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: _catChip(t, i),
            ),
        ],
      ),
    );
  }

  Widget _catChip(PxTokens t, int i) {
    final sel = i == _cat;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _pickCat(i),
        child: Container(
          constraints: const BoxConstraints(minHeight: 44),
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            color: sel ? t.accent : t.well,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            tr(context, _groups[i].$1),
            style: Px.body(context, 13,
                weight: FontWeight.w600, color: sel ? t.onAccent : t.text),
          ),
        ),
      ),
    );
  }

  Widget _previewsRow(PxTokens t) {
    if (_loading) {
      return Center(
        child: SizedBox(
          width: 26,
          height: 26,
          child: CircularProgressIndicator(strokeWidth: 2.4, color: t.accent),
        ),
      );
    }
    final names = _groups[_cat].$2;
    return ListView.builder(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      itemExtent: _thumbSize + 20.0,
      itemCount: names.length,
      itemBuilder: (_, i) => _thumbCell(t, names[i], i),
    );
  }

  Widget _thumbCell(PxTokens t, String name, int i) {
    final sel = _selected == name;
    final label = tr(context, _labels[name]!);
    return RepaintBoundary(
      child: Padding(
        padding: const EdgeInsets.only(right: 8),
        child: Tooltip(
          message: label,
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _tap(name),
              child: SizedBox(
                width: _thumbSize + 12,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        color: sel ? t.well : Colors.transparent,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Container(
                        width: _thumbSize.toDouble(),
                        height: _thumbSize.toDouble(),
                        clipBehavior: Clip.antiAlias,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: CustomPaint(
                          painter: const CheckerPainter(cell: 8),
                          child: i < _previews.length
                              ? RawImage(image: _previews[i], fit: BoxFit.cover)
                              : const SizedBox.expand(),
                        ),
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: Px.body(context, 11,
                          color: sel ? t.accent : t.text,
                          weight: sel ? FontWeight.w700 : FontWeight.w500),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Settings card shown above the list so it stays in view for long lists.
  Widget _settings(BuildContext context, PxTokens t, String name) {
    final params = _paramsFor(name);
    final specs = _schema[name] ?? const <_Param>[];
    final hasParams = specs.isNotEmpty || name == 'gradient_map';
    return Container(
      key: ValueKey(name),
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      margin: const EdgeInsets.only(bottom: 2),
      decoration: BoxDecoration(
        color: t.well,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  tr(context, _labels[name]!),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Px.display(context, 14, weight: FontWeight.w600),
                ),
              ),
              if (hasParams) ...[
                const SizedBox(width: 8),
                Material(
                  color: t.panel,
                  borderRadius: BorderRadius.circular(999),
                  clipBehavior: Clip.antiAlias,
                  child: MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: InkWell(
                      onTap: () => _resetParams(name),
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 44),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: t.panelBorder),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.refresh_rounded, size: 15, color: t.text),
                            const SizedBox(width: 5),
                            Text(
                              tr(context, 'Reset params'),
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
            ],
          ),
          const SizedBox(height: 10),
          if (name == 'gradient_map')
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _colorPill(context, 'color1', params),
                  _colorPill(context, 'color2', params),
                ],
              ),
            ),
          for (final p in specs)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 56),
                child: PxSlider(
                  label: tr(context, p.label),
                  value: params[p.key]!,
                  min: p.min,
                  max: p.max,
                  step: p.integer ? 1 : (p.max - p.min) / 100,
                  format: p.integer
                      ? (v) => v.round().toString()
                      : (v) => v.toStringAsFixed(2),
                  onChanged: (v) => setState(
                      () => params[p.key] = p.integer ? v.roundToDouble() : v),
                ),
              ),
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
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: InkWell(
            onTap: () => _pickHue(context, key, params),
            child: Container(
              constraints: const BoxConstraints(minHeight: 44),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: t.panelBorder),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 18,
                    height: 18,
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
      ),
    );
  }

  Future<void> _pickHue(
      BuildContext context, String key, Map<String, double> params) async {
    final initial = Color(params[key]!.round());
    final hsv = ColorX.rgbToHsv((initial.r * 255).round(),
        (initial.g * 255).round(), (initial.b * 255).round());
    var hue = hsv[0];
    var sat = hsv[1];
    var val = hsv[2];
    final result = await showPxDialog<Color>(
      context,
      StatefulBuilder(
        builder: (context, setDialogState) {
          final t = Px.of(context);
          final preview = ColorX.fromHsv(hue, sat, val);
          final hex = ColorX.toHex(preview);
          final onPreview =
              preview.computeLuminance() > 0.45 ? Colors.black : Colors.white;
          return SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(tr(context, 'Color'),
                    style: Px.display(context, 16, weight: FontWeight.w500)),
                const SizedBox(height: 12),
                Container(
                  height: 40,
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  alignment: Alignment.centerLeft,
                  decoration: BoxDecoration(
                    color: preview,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: t.panelBorder),
                  ),
                  child: Text(
                    hex,
                    style: Px.body(context, 13,
                        weight: FontWeight.w700, color: onPreview),
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  height: 168,
                  width: double.infinity,
                  child: LayoutBuilder(
                    builder: (context, box) {
                      void updateSv(Offset local) {
                        setDialogState(() {
                          sat = (local.dx / box.maxWidth).clamp(0.0, 1.0);
                          val = (1.0 - local.dy / box.maxHeight).clamp(0.0, 1.0);
                        });
                      }

                      return MouseRegion(
                        cursor: SystemMouseCursors.precise,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onPanDown: (d) => updateSv(d.localPosition),
                          onPanUpdate: (d) => updateSv(d.localPosition),
                          child: CustomPaint(
                            size: Size(box.maxWidth, box.maxHeight),
                            painter: _SvSquarePainter(
                                hue, sat, val, preview, t.panelBorder),
                          ),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(tr(context, 'Hue'), style: Px.body(context, 13)),
                    Text('${hue.round()}°',
                        style: Px.body(context, 12, color: t.muted)),
                  ],
                ),
                const SizedBox(height: 6),
                SizedBox(
                  height: 28,
                  width: double.infinity,
                  child: LayoutBuilder(
                    builder: (context, box) {
                      void updateHue(Offset local) {
                        setDialogState(() {
                          hue = (local.dx / box.maxWidth).clamp(0.0, 1.0) * 360;
                        });
                      }

                      return MouseRegion(
                        cursor: SystemMouseCursors.precise,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onPanDown: (d) => updateHue(d.localPosition),
                          onPanUpdate: (d) => updateHue(d.localPosition),
                          child: CustomPaint(
                            size: Size(box.maxWidth, box.maxHeight),
                            painter: _HueBarPainter(hue, t.panelBorder),
                          ),
                        ),
                      );
                    },
                  ),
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
                          .pop(ColorX.fromHsv(hue, sat, val)),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
    if (result != null && mounted) {
      setState(() => params[key] = result.toARGB32().toDouble());
    }
  }
}

class _SvSquarePainter extends CustomPainter {
  const _SvSquarePainter(
      this.hue, this.sat, this.val, this.color, this.borderColor);

  final double hue;
  final double sat;
  final double val;
  final Color color;
  final Color borderColor;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(12));
    final hueColor = ColorX.fromHsv(hue, 1, 1);

    canvas.save();
    canvas.clipRRect(rrect);
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [Colors.white, hueColor],
        ).createShader(rect),
    );
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.transparent, Colors.black],
        ).createShader(rect),
    );
    canvas.restore();

    canvas.drawRRect(
      rrect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = borderColor,
    );

    final pos = Offset(sat * size.width, (1 - val) * size.height);
    canvas.drawCircle(
        pos, 9, Paint()..color = Colors.black.withValues(alpha: 0.3));
    canvas.drawCircle(pos, 7, Paint()..color = color);
    canvas.drawCircle(
      pos,
      7,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = Colors.white,
    );
  }

  @override
  bool shouldRepaint(_SvSquarePainter old) =>
      old.hue != hue ||
      old.sat != sat ||
      old.val != val ||
      old.color != color ||
      old.borderColor != borderColor;
}

class _HueBarPainter extends CustomPainter {
  const _HueBarPainter(this.hue, this.borderColor);

  final double hue;
  final Color borderColor;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(999));
    final colors = [
      for (var i = 0; i <= 360; i += 30)
        ColorX.fromHsv((i % 360).toDouble(), 1, 1),
    ];
    canvas.drawRRect(
      rrect,
      Paint()..shader = LinearGradient(colors: colors).createShader(rect),
    );
    canvas.drawRRect(
      rrect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = borderColor,
    );

    final x = ((hue / 360.0).clamp(0.0, 1.0)) * size.width;
    final center = Offset(x.clamp(size.height / 2, size.width - size.height / 2),
        size.height / 2);
    final hueColor = ColorX.fromHsv(hue, 1, 1);
    canvas.drawCircle(
        center, 11, Paint()..color = Colors.black.withValues(alpha: 0.25));
    canvas.drawCircle(center, 9, Paint()..color = Colors.white);
    canvas.drawCircle(center, 6.5, Paint()..color = hueColor);
  }

  @override
  bool shouldRepaint(_HueBarPainter old) =>
      old.hue != hue || old.borderColor != borderColor;
}
