import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../core/blend.dart';
import '../../core/raster.dart';
import '../../engine/document.dart';
import '../../state/editor_controller.dart';
import '../glass.dart';
import '../l10n.dart';
import '../theme.dart';
import 'ibis_window.dart';

/// Blend modes grouped the way designers scan them. Every [PixBlend] value
/// appears exactly once (1 + 5 + 5 + 7 + 4 + 4 + 2 = 28).
const List<(String, List<PixBlend>)> _blendGroups = [
  ('Normal', [PixBlend.normal]),
  (
    'Darken',
    [
      PixBlend.darken,
      PixBlend.multiply,
      PixBlend.colorBurn,
      PixBlend.linearBurn,
      PixBlend.darkerColor,
    ]
  ),
  (
    'Lighten',
    [
      PixBlend.lighten,
      PixBlend.screen,
      PixBlend.colorDodge,
      PixBlend.add,
      PixBlend.lighterColor,
    ]
  ),
  (
    'Contrast',
    [
      PixBlend.overlay,
      PixBlend.softLight,
      PixBlend.hardLight,
      PixBlend.vividLight,
      PixBlend.linearLight,
      PixBlend.pinLight,
      PixBlend.hardMix,
    ]
  ),
  (
    'Inversion',
    [
      PixBlend.difference,
      PixBlend.exclusion,
      PixBlend.subtract,
      PixBlend.divide,
    ]
  ),
  (
    'Color',
    [
      PixBlend.hue,
      PixBlend.saturation,
      PixBlend.color,
      PixBlend.luminosity,
    ]
  ),
  ('Other', [PixBlend.dissolve, PixBlend.behind]),
];

/// Rename dialog body. It owns its controller so the controller outlives the
/// dialog's exit animation (disposing it in the caller races the rebuild).
class _RenameBody extends StatefulWidget {
  const _RenameBody({required this.initial});

  final String initial;

  @override
  State<_RenameBody> createState() => _RenameBodyState();
}

class _RenameBodyState extends State<_RenameBody> {
  late final TextEditingController _ctrl =
      TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(tr(context, 'Rename'),
            style: Px.display(context, 16, weight: FontWeight.w600)),
        const SizedBox(height: 12),
        PxField(
          controller: _ctrl,
          hint: tr(context, 'Name'),
          autofocus: true,
          onSubmitted: (v) => Navigator.pop(context, v),
        ),
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            PxPill(
              label: tr(context, 'Cancel'),
              filled: false,
              small: true,
              onTap: () => Navigator.pop(context),
            ),
            const SizedBox(width: 8),
            PxPill(
              label: tr(context, 'Apply'),
              small: true,
              onTap: () => Navigator.pop(context, _ctrl.text),
            ),
          ],
        ),
      ],
    );
  }
}

class LayersPanel extends StatefulWidget {
  const LayersPanel({
    super.key,
    required this.c,
    this.onClose,
    this.onDrag,
    this.onImport,
  });

  final EditorController c;
  final VoidCallback? onClose;
  final ValueChanged<Offset>? onDrag;
  final VoidCallback? onImport;

  @override
  State<LayersPanel> createState() => _LayersPanelState();
}

class _ThumbEntry {
  _ThumbEntry(this.future);

  final Future<ui.Image> future;
  ui.Image? image;
  bool disposed = false;
}

class _LayersPanelState extends State<LayersPanel> {
  static const int _thumbMaxDim = 80;
  static const int _maxCachedThumbs = 48;

  final Map<String, _ThumbEntry> _thumbs = {};
  final Map<String, _ThumbEntry> _latestByLayer = {};

  @override
  void dispose() {
    final all = <_ThumbEntry>{..._thumbs.values, ..._latestByLayer.values};
    _thumbs.clear();
    _latestByLayer.clear();
    for (final entry in all) {
      _disposeEntry(entry);
    }
    super.dispose();
  }

  void _disposeEntry(_ThumbEntry entry) {
    if (entry.disposed) return;
    entry.disposed = true;
    final img = entry.image;
    if (img != null) {
      entry.image = null;
      img.dispose();
    }
  }

  void _scheduleDisposeIfUnused(_ThumbEntry entry) {
    if (_thumbs.values.contains(entry) || _latestByLayer.values.contains(entry)) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_thumbs.values.contains(entry) &&
          !_latestByLayer.values.contains(entry)) {
        _disposeEntry(entry);
      }
    });
  }

  /// Fast nearest-neighbor downscale so rapid painting never stalls the UI
  /// thread on a full bilinear resample.
  static Raster _sampleThumb(Raster r) {
    final longest = math.max(r.width, r.height);
    if (longest <= _thumbMaxDim) return r;
    final dw = math.max(1, (r.width * _thumbMaxDim / longest).round());
    final dh = math.max(1, (r.height * _thumbMaxDim / longest).round());
    final out = Raster(dw, dh);
    final src = r.bytes;
    final dst = out.bytes;
    final rowStride = r.width * 4;
    var oi = 0;
    for (var y = 0; y < dh; y++) {
      final sy = ((y * r.height) ~/ dh) * rowStride;
      for (var x = 0; x < dw; x++) {
        final si = sy + ((x * r.width) ~/ dw) * 4;
        dst[oi] = src[si];
        dst[oi + 1] = src[si + 1];
        dst[oi + 2] = src[si + 2];
        dst[oi + 3] = src[si + 3];
        oi += 4;
      }
    }
    return out;
  }

  _ThumbEntry _thumbEntry(PaintLayer l) {
    // Raster identity is part of the key: duplicateLayer reuses the source id.
    final layerIdentity = '${l.id}:${identityHashCode(l.raster)}';
    final key = '$layerIdentity:${l.version}';
    final hit = _thumbs.remove(key);
    if (hit != null) {
      _thumbs[key] = hit;
      return hit;
    }
    final small = _sampleThumb(l.raster);
    late final _ThumbEntry entry;
    final future = small.toUiImage().then((img) {
      if (entry.disposed) {
        img.dispose();
        return img;
      }
      entry.image = img;
      final prev = _latestByLayer[layerIdentity];
      _latestByLayer[layerIdentity] = entry;
      if (prev != null && prev != entry) {
        _scheduleDisposeIfUnused(prev);
      }
      return img;
    });
    entry = _ThumbEntry(future);
    _thumbs[key] = entry;
    while (_thumbs.length > _maxCachedThumbs) {
      final oldestKey = _thumbs.keys.first;
      final evicted = _thumbs.remove(oldestKey);
      if (evicted != null) _scheduleDisposeIfUnused(evicted);
    }
    return entry;
  }

  String _blendName(BuildContext context, PixBlend m) {
    final en = switch (m) {
      PixBlend.normal => 'Normal',
      PixBlend.multiply => 'Multiply',
      PixBlend.screen => 'Screen',
      PixBlend.overlay => 'Overlay',
      PixBlend.darken => 'Darken',
      PixBlend.lighten => 'Lighten',
      PixBlend.colorDodge => 'Color Dodge',
      PixBlend.colorBurn => 'Color Burn',
      PixBlend.hardLight => 'Hard Light',
      PixBlend.softLight => 'Soft Light',
      PixBlend.difference => 'Difference',
      PixBlend.exclusion => 'Exclusion',
      PixBlend.hue => 'Hue',
      PixBlend.saturation => 'Saturation',
      PixBlend.color => 'Color',
      PixBlend.luminosity => 'Luminosity',
      PixBlend.add => 'Linear Dodge (Add)',
      PixBlend.linearBurn => 'Linear Burn',
      PixBlend.darkerColor => 'Darker Color',
      PixBlend.lighterColor => 'Lighter Color',
      PixBlend.vividLight => 'Vivid Light',
      PixBlend.linearLight => 'Linear Light',
      PixBlend.pinLight => 'Pin Light',
      PixBlend.hardMix => 'Hard Mix',
      PixBlend.subtract => 'Subtract',
      PixBlend.divide => 'Divide',
      PixBlend.dissolve => 'Dissolve',
      PixBlend.behind => 'Behind',
    };
    return tr(context, en);
  }

  String _groupName(BuildContext context, String en) => tr(context, en);

  // ---------- actions ----------

  Future<void> _rename(int realIndex) async {
    final c = widget.c;
    c.setActiveLayer(realIndex);
    final result = await showPxDialog<String>(
      context,
      _RenameBody(initial: c.doc.activeLayer.name),
    );
    if (!mounted || result == null) return;
    final name = result.trim();
    if (name.isNotEmpty) widget.c.renameLayer(name);
  }

  Future<void> _pickBlend() async {
    final c = widget.c;
    final current = c.doc.activeLayer.blend;
    final picked = await showPxSheet<PixBlend>(
      context,
      Builder(builder: (ctx) {
        final t = Px.of(ctx);
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(tr(ctx, 'Blend mode'),
                style: Px.display(ctx, 16, weight: FontWeight.w600)),
            const SizedBox(height: 8),
            ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: math.min(
                    440, MediaQuery.sizeOf(ctx).height * 0.6),
              ),
              child: ListView(
                shrinkWrap: true,
                padding: EdgeInsets.zero,
                children: [
                  for (final (group, modes) in _blendGroups) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
                      child: Text(
                        _groupName(ctx, group).toUpperCase(),
                        style: Px.body(ctx, 10,
                            weight: FontWeight.w700, color: t.muted),
                      ),
                    ),
                    for (final m in modes)
                      Material(
                        color: Colors.transparent,
                        borderRadius: BorderRadius.circular(12),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () => Navigator.pop(ctx, m),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 9),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    _blendName(ctx, m),
                                    style: Px.body(ctx, 13,
                                        weight: m == current
                                            ? FontWeight.w700
                                            : FontWeight.w400,
                                        color: m == current
                                            ? t.accent
                                            : t.text),
                                  ),
                                ),
                                if (m == current)
                                  Icon(Icons.check, size: 16, color: t.accent),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ],
              ),
            ),
          ],
        );
      }),
    );
    if (!mounted || picked == null) return;
    c.updateLayerProps((l) => l.blend = picked);
  }

  Future<bool> _confirm(String title, String body, String action) async {
    final ok = await showPxDialog<bool>(
      context,
      Builder(builder: (ctx) {
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title,
                style: Px.display(ctx, 16, weight: FontWeight.w600)),
            const SizedBox(height: 8),
            Text(body, style: Px.body(ctx, 13, color: Px.of(ctx).muted)),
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
                  label: action,
                  small: true,
                  onTap: () => Navigator.pop(ctx, true),
                ),
              ],
            ),
          ],
        );
      }),
      maxWidth: 380,
    );
    return ok ?? false;
  }

  Future<void> _deleteActive() async {
    final c = widget.c;
    if (c.doc.layers.length <= 1) {
      c.toast(tr(context, 'Keep at least one layer'));
      return;
    }
    final name = c.doc.activeLayer.name;
    final ok = await _confirm(
      tr(context, 'Delete layer?'),
      '"$name" ${tr(context, 'will be removed. You can undo this.')}',
      tr(context, 'Delete'),
    );
    if (!ok || !mounted) return;
    c.deleteLayer();
  }

  Future<void> _clearActive() async {
    final c = widget.c;
    final layer = c.doc.activeLayer;
    if (layer.locked) {
      c.toast(tr(context, 'Layer is locked'));
      return;
    }
    final ok = await _confirm(
      tr(context, 'Clear layer?'),
      '"${layer.name}" ${tr(context, 'will become transparent. You can undo this.')}',
      tr(context, 'Clear'),
    );
    if (!ok || !mounted) return;
    c.clearLayer();
  }

  // ---------- widgets ----------

  Widget _thumbWidget(PaintLayer l, PxTokens t, {double size = 38}) {
    final layerIdentity = '${l.id}:${identityHashCode(l.raster)}';
    final entry = _thumbEntry(l);
    final latest = _latestByLayer[layerIdentity];
    final fallback =
        (latest != null && !latest.disposed) ? latest.image : null;
    final initial = entry.image ?? fallback;
    return Opacity(
      opacity: l.visible ? 1 : 0.4,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: SizedBox(
          width: size,
          height: size,
          child: ColoredBox(
            color: t.canvasBg,
            child: FutureBuilder<ui.Image>(
              future: entry.future,
              initialData: initial,
              builder: (context, snap) {
                final img = snap.data ?? initial;
                if (img == null) return const SizedBox.shrink();
                return RawImage(
                    image: img, width: size, height: size, fit: BoxFit.contain);
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _stateBadge(
    PxTokens t, {
    required IconData icon,
    required String tooltip,
    bool accent = false,
  }) {
    return Tooltip(
      message: tooltip,
      child: Padding(
        padding: const EdgeInsets.only(left: 4),
        child: Icon(
          icon,
          size: 12,
          color: accent ? t.accent : t.muted,
        ),
      ),
    );
  }

  /// Visual 30x30 tonal circle inside a full 44x44 hit target.
  Widget _rowIconButton(
    PxTokens t, {
    required IconData icon,
    required String tooltip,
    required VoidCallback onTap,
    bool selected = false,
    Color? color,
  }) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.transparent,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          customBorder: const CircleBorder(),
          child: SizedBox(
            width: 44,
            height: 44,
            child: Center(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                curve: Curves.easeOut,
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: selected ? t.accent : t.well,
                ),
                child: Icon(
                  icon,
                  size: 15,
                  color: color ?? (selected ? t.onAccent : t.text),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _miniMoveButton(
    PxTokens t, {
    required IconData icon,
    required String tooltip,
    VoidCallback? onTap,
  }) {
    final enabled = onTap != null;
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(6),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            width: 26,
            height: 22,
            child: Icon(
              icon,
              size: 16,
              color: enabled ? t.text : t.muted.withValues(alpha: 0.35),
            ),
          ),
        ),
      ),
    );
  }

  Widget _reorderButtons(PxTokens t, int realIndex, int count) {
    final c = widget.c;
    return SizedBox(
      width: 26,
      height: 44,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          _miniMoveButton(
            t,
            icon: Icons.keyboard_arrow_up,
            tooltip: tr(context, 'Move up'),
            onTap: realIndex < count - 1
                ? () => c.moveLayer(realIndex, realIndex + 1)
                : null,
          ),
          _miniMoveButton(
            t,
            icon: Icons.keyboard_arrow_down,
            tooltip: tr(context, 'Move down'),
            onTap:
                realIndex > 0 ? () => c.moveLayer(realIndex, realIndex - 1) : null,
          ),
        ],
      ),
    );
  }

  Widget _row(
    BuildContext context,
    PxTokens t,
    PaintLayer l,
    int displayIndex,
    int realIndex,
    int layerCount, {
    required bool isNarrow,
  }) {
    final c = widget.c;
    final active = c.doc.frame.activeIndex == realIndex;
    final pct = '${(l.opacity * 100).round()}%';
    final subtitle = '${_blendName(context, l.blend)} · $pct';
    return Padding(
      key: ObjectKey(l),
      padding: const EdgeInsets.only(bottom: 6),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => c.setActiveLayer(realIndex),
        onDoubleTap: () => _rename(realIndex),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          padding: EdgeInsets.fromLTRB(isNarrow ? 2 : 4, 5, isNarrow ? 2 : 6, 5),
          decoration: BoxDecoration(
            color: active ? t.well : t.panel,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            children: [
              ReorderableDragStartListener(
                index: displayIndex,
                child: MouseRegion(
                  cursor: SystemMouseCursors.grab,
                  child: SizedBox(
                    width: isNarrow ? 20 : 26,
                    height: 44,
                    child: Center(
                      child:
                          Icon(Icons.drag_indicator, size: 17, color: t.muted),
                    ),
                  ),
                ),
              ),
              _thumbWidget(l, t, size: isNarrow ? 34 : 38),
              SizedBox(width: isNarrow ? 6 : 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      l.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Px.body(context, 13,
                          weight: active ? FontWeight.w700 : FontWeight.w500),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Px.body(context, 10, color: t.muted),
                          ),
                        ),
                        if (l.clipped)
                          _stateBadge(
                            t,
                            icon: Icons.subdirectory_arrow_right,
                            tooltip: tr(context, 'Clipping'),
                          ),
                        if (l.alphaLock)
                          _stateBadge(
                            t,
                            icon: Icons.opacity,
                            tooltip: tr(context, 'Alpha lock'),
                          ),
                        if (l.locked)
                          _stateBadge(
                            t,
                            icon: Icons.lock,
                            tooltip: tr(context, 'Lock'),
                            accent: true,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              _rowIconButton(
                t,
                icon: l.visible
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
                tooltip: tr(context, 'Visible'),
                color: l.visible ? t.text : t.muted,
                onTap: () {
                  c.setActiveLayer(realIndex);
                  c.updateLayerProps((x) => x.visible = !x.visible);
                },
              ),
              _rowIconButton(
                t,
                icon: l.locked ? Icons.lock : Icons.lock_open,
                tooltip: tr(context, 'Lock'),
                selected: l.locked,
                onTap: () {
                  c.setActiveLayer(realIndex);
                  c.updateLayerProps((x) => x.locked = !x.locked);
                },
              ),
              if (layerCount > 1 && (!isNarrow || active))
                _reorderButtons(t, realIndex, layerCount),
            ],
          ),
        ),
      ),
    );
  }

  /// Compact >=40dp pill button used in the layer action strip and quick toggles.
  Widget _actionChip(
    PxTokens t, {
    required IconData icon,
    required String label,
    VoidCallback? onTap,
    bool selected = false,
    bool enabled = true,
    bool danger = false,
  }) {
    final active = enabled && onTap != null;
    final Color bg = selected
        ? t.accent
        : danger && active
            ? t.danger.withValues(alpha: 0.14)
            : t.well;
    final Color fg = selected
        ? t.onAccent
        : danger && active
            ? t.danger
            : t.text;
    return Tooltip(
      message: label,
      child: Opacity(
        opacity: active ? 1.0 : 0.4,
        child: Material(
          color: bg,
          borderRadius: BorderRadius.circular(999),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: active ? onTap : null,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, size: 16, color: fg),
                    const SizedBox(width: 5),
                    Flexible(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Px.body(context, 12,
                            weight: FontWeight.w600, color: fg),
                      ),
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

  /// Unified wrapping primary toolbar: Add, Import, Duplicate, Merge Down, Paste.
  Widget _headerActions(PxTokens t) {
    final c = widget.c;
    final index = c.doc.frame.activeIndex;
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        _actionChip(
          t,
          icon: Icons.add,
          label: tr(context, 'Add layer'),
          onTap: c.addLayer,
        ),
        if (widget.onImport != null)
          _actionChip(
            t,
            icon: Icons.add_photo_alternate_outlined,
            label: tr(context, 'Import'),
            onTap: widget.onImport,
          ),
        _actionChip(
          t,
          icon: Icons.copy_all,
          label: tr(context, 'Duplicate'),
          onTap: c.duplicateLayer,
        ),
        _actionChip(
          t,
          icon: Icons.merge_type,
          label: tr(context, 'Merge down'),
          enabled: index > 0,
          onTap: c.mergeDown,
        ),
        _actionChip(
          t,
          icon: Icons.content_paste,
          label: tr(context, 'Paste'),
          enabled: c.hasClipboard,
          onTap: () => c.pasteClipboard(enterTransform: true),
        ),
      ],
    );
  }

  /// Focused bottom inspector: full-width opacity slider + wrapping layer controls.
  Widget _bottom(PxTokens t) {
    final c = widget.c;
    final active = c.doc.activeLayer;
    final count = c.doc.layers.length;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // A drag is one undo step: the group opens on the first change and
        // closes when the pointer lifts (or the gesture is cancelled).
        Listener(
          onPointerUp: (_) => c.endLayerPropsEdit(),
          onPointerCancel: (_) => c.endLayerPropsEdit(),
          child: PxSlider(
            value: active.opacity,
            min: 0,
            max: 1,
            label: tr(context, 'Opacity'),
            format: (v) => '${(v * 100).round()}%',
            onChanged: (v) {
              if ((v - active.opacity).abs() < 0.005) return;
              c.beginLayerPropsEdit();
              c.updateLayerProps((l) => l.opacity = v);
            },
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            _actionChip(
              t,
              icon: Icons.gradient,
              label: _blendName(context, active.blend),
              onTap: _pickBlend,
            ),
            _actionChip(
              t,
              icon: Icons.subdirectory_arrow_right,
              label: tr(context, 'Clipping'),
              selected: active.clipped,
              onTap: () => c.updateLayerProps((l) => l.clipped = !l.clipped),
            ),
            _actionChip(
              t,
              icon: Icons.opacity,
              label: tr(context, 'Alpha lock'),
              selected: active.alphaLock,
              onTap: () =>
                  c.updateLayerProps((l) => l.alphaLock = !l.alphaLock),
            ),
            _actionChip(
              t,
              icon: Icons.flip,
              label: tr(context, 'Flip H'),
              onTap: () => c.flipLayer(),
            ),
            _actionChip(
              t,
              icon: Icons.unfold_more,
              label: tr(context, 'Flip V'),
              onTap: () => c.flipLayer(horizontal: false),
            ),
            _actionChip(
              t,
              icon: Icons.content_copy,
              label: tr(context, 'Copy'),
              onTap: () {
                if (c.copySelection()) c.toast(tr(context, 'Copied'));
              },
            ),
            _actionChip(
              t,
              icon: Icons.layers_clear_outlined,
              label: tr(context, 'Clear'),
              onTap: _clearActive,
            ),
            _actionChip(
              t,
              icon: Icons.delete_outline,
              label: tr(context, 'Delete'),
              enabled: count > 1,
              danger: true,
              onTap: _deleteActive,
            ),
          ],
        ),
      ],
    );
  }

  Widget _list(PxTokens t, List<PaintLayer> layers, {required bool isNarrow}) {
    return ReorderableListView.builder(
      buildDefaultDragHandles: false,
      padding: const EdgeInsets.only(top: 2, bottom: 2),
      itemCount: layers.length,
      onReorderItem: (oldI, newI) {
        // Display order is top-first (reversed), so map back to doc space.
        widget.c.moveLayer(layers.length - 1 - oldI, layers.length - 1 - newI);
      },
      itemBuilder: (context, i) {
        final real = layers.length - 1 - i;
        return _row(
          context,
          t,
          layers[real],
          i,
          real,
          layers.length,
          isNarrow: isNarrow,
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.c,
      builder: (context, _) {
        final t = Px.of(context);
        final layers = widget.c.doc.layers;
        return IbisWindow(
          title: '${tr(context, 'Layers')} (${layers.length})',
          onClose: widget.onClose,
          onDrag: widget.onDrag,
          padding: const EdgeInsets.fromLTRB(10, 6, 10, 10),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final isNarrow = constraints.maxWidth < 320;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _headerActions(t),
                  const SizedBox(height: 8),
                  Expanded(
                    child: _list(t, layers, isNarrow: isNarrow),
                  ),
                  const SizedBox(height: 8),
                  _bottom(t),
                ],
              );
            },
          ),
        );
      },
    );
  }
}
