import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/material.dart';

import '../../platform/export.dart';
import '../../state/editor_controller.dart';
import '../dialogs/crop_resize_dialog.dart';
import '../glass.dart';
import '../l10n.dart';
import '../theme.dart';

typedef ToolSpec = (ToolType, IconData, String);

/// Every drawing tool with its icon and (localized) label. Tooltips double as
/// the labels the harness finds buttons by, so keep them stable.
List<ToolSpec> toolSpecs(BuildContext context) => [
  (ToolType.brush, CupertinoIcons.paintbrush_fill, tr(context, 'Brush')),
  (ToolType.eraser, Icons.cleaning_services_rounded, tr(context, 'Eraser')),
  (ToolType.smudge, CupertinoIcons.hand_point_right_fill, tr(context, 'Smudge')),
  (ToolType.fill, Icons.format_color_fill_rounded, tr(context, 'Fill')),
  (ToolType.picker, CupertinoIcons.eyedropper, tr(context, 'Eyedropper')),
  (ToolType.select, CupertinoIcons.wand_rays, tr(context, 'Selection')),
  (ToolType.lassoFill, Icons.gesture, tr(context, 'Lasso fill')),
  (ToolType.lassoEraser, Icons.cleaning_services_outlined,
      tr(context, 'Lasso eraser')),
  (ToolType.liquify, CupertinoIcons.drop_fill, tr(context, 'Liquify pen')),
  (ToolType.transform, Icons.transform_rounded, tr(context, 'Transform')),
  (ToolType.move, CupertinoIcons.move, tr(context, 'Move')),
  (ToolType.shape, CupertinoIcons.square_on_circle, tr(context, 'Shapes')),
  (ToolType.text, CupertinoIcons.textformat, tr(context, 'Text')),
  (ToolType.hand, CupertinoIcons.hand_draw_fill, tr(context, 'Hand')),
];

String fmtBrushSize(double v) =>
    v < 100 ? v.toStringAsFixed(1) : v.round().toString();

/// Round translucent button floating on the workspace, like the ibis top row.
/// Styled according to Apple Human Interface Design (Cupertino Pill Soft UI).
class IbisChip extends StatelessWidget {
  const IbisChip({
    super.key,
    required this.icon,
    required this.tooltip,
    this.onTap,
    this.selected = false,
    this.enabled = true,
    this.size = 40,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;
  final bool selected;
  final bool enabled;
  final double size;

  @override
  Widget build(BuildContext context) {
    final t = Px.of(context);
    final blended = Color.alphaBlend(t.chip, t.canvasBg);
    final fg = selected
        ? t.onAccent
        : bestOn(blended).withValues(alpha: enabled ? 1 : 0.35);
    final canTap = enabled && onTap != null;
    return Tooltip(
      message: tooltip,
      child: MouseRegion(
        cursor: canTap ? SystemMouseCursors.click : SystemMouseCursors.basic,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: canTap ? onTap : null,
          child: SizedBox(
            width: math.max(44.0, size),
            height: math.max(44.0, size),
            child: Center(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                width: size,
                height: size,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: selected ? t.accent : t.chip,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.06),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Icon(icon, size: size * 0.48, color: fg),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The ibis top row: undo / redo on the left, then the drawing aids. Packs from
/// the left and scrolls on very narrow screens.
class IbisTopChips extends StatelessWidget {
  const IbisTopChips({
    super.key,
    required this.c,
    required this.onTool,
    required this.onStabilizer,
    required this.onRuler,
    required this.onFx,
    required this.onReference,
    required this.onImport,
    required this.onMore,
    this.fxOpen = false,
  });

  final EditorController c;
  final ValueChanged<ToolType> onTool;
  final VoidCallback onStabilizer;
  final VoidCallback onRuler;
  final VoidCallback onFx;
  final VoidCallback onReference;
  final VoidCallback onImport;
  final VoidCallback onMore;
  final bool fxOpen;

  @override
  Widget build(BuildContext context) {
    final screenW = MediaQuery.sizeOf(context).width;
    final scroller = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 44),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        physics: const BouncingScrollPhysics(),
        child: Row(
          children: [
          IbisChip(
            icon: CupertinoIcons.arrow_counterclockwise,
            tooltip: '${tr(context, 'Undo')} (Ctrl+Z)',
            enabled: c.undo.canUndo,
            onTap: c.undoAction,
          ),
          IbisChip(
            icon: CupertinoIcons.arrow_clockwise,
            tooltip: '${tr(context, 'Redo')} (Ctrl+Y)',
            enabled: c.undo.canRedo,
            onTap: c.redoAction,
          ),
          const SizedBox(width: 6),
          IbisChip(
            icon: CupertinoIcons.arrow_left_right,
            tooltip: tr(context, 'Mirror canvas'),
            selected: c.mirror,
            onTap: () {
              c.mirror = !c.mirror;
              c.notify();
            },
          ),
          IbisChip(
            icon: CupertinoIcons.hand_raised_slash,
            tooltip: c.palmRejection
                ? tr(context, 'Stylus only')
                : tr(context, 'Finger drawing'),
            selected: c.palmRejection,
            onTap: () {
              c.palmRejection = !c.palmRejection;
              c.toast(c.palmRejection
                  ? tr(context, 'Palm rejection')
                  : tr(context, 'Finger drawing'));
              c.notify();
            },
          ),
          IbisChip(
            icon: CupertinoIcons.slider_horizontal_3,
            tooltip: tr(context, 'Stabilizer'),
            selected: c.stabilizer > 0,
            onTap: onStabilizer,
          ),
          IbisChip(
            icon: CupertinoIcons.wand_rays,
            tooltip: tr(context, 'Selection'),
            selected: c.tool == ToolType.select,
            onTap: () => onTool(ToolType.select),
          ),
          IbisChip(
            icon: CupertinoIcons.square_on_circle,
            tooltip: tr(context, 'Shapes'),
            selected: c.tool == ToolType.shape,
            onTap: () => onTool(ToolType.shape),
          ),
          IbisChip(
            icon: CupertinoIcons.compass,
            tooltip: tr(context, 'Ruler'),
            selected: c.ruler != RulerKind.none,
            onTap: onRuler,
          ),
          IbisChip(
            icon: CupertinoIcons.sparkles,
            tooltip: tr(context, 'Filters'),
            selected: fxOpen,
            onTap: onFx,
          ),
          IbisChip(
            icon: CupertinoIcons.viewfinder,
            tooltip: tr(context, 'Reference'),
            onTap: onReference,
          ),
          IbisChip(
            icon: CupertinoIcons.photo_on_rectangle,
            tooltip: tr(context, 'Import image'),
            onTap: onImport,
          ),
          IbisChip(
            icon: CupertinoIcons.ellipsis,
            tooltip: tr(context, 'More'),
            onTap: onMore,
          ),
        ],
      ),
    ),
    );
    if (screenW >= 900) {
      return Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: scroller,
        ),
      );
    }
    return scroller;
  }
}

/// The ibis bottom toolbar: tool select, brush, size, colour, hide, layers,
/// back. Solid bar so it reads as chrome on any workspace.
class IbisBottomBar extends StatelessWidget {
  const IbisBottomBar({
    super.key,
    required this.c,
    required this.onTool,
    required this.onBrush,
    required this.onSize,
    required this.onColor,
    required this.onHide,
    required this.onLayers,
    required this.onBack,
  });

  final EditorController c;
  final VoidCallback onTool;
  final VoidCallback onBrush;
  final VoidCallback onSize;
  final VoidCallback onColor;
  final VoidCallback onHide;
  final VoidCallback onLayers;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final t = Px.of(context);
    final cur = toolSpecs(context).firstWhere((s) => s.$1 == c.tool,
        orElse: () => toolSpecs(context).first);
    final mq = MediaQuery.of(context);
    final screenW = mq.size.width;
    final pad = mq.padding;
    final sidePad = math.max(2.0, math.max(pad.left, pad.right));
    final maxBarW = screenW >= 900 ? 720.0 : 640.0;
    final availW = math.max(0.0, math.min(maxBarW, screenW - 2 * sidePad));
    const itemCount = 8;
    // 8 equal-sized touch targets across bottom bar (>=44dp)
    final itemW = math.min(52.0, math.max(44.0, (availW - 4) / itemCount));
    final circleSize = math.min(38.0, itemW - 6);

    Widget wrapInteractive({
      required String tooltip,
      required VoidCallback onTap,
      VoidCallback? onLongPress,
      required Widget child,
    }) =>
        Tooltip(
          message: tooltip,
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onTap,
              onLongPress: onLongPress,
              child: child,
            ),
          ),
        );

    Widget btn(IconData icon, String tip, VoidCallback onTap, {bool active = false}) =>
        wrapInteractive(
          tooltip: tip,
          onTap: onTap,
          child: SizedBox(
            width: itemW,
            height: 52,
            child: Center(
              child: Container(
                width: circleSize,
                height: circleSize,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: active ? t.accent : Colors.transparent,
                ),
                child: Icon(
                  icon,
                  size: math.min(22.0, itemW * 0.52),
                  color: active ? t.onAccent : t.onBar,
                ),
              ),
            ),
          ),
        );

    return Container(
      color: t.bar,
      padding: EdgeInsets.only(
        left: sidePad,
        right: sidePad,
        bottom: math.max(2.0, pad.bottom),
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxBarW),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.center,
            child: SizedBox(
              width: math.max(availW, itemW * itemCount + 4),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  // 1. Tool Picker Button (shows active tool)
                  btn(cur.$2, cur.$3, onTool),

                  // 2. Brush / Eraser Quick Toggle Switch (like ibis Paint)
                  wrapInteractive(
                    tooltip: c.tool == ToolType.eraser
                        ? tr(context, 'Switch to Brush')
                        : tr(context, 'Switch to Eraser'),
                    onTap: () {
                      if (c.tool == ToolType.eraser) {
                        c.setTool(ToolType.brush);
                      } else {
                        c.setTool(ToolType.eraser);
                      }
                    },
                    child: SizedBox(
                      width: itemW,
                      height: 52,
                      child: Center(
                        child: Container(
                          width: circleSize,
                          height: circleSize,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(10),
                            color: c.tool == ToolType.eraser
                                ? t.accent.withValues(alpha: 0.25)
                                : t.well,
                            border: Border.all(
                              color: c.tool == ToolType.eraser
                                  ? t.accent
                                  : Colors.transparent,
                              width: 1.5,
                            ),
                          ),
                          child: Icon(
                            c.tool == ToolType.eraser
                                ? Icons.cleaning_services_rounded
                                : CupertinoIcons.paintbrush_fill,
                            size: math.min(20.0, itemW * 0.48),
                            color: c.tool == ToolType.eraser ? t.accent : t.onBar,
                          ),
                        ),
                      ),
                    ),
                  ),

                  // 3. Brush Size / Tip selector (tap for Brushes, long-press toggles sliders)
                  wrapInteractive(
                    tooltip: tr(context, 'Brushes'),
                    onTap: onBrush,
                    onLongPress: onSize,
                    child: SizedBox(
                      width: itemW,
                      height: 52,
                      child: Center(
                        child: Container(
                          width: circleSize,
                          height: circleSize,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: t.pill,
                            border: Border.all(
                              color: t.panelBorder.withValues(alpha: 0.5),
                              width: 1,
                            ),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            fmtBrushSize(c.brushSize),
                            style: Px.body(
                              context,
                              math.max(9.0, circleSize * 0.32),
                              weight: FontWeight.w700,
                              color: t.pillText,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),

                  // 4. Size / Opacity Sliders Toggle
                  btn(
                    CupertinoIcons.slider_horizontal_below_rectangle,
                    tr(context, 'Brush size'),
                    onSize,
                  ),

                  // 5. BIG PROMINENT COLOR WELL (ibis style: centered, bright, unmistakable)
                  wrapInteractive(
                    tooltip: tr(context, 'Color'),
                    onTap: onColor,
                    child: SizedBox(
                      width: itemW + 4,
                      height: 52,
                      child: Center(
                        child: Container(
                          width: circleSize + 2,
                          height: circleSize + 2,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: Colors.white,
                              width: 2.0,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.25),
                                blurRadius: 4,
                                offset: const Offset(0, 1),
                              ),
                            ],
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: ColoredBox(
                            color: c.color,
                          ),
                        ),
                      ),
                    ),
                  ),

                  // 6. Hide controls / Quick collapse
                  btn(CupertinoIcons.chevron_down, tr(context, 'Hide controls'), onHide),

                  // 7. Layers Button (shows layer count inside square icon, exactly like ibis)
                  wrapInteractive(
                    tooltip: tr(context, 'Layers'),
                    onTap: onLayers,
                    child: SizedBox(
                      width: itemW,
                      height: 52,
                      child: Center(
                        child: Container(
                          width: circleSize,
                          height: circleSize,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(8),
                            color: t.well,
                            border: Border.all(
                              color: t.panelBorder,
                              width: 1.2,
                            ),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            '${c.doc.layers.length}',
                            style: Px.body(
                              context,
                              math.max(11.0, circleSize * 0.38),
                              weight: FontWeight.w800,
                              color: t.onBar,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),

                  // 8. Back to Gallery
                  btn(CupertinoIcons.arrow_left, tr(context, 'Gallery'), onBack),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Two horizontal slider rows (size, opacity) with round -/+ steppers and a
/// leading value, sitting directly on the workspace like ibis.
class IbisSliderRows extends StatelessWidget {
  const IbisSliderRows({super.key, required this.c});

  final EditorController c;

  static const double _maxSize = 400;
  static double _sizeToT(double s) =>
      (math.log(s.clamp(1, _maxSize)) / math.log(_maxSize)).clamp(0.0, 1.0);
  static double _tToSize(double t) =>
      math.pow(_maxSize, t.clamp(0.0, 1.0)).toDouble().clamp(1.0, _maxSize);

  @override
  Widget build(BuildContext context) {
    final t = Px.of(context);
    final fg = bestOn(t.canvasBg);
    final size = c.brushSize.toDouble();
    final screenW = MediaQuery.sizeOf(context).width;
    final rows = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _row(
            context,
            value: fmtBrushSize(size),
            f: _sizeToT(size),
            fg: fg,
            step: size < 10 ? 0.5 : (size < 50 ? 1 : 5),
            current: size,
            min: 1,
            max: _maxSize,
            log: true,
            label: tr(context, 'Brush size'),
            onChanged: (v) {
              c.brushSize = v;
              c.notify();
            },
          ),
          const SizedBox(height: 2),
          _row(
            context,
            value: '${(c.brushOpacity * 100).round()}',
            f: c.brushOpacity.clamp(0.0, 1.0),
            fg: fg,
            checker: true,
            step: 0.01,
            current: c.brushOpacity,
            min: 0,
            max: 1,
            label: tr(context, 'Opacity'),
            onChanged: (v) {
              c.brushOpacity = v.clamp(0.0, 1.0);
              c.notify();
            },
          ),
        ],
      ),
    );
    if (screenW >= 900) {
      return Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: rows,
        ),
      );
    }
    return rows;
  }

  Widget _row(
    BuildContext context, {
    required String value,
    required double f,
    required Color fg,
    required double step,
    required double current,
    required double min,
    required double max,
    required String label,
    required ValueChanged<double> onChanged,
    bool checker = false,
    bool log = false,
  }) {
    final t = Px.of(context);
    void nudge(double d) {
      final next = (current + d).clamp(min, max).toDouble();
      onChanged(next);
    }

    return SizedBox(
      height: 44,
      child: Row(
        children: [
          SizedBox(
            width: 44,
            child: Text(value,
                textAlign: TextAlign.right,
                style: Px.body(context, 14, weight: FontWeight.w600, color: fg)),
          ),
          const SizedBox(width: 4),
          Tooltip(
            message: '$label -',
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => nudge(-step),
                child: SizedBox(
                  width: 44,
                  height: 44,
                  child: Center(
                    child: PxRoundButton(
                        icon: CupertinoIcons.minus, size: 34, onTap: () => nudge(-step)),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: LayoutBuilder(builder: (context, cs) {
              final w = cs.maxWidth;
              void set(Offset local) {
                final frac = ((local.dx - 13) / (w - 26)).clamp(0.0, 1.0);
                onChanged(log ? _tToSize(frac) : min + frac * (max - min));
              }

              return MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onPanDown: (d) => set(d.localPosition),
                  onPanUpdate: (d) => set(d.localPosition),
                  child: CustomPaint(
                    size: Size(w, 44),
                    painter: PxTrackPainter(f, t, checker: checker),
                  ),
                ),
              );
            }),
          ),
          const SizedBox(width: 4),
          Tooltip(
            message: '$label +',
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => nudge(step),
                child: SizedBox(
                  width: 44,
                  height: 44,
                  child: Center(
                    child: PxRoundButton(
                        icon: CupertinoIcons.plus, size: 34, onTap: () => nudge(step)),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}


/// ibis tool-select window body: a two-column grid of labelled tools.
class IbisToolPicker extends StatelessWidget {
  const IbisToolPicker({super.key, required this.c, required this.onPick});

  final EditorController c;
  final VoidCallback onPick;

  @override
  Widget build(BuildContext context) {
    final t = Px.of(context);
    return GridView(
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisExtent: 54,
        mainAxisSpacing: 4,
        crossAxisSpacing: 4,
      ),
      padding: const EdgeInsets.all(4),
      children: [
        for (final (tool, icon, label) in toolSpecs(context))
          Tooltip(
            message: label,
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  c.setTool(tool);
                  onPick();
                },
                child: Container(
                  decoration: BoxDecoration(
                    color: c.tool == tool
                        ? t.accent.withValues(alpha: 0.16)
                        : t.well.withValues(alpha: 0.5),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: c.tool == tool
                          ? t.accent.withValues(alpha: 0.35)
                          : Colors.transparent,
                      width: 1.5,
                    ),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(icon,
                          size: 24, color: c.tool == tool ? t.accent : t.text),
                      const SizedBox(height: 5),
                      Text(label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Px.body(context, 12,
                              weight: c.tool == tool ? FontWeight.w700 : FontWeight.w500,
                              color: c.tool == tool ? t.accent : t.text)),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Rename the document (tap the title in the more menu or top bar).
Future<void> showRenameDialog(BuildContext context, EditorController c) async {
  final controller = TextEditingController(text: c.doc.name);
  try {
    await showPxDialog<void>(
      context,
      Builder(
        builder: (dialogCtx) {
          final t = Px.of(dialogCtx);
          void submit() {
            final name = controller.text.trim();
            if (name.isNotEmpty) c.doc.name = name;
            c.notify();
            Navigator.pop(dialogCtx);
          }

          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      tr(dialogCtx, 'Rename'),
                      style: Px.display(dialogCtx, 20),
                    ),
                  ),
                  Tooltip(
                    message: tr(dialogCtx, 'Close'),
                    child: MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => Navigator.pop(dialogCtx),
                        child: SizedBox(
                          width: 44,
                          height: 44,
                          child: Icon(
                            CupertinoIcons.xmark,
                            size: 18,
                            color: t.muted,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              PxField(
                controller: controller,
                autofocus: true,
                onSubmitted: (_) => submit(),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  PxPill(
                    label: tr(dialogCtx, 'Cancel'),
                    filled: false,
                    onTap: () => Navigator.pop(dialogCtx),
                  ),
                  const SizedBox(width: 8),
                  PxPill(
                    label: tr(dialogCtx, 'Save'),
                    onTap: submit,
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  } finally {
    controller.dispose();
  }
}

/// Shows the keyboard shortcuts / quick help dialog.
Future<void> showShortcutsDialog(BuildContext context) {
  return showPxDialog<void>(
    context,
    Builder(
      builder: (dialogCtx) {
        final t = Px.of(dialogCtx);
        final rows = <(String, String)>[
          ('B', tr(dialogCtx, 'Brush')),
          ('S', tr(dialogCtx, 'Smudge')),
          ('E', tr(dialogCtx, 'Eraser')),
          ('G', tr(dialogCtx, 'Fill')),
          ('I', tr(dialogCtx, 'Eyedropper')),
          ('M', tr(dialogCtx, 'Selection')),
          ('V', tr(dialogCtx, 'Move')),
          ('T', tr(dialogCtx, 'Text')),
          ('Ctrl+T', tr(dialogCtx, 'Transform')),
          ('R', tr(dialogCtx, 'Shapes')),
          ('H', tr(dialogCtx, 'Hand')),
          ('Space', tr(dialogCtx, 'Hold to pan')),
          ('[ / ]', tr(dialogCtx, 'Brush size')),
          ('Ctrl+Z', tr(dialogCtx, 'Undo')),
          ('Ctrl+Y / Ctrl+Shift+Z', tr(dialogCtx, 'Redo')),
          ('Ctrl+S', tr(dialogCtx, 'Save')),
          ('Ctrl+E', tr(dialogCtx, 'Export')),
          ('Ctrl+I', tr(dialogCtx, 'Import image')),
          ('+ / -', tr(dialogCtx, 'Zoom in / out')),
          ('0', tr(dialogCtx, 'Fit to screen')),
          ('Esc', tr(dialogCtx, 'Close')),
        ];
        final maxH = math.min(520.0, MediaQuery.sizeOf(dialogCtx).height * 0.72);
        return ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxH),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      tr(dialogCtx, 'Keyboard Shortcuts'),
                      style: Px.display(dialogCtx, 20),
                    ),
                  ),
                  Tooltip(
                    message: tr(dialogCtx, 'Close'),
                    child: MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => Navigator.pop(dialogCtx),
                        child: SizedBox(
                          width: 44,
                          height: 44,
                          child: Icon(
                            CupertinoIcons.xmark,
                            size: 18,
                            color: t.muted,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    children: [
                      for (final r in rows)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 5),
                          child: Row(
                            children: [
                              Flexible(
                                flex: 4,
                                fit: FlexFit.tight,
                                child: Align(
                                  alignment: Alignment.centerLeft,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: t.well,
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      r.$1,
                                      style: Px.body(
                                        dialogCtx,
                                        12,
                                        weight: FontWeight.w600,
                                        color: t.text,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Flexible(
                                flex: 5,
                                fit: FlexFit.tight,
                                child: Text(
                                  r.$2,
                                  style: Px.body(dialogCtx, 14, color: t.text),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerRight,
                child: PxPill(
                  label: tr(dialogCtx, 'Close'),
                  onTap: () => Navigator.pop(dialogCtx),
                ),
              ),
            ],
          ),
        );
      },
    ),
  );
}

/// The overflow menu behind the top-row "more" chip.
Future<void> showEditorMoreMenu(
  BuildContext context,
  EditorController c, {
  required VoidCallback onImport,
  required VoidCallback onExport,
  required VoidCallback onSettings,
  required VoidCallback onAnimation,
}) async {
  await showPxSheet(
    context,
    Material(
      type: MaterialType.transparency,
      child: Builder(
        builder: (sheetCtx) {
          final maxH = MediaQuery.sizeOf(sheetCtx).height * 0.78;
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
                        _item(sheetCtx, CupertinoIcons.pencil,
                            tr(sheetCtx, 'Rename'), () {
                          Navigator.pop(sheetCtx);
                          showRenameDialog(context, c);
                        }),
                        _item(sheetCtx, CupertinoIcons.crop,
                            tr(sheetCtx, 'Crop & Resize'), () async {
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
                        }),
                        _item(
                            sheetCtx,
                            CupertinoIcons.arrow_up_left_arrow_down_right,
                            tr(sheetCtx, 'Fit'), () {
                          Navigator.pop(sheetCtx);
                          c.fitView();
                        }),
                        _item(sheetCtx, CupertinoIcons.zoom_in,
                            tr(sheetCtx, 'Zoom in'), () {
                          Navigator.pop(sheetCtx);
                          c.zoomBy(1.2);
                        }),
                        _item(sheetCtx, CupertinoIcons.zoom_out,
                            tr(sheetCtx, 'Zoom out'), () {
                          Navigator.pop(sheetCtx);
                          c.zoomBy(1 / 1.2);
                        }),
                        _item(sheetCtx, CupertinoIcons.rotate_right,
                            tr(sheetCtx, 'Rotate view'), () {
                          Navigator.pop(sheetCtx);
                          c.rotation = (c.rotation + 15) % 360;
                          c.notify();
                        }),
                        _item(sheetCtx, CupertinoIcons.arrow_left_right,
                            tr(sheetCtx, 'Mirror view'), () {
                          Navigator.pop(sheetCtx);
                          c.mirror = !c.mirror;
                          c.notify();
                        }),
                        _item(sheetCtx, CupertinoIcons.grid,
                            tr(sheetCtx, 'Grid'), () {
                          Navigator.pop(sheetCtx);
                          c.grid = !c.grid;
                          c.notify();
                        }),
                        _item(sheetCtx, CupertinoIcons.photo_on_rectangle,
                            tr(sheetCtx, 'Import image'), () {
                          Navigator.pop(sheetCtx);
                          onImport();
                        }),
                        _item(sheetCtx, CupertinoIcons.share,
                            tr(sheetCtx, 'Export'), () {
                          Navigator.pop(sheetCtx);
                          onExport();
                        }),
                        _item(sheetCtx, CupertinoIcons.film,
                            tr(sheetCtx, 'Animation'), () {
                          Navigator.pop(sheetCtx);
                          onAnimation();
                        }),
                        _item(sheetCtx, CupertinoIcons.square_stack_3d_up,
                            tr(sheetCtx, 'Add layer from canvas'), () {
                          Navigator.pop(sheetCtx);
                          c.addLayerFromCanvas();
                        }),
                        _item(sheetCtx, CupertinoIcons.photo,
                            tr(sheetCtx, 'Save layer as PNG'), () async {
                          final exported = tr(sheetCtx, 'Exported');
                          final failed = tr(sheetCtx, 'Export failed');
                          final layer = c.doc.activeLayer;
                          final name = '${c.doc.name}-${layer.name}.png';
                          final raster = layer.raster;
                          Navigator.pop(sheetCtx);
                          try {
                            final bytes = await compute(encodePngJob, raster);
                            final ok = await Exporter.saveBytes(
                                bytes, name,
                                mimeType: 'image/png');
                            c.toast(ok ? exported : failed);
                          } catch (_) {
                            c.toast(failed);
                          }
                        }),
                        _item(sheetCtx, CupertinoIcons.floppy_disk,
                            tr(sheetCtx, 'Save'), () async {
                          Navigator.pop(sheetCtx);
                          final ok = await c.saveNow();
                          if (!context.mounted) return;
                          c.toast(tr(context, ok ? 'Saved' : 'Save failed'));
                        }),
                        _item(sheetCtx, CupertinoIcons.keyboard,
                            tr(sheetCtx, 'Keyboard Shortcuts'), () {
                          Navigator.pop(sheetCtx);
                          if (!context.mounted) return;
                          showShortcutsDialog(context);
                        }),
                        _item(sheetCtx, CupertinoIcons.gear_alt,
                            tr(sheetCtx, 'Settings'), () {
                          Navigator.pop(sheetCtx);
                          onSettings();
                        }),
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
    BuildContext context, IconData icon, String label, VoidCallback onTap) {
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