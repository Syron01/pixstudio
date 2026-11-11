import 'package:flutter/material.dart';

import '../../state/editor_controller.dart';
import '../glass.dart';
import '../l10n.dart';

class SliderDock extends StatelessWidget {
  const SliderDock({super.key, required this.c, this.vertical = false});

  final EditorController c;
  final bool vertical;

  @override
  Widget build(BuildContext context) {
    return GlassPanel(
      radius: 24,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: SizedBox(
        width: vertical ? 180 : 240,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            PxSlider(
              label: tr(context, 'Size'),
              value: c.brushSize,
              min: 1,
              max: 400,
              onChanged: (v) {
                c.brushSize = v;
                c.notify();
              },
            ),
            const SizedBox(height: 8),
            PxSlider(
              label: tr(context, 'Opacity'),
              value: c.brushOpacity,
              min: 0.01,
              max: 1,
              format: (v) => '${(v * 100).round()}%',
              onChanged: (v) {
                c.brushOpacity = v;
                c.notify();
              },
            ),
            const SizedBox(height: 8),
            PxSlider(
              label: tr(context, 'Stabilizer'),
              value: c.stabilizer.toDouble(),
              min: 0,
              max: 10,
              onChanged: (v) {
                c.stabilizer = v.round();
                c.notify();
              },
            ),
          ],
        ),
      ),
    );
  }
}