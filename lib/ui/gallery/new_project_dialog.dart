import 'package:flutter/material.dart';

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
  static const int _customIndex = 7;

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
    if (_applyingPreset) return;
    if (_preset != _customIndex) setState(() => _preset = _customIndex);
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

  int _dim(TextEditingController controller, int fallback) =>
      (int.tryParse(controller.text.trim()) ?? fallback).clamp(16, 8192);

  void _create() {
    final w = _dim(_width, 2048);
    final h = _dim(_height, 2048);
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

  Widget _header(BuildContext context, PxTokens t) => Padding(
    padding: const EdgeInsets.fromLTRB(24, 20, 12, 12),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(tr(context, 'New canvas'), style: Px.display(context, 26)),
              const SizedBox(height: 4),
              Text(
                tr(context, 'Pick a size and a background.'),
                style: Px.body(context, 13, color: t.muted),
              ),
            ],
          ),
        ),
        IconButton(
          tooltip: tr(context, 'Cancel'),
          icon: Icon(Icons.close, color: t.muted),
          onPressed: () => Navigator.pop(context),
        ),
      ],
    ),
  );

  Widget _sizeGrid(BuildContext context, PxTokens t) => LayoutBuilder(
    builder: (context, c) {
      final cols = c.maxWidth >= 440 ? 3 : 2;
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

  Widget _dimensions(BuildContext context, PxTokens t, int w, int h) {
    final aspect = w / h;
    const box = 44.0;
    final previewW = aspect >= 1 ? box : box * aspect;
    final previewH = aspect >= 1 ? box / aspect : box;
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
                  PxField(
                    controller: _width,
                    keyboardType: TextInputType.number,
                    onSubmitted: (_) => _create(),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _fieldLabel(context, tr(context, 'Height')),
                  const SizedBox(height: 6),
                  PxField(
                    controller: _height,
                    keyboardType: TextInputType.number,
                    onSubmitted: (_) => _create(),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            SizedBox(
              width: box,
              height: box,
              child: Center(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeOutCubic,
                  width: previewW,
                  height: previewH,
                  decoration: BoxDecoration(
                    color: t.panel,
                    borderRadius: BorderRadius.circular(3),
                    border: Border.all(color: t.accent, width: 1.2),
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          tr(context, 'Each side from 16 to 8192 px.'),
          style: Px.body(context, 11, color: t.muted),
        ),
      ],
    );
  }

  Widget _footer(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(24, 14, 24, 18),
    child: Row(
      children: [
        PxPill(
          label: tr(context, 'Cancel'),
          filled: false,
          onTap: () => Navigator.pop(context),
        ),
        const Spacer(),
        PxPill(
          label: tr(context, 'Create'),
          icon: Icons.check,
          selected: true,
          onTap: _create,
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final t = Px.of(context);
    final w = _dim(_width, 2048);
    final h = _dim(_height, 2048);
    // Dialog provides the Material ancestor PxField needs. The body scrolls
    // while the header and footer stay pinned, so Create is always reachable.
    return Dialog(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 520,
          maxHeight: MediaQuery.sizeOf(context).height - 48,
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
                _header(context, t),
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(24, 4, 24, 20),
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
                        const SizedBox(height: 20),
                        _fieldLabel(context, tr(context, 'Size')),
                        const SizedBox(height: 8),
                        _sizeGrid(context, t),
                        const SizedBox(height: 20),
                        _fieldLabel(context, tr(context, 'Dimensions (px)')),
                        const SizedBox(height: 8),
                        _dimensions(context, t, w, h),
                        const SizedBox(height: 20),
                        _fieldLabel(context, tr(context, 'Background')),
                        const SizedBox(height: 8),
                        PxSegmented(
                          labels: [
                            tr(context, 'White'),
                            tr(context, 'Transparent'),
                          ],
                          index: _background,
                          onChanged: (i) => setState(() => _background = i),
                        ),
                      ],
                    ),
                  ),
                ),
                Divider(height: 1, color: t.panelBorder),
                _footer(context),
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
      color: selected ? t.accent.withValues(alpha: 0.12) : Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: selected ? t.accent : t.panelBorder),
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
