import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../core/blend.dart';
import '../../engine/document.dart';
import '../../state/editor_controller.dart';
import '../glass.dart';
import '../l10n.dart';
import '../theme.dart';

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

  Future<void> _rename(int realIndex) async {
    final c = widget.c;
    c.setActiveLayer(realIndex);
    final ctrl = TextEditingController(text: c.doc.activeLayer.name);
    final result = await showPxDialog<String>(
      context,
      Builder(builder: (ctx) {
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(tr(ctx, 'Rename'),
                style: Px.display(ctx, 16, weight: FontWeight.w600)),
            const SizedBox(height: 12),
            PxField(
              controller: ctrl,
              hint: tr(ctx, 'Name'),
              autofocus: true,
              onSubmitted: (v) => Navigator.pop(ctx, v),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                PxPill(
                  label: tr(ctx, 'Cancel'),
                  filled: false,
                  small: true,
                  onTap: () => Navigator.pop(ctx),
                ),
                const SizedBox(width: 8),
                PxPill(
                  label: tr(ctx, 'Apply'),
                  small: true,
                  onTap: () => Navigator.pop(ctx, ctrl.text),
                ),
              ],
            ),
          ],
        );
      }),
    );
    ctrl.dispose();
    if (!mounted || result == null) return;
    final name = result.trim();
    if (name.isNotEmpty) c.renameLayer(name);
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
            const SizedBox(height: 10),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 380),
              child: ListView(
                shrinkWrap: true,
                padding: EdgeInsets.zero,
                children: [
                  for (final m in PixBlend.values)
                    Material(
                      color: Colors.transparent,
                      borderRadius: BorderRadius.circular(14),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => Navigator.pop(ctx, m),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 10),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  _blendName(ctx, m),
                                  style: Px.body(ctx, 13,
                                      weight: m == current
                                          ? FontWeight.w700
                                          : FontWeight.w400,
                                      color: m == current ? t.accent : t.text),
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
              ),
            ),
          ],
        );
      }),
    );
    if (!mounted || picked == null) return;
    c.updateLayerProps((l) => l.blend = picked);
  }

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
          size: 38,
          iconSize: 18,
          tooltip: tr(context, 'Add layer'),
          onTap: widget.c.addLayer,
        ),
      ],
    );
  }

  Widget _thumbWidget(PaintLayer l, PxTokens t) {
    return Opacity(
      opacity: l.visible ? 1 : 0.4,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: SizedBox(
          width: 44,
          height: 44,
          child: ColoredBox(
            color: t.canvasBg,
            child: FutureBuilder<ui.Image>(
              future: _thumb(l),
              builder: (context, snap) {
                final img = snap.data;
                if (img == null) return const SizedBox.shrink();
                return RawImage(
                    image: img, width: 44, height: 44, fit: BoxFit.contain);
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _row(BuildContext context, PxTokens t, PaintLayer l, int displayIndex,
      int realIndex) {
    final c = widget.c;
    final active = c.doc.frame.activeIndex == realIndex;
    return Padding(
      key: ObjectKey(l),
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => c.setActiveLayer(realIndex),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            decoration: BoxDecoration(
              color: active
                  ? t.accent.withValues(alpha: 0.08)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                  color: active ? t.accent : Colors.transparent, width: 1.2),
            ),
            child: Row(
              children: [
                ReorderableDragStartListener(
                  index: displayIndex,
                  child: MouseRegion(
                    cursor: SystemMouseCursors.grab,
                    child: Icon(Icons.drag_indicator, size: 18, color: t.muted),
                  ),
                ),
                const SizedBox(width: 4),
                _thumbWidget(l, t),
                const SizedBox(width: 10),
                Expanded(
                  child: Tooltip(
                    message: tr(context, 'Rename'),
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => _rename(realIndex),
                      child: Text(
                        l.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Px.body(context, 13,
                            weight: active ? FontWeight.w700 : FontWeight.w500),
                      ),
                    ),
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
      ),
    );
  }

  Widget _chip(BuildContext context, String label, IconData icon, bool selected,
      VoidCallback onTap) {
    return PxPill(
        label: label, icon: icon, small: true, selected: selected, onTap: onTap);
  }

  Widget _controls(BuildContext context, PxTokens t) {
    final c = widget.c;
    final active = c.doc.activeLayer;
    final index = c.doc.frame.activeIndex;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 10),
        Text(
          active.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Px.body(context, 11, color: t.muted),
        ),
        const SizedBox(height: 8),
        PxSlider(
          value: active.opacity,
          min: 0,
          max: 1,
          label: tr(context, 'Opacity'),
          format: (v) => '${(v * 100).round()}%',
          onChanged: (v) => c.updateLayerProps((l) => l.opacity = v),
        ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: Tooltip(
            message: tr(context, 'Blend mode'),
            child: PxPill(
              label: _blendName(context, active.blend),
              icon: Icons.gradient,
              filled: false,
              small: true,
              onTap: _pickBlend,
            ),
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _chip(
                context,
                tr(context, 'Alpha lock'),
                Icons.opacity,
                active.alphaLock,
                () => c.updateLayerProps((l) => l.alphaLock = !l.alphaLock)),
            _chip(
                context,
                tr(context, 'Clipping'),
                Icons.layers_outlined,
                active.clipped,
                () => c.updateLayerProps((l) => l.clipped = !l.clipped)),
            _chip(
                context,
                tr(context, 'Lock'),
                active.locked ? Icons.lock : Icons.lock_open,
                active.locked,
                () => c.updateLayerProps((l) => l.locked = !l.locked)),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            GlassCircle(
              icon: Icons.copy_all,
              size: 40,
              iconSize: 18,
              tooltip: tr(context, 'Duplicate'),
              onTap: c.duplicateLayer,
            ),
            const SizedBox(width: 10),
            GlassCircle(
              icon: Icons.merge_type,
              size: 40,
              iconSize: 18,
              tooltip: tr(context, 'Merge down'),
              onTap: index > 0 ? c.mergeDown : null,
            ),
            const SizedBox(width: 10),
            GlassCircle(
              icon: Icons.delete_outline,
              size: 40,
              iconSize: 18,
              color: t.danger,
              tooltip: tr(context, 'Delete'),
              onTap: c.doc.layers.length > 1 ? c.deleteLayer : null,
            ),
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
        return LayoutBuilder(builder: (context, box) {
          final compact = MediaQuery.sizeOf(context).width < 600 ||
              !box.maxHeight.isFinite;
          final list = ReorderableListView.builder(
            shrinkWrap: compact,
            physics: compact ? const NeverScrollableScrollPhysics() : null,
            buildDefaultDragHandles: false,
            padding: const EdgeInsets.only(top: 10, bottom: 4),
            itemCount: layers.length,
            onReorderItem: (oldI, newI) {
              // Display order is top-first (reversed), so map back to doc space.
              c.moveLayer(layers.length - 1 - oldI, layers.length - 1 - newI);
            },
            itemBuilder: (context, i) {
              final real = layers.length - 1 - i;
              return _row(context, t, layers[real], i, real);
            },
          );
          final header = _header(context, t, layers.length);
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
                  children: [header, list, controls],
                ),
              ),
            );
          } else {
            body = Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [header, Expanded(child: list), controls],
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