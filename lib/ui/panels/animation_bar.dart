import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../core/raster.dart';
import '../../engine/document.dart';
import '../../state/editor_controller.dart';
import '../glass.dart';
import '../l10n.dart';
import '../theme.dart';

class AnimationBar extends StatefulWidget {
  const AnimationBar({super.key, required this.c, this.onClose});

  final EditorController c;
  final VoidCallback? onClose;

  @override
  State<AnimationBar> createState() => _AnimationBarState();
}

class _Thumb {
  _Thumb(this.key, this.raster);

  final int key;
  final Raster raster;
  ui.Image? image;
}

class _AnimationBarState extends State<AnimationBar> {
  final Map<int, _Thumb> _thumbs = {};
  int _frameCount = -1;
  bool _collapsed = false;

  EditorController get c => widget.c;

  @override
  void dispose() {
    for (final t in _thumbs.values) {
      t.image?.dispose();
    }
    _thumbs.clear();
    super.dispose();
  }

  void _disposeLater(List<_Thumb> thumbs) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final t in thumbs) {
        t.image?.dispose();
      }
    });
  }

  // controller.composite only handles the active frame; thumbnails need any frame.
  // Downsample each layer to thumbnail dimensions first so large canvases
  // (e.g. 2048x2048) never composite millions of pixels on the UI thread.
  Raster _compositeThumb(Frame f, int tw, int th) {
    final out = Raster(tw, th);
    final layers = f.layers;
    final downsampled = List<Raster?>.filled(layers.length, null);

    Raster layerThumb(int idx) {
      final cached = downsampled[idx];
      if (cached != null) return cached;
      final r = layers[idx].raster;
      final scaled = (r.width == tw && r.height == th) ? r : r.resized(tw, th);
      downsampled[idx] = scaled;
      return scaled;
    }

    for (var i = 0; i < layers.length; i++) {
      final l = layers[i];
      if (!l.visible) continue;
      final src = layerThumb(i);
      if (l.clipped && i > 0) {
        final below = layerThumb(i - 1);
        final tmp = below.clone();
        tmp.composite(src, opacity: l.opacity, mode: l.blend);
        for (var p = 3; p < tmp.bytes.length; p += 4) {
          tmp.bytes[p] = (tmp.bytes[p] * below.bytes[p] / 255).round();
        }
        out.composite(tmp);
      } else {
        out.composite(src, opacity: l.opacity, mode: l.blend);
      }
    }
    return out;
  }

  _Thumb _thumbFor(int index) {
    final f = c.doc.frames[index];
    // Include doc dimensions, layer versions, count, and visual properties so
    // adding/editing/toggling layers invalidates the cached thumbnail.
    final key = Object.hashAll([
      c.doc.width,
      c.doc.height,
      for (final l in f.layers)
        Object.hash(l.id, l.version, l.visible, l.opacity, l.blend, l.clipped),
    ]);
    final cached = _thumbs[index];
    if (cached != null && cached.key == key) return cached;
    if (cached != null) _disposeLater([cached]);
    final maxSide = math.max(1, math.max(c.doc.width, c.doc.height));
    final scale = 64 / maxSide;
    final tw = math.max(1, (c.doc.width * scale).round());
    final th = math.max(1, (c.doc.height * scale).round());
    final thumb = _compositeThumb(f, tw, th);
    final entry = _Thumb(key, thumb);
    _thumbs[index] = entry;
    thumb.toUiImage().then((image) {
      if (!mounted || _thumbs[index] != entry) {
        image.dispose();
        return;
      }
      setState(() => entry.image = image);
    });
    return entry;
  }

  Widget _header(BuildContext context) {
    final t = Px.of(context);
    final count = c.doc.frames.length;
    final hasClose = widget.onClose != null;
    final title = count > 1
        ? '${tr(context, 'Animation')} ($count)'
        : tr(context, 'Animation');
    return Row(
      mainAxisSize: _collapsed ? MainAxisSize.min : MainAxisSize.max,
      children: [
        Icon(Icons.animation, size: 16, color: t.muted),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Px.body(context, 13, weight: FontWeight.w600),
          ),
        ),
        if (!_collapsed) const Spacer() else const SizedBox(width: 8),
        SizedBox(
          width: 44,
          height: 44,
          child: IconButton(
            padding: EdgeInsets.zero,
            tooltip: hasClose
                ? tr(context, 'Close')
                : tr(context, 'Animation'),
            icon: Icon(
              hasClose
                  ? Icons.close
                  : (_collapsed
                      ? Icons.keyboard_arrow_up_rounded
                      : Icons.keyboard_arrow_down_rounded),
              size: 20,
              color: t.text,
            ),
            onPressed: hasClose
                ? widget.onClose
                : () => setState(() => _collapsed = !_collapsed),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: c,
      builder: (context, _) {
        if (_frameCount != c.doc.frames.length) {
          // Adding/removing frames shifts indices; cached thumbs would show
          // the wrong frame.
          _frameCount = c.doc.frames.length;
          _disposeLater(_thumbs.values.toList());
          _thumbs.clear();
        }
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: GlassPanel(
              radius: Px.radiusCard,
              padding: EdgeInsets.symmetric(
                  horizontal: 14, vertical: _collapsed ? 6 : 10),
              child: _collapsed
                  ? _header(context)
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _header(context),
                        const SizedBox(height: 6),
                        c.doc.frames.length == 1
                            ? _enterAnimation(context)
                            : _strip(context),
                      ],
                    ),
            ),
          ),
        );
      },
    );
  }

  Widget _enterAnimation(BuildContext context) => Center(
        child: Tooltip(
          message: tr(context, 'Animation'),
          child: PxPill(
            label: tr(context, 'Animation'),
            icon: Icons.animation,
            onTap: c.addFrame,
          ),
        ),
      );

  Widget _strip(BuildContext context) {
    final frames = SizedBox(
      height: 96,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        itemCount: c.doc.frames.length,
        itemBuilder: (context, i) => _frameTile(context, i),
      ),
    );
    final controls = Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        GlassCircle(
          icon: Icons.add,
          size: 44,
          iconSize: 18,
          tooltip: tr(context, 'Add frame'),
          onTap: c.addFrame,
        ),
        GlassCircle(
          icon: Icons.content_copy,
          size: 44,
          iconSize: 16,
          tooltip: tr(context, 'Duplicate'),
          onTap: c.duplicateFrame,
        ),
        GlassCircle(
          icon: Icons.delete_outline,
          size: 44,
          iconSize: 18,
          tooltip: tr(context, 'Delete'),
          onTap: c.deleteFrame,
        ),
        GlassCircle(
          icon: c.playing ? Icons.stop : Icons.play_arrow,
          size: 44,
          iconSize: 18,
          selected: c.playing,
          tooltip: tr(context, c.playing ? 'Stop' : 'Play'),
          onTap: c.togglePlayback,
        ),
        GlassCircle(
          icon: Icons.layers_outlined,
          size: 44,
          iconSize: 18,
          selected: c.onionSkin,
          tooltip: tr(context, 'Onion skin'),
          onTap: () {
            c.onionSkin = !c.onionSkin;
            c.notify();
          },
        ),
        SizedBox(
          width: 168,
          child: PxSlider(
            label: tr(context, 'FPS'),
            value: c.fps,
            min: 1,
            max: 24,
            onChanged: (v) {
              c.fps = v.round().toDouble();
              c.notify();
            },
          ),
        ),
      ],
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 600) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [frames, const SizedBox(height: 10), controls],
          );
        }
        return Row(
          children: [
            Expanded(child: frames),
            const SizedBox(width: 14),
            ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: math.max(180.0, constraints.maxWidth * 0.55),
              ),
              child: controls,
            ),
          ],
        );
      },
    );
  }

  Widget _frameTile(BuildContext context, int i) {
    final t = Px.of(context);
    final active = i == c.doc.frameIndex;
    final thumb = _thumbFor(i);
    return Padding(
      padding: const EdgeInsets.only(right: 10),
      child: Tooltip(
        message: '${tr(context, 'Frame')} ${i + 1}',
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            onTap: () => c.gotoFrame(i),
            child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            width: 78,
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: active ? t.well : t.canvasBg,
              borderRadius: BorderRadius.circular(14),
              boxShadow: active
                  ? [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.12),
                        blurRadius: 10,
                        offset: const Offset(0, 2),
                      ),
                    ]
                  : null,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 64,
                  height: 64,
                  child: thumb.image != null
                      ? FittedBox(
                          fit: BoxFit.contain,
                          child: RawImage(image: thumb.image),
                        )
                      : null,
                ),
                const SizedBox(height: 2),
                Flexible(
                  child: Text(
                    '${i + 1}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Px.body(context, 9,
                        color: active ? t.text : t.muted),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
    );
  }
}