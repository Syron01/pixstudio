import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../core/blend.dart';
import '../../engine/document.dart';
import '../../state/editor_controller.dart';
import '../glass.dart';
import '../l10n.dart';
import '../theme.dart';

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

const double _rowExtent = 58;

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
  const LayersPanel({super.key, required this.c});

  final EditorController c;

  @override
  State<LayersPanel> createState() => _LayersPanelState();
}

class _LayersPanelState extends State<LayersPanel> {
  final Map<String, Future<ui.Image>> _thumbs = {};

  @override
  void dispose() {
    for (final f in _thumbs.values) {
      f.then((img) => img.dispose());
    }
    _thumbs.clear();
    super.dispose();
  }

  Future<ui.Image> _thumb(PaintLayer l) {
    // Raster identity is part of the key: duplicateLayer reuses the source id.
    final key = '${l.id}:${l.version}:${identityHashCode(l.raster)}';
    final hit = _thumbs[key];
    if (hit != null) return hit;
    final r = l.raster;
    final longest = math.max(r.width, r.height);
    // Decode a downscaled copy; premultiplying a full-res layer blocks the UI.
    final small = longest <= 96
        ? r
        : r.resized(math.max(1, (r.width * 96 / longest).round()),
            math.max(1, (r.height * 96 / longest).round()));
    final f = small.toUiImage();
    _thumbs[key] = f;
    if (_thumbs.length > 60) _thumbs.remove(_thumbs.keys.first);
    return f;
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

  Future<void> _addMenu() async {
    final choice = await showPxSheet<String>(
      context,
      Builder(builder: (ctx) {
        final t = Px.of(ctx);
        Widget row(IconData icon, String label, String value) {
          return Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(12),
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => Navigator.pop(ctx, value),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                child: Row(
                  children: [
                    Icon(icon, size: 18, color: t.text),
                    const SizedBox(width: 12),
                    Text(label, style: Px.body(ctx, 14, weight: FontWeight.w600)),
                  ],
                ),
              ),
            ),
          );
        }

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(tr(ctx, 'Add layer'),
                style: Px.display(ctx, 16, weight: FontWeight.w600)),
            const SizedBox(height: 8),
            row(Icons.add_box_outlined, tr(ctx, 'New layer'), 'new'),
            row(Icons.copy_all, tr(ctx, 'Duplicate layer'), 'duplicate'),
          ],
        );
      }),
      maxWidth: 340,
    );
    if (!mounted) return;
    if (choice == 'new') widget.c.addLayer();
    if (choice == 'duplicate') widget.c.duplicateLayer();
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

  Widget _header(BuildContext context, PxTokens t, int count) {
    return Row(
      children: [
        Text(tr(context, 'Layers'),
            style: Px.display(context, 18, weight: FontWeight.w600)),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(
            color: t.panel,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: t.panelBorder),
          ),
          child: Text('$count',
              style: Px.body(context, 11,
                  weight: FontWeight.w700, color: t.muted)),
        ),
        const Spacer(),
        GlassCircle(
          icon: Icons.add,
          size: 36,
          iconSize: 18,
          tooltip: tr(context, 'Add layer'),
          onTap: _addMenu,
        ),
      ],
    );
  }

  Widget _thumbWidget(PaintLayer l, PxTokens t) {
    return Opacity(
      opacity: l.visible ? 1 : 0.4,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: SizedBox(
          width: 40,
          height: 40,
          child: ColoredBox(
            color: t.canvasBg,
            child: FutureBuilder<ui.Image>(
              future: _thumb(l),
              builder: (context, snap) {
                final img = snap.data;
                if (img == null) return const SizedBox.shrink();
                return RawImage(
                    image: img, width: 40, height: 40, fit: BoxFit.contain);
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _stateIcon(IconData icon, PxTokens t) =>
      Padding(
        padding: const EdgeInsets.only(right: 4),
        child: Icon(icon, size: 11, color: t.muted),
      );

  Widget _row(BuildContext context, PxTokens t, PaintLayer l, int displayIndex,
      int realIndex) {
    final c = widget.c;
    final active = c.doc.frame.activeIndex == realIndex;
    final pct = '${(l.opacity * 100).round()}%';
    final subtitle = l.blend == PixBlend.normal
        ? pct
        : '${_blendName(context, l.blend)} · $pct';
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
          padding: const EdgeInsets.fromLTRB(4, 6, 6, 6),
          decoration: BoxDecoration(
            color: active ? t.accent.withValues(alpha: 0.08) : t.panel,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
                color: active ? t.accent : t.panelBorder,
                width: active ? 1.4 : 1),
          ),
          child: Row(
            children: [
              ReorderableDragStartListener(
                index: displayIndex,
                child: MouseRegion(
                  cursor: SystemMouseCursors.grab,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Icon(Icons.drag_indicator, size: 18, color: t.muted),
                  ),
                ),
              ),
              _thumbWidget(l, t),
              const SizedBox(width: 10),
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
                        if (l.clipped) _stateIcon(Icons.subdirectory_arrow_right, t),
                        if (l.alphaLock) _stateIcon(Icons.opacity, t),
                        if (l.locked) _stateIcon(Icons.lock, t),
                        Expanded(
                          child: Text(
                            subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Px.body(context, 10, color: t.muted),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              GlassCircle(
                icon: l.visible
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
                size: 30,
                iconSize: 15,
                color: l.visible ? null : t.muted,
                tooltip: tr(context, 'Visible'),
                onTap: () {
                  c.setActiveLayer(realIndex);
                  c.updateLayerProps((x) => x.visible = !x.visible);
                },
              ),
              const SizedBox(width: 4),
              GlassCircle(
                icon: l.locked ? Icons.lock : Icons.lock_open,
                size: 30,
                iconSize: 15,
                selected: l.locked,
                tooltip: tr(context, 'Lock'),
                onTap: () {
                  c.setActiveLayer(realIndex);
                  c.updateLayerProps((x) => x.locked = !x.locked);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _toggle(BuildContext context, String label, IconData icon,
      bool selected, VoidCallback onTap) {
    return PxPill(
        label: label, icon: icon, small: true, selected: selected, onTap: onTap);
  }

  Widget _actionButton(BuildContext context, PxTokens t, IconData icon,
      String tip, VoidCallback? onTap,
      {Color? color}) {
    final enabled = onTap != null;
    return GlassCircle(
      icon: icon,
      size: 38,
      iconSize: 17,
      tooltip: tip,
      color: enabled ? color : t.muted.withValues(alpha: 0.45),
      onTap: onTap,
    );
  }

  Widget _controls(BuildContext context, PxTokens t) {
    final c = widget.c;
    final active = c.doc.activeLayer;
    final index = c.doc.frame.activeIndex;
    final count = c.doc.layers.length;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 12),
        Divider(height: 1, color: t.panelBorder),
        const SizedBox(height: 12),
        Text(
          active.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Px.body(context, 12, weight: FontWeight.w700),
        ),
        const SizedBox(height: 10),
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
        const SizedBox(height: 10),
        Align(
          alignment: Alignment.centerLeft,
          child: PxPill(
            label: _blendName(context, active.blend),
            icon: Icons.gradient,
            filled: false,
            small: true,
            onTap: _pickBlend,
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            _toggle(
                context,
                tr(context, 'Visible'),
                active.visible ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                active.visible,
                () => c.updateLayerProps((l) => l.visible = !l.visible)),
            _toggle(
                context,
                tr(context, 'Lock'),
                active.locked ? Icons.lock : Icons.lock_open,
                active.locked,
                () => c.updateLayerProps((l) => l.locked = !l.locked)),
            _toggle(
                context,
                tr(context, 'Alpha lock'),
                Icons.opacity,
                active.alphaLock,
                () => c.updateLayerProps((l) => l.alphaLock = !l.alphaLock)),
            _toggle(
                context,
                tr(context, 'Clipping'),
                Icons.subdirectory_arrow_right,
                active.clipped,
                () => c.updateLayerProps((l) => l.clipped = !l.clipped)),
          ],
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _actionButton(context, t, Icons.copy_all, tr(context, 'Duplicate'),
                c.duplicateLayer),
            _actionButton(context, t, Icons.merge_type,
                tr(context, 'Merge down'), index > 0 ? c.mergeDown : null),
            _actionButton(context, t, Icons.layers_clear_outlined,
                tr(context, 'Clear'), _clearActive),
            _actionButton(context, t, Icons.delete_outline,
                tr(context, 'Delete'), count > 1 ? _deleteActive : null,
                color: t.danger),
          ],
        ),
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
        final layers = c.doc.layers;
        final compact = MediaQuery.sizeOf(context).width < 600;
        return LayoutBuilder(builder: (context, box) {
          // Size the list to its rows (no empty band); scroll past the cap.
          final cap = box.maxHeight.isFinite
              ? math.max(_rowExtent * 2.5, box.maxHeight * 0.42)
              : 320.0;
          final listHeight = math.min(layers.length * _rowExtent + 6, cap);
          final list = SizedBox(
            height: listHeight,
            child: ReorderableListView.builder(
              buildDefaultDragHandles: false,
              padding: const EdgeInsets.only(top: 10, bottom: 2),
              itemCount: layers.length,
              onReorderItem: (oldI, newI) {
                // Display order is top-first (reversed), so map back to doc space.
                c.moveLayer(
                    layers.length - 1 - oldI, layers.length - 1 - newI);
              },
              itemBuilder: (context, i) {
                final real = layers.length - 1 - i;
                return _row(context, t, layers[real], i, real);
              },
            ),
          );
          return GlassPanel(
            padding: EdgeInsets.all(compact ? 12 : 16),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _header(context, t, layers.length),
                  list,
                  _controls(context, t),
                ],
              ),
            ),
          );
        });
      },
    );
  }
}
