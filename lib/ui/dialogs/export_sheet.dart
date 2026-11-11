import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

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

// GIF encoding of many frames is heavy; keep it off the UI isolate.
Uint8List _encodeGifJob((List<Raster>, double) job) =>
    Exporter.encodeGif(job.$1, job.$2);

// controller.composite only handles the active frame; GIF needs every frame.
Raster _compositeFrame(Frame f, int w, int h, {bool white = false}) {
  final out = Raster(w, h);
  if (white) {
    for (var i = 0; i < out.bytes.length; i += 4) {
      out.bytes[i] = 255;
      out.bytes[i + 1] = 255;
      out.bytes[i + 2] = 255;
      out.bytes[i + 3] = 255;
    }
  }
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
    final bytes = c.composite(white: _white).encodePng();
    return Exporter.saveBytes(bytes, '${c.doc.name}.png');
  }

  Future<bool> _jpeg() async {
    final bytes = c.composite(white: true).encodeJpeg();
    return Exporter.saveBytes(bytes, '${c.doc.name}.jpg');
  }

  Future<bool> _gif() async {
    final frames = [
      for (final f in c.doc.frames)
        _compositeFrame(f, c.doc.width, c.doc.height, white: true),
    ];
    final bytes = await compute(_encodeGifJob, (frames, c.fps));
    return Exporter.saveBytes(bytes, '${c.doc.name}.gif');
  }

  Future<bool> _timelapse() async {
    if (c.timelapseFrames.isEmpty) {
      c.toast(tr(context, 'No timelapse frames yet'));
      return false;
    }
    final bytes = await compute(
        _encodeGifJob, (List<Raster>.of(c.timelapseFrames), c.fps));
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
        const SizedBox(height: 12),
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
            _pill('Export timelapse', Icons.timelapse_outlined,
                () => _run(_timelapse)),
            _pill('Save project', Icons.save_outlined, _saveProject),
          ],
        ),
      ],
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