import 'package:flutter/material.dart';

import '../../core/raster.dart';
import '../../engine/document.dart';
import '../glass.dart';
import '../l10n.dart';
import '../theme.dart';

class NewProjectDialog extends StatefulWidget {
  const NewProjectDialog({super.key});

  @override
  State<NewProjectDialog> createState() => _NewProjectDialogState();
}

class _Preset {
  const _Preset(this.label, this.width, this.height);

  final String label;
  final int width;
  final int height;
}

const List<_Preset> _presets = [
  _Preset('Square', 2048, 2048),
  _Preset('HD', 1920, 1080),
  _Preset('Portrait', 1080, 1920),
  _Preset('A4', 2480, 3508),
];

class _NewProjectDialogState extends State<NewProjectDialog> {
  final TextEditingController _name = TextEditingController(text: 'Untitled');
  final TextEditingController _width = TextEditingController(text: '2048');
  final TextEditingController _height = TextEditingController(text: '2048');
  int _preset = 0;
  int _background = 0;
  bool _applyingPreset = false;

  @override
  void initState() {
    super.initState();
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
    setState(() => _preset = _presets.length);
  }

  void _applyPreset(int i) {
    _applyingPreset = true;
    if (i < _presets.length) {
      _width.text = _presets[i].width.toString();
      _height.text = _presets[i].height.toString();
    }
    _applyingPreset = false;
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
          layers: [
            PaintLayer(id: 'base', name: 'Layer 1', raster: raster),
          ],
        ),
      ],
    );
    final id = DateTime.now().microsecondsSinceEpoch.toString();
    Navigator.pop(context, (doc, id));
  }

  Widget _label(BuildContext context, String text) => Text(
        text,
        style: Px.body(context, 11,
            weight: FontWeight.w700, color: Px.of(context).muted),
      );

  @override
  Widget build(BuildContext context) {
    final t = Px.of(context);
    final w = _dim(_width, 2048);
    final h = _dim(_height, 2048);
    final aspect = w / h;
    final previewW = aspect >= 1 ? 52.0 : 52.0 * aspect;
    final previewH = aspect >= 1 ? 52.0 / aspect : 52.0;
    // showPxDialog provides no Material ancestor; PxField requires one.
    return Material(
      color: Colors.transparent,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height - 96,
        ),
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(tr(context, 'New project'),
                    style: Px.display(context, 24)),
                const SizedBox(height: 18),
                _label(context, tr(context, 'Name')),
                const SizedBox(height: 6),
                PxField(
                  controller: _name,
                  hint: tr(context, 'Name'),
                  autofocus: true,
                  onSubmitted: (_) => _create(),
                ),
                const SizedBox(height: 16),
                _label(context, tr(context, 'Size')),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (var i = 0; i < _presets.length; i++)
                      Tooltip(
                        message:
                            '${_presets[i].width} × ${_presets[i].height}',
                        child: PxPill(
                          label: tr(context, _presets[i].label),
                          small: true,
                          filled: false,
                          selected: _preset == i,
                          onTap: () => _applyPreset(i),
                        ),
                      ),
                    PxPill(
                      label: tr(context, 'Custom'),
                      small: true,
                      filled: false,
                      selected: _preset == _presets.length,
                      onTap: () => _applyPreset(_presets.length),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _label(context, tr(context, 'Width')),
                          const SizedBox(height: 6),
                          PxField(
                            controller: _width,
                            keyboardType: TextInputType.number,
                            onSubmitted: (_) => _create(),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _label(context, tr(context, 'Height')),
                          const SizedBox(height: 6),
                          PxField(
                            controller: _height,
                            keyboardType: TextInputType.number,
                            onSubmitted: (_) => _create(),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    SizedBox(
                      width: 56,
                      height: 74,
                      child: Center(
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 250),
                          curve: Curves.easeOutCubic,
                          width: previewW,
                          height: previewH,
                          decoration: BoxDecoration(
                            color: t.panel,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: t.accent.withValues(alpha: 0.6),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                _label(context, tr(context, 'Background')),
                const SizedBox(height: 8),
                PxSegmented(
                  labels: [tr(context, 'White'), tr(context, 'Transparent')],
                  index: _background,
                  onChanged: (i) => setState(() => _background = i),
                ),
                const SizedBox(height: 22),
                Row(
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
              ],
            ),
          ),
        ),
      ),
    );
  }
}