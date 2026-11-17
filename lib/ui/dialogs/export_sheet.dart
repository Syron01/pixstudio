import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../core/blend.dart';
import '../../core/raster.dart';
import '../../engine/document.dart';
import '../../platform/export.dart';
import '../../state/editor_controller.dart';
import '../glass.dart';
import '../l10n.dart';
import '../theme.dart';

Future<void> showExportSheet(BuildContext context, EditorController c) {
  return showPxSheet<void>(context, _ExportSheet(c: c));
}

class _LayerJob {
  const _LayerJob(
      this.raster, this.opacity, this.blend, this.clipped, this.visible);

  final Raster? raster;
  final double opacity;
  final PixBlend blend;
  final bool clipped;
  final bool visible;
}

List<_LayerJob> _snapshotLayers(List<PaintLayer> layers) {
  return [
    for (var i = 0; i < layers.length; i++)
      _LayerJob(
        (layers[i].visible ||
                (i + 1 < layers.length &&
                    layers[i + 1].visible &&
                    layers[i + 1].clipped))
            ? layers[i].raster
            : null,
        layers[i].opacity,
        layers[i].blend,
        layers[i].clipped,
        layers[i].visible,
      ),
  ];
}

// Keep compositing + image encoding off the UI isolate so large 2048x2048
// exports never freeze the spinner.
Raster _compositeLayers(List<_LayerJob> layers, int w, int h,
    {bool white = false}) {
  final out = Raster(w, h);
  if (white) {
    for (var i = 0; i < out.bytes.length; i += 4) {
      out.bytes[i] = 255;
      out.bytes[i + 1] = 255;
      out.bytes[i + 2] = 255;
      out.bytes[i + 3] = 255;
    }
  }
  for (var i = 0; i < layers.length; i++) {
    final l = layers[i];
    final r = l.raster;
    if (!l.visible || r == null) continue;
    if (l.clipped && i > 0) {
      final below = layers[i - 1].raster;
      if (below == null) continue;
      final tmp = below.clone();
      tmp.composite(r, opacity: l.opacity, mode: l.blend);
      for (var p = 3; p < tmp.bytes.length; p += 4) {
        tmp.bytes[p] = (tmp.bytes[p] * below.bytes[p] / 255).round();
      }
      out.composite(tmp);
    } else {
      out.composite(r, opacity: l.opacity, mode: l.blend);
    }
  }
  return out;
}

Uint8List _encodePngJob((List<_LayerJob>, int, int, bool) job) =>
    _compositeLayers(job.$1, job.$2, job.$3, white: job.$4).encodePng();

Uint8List _encodeJpegJob((List<_LayerJob>, int, int) job) =>
    _compositeLayers(job.$1, job.$2, job.$3, white: true).encodeJpeg();

Uint8List _encodeGifFramesJob((List<List<_LayerJob>>, int, int, double) job) {
  final frames = [
    for (final layers in job.$1)
      _compositeLayers(layers, job.$2, job.$3, white: true),
  ];
  return Exporter.encodeGif(frames, job.$4);
}

Uint8List _encodeTimelapseJob((List<Raster>, double) job) =>
    Exporter.encodeGif(job.$1, job.$2);

class _ExportSheet extends StatefulWidget {
  const _ExportSheet({required this.c});

  final EditorController c;

  @override
  State<_ExportSheet> createState() => _ExportSheetState();
}

class _ExportSheetState extends State<_ExportSheet> {
  bool _white = true;
  bool _busy = false;

  EditorController get c => widget.c;

  Future<void> _run(Future<bool> Function() job) async {
    if (_busy) return;
    final exported = tr(context, 'Exported');
    setState(() => _busy = true);
    try {
      final ok = await job();
      if (ok) c.toast(exported);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<bool> _png() async {
    final layers = _snapshotLayers(c.doc.layers);
    final bytes =
        await compute(_encodePngJob, (layers, c.doc.width, c.doc.height, _white));
    return Exporter.saveBytes(bytes, '${c.doc.name}.png');
  }

  Future<bool> _jpeg() async {
    final layers = _snapshotLayers(c.doc.layers);
    final bytes =
        await compute(_encodeJpegJob, (layers, c.doc.width, c.doc.height));
    return Exporter.saveBytes(bytes, '${c.doc.name}.jpg');
  }

  Future<bool> _gif() async {
    final frames = [
      for (final f in c.doc.frames) _snapshotLayers(f.layers),
    ];
    final bytes = await compute(
        _encodeGifFramesJob, (frames, c.doc.width, c.doc.height, c.fps));
    return Exporter.saveBytes(bytes, '${c.doc.name}.gif');
  }

  Future<bool> _timelapse() async {
    if (c.timelapseFrames.isEmpty) {
      c.toast(tr(context, 'No timelapse frames yet'));
      return false;
    }
    final bytes = await compute(
        _encodeTimelapseJob, (List<Raster>.of(c.timelapseFrames), c.fps));
    return Exporter.saveBytes(bytes, '${c.doc.name}-timelapse.gif');
  }

  Future<void> _saveProject() async {
    if (_busy) return;
    final saved = tr(context, 'Saved');
    setState(() => _busy = true);
    await c.saveNow();
    if (!mounted) return;
    c.toast(saved);
    setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final t = Px.of(context);
    final timelapseCount = c.timelapseFrames.length;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(tr(context, 'Export'),
                style: Px.display(context, 18, weight: FontWeight.w500)),
            const Spacer(),
            if (_busy)
              SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2, color: t.accent),
              ),
          ],
        ),
        const SizedBox(height: 10),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: t.well,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Wrap(
            spacing: 12,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _infoItem(
                context,
                Icons.aspect_ratio_outlined,
                '${c.doc.width} × ${c.doc.height} px',
              ),
              _infoItem(
                context,
                Icons.layers_outlined,
                '${c.doc.layers.length} ${tr(context, 'Layers')}',
              ),
              if (c.doc.frames.length > 1)
                _infoItem(
                  context,
                  Icons.movie_outlined,
                  '${c.doc.frames.length} ${tr(context, 'Frame')}',
                ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Tooltip(
          message: tr(context, 'White background'),
          child: Row(
            children: [
              Expanded(
                child: Text(tr(context, 'White background'),
                    style: Px.body(context, 13)),
              ),
              Switch(
                value: _white,
                onChanged:
                    _busy ? null : (v) => setState(() => _white = v),
                activeThumbColor: t.pill,
                activeTrackColor: t.accent,
                inactiveThumbColor: t.muted,
                inactiveTrackColor: t.panel,
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _pill('Export PNG', Icons.image_outlined, () => _run(_png)),
            _pill('Export JPEG', Icons.photo_outlined, () => _run(_jpeg)),
            _pill('Export GIF', Icons.gif_box_outlined, () => _run(_gif)),
            _timelapsePill(context, timelapseCount),
            _pill('Save project', Icons.save_outlined, _saveProject),
          ],
        ),
      ],
    );
  }

  Widget _infoItem(BuildContext context, IconData icon, String label) {
    final t = Px.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: t.muted),
        const SizedBox(width: 5),
        Text(label, style: Px.body(context, 12, color: t.muted)),
      ],
    );
  }

  Widget _timelapsePill(BuildContext context, int count) {
    final t = Px.of(context);
    final label = tr(context, 'Export timelapse');
    return Tooltip(
      message: label,
      child: Material(
        color: t.pill,
        borderRadius: BorderRadius.circular(999),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: _busy ? null : () => _run(_timelapse),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.timelapse_outlined, size: 14, color: t.pillText),
                const SizedBox(width: 8),
                Text(
                  label,
                  style: Px.body(context, 12,
                      weight: FontWeight.w600, color: t.pillText),
                ),
                const SizedBox(width: 6),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                  decoration: BoxDecoration(
                    color: t.pillText.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '$count',
                    style: Px.body(context, 10,
                        weight: FontWeight.w700, color: t.pillText),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _pill(String label, IconData icon, VoidCallback onTap) => Tooltip(
        message: tr(context, label),
        child: PxPill(
          label: tr(context, label),
          icon: icon,
          small: true,
          onTap: _busy ? null : onTap,
        ),
      );
}