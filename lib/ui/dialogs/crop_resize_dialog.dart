import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../state/editor_controller.dart';
import '../glass.dart';
import '../l10n.dart';
import '../panels/ibis_window.dart';
import '../theme.dart';

/// Minimum and maximum allowed canvas dimensions in pixels.
const int kCropResizeMinDim = 16;
const int kCropResizeMaxDim = 4096;

/// Result returned by [showCropResizeDialog] when the user taps Apply.
class CropResizeResult {
  const CropResizeResult(this.width, this.height, this.resample, this.align);

  final int width;
  final int height;
  final bool resample;
  final Alignment align;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CropResizeResult &&
          other.width == width &&
          other.height == height &&
          other.resample == resample &&
          other.align == align;

  @override
  int get hashCode => Object.hash(width, height, resample, align);

  @override
  String toString() =>
      'CropResizeResult($width, $height, resample: $resample, align: $align)';
}

class _CropPreset {
  const _CropPreset(this.label, this.width, this.height);

  final String label;
  final int width;
  final int height;
}

const List<_CropPreset> _kPresets = [
  _CropPreset('1024×1024', 1024, 1024),
  _CropPreset('1920×1080', 1920, 1080),
  _CropPreset('1080×1920', 1080, 1920),
  _CropPreset('2048×2048', 2048, 2048),
  _CropPreset('A4 300dpi', 2480, 3508),
];

const List<List<Alignment>> _kAnchorGrid = [
  [Alignment.topLeft, Alignment.topCenter, Alignment.topRight],
  [Alignment.centerLeft, Alignment.center, Alignment.centerRight],
  [Alignment.bottomLeft, Alignment.bottomCenter, Alignment.bottomRight],
];

/// Shows the Crop & Resize Canvas dialog for [c].
///
/// Resolves to a [CropResizeResult] when applied, or `null` when cancelled.
Future<CropResizeResult?> showCropResizeDialog(
  BuildContext context,
  EditorController c,
) {
  return showPxDialog<CropResizeResult>(
    context,
    CropResizeDialog(
      initialWidth: c.doc.width,
      initialHeight: c.doc.height,
    ),
    maxWidth: 480,
  );
}

/// Dialog for cropping, padding, or resampling the active canvas.
class CropResizeDialog extends StatefulWidget {
  const CropResizeDialog({
    super.key,
    required this.initialWidth,
    required this.initialHeight,
  });

  final int initialWidth;
  final int initialHeight;

  @override
  State<CropResizeDialog> createState() => _CropResizeDialogState();
}

class _CropResizeDialogState extends State<CropResizeDialog> {
  late final TextEditingController _widthCtrl;
  late final TextEditingController _heightCtrl;

  late double _aspectRatio;
  bool _aspectLocked = true;
  bool _resample = false;
  Alignment _align = Alignment.center;
  bool _syncing = false;

  @override
  void initState() {
    super.initState();
    final w = widget.initialWidth.clamp(kCropResizeMinDim, kCropResizeMaxDim);
    final h = widget.initialHeight.clamp(kCropResizeMinDim, kCropResizeMaxDim);
    _aspectRatio = w / h;
    _widthCtrl = TextEditingController(text: '$w');
    _heightCtrl = TextEditingController(text: '$h');
    _widthCtrl.addListener(_onWidthChanged);
    _heightCtrl.addListener(_onHeightChanged);
  }

  @override
  void dispose() {
    _widthCtrl.removeListener(_onWidthChanged);
    _heightCtrl.removeListener(_onHeightChanged);
    _widthCtrl.dispose();
    _heightCtrl.dispose();
    super.dispose();
  }

  int? _parseRaw(TextEditingController ctrl) => int.tryParse(ctrl.text.trim());

  bool _isValidDim(int? v) =>
      v != null && v >= kCropResizeMinDim && v <= kCropResizeMaxDim;

  int get _effectiveWidth => (_parseRaw(_widthCtrl) ?? widget.initialWidth)
      .clamp(kCropResizeMinDim, kCropResizeMaxDim);

  int get _effectiveHeight => (_parseRaw(_heightCtrl) ?? widget.initialHeight)
      .clamp(kCropResizeMinDim, kCropResizeMaxDim);

  bool get _isValid =>
      _isValidDim(_parseRaw(_widthCtrl)) && _isValidDim(_parseRaw(_heightCtrl));

  void _onWidthChanged() {
    if (_syncing || !mounted) return;
    if (_aspectLocked) {
      final w = _parseRaw(_widthCtrl);
      if (w != null && w > 0) {
        var targetH = (w / _aspectRatio).round();
        int? adjustedW;
        if (targetH > kCropResizeMaxDim) {
          targetH = kCropResizeMaxDim;
          adjustedW = (targetH * _aspectRatio)
              .round()
              .clamp(kCropResizeMinDim, kCropResizeMaxDim);
        } else if (targetH < kCropResizeMinDim && w >= kCropResizeMinDim) {
          targetH = kCropResizeMinDim;
          adjustedW = (targetH * _aspectRatio)
              .round()
              .clamp(kCropResizeMinDim, kCropResizeMaxDim);
        } else if (w > kCropResizeMaxDim) {
          adjustedW = kCropResizeMaxDim;
          targetH = (adjustedW / _aspectRatio)
              .round()
              .clamp(kCropResizeMinDim, kCropResizeMaxDim);
        }
        _syncing = true;
        _heightCtrl.text = '$targetH';
        if (adjustedW != null && adjustedW != w) {
          _widthCtrl.text = '$adjustedW';
          _widthCtrl.selection =
              TextSelection.collapsed(offset: _widthCtrl.text.length);
        }
        _syncing = false;
      }
    }
    setState(() {});
  }

  void _onHeightChanged() {
    if (_syncing || !mounted) return;
    if (_aspectLocked) {
      final h = _parseRaw(_heightCtrl);
      if (h != null && h > 0) {
        var targetW = (h * _aspectRatio).round();
        int? adjustedH;
        if (targetW > kCropResizeMaxDim) {
          targetW = kCropResizeMaxDim;
          adjustedH = (targetW / _aspectRatio)
              .round()
              .clamp(kCropResizeMinDim, kCropResizeMaxDim);
        } else if (targetW < kCropResizeMinDim && h >= kCropResizeMinDim) {
          targetW = kCropResizeMinDim;
          adjustedH = (targetW / _aspectRatio)
              .round()
              .clamp(kCropResizeMinDim, kCropResizeMaxDim);
        } else if (h > kCropResizeMaxDim) {
          adjustedH = kCropResizeMaxDim;
          targetW = (adjustedH * _aspectRatio)
              .round()
              .clamp(kCropResizeMinDim, kCropResizeMaxDim);
        }
        _syncing = true;
        _widthCtrl.text = '$targetW';
        if (adjustedH != null && adjustedH != h) {
          _heightCtrl.text = '$adjustedH';
          _heightCtrl.selection =
              TextSelection.collapsed(offset: _heightCtrl.text.length);
        }
        _syncing = false;
      }
    }
    setState(() {});
  }

  void _toggleAspectLock() {
    setState(() {
      _aspectLocked = !_aspectLocked;
      if (_aspectLocked) {
        final w = _effectiveWidth;
        final h = _effectiveHeight;
        _aspectRatio = w / h;
      }
    });
  }

  void _swapDimensions() {
    final wText = _widthCtrl.text;
    final hText = _heightCtrl.text;
    _syncing = true;
    _widthCtrl.text = hText;
    _heightCtrl.text = wText;
    _syncing = false;
    final w = _parseRaw(_widthCtrl);
    final h = _parseRaw(_heightCtrl);
    if (w != null && h != null && w > 0 && h > 0) {
      _aspectRatio = w / h;
    } else {
      _aspectRatio = 1 / _aspectRatio;
    }
    setState(() {});
  }

  void _applyPreset(_CropPreset preset) {
    _syncing = true;
    _widthCtrl.text = '${preset.width}';
    _heightCtrl.text = '${preset.height}';
    _syncing = false;
    _aspectRatio = preset.width / preset.height;
    setState(() {});
  }

  void _apply() {
    if (!_isValid) return;
    final w = _parseRaw(_widthCtrl)!;
    final h = _parseRaw(_heightCtrl)!;
    Navigator.of(context).pop(
      CropResizeResult(w, h, _resample, _align),
    );
  }

  String _formatRatio(int w, int h) {
    final g = w.gcd(h);
    final rw = w ~/ g;
    final rh = h ~/ g;
    if (rw <= 32 && rh <= 32) return '$rw:$rh';
    if (w >= h) return '${(w / h).toStringAsFixed(2)}:1';
    return '1:${(h / w).toStringAsFixed(2)}';
  }

  String _anchorName(BuildContext context, Alignment align) {
    if (align == Alignment.topLeft) return tr(context, 'Top Left');
    if (align == Alignment.topCenter) return tr(context, 'Top Center');
    if (align == Alignment.topRight) return tr(context, 'Top Right');
    if (align == Alignment.centerLeft) return tr(context, 'Center Left');
    if (align == Alignment.center) return tr(context, 'Center');
    if (align == Alignment.centerRight) return tr(context, 'Center Right');
    if (align == Alignment.bottomLeft) return tr(context, 'Bottom Left');
    if (align == Alignment.bottomCenter) return tr(context, 'Bottom Center');
    return tr(context, 'Bottom Right');
  }

  String _modeBadge(BuildContext context, int targetW, int targetH) {
    if (targetW == widget.initialWidth && targetH == widget.initialHeight) {
      return tr(context, 'Unchanged');
    }
    if (_resample) return tr(context, 'Resample');
    if (targetW >= widget.initialWidth && targetH >= widget.initialHeight) {
      return tr(context, 'Pad');
    }
    if (targetW <= widget.initialWidth && targetH <= widget.initialHeight) {
      return tr(context, 'Crop');
    }
    return tr(context, 'Crop & Pad');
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

  Widget _circleAction({
    required IconData icon,
    required String tooltip,
    required VoidCallback onTap,
    bool selected = false,
  }) {
    final t = Px.of(context);
    return Tooltip(
      message: tooltip,
      child: Material(
        color: selected ? t.accent : t.well,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          customBorder: const CircleBorder(),
          child: SizedBox(
            width: 44,
            height: 44,
            child: Icon(
              icon,
              size: 19,
              color: selected ? t.onAccent : t.text,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildAnchorGrid(BuildContext context, PxTokens t) {
    const double cellSize = 32;
    const double gap = 4;
    return Container(
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: t.panel,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var r = 0; r < 3; r++) ...[
            if (r > 0) const SizedBox(height: gap),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var c = 0; c < 3; c++) ...[
                  if (c > 0) const SizedBox(width: gap),
                  _AnchorCell(
                    alignment: _kAnchorGrid[r][c],
                    selected: _align == _kAnchorGrid[r][c],
                    enabled: !_resample,
                    size: cellSize,
                    onTap: _resample
                        ? null
                        : () => setState(() => _align = _kAnchorGrid[r][c]),
                  ),
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildAspectThumb(PxTokens t, int w, int h) {
    final aspect = w / h;
    const box = 42.0;
    final previewW = aspect >= 1 ? box : box * aspect;
    final previewH = aspect >= 1 ? box / aspect : box;
    return SizedBox(
      width: box,
      height: box,
      child: Center(
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          width: math.max(8, previewW),
          height: math.max(8, previewH),
          decoration: BoxDecoration(
            color: t.canvasBg,
            border: Border.all(
              color: t.muted.withValues(alpha: 0.45),
              width: 1,
            ),
            borderRadius: BorderRadius.circular(3),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Px.of(context);
    final rawW = _parseRaw(_widthCtrl);
    final rawH = _parseRaw(_heightCtrl);
    final valid = _isValid;
    final dispW = _isValidDim(rawW) ? rawW! : _effectiveWidth;
    final dispH = _isValidDim(rawH) ? rawH! : _effectiveHeight;
    final ratio = _formatRatio(dispW, dispH);

    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tr(context, 'Crop & Resize'),
                      style: Px.display(context, 20, weight: FontWeight.w500),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      tr(context, 'Adjust canvas size or resample layers.'),
                      style: Px.body(context, 12, color: t.muted),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: tr(context, 'Cancel'),
                constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                icon: Icon(Icons.close, color: t.muted, size: 20),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _fieldLabel(context, tr(context, 'Presets')),
          const SizedBox(height: 6),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (var i = 0; i < _kPresets.length; i++) ...[
                  if (i > 0) const SizedBox(width: 6),
                  PxPill(
                    label: _kPresets[i].label,
                    small: true,
                    filled: false,
                    selected:
                        rawW == _kPresets[i].width && rawH == _kPresets[i].height,
                    onTap: () => _applyPreset(_kPresets[i]),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _fieldLabel(context, tr(context, 'Width')),
                    const SizedBox(height: 6),
                    PxField(
                      controller: _widthCtrl,
                      hint: '$kCropResizeMinDim–$kCropResizeMaxDim',
                      keyboardType: TextInputType.number,
                      onSubmitted: (_) => _apply(),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              _circleAction(
                icon: _aspectLocked ? Icons.lock_outline : Icons.lock_open,
                tooltip: tr(context, 'Lock aspect ratio'),
                selected: _aspectLocked,
                onTap: _toggleAspectLock,
              ),
              const SizedBox(width: 6),
              _circleAction(
                icon: Icons.swap_horiz,
                tooltip: tr(context, 'Swap Width / Height'),
                onTap: _swapDimensions,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _fieldLabel(context, tr(context, 'Height')),
                    const SizedBox(height: 6),
                    PxField(
                      controller: _heightCtrl,
                      hint: '$kCropResizeMinDim–$kCropResizeMaxDim',
                      keyboardType: TextInputType.number,
                      onSubmitted: (_) => _apply(),
                    ),
                  ],
                ),
              ),
            ],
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
          const SizedBox(height: 12),
          Container(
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
                    '${widget.initialWidth} × ${widget.initialHeight}'
                    ' → $dispW × $dispH px  •  $ratio',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Px.body(
                      context,
                      12,
                      weight: FontWeight.w600,
                      color: valid ? t.text : t.danger,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          IbisToggleRow(
            label: tr(context, 'Resample'),
            value: _resample,
            onChanged: (v) => setState(() => _resample = v),
          ),
          Text(
            _resample
                ? tr(context, 'Scales artwork smoothly to target dimensions.')
                : tr(context, 'Crops or pads canvas without stretching artwork.'),
            style: Px.body(context, 11, color: t.muted),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: t.well,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                IgnorePointer(
                  ignoring: _resample,
                  child: AnimatedOpacity(
                    opacity: _resample ? 0.35 : 1.0,
                    duration: const Duration(milliseconds: 150),
                    child: _buildAnchorGrid(context, t),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _fieldLabel(context, tr(context, 'Anchor')),
                      const SizedBox(height: 4),
                      Text(
                        _resample
                            ? tr(context, 'Disabled while resampling')
                            : _anchorName(context, _align),
                        style: Px.body(
                          context,
                          14,
                          weight: FontWeight.w600,
                          color: _resample ? t.muted : t.text,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          _buildAspectThumb(t, dispW, dispH),
                          const SizedBox(width: 10),
                          Flexible(
                            child: Text(
                              _modeBadge(context, dispW, dispH),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Px.body(
                                context,
                                12,
                                weight: FontWeight.w600,
                                color: t.muted,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _DialogActionButton(
                  label: tr(context, 'Cancel'),
                  filled: false,
                  onTap: () => Navigator.of(context).pop(),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _DialogActionButton(
                  label: tr(context, 'Apply'),
                  icon: Icons.check,
                  filled: true,
                  onTap: valid ? _apply : null,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _AnchorCell extends StatelessWidget {
  const _AnchorCell({
    required this.alignment,
    required this.selected,
    required this.enabled,
    required this.size,
    required this.onTap,
  });

  final Alignment alignment;
  final bool selected;
  final bool enabled;
  final double size;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = Px.of(context);
    return Material(
      color: selected ? t.accent : t.well,
      borderRadius: BorderRadius.circular(8),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          width: size,
          height: size,
          child: Center(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 140),
              width: selected ? 10 : 5,
              height: selected ? 10 : 5,
              decoration: BoxDecoration(
                color: selected
                    ? t.onAccent
                    : t.muted.withValues(alpha: enabled ? 0.55 : 0.35),
                borderRadius: BorderRadius.circular(selected ? 3 : 99),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DialogActionButton extends StatelessWidget {
  const _DialogActionButton({
    required this.label,
    required this.filled,
    required this.onTap,
    this.icon,
  });

  final String label;
  final bool filled;
  final VoidCallback? onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final t = Px.of(context);
    final disabled = onTap == null;
    final bg = filled
        ? (disabled ? t.accent.withValues(alpha: 0.35) : t.accent)
        : t.well;
    final fg = filled
        ? (disabled ? t.onAccent.withValues(alpha: 0.55) : t.onAccent)
        : t.text;

    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(999),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 46),
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 16, color: fg),
                const SizedBox(width: 8),
              ],
              Text(
                label,
                style: Px.body(context, 14, weight: FontWeight.w600, color: fg),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
