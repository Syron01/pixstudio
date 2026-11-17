import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/raster.dart';
import '../../engine/document.dart';
import '../glass.dart';
import '../l10n.dart';
import '../theme.dart';

class CanvasPreset {
  const CanvasPreset(this.label, this.width, this.height);

  final String label;
  final int? width;
  final int? height;

  bool get isCustom => width == null || height == null;
}

const List<CanvasPreset> kCanvasPresets = [
  CanvasPreset('Square', 2048, 2048),
  CanvasPreset('HD', 1920, 1080),
  CanvasPreset('4K', 3840, 2160),
  CanvasPreset('A4', 2480, 3508),
  CanvasPreset('Instagram', 1080, 1080),
  CanvasPreset('Twitter header', 1500, 500),
  CanvasPreset('Phone wallpaper', 1080, 1920),
  CanvasPreset('Story / Reels', 1080, 1920),
  CanvasPreset('Pixel Art', 64, 64),
  CanvasPreset('Comic / Manga', 1748, 2480),
  CanvasPreset('Custom', null, null),
];

/// Shows the new-canvas dialog. Resolves to the created document and its id,
/// or null when cancelled. [presetLabel] preselects one of [kCanvasPresets].
Future<(PaintDocument, String)?> showNewProjectDialog(
  BuildContext context, {
  String? presetLabel,
}) {
  return showDialog<(PaintDocument, String)>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: 0.5),
    builder: (_) => NewProjectDialog(presetLabel: presetLabel),
  );
}

class NewProjectDialog extends StatefulWidget {
  const NewProjectDialog({super.key, this.presetLabel});

  final String? presetLabel;

  @override
  State<NewProjectDialog> createState() => _NewProjectDialogState();
}

class _NewProjectDialogState extends State<NewProjectDialog> {
  static const int _minDim = 16;
  static const int _maxDim = 4096;
  static final int _customIndex = kCanvasPresets.indexWhere((p) => p.isCustom);

  late final TextEditingController _name = TextEditingController(
    text: 'Untitled',
  );
  late final TextEditingController _width;
  late final TextEditingController _height;
  late int _preset;
  int _background = 0;
  bool _applyingPreset = false;

  @override
  void initState() {
    super.initState();
    final found = kCanvasPresets.indexWhere(
      (p) => p.label == widget.presetLabel,
    );
    _preset = found < 0 ? 0 : found;
    final p = kCanvasPresets[_preset];
    _width = TextEditingController(text: '${p.width ?? 2048}');
    _height = TextEditingController(text: '${p.height ?? 2048}');
    _width.addListener(_onDimEdited);
    _height.addListener(_onDimEdited);
  }

  @override
  void dispose() {
    _width.removeListener(_onDimEdited);
    _height.removeListener(_onDimEdited);
    _name.dispose();
    _width.dispose();
    _height.dispose();
    super.dispose();
  }

  void _onDimEdited() {
    if (_applyingPreset || !mounted) return;
    setState(() => _preset = _customIndex);
  }

  void _applyPreset(int i) {
    final p = kCanvasPresets[i];
    if (!p.isCustom) {
      _applyingPreset = true;
      _width.text = '${p.width}';
      _height.text = '${p.height}';
      _applyingPreset = false;
    }
    setState(() => _preset = i);
  }

  void _swapDimensions() {
    final wText = _width.text;
    final hText = _height.text;
    _applyingPreset = true;
    _width.text = hText;
    _height.text = wText;
    _applyingPreset = false;
    final w = _dim(_width, 2048);
    final h = _dim(_height, 2048);
    final cur = kCanvasPresets[_preset];
    final stillMatches = !cur.isCustom && cur.width == w && cur.height == h;
    setState(() {
      if (!stillMatches) _preset = _customIndex;
    });
  }

  int? _parseRaw(TextEditingController controller) =>
      int.tryParse(controller.text.trim());

  bool _isValidDim(int? value) =>
      value != null && value >= _minDim && value <= _maxDim;

  bool get _isValid =>
      _isValidDim(_parseRaw(_width)) && _isValidDim(_parseRaw(_height));

  int _dim(TextEditingController controller, int fallback) =>
      (_parseRaw(controller) ?? fallback).clamp(_minDim, _maxDim);

  String _formatRatio(int w, int h) {
    final g = w.gcd(h);
    final rw = w ~/ g;
    final rh = h ~/ g;
    if (rw <= 32 && rh <= 32) return '$rw:$rh';
    if (w >= h) return '${(w / h).toStringAsFixed(2)}:1';
    return '1:${(h / w).toStringAsFixed(2)}';
  }

  String _infoSummary(int w, int h) {
    final mp = (w * h) / 1000000.0;
    final mpText = mp >= 0.1 ? mp.toStringAsFixed(2) : mp.toStringAsFixed(3);
    final ratio = _formatRatio(w, h);
    final bytesPerLayer = w * h * 4;
    final maxLayers = (512 * 1024 * 1024 ~/ bytesPerLayer).clamp(4, 256);
    final layersText = maxLayers >= 256 ? '256+ layers' : '~$maxLayers layers';
    return '$w × $h px • $mpText MP • $ratio • $layersText';
  }

  void _create() {
    if (!_isValid) return;
    final w = _parseRaw(_width)!;
    final h = _parseRaw(_height)!;
    final name = _name.text.trim().isEmpty ? 'Untitled' : _name.text.trim();
    final raster = Raster(w, h);
    if (_background == 0) {
      for (var i = 0; i < raster.bytes.length; i += 4) {
        raster.bytes[i] = 255;
        raster.bytes[i + 1] = 255;
        raster.bytes[i + 2] = 255;
        raster.bytes[i + 3] = 255;
      }
    }
    final doc = PaintDocument(
      width: w,
      height: h,
      name: name,
      frames: [
        Frame(
          layers: [PaintLayer(id: 'base', name: 'Layer 1', raster: raster)],
        ),
      ],
    );
    final id = DateTime.now().microsecondsSinceEpoch.toString();
    Navigator.pop(context, (doc, id));
  }

  Widget _fieldLabel(BuildContext context, String text) => Text(
    text,
    style: Px.body(
      context,
      12,
      weight: FontWeight.w600,
      color: Px.of(context).muted,
    ),
  );

  Widget _header(BuildContext context, PxTokens t, double hPad) => Padding(
    padding: EdgeInsets.fromLTRB(hPad, 18, 12, 10),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(tr(context, 'New canvas'), style: Px.display(context, 24)),
              const SizedBox(height: 4),
              Text(
                tr(context, 'Pick a size and a background.'),
                style: Px.body(context, 13, color: t.muted),
              ),
            ],
          ),
        ),
        IconButton(
          tooltip: tr(context, 'Close'),
          constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
          icon: Icon(Icons.close, color: t.muted),
          onPressed: () => Navigator.pop(context),
        ),
      ],
    ),
  );

  Widget _sizeGrid(BuildContext context, PxTokens t) => LayoutBuilder(
    builder: (context, c) {
      final cols = c.maxWidth >= 420 ? 3 : 2;
      const gap = 8.0;
      final tileW = (c.maxWidth - gap * (cols - 1)) / cols;
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [
          for (var i = 0; i < kCanvasPresets.length; i++)
            SizedBox(
              width: tileW,
              child: _PresetTile(
                preset: kCanvasPresets[i],
                selected: _preset == i,
                onTap: () => _applyPreset(i),
              ),
            ),
        ],
      );
    },
  );

  Widget _dimensions(
    BuildContext context,
    PxTokens t,
    int w,
    int h, {
    required bool wValid,
    required bool hValid,
    required bool narrow,
  }) {
    final valid = wValid && hValid;
    final aspect = w / h;
    final box = narrow ? 22.0 : 40.0;
    final previewW = aspect >= 1 ? box : box * aspect;
    final previewH = aspect >= 1 ? box / aspect : box;
    final previewRect = AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOutCubic,
      width: math.max(6, previewW),
      height: math.max(6, previewH),
      decoration: BoxDecoration(
        color: t.canvasBg,
        border: Border.all(
          color: t.muted.withValues(alpha: 0.45),
          width: 1,
        ),
        borderRadius: BorderRadius.circular(3),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _fieldLabel(context, tr(context, 'Width')),
                  const SizedBox(height: 6),
                  _DimField(
                    controller: _width,
                    hint: '$_minDim–$_maxDim',
                    invalid: !wValid,
                    onSubmitted: (_) => _create(),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Tooltip(
                message: tr(context, 'Swap Width / Height'),
                child: Material(
                  color: t.well,
                  shape: const CircleBorder(),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: _swapDimensions,
                    customBorder: const CircleBorder(),
                    child: SizedBox(
                      width: 44,
                      height: 44,
                      child: Icon(
                        Icons.swap_horiz_rounded,
                        size: 20,
                        color: t.text,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _fieldLabel(context, tr(context, 'Height')),
                  const SizedBox(height: 6),
                  _DimField(
                    controller: _height,
                    hint: '$_minDim–$_maxDim',
                    invalid: !hValid,
                    onSubmitted: (_) => _create(),
                  ),
                ],
              ),
            ),
            if (!narrow) ...[
              const SizedBox(width: 8),
              SizedBox(
                width: box,
                height: 44,
                child: Center(child: previewRect),
              ),
            ],
          ],
        ),
        const SizedBox(height: 10),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: BoxDecoration(
            color: t.well,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              Icon(Icons.aspect_ratio_rounded, size: 16, color: t.muted),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _infoSummary(w, h),
                  style: Px.body(
                    context,
                    12,
                    weight: FontWeight.w600,
                    color: t.text,
                  ),
                ),
              ),
              if (narrow) ...[
                const SizedBox(width: 8),
                Container(
                  width: 30,
                  height: 30,
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    color: t.panel,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: t.panelBorder),
                  ),
                  child: Center(child: previewRect),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 6),
        Text(
          valid
              ? tr(context, 'Each side from 16 to 4096 px.')
              : tr(context, 'Enter a width and height between 16 and 4096 px.'),
          style: Px.body(
            context,
            11,
            color: valid ? t.muted : t.danger,
            weight: valid ? FontWeight.w400 : FontWeight.w600,
          ),
        ),
      ],
    );
  }

  Widget _footer(BuildContext context, double hPad, bool valid) => Padding(
    padding: EdgeInsets.fromLTRB(hPad, 12, hPad, 16),
    child: Row(
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
          child: PxPill(
            label: tr(context, 'Cancel'),
            filled: false,
            onTap: () => Navigator.pop(context),
          ),
        ),
        const Spacer(),
        Opacity(
          opacity: valid ? 1 : 0.45,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
            child: PxPill(
              label: tr(context, 'Create'),
              icon: Icons.check,
              selected: true,
              onTap: valid ? _create : null,
            ),
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final t = Px.of(context);
    final rawW = _parseRaw(_width);
    final rawH = _parseRaw(_height);
    final wValid = _isValidDim(rawW);
    final hValid = _isValidDim(rawH);
    final valid = wValid && hValid;
    final w = _dim(_width, 2048);
    final h = _dim(_height, 2048);
    final screen = MediaQuery.sizeOf(context);
    final narrow = screen.width < 380;
    final hPad = screen.width < 400 ? 18.0 : 24.0;
    // Dialog provides the Material ancestor PxField needs. The body scrolls
    // while the header and footer stay pinned, so Create is always reachable.
    return Dialog(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 18),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 520,
          maxHeight: math.max(240, screen.height - 36),
        ),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: t.bg,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: t.panelBorder),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _header(context, t, hPad),
                Flexible(
                  child: SingleChildScrollView(
                    padding: EdgeInsets.fromLTRB(hPad, 4, hPad, 18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _fieldLabel(context, tr(context, 'Name')),
                        const SizedBox(height: 6),
                        PxField(
                          controller: _name,
                          hint: tr(context, 'Name'),
                          autofocus: true,
                          onSubmitted: (_) => _create(),
                        ),
                        const SizedBox(height: 18),
                        _fieldLabel(context, tr(context, 'Size')),
                        const SizedBox(height: 8),
                        _sizeGrid(context, t),
                        const SizedBox(height: 18),
                        _fieldLabel(context, tr(context, 'Dimensions (px)')),
                        const SizedBox(height: 8),
                        _dimensions(
                          context,
                          t,
                          w,
                          h,
                          wValid: wValid,
                          hValid: hValid,
                          narrow: narrow,
                        ),
                        const SizedBox(height: 18),
                        _fieldLabel(context, tr(context, 'Background')),
                        const SizedBox(height: 8),
                        ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 44),
                          child: PxSegmented(
                            expand: true,
                            labels: [
                              tr(context, 'White'),
                              tr(context, 'Transparent'),
                            ],
                            index: _background,
                            onChanged: (i) => setState(() => _background = i),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Divider(height: 1, color: t.panelBorder),
                _footer(context, hPad, valid),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PresetTile extends StatelessWidget {
  const _PresetTile({
    required this.preset,
    required this.selected,
    required this.onTap,
  });

  final CanvasPreset preset;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = Px.of(context);
    const box = 36.0;
    Widget thumb;
    if (preset.isCustom) {
      thumb = Icon(Icons.tune, size: 22, color: t.muted);
    } else {
      final aspect = preset.width! / preset.height!;
      final w = aspect >= 1 ? box : box * aspect;
      final h = aspect >= 1 ? box / aspect : box;
      thumb = Container(
        width: w,
        height: h,
        decoration: BoxDecoration(
          color: selected ? t.accent : t.muted.withValues(alpha: 0.35),
          borderRadius: BorderRadius.circular(3),
        ),
      );
    }
    return Material(
      color: selected ? t.well : Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                height: box,
                width: double.infinity,
                child: Align(alignment: Alignment.bottomLeft, child: thumb),
              ),
              const SizedBox(height: 8),
              Text(
                tr(context, preset.label),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Px.body(context, 12, weight: FontWeight.w600),
              ),
              const SizedBox(height: 1),
              Text(
                preset.isCustom
                    ? tr(context, 'Any size')
                    : '${preset.width} × ${preset.height}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Px.body(context, 11, color: t.muted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DimField extends StatelessWidget {
  const _DimField({
    required this.controller,
    required this.invalid,
    this.hint,
    this.onSubmitted,
  });

  final TextEditingController controller;
  final bool invalid;
  final String? hint;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) {
    final t = Px.of(context);
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(999),
      borderSide: invalid
          ? BorderSide(color: t.danger, width: 1.5)
          : BorderSide.none,
    );
    return TextField(
      controller: controller,
      keyboardType: TextInputType.number,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      onSubmitted: onSubmitted,
      style: Px.body(context, 14, color: invalid ? t.danger : t.text),
      cursorColor: invalid ? t.danger : t.accent,
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: Px.body(context, 14, color: t.muted),
        filled: true,
        fillColor: t.well,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 10,
          vertical: 12,
        ),
        border: border,
        enabledBorder: border,
        focusedBorder: invalid
            ? border
            : OutlineInputBorder(
                borderRadius: BorderRadius.circular(999),
                borderSide: BorderSide.none,
              ),
      ),
    );
  }
}
