import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../state/editor_controller.dart';
import '../dialogs/crop_resize_dialog.dart';
import '../l10n.dart';
import '../theme.dart';

/// Procreate-style Top Navigation Bar.
/// Ultra-minimalist, floating Cupertino glass bar following Apple Human Interface Guidelines.
class ProcreateTopBar extends StatelessWidget {
  const ProcreateTopBar({
    super.key,
    required this.c,
    required this.onGallery,
    required this.onActions,
    required this.onAdjustments,
    required this.onSelection,
    required this.onTransform,
    required this.onBrush,
    required this.onSmudge,
    required this.onEraser,
    required this.onLayers,
    required this.onColor,
    this.onQuickMenu,
    this.onColorDrop,
    this.actionsOpen = false,
    this.adjustmentsOpen = false,
    this.quickMenuOpen = false,
    this.layersOpen = false,
    this.colorOpen = false,
  });

  final EditorController c;
  final VoidCallback onGallery;
  final VoidCallback onActions;
  final VoidCallback onAdjustments;
  final VoidCallback onSelection;
  final VoidCallback onTransform;
  final VoidCallback onBrush;
  final VoidCallback onSmudge;
  final VoidCallback onEraser;
  final VoidCallback onLayers;
  final VoidCallback onColor;
  final VoidCallback? onQuickMenu;
  final void Function(Color color, Offset globalOffset)? onColorDrop;
  final bool actionsOpen;
  final bool adjustmentsOpen;
  final bool quickMenuOpen;
  final bool layersOpen;
  final bool colorOpen;

  @override
  Widget build(BuildContext context) {
    final t = Px.of(context);
    final pad = MediaQuery.paddingOf(context);

    return SafeArea(
      bottom: false,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final w = constraints.maxWidth - 16;
          final isNarrow = w < 520;
          final isDesktop = w >= 960;
          final showGalleryLabel = w >= 640;
          final btnSize = isNarrow ? 34.0 : 36.0;
          const hitW = 44.0;
          const hitH = 44.0;
          final spacing = isNarrow ? 4.0 : (w >= 680 ? 4.0 : 2.0);
          final colorSize = isNarrow ? 30.0 : 32.0;

          Widget buildColorDisc({double alpha = 1.0}) => Container(
                width: colorSize,
                height: colorSize,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: c.color.withValues(alpha: c.color.a * alpha),
                  border: Border.all(
                    color: colorOpen
                        ? t.accent
                        : Colors.white.withValues(alpha: 0.85 * alpha),
                    width: colorOpen ? 2.5 : 1.5,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.2 * alpha),
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
              );

          final galleryBtn = _ProcreatePillButton(
            icon: CupertinoIcons.chevron_back,
            label: showGalleryLabel ? tr(context, 'Gallery') : null,
            tooltip: tr(context, 'Gallery'),
            height: btnSize,
            hitHeight: hitH,
            onTap: onGallery,
          );
          final actionsBtn = _ProcreateIconButton(
            icon: CupertinoIcons.wrench_fill,
            tooltip: tr(context, 'Actions'),
            selected: actionsOpen,
            size: btnSize,
            hitWidth: hitW,
            hitHeight: hitH,
            onTap: onActions,
          );
          final adjustmentsBtn = _ProcreateIconButton(
            icon: CupertinoIcons.wand_rays_inverse,
            tooltip: tr(context, 'Adjustments'),
            selected: adjustmentsOpen,
            size: btnSize,
            hitWidth: hitW,
            hitHeight: hitH,
            onTap: onAdjustments,
          );
          final selectionBtn = _ProcreateIconButton(
            icon: CupertinoIcons.lasso,
            tooltip: tr(context, 'Selection'),
            selected: c.tool == ToolType.select,
            size: btnSize,
            hitWidth: hitW,
            hitHeight: hitH,
            onTap: onSelection,
          );
          final transformBtn = _ProcreateIconButton(
            icon: CupertinoIcons.arrow_up_left_arrow_down_right,
            tooltip: tr(context, 'Transform'),
            selected: c.tool == ToolType.transform || c.transforming,
            size: btnSize,
            hitWidth: hitW,
            hitHeight: hitH,
            onTap: onTransform,
          );
          final quickMenuBtn = _ProcreateIconButton(
            icon: Icons.apps_rounded,
            tooltip: tr(context, 'QuickMenu'),
            selected: quickMenuOpen,
            size: btnSize,
            hitWidth: hitW,
            hitHeight: hitH,
            onTap: onQuickMenu ?? () {},
          );
          final brushBtn = _ProcreateIconButton(
            icon: CupertinoIcons.paintbrush_fill,
            tooltip: tr(context, 'Brush'),
            selected: c.tool == ToolType.brush,
            size: btnSize,
            hitWidth: hitW,
            hitHeight: hitH,
            onTap: onBrush,
          );
          final smudgeBtn = _ProcreateIconButton(
            icon: CupertinoIcons.hand_point_right_fill,
            tooltip: tr(context, 'Smudge'),
            selected: c.tool == ToolType.smudge,
            size: btnSize,
            hitWidth: hitW,
            hitHeight: hitH,
            onTap: onSmudge,
          );
          final eraserBtn = _ProcreateIconButton(
            icon: CupertinoIcons.bandage_fill,
            tooltip: tr(context, 'Eraser'),
            selected: c.tool == ToolType.eraser,
            size: btnSize,
            hitWidth: hitW,
            hitHeight: hitH,
            onTap: onEraser,
          );
          final layersBtn = _ProcreateIconButton(
            icon: CupertinoIcons.square_stack_3d_up_fill,
            tooltip: tr(context, 'Layers'),
            selected: layersOpen,
            size: btnSize,
            hitWidth: hitW,
            hitHeight: hitH,
            onTap: onLayers,
          );
          final colorBtn = Tooltip(
            message: tr(context, 'Color'),
            child: Draggable<Color>(
              data: c.color,
              maxSimultaneousDrags: 1,
              feedback: IgnorePointer(
                child: Material(
                  type: MaterialType.transparency,
                  child: Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: c.color,
                      border: Border.all(
                        color: Colors.white,
                        width: 3,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.3),
                          blurRadius: 10,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              childWhenDragging: SizedBox(
                width: hitW,
                height: hitH,
                child: Center(child: buildColorDisc(alpha: 0.4)),
              ),
              onDragEnd: (details) {
                onColorDrop?.call(
                  c.color,
                  details.offset + const Offset(21, 21),
                );
              },
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: Material(
                  type: MaterialType.transparency,
                  child: InkWell(
                    onTap: onColor,
                    customBorder: const CircleBorder(),
                    hoverColor: t.accent.withValues(alpha: 0.14),
                    splashColor: t.accent.withValues(alpha: 0.2),
                    child: SizedBox(
                      width: hitW,
                      height: hitH,
                      child: Center(child: buildColorDisc()),
                    ),
                  ),
                ),
              ),
            ),
          );

          Widget rowWithGap(List<Widget> items, double gap) {
            if (w < 266) {
              return Wrap(
                alignment: WrapAlignment.center,
                spacing: 2,
                runSpacing: 2,
                children: items,
              );
            }
            return Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < items.length; i++) ...[
                  if (i > 0) SizedBox(width: gap),
                  items[i],
                ],
              ],
            );
          }

          return Padding(
            padding: EdgeInsets.only(
              top: math.max(0.0, (isNarrow ? 2.0 : 4.0) - pad.top),
              left: 8,
              right: 8,
              bottom: isNarrow ? 2.0 : 4.0,
            ),
            child: isNarrow
                ? Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      rowWithGap(
                        [
                          galleryBtn,
                          actionsBtn,
                          adjustmentsBtn,
                          selectionBtn,
                          transformBtn,
                          quickMenuBtn,
                        ],
                        ((w - 6 * hitW - 2.0) / 5).clamp(0.0, 12.0),
                      ),
                      rowWithGap(
                        [
                          brushBtn,
                          smudgeBtn,
                          eraserBtn,
                          layersBtn,
                          colorBtn,
                        ],
                        ((w - 5 * hitW - 2.0) / 4).clamp(0.0, 14.0),
                      ),
                    ],
                  )
                : Row(
                    children: [
                      Expanded(
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: rowWithGap(
                            [
                              galleryBtn,
                              actionsBtn,
                              adjustmentsBtn,
                              selectionBtn,
                              transformBtn,
                            ],
                            spacing,
                          ),
                        ),
                      ),
                      SizedBox(width: spacing + 2),
                      if (isDesktop)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _DocZoomPill(
                              docName: c.doc.name,
                              zoom: c.zoom,
                              onTap: c.fitView,
                            ),
                            const SizedBox(width: 6),
                            quickMenuBtn,
                          ],
                        )
                      else
                        quickMenuBtn,
                      SizedBox(width: spacing + 2),
                      Expanded(
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: rowWithGap(
                            [
                              brushBtn,
                              smudgeBtn,
                              eraserBtn,
                              layersBtn,
                              colorBtn,
                            ],
                            spacing,
                          ),
                        ),
                      ),
                    ],
                  ),
          );
        },
      ),
    );
  }
}

/// Procreate Left / Right Floating Sidebar.
/// Contains vertical Brush Size slider, Center Square Modify button,
/// vertical Brush Opacity slider, and Rapid Undo & Redo buttons underneath.
class ProcreateSidebar extends StatefulWidget {
  const ProcreateSidebar({
    super.key,
    required this.c,
    required this.onModify,
    this.pickerActive = false,
  });

  final EditorController c;
  final VoidCallback onModify;
  final bool pickerActive;

  @override
  State<ProcreateSidebar> createState() => _ProcreateSidebarState();
}

class _ProcreateSidebarState extends State<ProcreateSidebar> {
  bool _draggingSize = false;
  bool _draggingOpacity = false;

  EditorController get c => widget.c;

  static const double _maxSize = 400.0;

  static double _sizeToT(double s) =>
      (math.log(s.clamp(1.0, _maxSize)) / math.log(_maxSize)).clamp(0.0, 1.0);

  static double _tToSize(double t) =>
      math.pow(_maxSize, t.clamp(0.0, 1.0)).toDouble().clamp(1.0, _maxSize);

  @override
  Widget build(BuildContext context) {
    final t = Px.of(context);
    final sizeT = _sizeToT(c.brushSize);
    final opacityT = c.brushOpacity.clamp(0.01, 1.0);
    final mq = MediaQuery.of(context);
    final maxH = math.max(200.0, mq.size.height - mq.padding.top - mq.padding.bottom - 72);

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxH),
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment:
              c.rightHanded ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [
        // Sliders & Square container
        Container(
          width: 44,
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: t.panel.withValues(alpha: 0.85),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: t.panelBorder, width: 0.5),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.15),
                blurRadius: 16,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Size slider
              _VerticalSliderTrack(
                value: sizeT,
                isDragging: _draggingSize,
                label: '${c.brushSize.round()} px',
                rightHanded: c.rightHanded,
                onDragStart: () => setState(() => _draggingSize = true),
                onDragEnd: () => setState(() => _draggingSize = false),
                onChanged: (val) {
                  c.brushSize = _tToSize(val);
                  c.notify();
                },
              ),

              const SizedBox(height: 6),

              // Square Modify / Eyedropper Button (44x44 touch target)
              Tooltip(
                message: tr(context, 'Eyedropper'),
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: Material(
                    type: MaterialType.transparency,
                    child: InkWell(
                      onTap: widget.onModify,
                      borderRadius: BorderRadius.circular(10),
                      hoverColor: t.accent.withValues(alpha: 0.12),
                      splashColor: t.accent.withValues(alpha: 0.18),
                      child: SizedBox(
                        width: 44,
                        height: 44,
                        child: Center(
                          child: Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              color: widget.pickerActive ? t.accent : t.well,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: widget.pickerActive
                                    ? t.accent
                                    : t.panelBorder.withValues(alpha: 0.4),
                                width: 1,
                              ),
                            ),
                            alignment: Alignment.center,
                            child: Container(
                              width: 14,
                              height: 14,
                              decoration: BoxDecoration(
                                border: Border.all(
                                  color: widget.pickerActive
                                      ? t.onAccent
                                      : t.text.withValues(alpha: 0.7),
                                  width: 2,
                                ),
                                borderRadius: BorderRadius.circular(3),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 6),

              // Opacity slider
              _VerticalSliderTrack(
                value: opacityT,
                isDragging: _draggingOpacity,
                label: '${(c.brushOpacity * 100).round()}%',
                rightHanded: c.rightHanded,
                onDragStart: () => setState(() => _draggingOpacity = true),
                onDragEnd: () => setState(() => _draggingOpacity = false),
                onChanged: (val) {
                  c.brushOpacity = val.clamp(0.01, 1.0);
                  c.notify();
                },
              ),
            ],
          ),
        ),

        const SizedBox(height: 8),

        // Rapid Undo & Redo buttons stacked vertically inside the 44px column
        SizedBox(
          width: 44,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _ProcreateMiniRoundButton(
                icon: CupertinoIcons.arrow_counterclockwise,
                tooltip: '${tr(context, 'Undo')} (2-finger tap)',
                enabled: c.undo.canUndo,
                onTap: c.undoAction,
              ),
              _ProcreateMiniRoundButton(
                icon: CupertinoIcons.arrow_clockwise,
                tooltip: '${tr(context, 'Redo')} (3-finger tap)',
                enabled: c.undo.canRedo,
                onTap: c.redoAction,
              ),
            ],
          ),
        ),
      ],
    ),
      ),
    );
  }
}

class _VerticalSliderTrack extends StatelessWidget {
  const _VerticalSliderTrack({
    required this.value,
    required this.isDragging,
    required this.label,
    required this.rightHanded,
    required this.onChanged,
    required this.onDragStart,
    required this.onDragEnd,
  });

  final double value;
  final bool isDragging;
  final String label;
  final bool rightHanded;
  final ValueChanged<double> onChanged;
  final VoidCallback onDragStart;
  final VoidCallback onDragEnd;

  static const double _trackH = 120.0;
  static const double _trackW = 34.0;
  static const double _handleH = 22.0;

  void _handlePan(Offset local) {
    // 0 is bottom (min), _trackH is top (max)
    final clampedY = local.dy.clamp(0.0, _trackH);
    final t = 1.0 - (clampedY / _trackH);
    onChanged(t.clamp(0.0, 1.0));
  }

  @override
  Widget build(BuildContext context) {
    final t = Px.of(context);
    final handleTop = (1.0 - value) * (_trackH - _handleH);

    return Stack(
      clipBehavior: Clip.none,
      children: [
        MouseRegion(
          cursor: isDragging
              ? SystemMouseCursors.grabbing
              : SystemMouseCursors.grab,
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerSignal: (event) {
              if (event is PointerScrollEvent) {
                GestureBinding.instance.pointerSignalResolver.register(
                  event,
                  (resolved) {
                    final scroll = resolved as PointerScrollEvent;
                    final delta = -scroll.scrollDelta.dy / 2400.0;
                    onChanged((value + delta).clamp(0.0, 1.0));
                  },
                );
              }
            },
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (e) => _handlePan(e.localPosition),
              onVerticalDragStart: (e) {
                onDragStart();
                _handlePan(e.localPosition);
              },
              onVerticalDragUpdate: (e) => _handlePan(e.localPosition),
              onVerticalDragEnd: (_) => onDragEnd(),
              onVerticalDragCancel: onDragEnd,
              child: Container(
                width: _trackW,
                height: _trackH,
                decoration: BoxDecoration(
                  color: t.well.withValues(alpha: 0.6),
                  borderRadius: BorderRadius.circular(17),
                  border: Border.all(
                    color: t.panelBorder.withValues(alpha: 0.3),
                    width: 0.5,
                  ),
                ),
                child: Stack(
                  children: [
                    // Filled portion from bottom up
                    Positioned(
                      left: 2,
                      right: 2,
                      bottom: 2,
                      top: handleTop + (_handleH / 2),
                      child: Container(
                        decoration: BoxDecoration(
                          color: t.accent.withValues(alpha: 0.25),
                          borderRadius: BorderRadius.circular(15),
                        ),
                      ),
                    ),
                    // Draggable handle pill
                    Positioned(
                      top: handleTop,
                      left: 3,
                      right: 3,
                      height: _handleH,
                      child: Container(
                        decoration: BoxDecoration(
                          color: isDragging
                              ? Colors.white
                              : Colors.white.withValues(alpha: 0.9),
                          borderRadius: BorderRadius.circular(11),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.2),
                              blurRadius: 4,
                              offset: const Offset(0, 1),
                            ),
                          ],
                        ),
                        alignment: Alignment.center,
                        child: Container(
                          width: 14,
                          height: 3,
                          decoration: BoxDecoration(
                            color: Colors.black38,
                            borderRadius: BorderRadius.circular(1.5),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),

        // Readout floating bubble during dragging
        if (isDragging)
          Positioned(
            top: handleTop - 6,
            left: rightHanded ? -90 : 42,
            child: IgnorePointer(
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: t.bar,
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.2),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Text(
                  label,
                  style: Px.body(
                    context,
                    12,
                    weight: FontWeight.w700,
                    color: t.onBar,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _DocZoomPill extends StatelessWidget {
  const _DocZoomPill({
    required this.docName,
    required this.zoom,
    required this.onTap,
  });

  final String docName;
  final double zoom;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = Px.of(context);
    final zoomPct = '${(zoom * 100).round()}%';
    return Tooltip(
      message: tr(context, 'Fit'),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(22),
            hoverColor: t.accent.withValues(alpha: 0.12),
            splashColor: t.accent.withValues(alpha: 0.18),
            child: Container(
              constraints: const BoxConstraints(minHeight: 44, maxWidth: 220),
              alignment: Alignment.center,
              child: Container(
                height: 36,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: t.chip.withValues(alpha: 0.92),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: t.panelBorder.withValues(alpha: 0.5),
                    width: 0.5,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.08),
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        docName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Px.body(context, 12.5, weight: FontWeight.w600),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: Text(
                        '·',
                        style: Px.body(
                          context,
                          12.5,
                          weight: FontWeight.w700,
                          color: t.muted,
                        ),
                      ),
                    ),
                    Text(
                      zoomPct,
                      style: Px.body(
                        context,
                        12,
                        weight: FontWeight.w700,
                        color: t.accent,
                      ),
                    ),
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

class _ProcreatePillButton extends StatelessWidget {
  const _ProcreatePillButton({
    required this.icon,
    this.label,
    required this.tooltip,
    required this.onTap,
    this.height = 36,
    this.hitHeight = 44,
  });

  final IconData icon;
  final String? label;
  final String tooltip;
  final VoidCallback onTap;
  final double height;
  final double hitHeight;

  @override
  Widget build(BuildContext context) {
    final t = Px.of(context);
    return Tooltip(
      message: tooltip,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(hitHeight / 2),
            hoverColor: t.accent.withValues(alpha: 0.12),
            splashColor: t.accent.withValues(alpha: 0.18),
            child: Container(
              constraints: BoxConstraints(minWidth: hitHeight, minHeight: hitHeight),
              alignment: Alignment.center,
              child: Container(
                height: height,
                padding: EdgeInsets.symmetric(horizontal: label != null ? 10 : 8),
                decoration: BoxDecoration(
                  color: t.chip,
                  borderRadius: BorderRadius.circular(height / 2),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.08),
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, size: height * 0.45, color: t.text),
                    if (label != null) ...[
                      const SizedBox(width: 4),
                      Text(
                        label!,
                        style: Px.body(context, 13, weight: FontWeight.w600),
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

class _ProcreateIconButton extends StatelessWidget {
  const _ProcreateIconButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.selected = false,
    this.size = 36,
    this.hitWidth = 44,
    this.hitHeight = 44,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool selected;
  final double size;
  final double hitWidth;
  final double hitHeight;

  @override
  Widget build(BuildContext context) {
    final t = Px.of(context);
    return Tooltip(
      message: tooltip,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            customBorder: const CircleBorder(),
            hoverColor: t.accent.withValues(alpha: 0.12),
            splashColor: t.accent.withValues(alpha: 0.18),
            child: SizedBox(
              width: hitWidth,
              height: hitHeight,
              child: Center(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 140),
                  width: size,
                  height: size,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: selected ? t.accent : t.chip,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.08),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Icon(
                    icon,
                    size: size * 0.5,
                    color: selected ? t.onAccent : t.text,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ProcreateMiniRoundButton extends StatelessWidget {
  const _ProcreateMiniRoundButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.enabled = true,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final t = Px.of(context);
    return Tooltip(
      message: tooltip,
      child: MouseRegion(
        cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: enabled ? onTap : null,
            customBorder: const CircleBorder(),
            hoverColor: t.accent.withValues(alpha: 0.12),
            splashColor: t.accent.withValues(alpha: 0.18),
            child: SizedBox(
              width: 44,
              height: 44,
              child: Center(
                child: Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: t.panel.withValues(alpha: 0.85),
                    border: Border.all(color: t.panelBorder, width: 0.5),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.1),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Icon(
                    icon,
                    size: 15,
                    color: t.text.withValues(alpha: enabled ? 0.9 : 0.3),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Procreate Actions Popover (Wrench icon).
/// Features 4 tabs: Canvas | Share | Prefs | Help.
class ProcreateActionsSheet extends StatefulWidget {
  const ProcreateActionsSheet({
    super.key,
    required this.c,
    required this.onClose,
    required this.onExport,
    required this.onImport,
    required this.onReference,
    required this.onSettings,
    required this.onTools,
    required this.onRuler,
    required this.onStabilizer,
    required this.onToggleLayout,
    this.onQuickMenu,
  });

  final EditorController c;
  final VoidCallback onClose;
  final VoidCallback onExport;
  final VoidCallback onImport;
  final VoidCallback onReference;
  final VoidCallback onSettings;
  final VoidCallback onTools;
  final VoidCallback onRuler;
  final VoidCallback onStabilizer;
  final ValueChanged<bool> onToggleLayout;
  final VoidCallback? onQuickMenu;

  @override
  State<ProcreateActionsSheet> createState() => _ProcreateActionsSheetState();
}

class _ProcreateActionsSheetState extends State<ProcreateActionsSheet> {
  int _tab = 0; // 0 Canvas, 1 Share, 2 Prefs, 3 Help

  EditorController get c => widget.c;

  @override
  Widget build(BuildContext context) {
    final t = Px.of(context);
    final w = math.min(360.0, MediaQuery.sizeOf(context).width - 24);

    Widget segLabel(String label) => FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            label,
            maxLines: 1,
            style: Px.body(context, 12, weight: FontWeight.w600),
          ),
        );

    return Container(
      width: w,
      constraints: BoxConstraints(
        maxHeight: math.min(520.0, MediaQuery.sizeOf(context).height * 0.72),
      ),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(Px.radiusPanel),
        border: Border.all(color: t.panelBorder, width: 0.5),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.2),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Material(
        color: t.panel,
        borderRadius: BorderRadius.circular(Px.radiusPanel),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Segmented Tabs Header
          Row(
            children: [
              Expanded(
                child: CupertinoSlidingSegmentedControl<int>(
                  groupValue: _tab,
                  children: {
                    0: segLabel(tr(context, 'Canvas')),
                    1: segLabel(tr(context, 'Share')),
                    2: segLabel(tr(context, 'Prefs')),
                    3: segLabel(tr(context, 'Help')),
                  },
                  onValueChanged: (v) {
                    if (v != null) setState(() => _tab = v);
                  },
                ),
              ),
              const SizedBox(width: 6),
              IconButton(
                icon: const Icon(CupertinoIcons.xmark, size: 16),
                tooltip: tr(context, 'Close'),
                onPressed: widget.onClose,
                constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                padding: EdgeInsets.zero,
              ),
            ],
          ),

          const SizedBox(height: 8),
          const Divider(height: 1),
          const SizedBox(height: 6),

          Flexible(
            child: SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              child: switch (_tab) {
                0 => _buildCanvasTab(),
                1 => _buildShareTab(),
                2 => _buildPrefsTab(),
                _ => _buildHelpTab(),
              },
            ),
          ),
        ],
      ),
        ),
      ),
    );
  }

  Widget _sectionLabel(String text) => Padding(
        padding: const EdgeInsets.only(left: 4, top: 6, bottom: 6),
        child: Align(
          alignment: Alignment.centerLeft,
          child: Text(
            text.toUpperCase(),
            style: Px.body(
              context,
              10.5,
              weight: FontWeight.w700,
              color: Px.of(context).muted,
            ),
          ),
        ),
      );

  Widget _quickEditButton({
    required IconData icon,
    required String label,
    required VoidCallback? onTap,
  }) {
    final t = Px.of(context);
    final enabled = onTap != null;
    return Expanded(
      child: Material(
        color: t.well.withValues(alpha: enabled ? 0.85 : 0.4),
        borderRadius: BorderRadius.circular(10),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 44),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  icon,
                  size: 16,
                  color: t.text.withValues(alpha: enabled ? 0.92 : 0.35),
                ),
                const SizedBox(width: 5),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Px.body(
                      context,
                      12,
                      weight: FontWeight.w600,
                      color: t.text.withValues(alpha: enabled ? 1.0 : 0.38),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _compactChip({
    required String label,
    IconData? icon,
    bool selected = false,
    required VoidCallback onTap,
  }) {
    final t = Px.of(context);
    return Material(
      color: selected ? t.accent : t.well.withValues(alpha: 0.8),
      borderRadius: BorderRadius.circular(999),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(
                  icon,
                  size: 14,
                  color: selected ? t.onAccent : t.text,
                ),
                const SizedBox(width: 5),
              ],
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Px.body(
                  context,
                  12,
                  weight: FontWeight.w600,
                  color: selected ? t.onAccent : t.text,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCanvasTab() {
    void toggleAnim(bool v) {
      c.onionSkin = v;
      if (v && c.doc.frames.length == 1) {
        c.addFrame();
      }
      c.notify();
      setState(() {});
    }

    final animOn = c.doc.frames.length > 1 || c.onionSkin;
    const templates = [
      (PaperTemplate.none, 'None'),
      (PaperTemplate.ruled, 'Ruled'),
      (PaperTemplate.grid, 'Grid'),
      (PaperTemplate.dotted, 'Dotted'),
      (PaperTemplate.cornell, 'Cornell'),
      (PaperTemplate.isometric, 'Iso'),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Quick Edit Row: Copy | Cut | Paste
        _sectionLabel(tr(context, 'Copy & Paste')),
        Row(
          children: [
            _quickEditButton(
              icon: Icons.content_copy_rounded,
              label: tr(context, 'Copy'),
              onTap: () {
                if (c.copySelection()) {
                  c.toast(tr(context, 'Copied'));
                  widget.onClose();
                } else {
                  c.toast(tr(context, 'No selection'));
                }
              },
            ),
            const SizedBox(width: 6),
            _quickEditButton(
              icon: Icons.content_cut_rounded,
              label: tr(context, 'Cut'),
              onTap: () {
                if (c.cutSelection()) {
                  c.toast(tr(context, 'Cut'));
                  widget.onClose();
                } else if (!c.doc.activeLayer.locked) {
                  c.toast(tr(context, 'No selection'));
                }
              },
            ),
            const SizedBox(width: 6),
            _quickEditButton(
              icon: Icons.content_paste_rounded,
              label: tr(context, 'Paste'),
              onTap: c.hasClipboard
                  ? () {
                      c.pasteClipboard(enterTransform: true);
                      c.toast(tr(context, 'Pasted'));
                      widget.onClose();
                    }
                  : null,
            ),
          ],
        ),

        const SizedBox(height: 6),

        // GoodNotes Paper Templates + Warm tint
        _sectionLabel(tr(context, 'Background')),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final (tmpl, label) in templates)
              _compactChip(
                label: tr(context, label),
                selected: c.paperTemplate == tmpl,
                onTap: () {
                  c.setPaperTemplate(tmpl);
                  setState(() {});
                },
              ),
            _compactChip(
              label: tr(context, 'Warm'),
              icon: CupertinoIcons.sun_max,
              selected: c.paperWarmTint,
              onTap: () {
                c.setPaperTemplate(
                  c.paperTemplate,
                  warmTint: !c.paperWarmTint,
                );
                setState(() {});
              },
            ),
          ],
        ),

        const SizedBox(height: 6),

        // Tools & Guides
        _sectionLabel(tr(context, 'Tools')),
        if (widget.onQuickMenu != null)
          _ActionTile(
            icon: Icons.apps_rounded,
            title: tr(context, 'QuickMenu'),
            onTap: () {
              widget.onClose();
              widget.onQuickMenu!();
            },
          ),
        _ActionTile(
          icon: CupertinoIcons.square_grid_2x2,
          title: tr(context, 'Tools'),
          onTap: () {
            widget.onClose();
            widget.onTools();
          },
        ),
        _ActionTile(
          icon: CupertinoIcons.compass,
          title: tr(context, 'Ruler'),
          onTap: () {
            widget.onClose();
            widget.onRuler();
          },
        ),
        _ActionTile(
          icon: CupertinoIcons.waveform_path,
          title: tr(context, 'Stabilizer'),
          onTap: () {
            widget.onClose();
            widget.onStabilizer();
          },
        ),
        _ActionTile(
          icon: CupertinoIcons.fullscreen,
          title: tr(context, 'Fit'),
          onTap: () {
            c.fitView();
            widget.onClose();
          },
        ),
        _ActionTile(
          icon: Icons.crop_rounded,
          title: tr(context, 'Crop & Resize'),
          onTap: () async {
            final res = await showCropResizeDialog(context, c);
            if (res != null) {
              widget.onClose();
              c.resizeCanvas(
                res.width,
                res.height,
                resample: res.resample,
                align: res.align,
              );
            }
          },
        ),
        _ActionTile(
          icon: CupertinoIcons.grid,
          title: tr(context, 'Grid'),
          trailing: Switch.adaptive(
            value: c.grid,
            onChanged: (v) {
              c.grid = v;
              c.notify();
              setState(() {});
            },
          ),
          onTap: () {
            c.grid = !c.grid;
            c.notify();
            setState(() {});
          },
        ),
        _ActionTile(
          icon: CupertinoIcons.arrow_left_right,
          title: tr(context, 'Mirror'),
          trailing: Switch.adaptive(
            value: c.mirror,
            onChanged: (v) {
              c.mirror = v;
              c.notify();
              setState(() {});
            },
          ),
          onTap: () {
            c.mirror = !c.mirror;
            c.notify();
            setState(() {});
          },
        ),
        _ActionTile(
          icon: CupertinoIcons.sparkles,
          title: tr(context, 'Symmetry'),
          trailing: Switch.adaptive(
            value: c.ruler == RulerKind.symmetry,
            onChanged: (v) {
              c.ruler = v ? RulerKind.symmetry : RulerKind.none;
              c.notify();
              setState(() {});
            },
          ),
          onTap: () {
            c.ruler =
                c.ruler == RulerKind.symmetry ? RulerKind.none : RulerKind.symmetry;
            c.notify();
            setState(() {});
          },
        ),
        _ActionTile(
          icon: Icons.straighten_rounded,
          title: tr(context, 'Snap'),
          trailing: Switch.adaptive(
            value: c.snapEnabled,
            onChanged: (v) {
              c.snapEnabled = v;
              c.notify();
              setState(() {});
            },
          ),
          onTap: () {
            c.snapEnabled = !c.snapEnabled;
            c.notify();
            setState(() {});
          },
        ),
        _ActionTile(
          icon: CupertinoIcons.viewfinder,
          title: tr(context, 'Reference'),
          onTap: () {
            widget.onClose();
            widget.onReference();
          },
        ),
        _ActionTile(
          icon: CupertinoIcons.photo_on_rectangle,
          title: tr(context, 'Insert a photo'),
          onTap: () {
            widget.onClose();
            widget.onImport();
          },
        ),
        _ActionTile(
          icon: CupertinoIcons.layers_alt,
          title: tr(context, 'Onion skin'),
          trailing: Switch.adaptive(
            value: c.onionSkin,
            onChanged: (v) {
              c.onionSkin = v;
              c.notify();
              setState(() {});
            },
          ),
          onTap: () {
            c.onionSkin = !c.onionSkin;
            c.notify();
            setState(() {});
          },
        ),
        _ActionTile(
          icon: CupertinoIcons.film,
          title: tr(context, 'Animation assist'),
          trailing: Switch.adaptive(
            value: animOn,
            onChanged: toggleAnim,
          ),
          onTap: () => toggleAnim(!animOn),
        ),
        _ActionTile(
          icon: CupertinoIcons.info_circle,
          title: tr(context, 'Canvas information'),
          onTap: () => _showCanvasInfo(),
        ),
      ],
    );
  }

  Widget _buildShareTab() {
    return Column(
      children: [
        _ActionTile(
          icon: CupertinoIcons.share,
          title: tr(context, 'Export'),
          onTap: () {
            widget.onClose();
            widget.onExport();
          },
        ),
        _ActionTile(
          icon: CupertinoIcons.floppy_disk,
          title: tr(context, 'Save project now'),
          onTap: () async {
            final savedMsg = tr(context, 'Saved');
            await c.saveNow();
            c.toast(savedMsg);
            widget.onClose();
          },
        ),
        _ActionTile(
          icon: CupertinoIcons.videocam,
          title: c.timelapseFrames.isEmpty
              ? tr(context, 'Time-lapse')
              : '${tr(context, 'Time-lapse')} (${c.timelapseFrames.length})',
          trailing: Switch.adaptive(
            value: c.timelapseEnabled,
            onChanged: (v) {
              c.timelapseEnabled = v;
              c.notify();
              setState(() {});
            },
          ),
          onTap: () {
            c.timelapseEnabled = !c.timelapseEnabled;
            c.notify();
            setState(() {});
          },
        ),
      ],
    );
  }

  Widget _buildPrefsTab() {
    return Column(
      children: [
        _ActionTile(
          icon: CupertinoIcons.wand_stars,
          title: tr(context, 'QuickShape'),
          trailing: Switch.adaptive(
            value: c.quickShapeEnabled,
            onChanged: (v) {
              c.quickShapeEnabled = v;
              c.notify();
              setState(() {});
            },
          ),
          onTap: () {
            c.quickShapeEnabled = !c.quickShapeEnabled;
            c.notify();
            setState(() {});
          },
        ),
        _ActionTile(
          icon: CupertinoIcons.hand_raised_slash,
          title: tr(context, 'Palm rejection'),
          trailing: Switch.adaptive(
            value: c.palmRejection,
            onChanged: (v) {
              c.palmRejection = v;
              c.notify();
              setState(() {});
            },
          ),
          onTap: () {
            c.palmRejection = !c.palmRejection;
            c.notify();
            setState(() {});
          },
        ),
        _ActionTile(
          icon: CupertinoIcons.circle,
          title: tr(context, 'Brush cursor ring'),
          trailing: Switch.adaptive(
            value: c.showBrushCursor,
            onChanged: (v) {
              c.showBrushCursor = v;
              c.notify();
              setState(() {});
            },
          ),
          onTap: () {
            c.showBrushCursor = !c.showBrushCursor;
            c.notify();
            setState(() {});
          },
        ),
        _ActionTile(
          icon: CupertinoIcons.sidebar_right,
          title: tr(context, 'Right-hand'),
          trailing: Switch.adaptive(
            value: c.rightHanded,
            onChanged: (v) {
              c.rightHanded = v;
              c.notify();
              setState(() {});
            },
          ),
          onTap: () {
            c.rightHanded = !c.rightHanded;
            c.notify();
            setState(() {});
          },
        ),
        _ActionTile(
          icon: CupertinoIcons.rectangle_3_offgrid,
          title: tr(context, 'Studio layout'),
          trailing: Switch.adaptive(
            value: c.procreateMode,
            onChanged: (v) {
              widget.onToggleLayout(v);
              widget.onClose();
            },
          ),
          onTap: () {
            widget.onToggleLayout(!c.procreateMode);
            widget.onClose();
          },
        ),
        _ActionTile(
          icon: CupertinoIcons.settings,
          title: tr(context, 'App Settings & Themes'),
          onTap: () {
            widget.onClose();
            widget.onSettings();
          },
        ),
      ],
    );
  }

  Widget _buildHelpTab() {
    final t = Px.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
          child: Text(
            tr(context, 'Gesture Controls'),
            style: Px.body(context, 14, weight: FontWeight.w700),
          ),
        ),
        _GestureInfoRow(
          gesture: '2 Fingers Tap',
          action: tr(context, 'Undo'),
        ),
        _GestureInfoRow(
          gesture: '3 Fingers Tap',
          action: tr(context, 'Redo'),
        ),
        _GestureInfoRow(
          gesture: 'Pinch & Drag',
          action: tr(context, 'Zoom, Pan & Rotate Canvas'),
        ),
        _GestureInfoRow(
          gesture: 'Drag Color Disc',
          action: tr(context, 'ColorDrop'),
        ),
        _GestureInfoRow(
          gesture: 'Tap Square Button',
          action: tr(context, 'Eyedropper Color Picker'),
        ),
        const SizedBox(height: 10),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: t.well.withValues(alpha: 0.65),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: t.panelBorder.withValues(alpha: 0.6),
              width: 0.5,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(left: 8, top: 2, bottom: 6),
                child: Text(
                  tr(context, 'Keyboard & Mouse Shortcuts'),
                  style: Px.body(context, 13, weight: FontWeight.w700),
                ),
              ),
              _GestureInfoRow(
                gesture: 'Space / Right-drag',
                action: tr(context, 'Pan'),
              ),
              _GestureInfoRow(
                gesture: 'Scroll wheel',
                action: tr(context, 'Zoom'),
              ),
              _GestureInfoRow(
                gesture: '[ / ]',
                action: tr(context, 'Brush size'),
              ),
              _GestureInfoRow(
                gesture: 'B / E / S / G / I / M / V / T',
                action: tr(context, 'Tools'),
              ),
              _GestureInfoRow(
                gesture: 'Ctrl+Z / Ctrl+Y',
                action: '${tr(context, 'Undo')} / ${tr(context, 'Redo')}',
              ),
              _GestureInfoRow(
                gesture: 'Arrow keys',
                action: tr(context, 'Nudge Transform'),
              ),
              _GestureInfoRow(
                gesture: 'Esc',
                action: tr(context, 'Cancel'),
              ),
            ],
          ),
        ),
      ],
    );
  }

  void _showCanvasInfo() {
    showCupertinoDialog(
      context: context,
      builder: (ctx) => CupertinoAlertDialog(
        title: Text(tr(context, 'Canvas information')),
        content: Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Column(
            children: [
              Text('${tr(context, 'Dimensions')}: ${c.doc.width} × ${c.doc.height} px'),
              const SizedBox(height: 4),
              Text('${tr(context, 'Megapixels')}: ${(c.doc.width * c.doc.height / 1000000).toStringAsFixed(2)} MP'),
              const SizedBox(height: 4),
              Text('${tr(context, 'Layers')}: ${c.doc.layers.length}'),
            ],
          ),
        ),
        actions: [
          CupertinoDialogAction(
            child: Text(tr(context, 'OK')),
            onPressed: () => Navigator.pop(ctx),
          ),
        ],
      ),
    );
  }
}

class _ActionTile extends StatelessWidget {
  const _ActionTile({
    required this.icon,
    required this.title,
    required this.onTap,
    this.trailing,
  });

  final IconData icon;
  final String title;
  final VoidCallback onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final t = Px.of(context);
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 44),
      child: ListTile(
        dense: true,
        visualDensity: VisualDensity.compact,
        contentPadding: const EdgeInsets.symmetric(horizontal: 8),
        leading: Icon(icon, size: 20, color: t.text),
        title: Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Px.body(context, 13, weight: FontWeight.w500),
        ),
        trailing: trailing,
        onTap: onTap,
      ),
    );
  }
}

class _GestureInfoRow extends StatelessWidget {
  const _GestureInfoRow({required this.gesture, required this.action});
  final String gesture;
  final String action;

  @override
  Widget build(BuildContext context) {
    final t = Px.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            child: Text(
              gesture,
              overflow: TextOverflow.ellipsis,
              style: Px.body(context, 12, weight: FontWeight.w600, color: t.accent),
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              action,
              textAlign: TextAlign.right,
              overflow: TextOverflow.ellipsis,
              style: Px.body(context, 12, color: t.muted),
            ),
          ),
        ],
      ),
    );
  }
}
