import 'package:flutter/material.dart';

import '../../state/editor_controller.dart';
import '../glass.dart';
import '../l10n.dart';
import '../theme.dart';

class TopBar extends StatelessWidget {
  const TopBar({
    super.key,
    required this.c,
    required this.onBack,
    required this.onExport,
    required this.onImport,
    required this.onSettings,
    required this.onShowTab,
  });

  final EditorController c;
  final VoidCallback onBack;
  final VoidCallback onExport;
  final VoidCallback onImport;
  final VoidCallback onSettings;
  final void Function(String tab) onShowTab;

  @override
  Widget build(BuildContext context) {
    final t = Px.of(context);
    return GlassPanel(
      radius: 999,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          GlassCircle(
            icon: Icons.arrow_back_rounded,
            tooltip: tr(context, 'Gallery'),
            size: 38,
            onTap: onBack,
          ),
          const SizedBox(width: 8),
          GestureDetector(
            onTap: () => _rename(context),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 180),
              child: Text(
                c.doc.name,
                overflow: TextOverflow.ellipsis,
                style: Px.body(context, 14, weight: FontWeight.w600),
              ),
            ),
          ),
          const SizedBox(width: 12),
          GlassCircle(
            icon: Icons.undo_rounded,
            tooltip: '${tr(context, 'Undo')} (Ctrl+Z)',
            size: 38,
            onTap: c.undo.canUndo ? c.undoAction : null,
            color: c.undo.canUndo ? null : t.muted,
          ),
          const SizedBox(width: 6),
          GlassCircle(
            icon: Icons.redo_rounded,
            tooltip: '${tr(context, 'Redo')} (Ctrl+Y)',
            size: 38,
            onTap: c.undo.canRedo ? c.redoAction : null,
            color: c.undo.canRedo ? null : t.muted,
          ),
          const SizedBox(width: 12),
          GlassCircle(
            icon: Icons.remove_rounded,
            tooltip: tr(context, 'Zoom'),
            size: 38,
            onTap: () => c.zoomBy(1 / 1.2),
          ),
          const SizedBox(width: 6),
          GestureDetector(
            onTap: c.fitView,
            child: SizedBox(
              width: 52,
              child: Text(
                '${(c.zoom * 100).round()}%',
                textAlign: TextAlign.center,
                style: Px.body(context, 12, color: t.muted),
              ),
            ),
          ),
          const SizedBox(width: 6),
          GlassCircle(
            icon: Icons.add_rounded,
            tooltip: tr(context, 'Zoom'),
            size: 38,
            onTap: () => c.zoomBy(1.2),
          ),
          const SizedBox(width: 6),
          GlassCircle(
            icon: Icons.fit_screen_rounded,
            tooltip: tr(context, 'Fit'),
            size: 38,
            onTap: c.fitView,
          ),
          const SizedBox(width: 6),
          GlassCircle(
            icon: Icons.rotate_90_degrees_cw_rounded,
            tooltip: tr(context, 'Rotate view'),
            size: 38,
            onTap: () {
              c.rotation = (c.rotation + 15) % 360;
              c.notify();
            },
          ),
          const SizedBox(width: 6),
          GlassCircle(
            icon: Icons.flip_rounded,
            tooltip: tr(context, 'Mirror view'),
            size: 38,
            selected: c.mirror,
            onTap: () {
              c.mirror = !c.mirror;
              c.notify();
            },
          ),
          const SizedBox(width: 6),
          GlassCircle(
            icon: Icons.grid_4x4_rounded,
            tooltip: tr(context, 'Grid'),
            size: 38,
            selected: c.grid,
            onTap: () {
              c.grid = !c.grid;
              c.notify();
            },
          ),
          const SizedBox(width: 6),
          GlassCircle(
            icon: Icons.more_horiz_rounded,
            tooltip: tr(context, 'Tools'),
            size: 38,
            onTap: () => _menu(context),
          ),
        ],
      ),
    );
  }

  void _rename(BuildContext context) {
    final controller = TextEditingController(text: c.doc.name);
    showPxDialog(
      context,
      Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(tr(context, 'Rename'), style: Px.display(context, 20)),
          const SizedBox(height: 12),
          PxField(controller: controller, autofocus: true),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              PxPill(
                label: tr(context, 'Save'),
                onTap: () {
                  c.doc.name = controller.text.trim().isEmpty
                      ? c.doc.name
                      : controller.text.trim();
                  c.notify();
                  Navigator.pop(context);
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _menu(BuildContext context) {
    showPxSheet(
      context,
      Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _item(context, Icons.image_rounded, tr(context, 'Import image'), () {
            Navigator.pop(context);
            onImport();
          }),
          _item(context, Icons.ios_share_rounded, tr(context, 'Export'), () {
            Navigator.pop(context);
            onExport();
          }),
          _item(context, Icons.tune_rounded, tr(context, 'Filters'), () {
            Navigator.pop(context);
            onShowTab('filters');
          }),
          _item(context, Icons.animation_rounded, tr(context, 'Animation'), () {
            Navigator.pop(context);
            onShowTab('animation');
          }),
          _item(context, Icons.save_rounded, tr(context, 'Save'), () {
            Navigator.pop(context);
            c.saveNow();
            c.toast(tr(context, 'Saved'));
          }),
          _item(context, Icons.settings_rounded, tr(context, 'Settings'), () {
            Navigator.pop(context);
            onSettings();
          }),
        ],
      ),
    );
  }

  Widget _item(BuildContext context, IconData icon, String label,
      VoidCallback onTap) {
    final t = Px.of(context);
    return ListTile(
      leading: Icon(icon, color: t.text, size: 20),
      title: Text(label, style: Px.body(context, 14)),
      onTap: onTap,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    );
  }
}