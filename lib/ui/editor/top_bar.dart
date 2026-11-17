import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../state/editor_controller.dart';
import '../dialogs/crop_resize_dialog.dart';
import '../glass.dart';
import '../l10n.dart';
import '../theme.dart';
import 'ibis_chrome.dart';

class TopBar extends StatelessWidget {
  const TopBar({
    super.key,
    required this.c,
    required this.onBack,
    required this.onExport,
    required this.onImport,
    required this.onSettings,
    required this.onShowTab,
    this.compact = false,
  });

  final EditorController c;
  final VoidCallback onBack;
  final VoidCallback onExport;
  final VoidCallback onImport;
  final VoidCallback onSettings;
  final void Function(String tab) onShowTab;

  /// Phone layout: back, title, undo, redo and an overflow menu that holds
  /// the view controls (zoom, fit, rotate, mirror, grid).
  final bool compact;

  Widget _circle({
    required IconData icon,
    required String tooltip,
    required VoidCallback? onTap,
    bool selected = false,
    Color? color,
  }) {
    return MouseRegion(
      cursor: onTap != null ? SystemMouseCursors.click : SystemMouseCursors.basic,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
        child: GlassCircle(
          icon: icon,
          tooltip: tooltip,
          size: 44,
          selected: selected,
          onTap: onTap,
          color: color,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Px.of(context);
    final undo = _circle(
      icon: Icons.undo_rounded,
      tooltip: '${tr(context, 'Undo')} (Ctrl+Z)',
      onTap: c.undo.canUndo ? c.undoAction : null,
      color: c.undo.canUndo ? null : t.muted,
    );
    final redo = _circle(
      icon: Icons.redo_rounded,
      tooltip: '${tr(context, 'Redo')} (Ctrl+Y)',
      onTap: c.undo.canRedo ? c.redoAction : null,
      color: c.undo.canRedo ? null : t.muted,
    );
    final more = _circle(
      icon: Icons.more_horiz_rounded,
      tooltip: tr(context, 'More'),
      onTap: () => _menu(context),
    );
    final back = _circle(
      icon: Icons.arrow_back_rounded,
      tooltip: tr(context, 'Gallery'),
      onTap: onBack,
    );
    final title = Tooltip(
      message: tr(context, 'Rename'),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => _rename(context),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
            child: Align(
              alignment: Alignment.centerLeft,
              widthFactor: compact ? null : 1.0,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Text(
                  c.doc.name,
                  overflow: TextOverflow.ellipsis,
                  style: Px.body(context, 14, weight: FontWeight.w600),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    if (compact) {
      return GlassPanel(
        radius: 999,
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
        child: Row(
          children: [
            back,
            const SizedBox(width: 4),
            Expanded(child: title),
            const SizedBox(width: 4),
            undo,
            const SizedBox(width: 4),
            redo,
            const SizedBox(width: 4),
            more,
          ],
        ),
      );
    }

    return GlassPanel(
      radius: 999,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          back,
          const SizedBox(width: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 180),
            child: title,
          ),
          const SizedBox(width: 10),
          undo,
          const SizedBox(width: 6),
          redo,
          const SizedBox(width: 10),
          _circle(
            icon: Icons.remove_rounded,
            tooltip: tr(context, 'Zoom out'),
            onTap: () => c.zoomBy(1 / 1.2),
          ),
          const SizedBox(width: 4),
          Tooltip(
            message: tr(context, 'Fit to screen'),
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: c.fitView,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                  child: SizedBox(
                    width: 52,
                    height: 44,
                    child: Center(
                      child: Text(
                        '${(c.zoom * 100).round()}%',
                        textAlign: TextAlign.center,
                        style: Px.body(context, 12, color: t.muted),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 4),
          _circle(
            icon: Icons.add_rounded,
            tooltip: tr(context, 'Zoom in'),
            onTap: () => c.zoomBy(1.2),
          ),
          const SizedBox(width: 6),
          _circle(
            icon: Icons.fit_screen_rounded,
            tooltip: tr(context, 'Fit'),
            onTap: c.fitView,
          ),
          const SizedBox(width: 6),
          _circle(
            icon: Icons.rotate_90_degrees_cw_rounded,
            tooltip: tr(context, 'Rotate view'),
            onTap: () {
              c.rotation = (c.rotation + 15) % 360;
              c.notify();
            },
          ),
          const SizedBox(width: 6),
          _circle(
            icon: Icons.flip_rounded,
            tooltip: tr(context, 'Mirror view'),
            selected: c.mirror,
            onTap: () {
              c.mirror = !c.mirror;
              c.notify();
            },
          ),
          const SizedBox(width: 6),
          _circle(
            icon: Icons.grid_4x4_rounded,
            tooltip: tr(context, 'Grid'),
            selected: c.grid,
            onTap: () {
              c.grid = !c.grid;
              c.notify();
            },
          ),
          const SizedBox(width: 6),
          more,
        ],
      ),
    );
  }

  Future<void> _rename(BuildContext context) => showRenameDialog(context, c);

  void _menu(BuildContext context) {
    showPxSheet<void>(
      context,
      Material(
        type: MaterialType.transparency,
        child: Builder(
          builder: (sheetCtx) {
            final maxH = math.min(
              620.0,
              MediaQuery.sizeOf(sheetCtx).height * 0.78,
            );
            return ConstrainedBox(
              constraints: BoxConstraints(maxHeight: maxH),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (compact) ...[
                            _item(
                              sheetCtx,
                              Icons.fit_screen_rounded,
                              tr(sheetCtx, 'Fit'),
                              () {
                                Navigator.pop(sheetCtx);
                                c.fitView();
                              },
                            ),
                            _item(
                              sheetCtx,
                              Icons.add_rounded,
                              tr(sheetCtx, 'Zoom in'),
                              () {
                                Navigator.pop(sheetCtx);
                                c.zoomBy(1.2);
                              },
                            ),
                            _item(
                              sheetCtx,
                              Icons.remove_rounded,
                              tr(sheetCtx, 'Zoom out'),
                              () {
                                Navigator.pop(sheetCtx);
                                c.zoomBy(1 / 1.2);
                              },
                            ),
                            _item(
                              sheetCtx,
                              Icons.rotate_90_degrees_cw_rounded,
                              tr(sheetCtx, 'Rotate view'),
                              () {
                                Navigator.pop(sheetCtx);
                                c.rotation = (c.rotation + 15) % 360;
                                c.notify();
                              },
                            ),
                            _item(
                              sheetCtx,
                              Icons.flip_rounded,
                              tr(sheetCtx, 'Mirror view'),
                              () {
                                Navigator.pop(sheetCtx);
                                c.mirror = !c.mirror;
                                c.notify();
                              },
                            ),
                            _item(
                              sheetCtx,
                              Icons.grid_4x4_rounded,
                              tr(sheetCtx, 'Grid'),
                              () {
                                Navigator.pop(sheetCtx);
                                c.grid = !c.grid;
                                c.notify();
                              },
                            ),
                          ],
                          _item(
                            sheetCtx,
                            Icons.crop_rounded,
                            tr(sheetCtx, 'Crop & Resize'),
                            () async {
                              Navigator.pop(sheetCtx);
                              if (!context.mounted) return;
                              final res = await showCropResizeDialog(context, c);
                              if (res != null) {
                                c.resizeCanvas(
                                  res.width,
                                  res.height,
                                  resample: res.resample,
                                  align: res.align,
                                );
                              }
                            },
                          ),
                          _item(
                            sheetCtx,
                            Icons.image_rounded,
                            tr(sheetCtx, 'Import image'),
                            () {
                              Navigator.pop(sheetCtx);
                              onImport();
                            },
                          ),
                          _item(
                            sheetCtx,
                            Icons.ios_share_rounded,
                            tr(sheetCtx, 'Export'),
                            () {
                              Navigator.pop(sheetCtx);
                              onExport();
                            },
                          ),
                          _item(
                            sheetCtx,
                            Icons.tune_rounded,
                            tr(sheetCtx, 'Filters'),
                            () {
                              Navigator.pop(sheetCtx);
                              onShowTab('filters');
                            },
                          ),
                          _item(
                            sheetCtx,
                            Icons.animation_rounded,
                            tr(sheetCtx, 'Animation'),
                            () {
                              Navigator.pop(sheetCtx);
                              onShowTab('animation');
                            },
                          ),
                          _item(
                            sheetCtx,
                            Icons.save_rounded,
                            tr(sheetCtx, 'Save'),
                            () {
                              Navigator.pop(sheetCtx);
                              c.saveNow();
                              c.toast(tr(sheetCtx, 'Saved'));
                            },
                          ),
                          _item(
                            sheetCtx,
                            Icons.keyboard_rounded,
                            tr(sheetCtx, 'Keyboard Shortcuts'),
                            () {
                              Navigator.pop(sheetCtx);
                              if (!context.mounted) return;
                              showShortcutsDialog(context);
                            },
                          ),
                          _item(
                            sheetCtx,
                            Icons.settings_rounded,
                            tr(sheetCtx, 'Settings'),
                            () {
                              Navigator.pop(sheetCtx);
                              onSettings();
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerRight,
                    child: PxPill(
                      label: tr(sheetCtx, 'Close'),
                      filled: false,
                      onTap: () => Navigator.pop(sheetCtx),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _item(
    BuildContext context,
    IconData icon,
    String label,
    VoidCallback onTap,
  ) {
    final t = Px.of(context);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: ListTile(
        leading: Icon(icon, color: t.text, size: 20),
        title: Text(label, style: Px.body(context, 14)),
        onTap: onTap,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    );
  }
}
