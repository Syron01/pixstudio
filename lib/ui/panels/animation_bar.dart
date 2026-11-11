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
  const AnimationBar({super.key, required this.c});

  final EditorController c;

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
  Raster _compositeFrame(Frame f) {
    final out = Raster(c.doc.width, c.doc.height);
    final layers = f.layers;
    for (var i = 0; i < layers.length; i++) {
      final l = layers[i];
      if (!l.visible) continue;
      if (l.clipped && i > 0) {
        final below = layers[i - 1];
        final tmp = below.raster.clone();
        tmp.composite(l.raster, opacity: l.opacity, mode: l.blend);
        for (var p = 3; p < tmp.bytes.length; p += 4) {
          tmp.bytes[p] = (tmp.bytes[p] * below.raster.bytes[p] / 255).round();
        }
        out.composite(tmp);
      } else {
        out.composite(l.raster, opacity: l.opacity, mode: l.blend);
      }
    }
    return out;
  }

  _Thumb _thumbFor(int index) {
    final f = c.doc.frames[index];
    var sum = 0;
    for (final l in f.layers) {
      sum += l.version;
    }
    // Layer count is folded in: a fresh layer starts at version 0, so the sum
    // alone would not invalidate the cache when one is added.
    final key = sum * 31 + f.layers.length;
    final cached = _thumbs[index];
    if (cached != null && cached.key == key) return cached;
    if (cached != null) _disposeLater([cached]);
    final comp = _compositeFrame(f);
    final scale = 64 / math.max(comp.width, comp.height);
    final thumb = comp.resized(
      math.max(1, (comp.width * scale).round()),
      math.max(1, (comp.height * scale).round()),
    );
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
        return GlassPanel(
          radius: Px.radiusCard,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: c.doc.frames.length == 1
              ? _enterAnimation(context)
              : _strip(context),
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
          size: 38,
          iconSize: 18,
          tooltip: tr(context, 'Add frame'),
          onTap: c.addFrame,
        ),
        GlassCircle(
          icon: Icons.content_copy,
          size: 38,
          iconSize: 16,
          tooltip: tr(context, 'Duplicate'),
          onTap: c.duplicateFrame,
        ),
        GlassCircle(
          icon: Icons.delete_outline,
          size: 38,
          iconSize: 18,
          tooltip: tr(context, 'Delete'),
          onTap: c.deleteFrame,
        ),
        GlassCircle(
          icon: c.playing ? Icons.stop : Icons.play_arrow,
          size: 38,
          iconSize: 18,
          selected: c.playing,
          tooltip: tr(context, c.playing ? 'Stop' : 'Play'),
          onTap: c.togglePlayback,
        ),
        GlassCircle(
          icon: Icons.layers_outlined,
          size: 38,
          iconSize: 18,
          selected: c.onionSkin,
          tooltip: tr(context, 'Onion skin'),
          onTap: () {
            c.onionSkin = !c.onionSkin;
            c.notify();
          },
        ),
        SizedBox(
          width: 96,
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
        if (constraints.maxWidth < 620) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [frames, const SizedBox(height: 10), controls],
          );
        }
        return Row(
          children: [
            Expanded(child: frames),
            const SizedBox(width: 14),
            controls,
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
        child: GestureDetector(
          onTap: () => c.gotoFrame(i),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            width: 78,
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: t.canvasBg,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: active ? t.accent : t.panelBorder,
                width: active ? 2 : 1,
              ),
              boxShadow: active
                  ? [
                      BoxShadow(
                        color: t.glow.withValues(alpha: 0.35),
                        blurRadius: 12,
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
                Text(
                  '${i + 1}',
                  style: Px.body(context, 9,
                      color: active ? t.text : t.muted),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}