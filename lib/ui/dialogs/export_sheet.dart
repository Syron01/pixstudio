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
  return showPxSheet<void>(context, _ExportSheet(c: c), maxWidth: 520);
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
    out.bytes.fillRange(0, out.bytes.length, 255);
  }
  Raster? baseRaster;
  for (var i = 0; i < layers.length; i++) {
    final l = layers[i];
    final r = l.raster;
    if (!l.visible || r == null) {
      if (!l.clipped) baseRaster = null;
      continue;
    }
    if (l.clipped && i > 0) {
      // A clipped layer whose base is hidden must stay hidden, exactly like
      // the canvas renderer; never bake it unmasked.
      if (baseRaster != null) {
        out.composite(r, opacity: l.opacity, mode: l.blend, mask: baseRaster);
      }
      continue;
    }
    baseRaster = r;
    out.composite(r, opacity: l.opacity, mode: l.blend);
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
    final failed = tr(context, 'Export failed');
    setState(() => _busy = true);
    try {
      final ok = await job();
      if (ok) {
        c.toast(exported);
      } else {
        c.toast(failed);
      }
    } catch (_) {
      c.toast(failed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<bool> _png() async {
    final layers = _snapshotLayers(c.doc.layers);
    final bytes =
        await compute(_encodePngJob, (layers, c.doc.width, c.doc.height, _white));
    return Exporter.saveBytes(bytes, '${c.doc.name}.png', mimeType: 'image/png');
  }

  Future<bool> _jpeg() async {
    final layers = _snapshotLayers(c.doc.layers);
    final bytes =
        await compute(_encodeJpegJob, (layers, c.doc.width, c.doc.height));
    return Exporter.saveBytes(bytes, '${c.doc.name}.jpg', mimeType: 'image/jpeg');
  }

  Future<bool> _gif() async {
    final frames = [
      for (final f in c.doc.frames) _snapshotLayers(f.layers),
    ];
    final bytes = await compute(
        _encodeGifFramesJob, (frames, c.doc.width, c.doc.height, c.fps));
    return Exporter.saveBytes(bytes, '${c.doc.name}.gif', mimeType: 'image/gif');
  }

  Future<bool> _timelapse() async {
    if (c.timelapseFrames.isEmpty) {
      c.toast(tr(context, 'No timelapse frames yet'));
      return false;
    }
    final bytes = await compute(
        _encodeTimelapseJob, (List<Raster>.of(c.timelapseFrames), c.fps));
    return Exporter.saveBytes(bytes, '${c.doc.name}-timelapse.gif',
        mimeType: 'image/gif');
  }

  Future<void> _saveProject() async {
    if (_busy) return;
    final saved = tr(context, 'Saved');
    final failed = tr(context, 'Save failed');
    setState(() => _busy = true);
    try {
      final ok = await (c.saveNow() as dynamic);
      if (!mounted) return;
      if (ok != false) {
        c.toast(saved);
      } else {
        c.toast(failed);
      }
    } catch (_) {
      if (mounted) c.toast(failed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Px.of(context);
    final timelapseCount = c.timelapseFrames.length;
    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  tr(context, 'Export'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Px.display(context, 18, weight: FontWeight.w500),
                ),
              ),
              if (_busy) ...[
                SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: t.accent,
                  ),
                ),
                const SizedBox(width: 8),
              ],
              SizedBox(
                width: 44,
                height: 44,
                child: IconButton(
                  tooltip: tr(context, 'Close'),
                  onPressed: () => Navigator.pop(context),
                  padding: EdgeInsets.zero,
                  constraints:
                      const BoxConstraints.tightFor(width: 44, height: 44),
                  style: IconButton.styleFrom(
                    backgroundColor: t.well,
                    shape: const CircleBorder(),
                  ),
                  icon: Icon(Icons.close_rounded, color: t.text, size: 20),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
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
          const SizedBox(height: 8),
          Tooltip(
            message: tr(context, 'White background'),
            child: Material(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(10),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: _busy ? null : () => setState(() => _white = !_white),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 44),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            tr(context, 'White background'),
                            style: Px.body(context, 13),
                          ),
                        ),
                        Switch(
                          value: _white,
                          onChanged:
                              _busy ? null : (v) => setState(() => _white = v),
                          materialTapTargetSize: MaterialTapTargetSize.padded,
                          activeThumbColor: t.pill,
                          activeTrackColor: t.accent,
                          inactiveThumbColor: t.muted,
                          inactiveTrackColor: t.panel,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          LayoutBuilder(
            builder: (context, constraints) {
              final twoColumnAll = constraints.maxWidth >= 340;
              final pngBtn = _actionButton(
                'Export PNG',
                Icons.image_outlined,
                () => _run(_png),
              );
              final jpegBtn = _actionButton(
                'Export JPEG',
                Icons.photo_outlined,
                () => _run(_jpeg),
              );
              final gifBtn = _actionButton(
                'Export GIF',
                Icons.gif_box_outlined,
                () => _run(_gif),
              );
              final timelapseBtn = _actionButton(
                'Export timelapse',
                Icons.timelapse_outlined,
                () => _run(_timelapse),
                badge: timelapseCount,
              );
              final saveBtn = _actionButton(
                'Save project',
                Icons.save_outlined,
                _saveProject,
              );

              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Expanded(child: pngBtn),
                      const SizedBox(width: 8),
                      Expanded(child: jpegBtn),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (twoColumnAll)
                    Row(
                      children: [
                        Expanded(child: gifBtn),
                        const SizedBox(width: 8),
                        Expanded(child: timelapseBtn),
                      ],
                    )
                  else ...[
                    SizedBox(width: double.infinity, child: gifBtn),
                    const SizedBox(height: 8),
                    SizedBox(width: double.infinity, child: timelapseBtn),
                  ],
                  const SizedBox(height: 8),
                  SizedBox(width: double.infinity, child: saveBtn),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _infoItem(BuildContext context, IconData icon, String label) {
    final t = Px.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: t.muted),
        const SizedBox(width: 5),
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Px.body(context, 12, color: t.muted),
          ),
        ),
      ],
    );
  }

  Widget _actionButton(
    String key,
    IconData icon,
    VoidCallback onTap, {
    int? badge,
  }) {
    final t = Px.of(context);
    final label = tr(context, key);
    return Tooltip(
      message: label,
      child: Semantics(
        button: true,
        label: label,
        child: Material(
          color: t.pill,
          borderRadius: BorderRadius.circular(999),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: _busy ? null : onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(icon, size: 15, color: t.pillText),
                    const SizedBox(width: 7),
                    Flexible(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Px.body(
                          context,
                          13,
                          weight: FontWeight.w600,
                          color: t.pillText,
                        ),
                      ),
                    ),
                    if (badge != null) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 1),
                        decoration: BoxDecoration(
                          color: t.pillText.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          '$badge',
                          style: Px.body(
                            context,
                            10,
                            weight: FontWeight.w700,
                            color: t.pillText,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}