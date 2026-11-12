import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../engine/transform.dart';
import '../../platform/export.dart';
import '../../state/editor_controller.dart';
import '../../state/settings_controller.dart';
import '../dialogs/export_sheet.dart';
import '../dialogs/text_dialog.dart';
import '../glass.dart';
import '../l10n.dart';
import '../panels/animation_bar.dart';
import '../panels/brush_panel.dart';
import '../panels/color_panel.dart';
import '../panels/filters_panel.dart';
import '../panels/layers_panel.dart';
import '../panels/tool_options_panel.dart';
import '../settings/settings_screen.dart';
import '../theme.dart';
import 'canvas_view.dart';
import 'slider_dock.dart';
import 'tool_rail.dart';
import 'top_bar.dart';

/// Width at which the desktop layout (side panels) replaces the phone layout.
const double kDesktopBreakpoint = 900;

class EditorScreen extends StatefulWidget {
  const EditorScreen({super.key, required this.c, required this.settings});
  final EditorController c;
  final SettingsController settings;

  @override
  State<EditorScreen> createState() => _EditorScreenState();
}

class _EditorScreenState extends State<EditorScreen> {
  String _tab = 'layers';
  String? _toast;
  Timer? _toastTimer;
  ToolType? _prevTool;

  EditorController get c => widget.c;

  @override
  void initState() {
    super.initState();
    c.onToast = (m) {
      setState(() => _toast = m);
      _toastTimer?.cancel();
      _toastTimer = Timer(const Duration(seconds: 2), () {
        if (mounted) setState(() => _toast = null);
      });
    };
    c.onRequestText = (at) => showTextDialog(context, c, at);
    WidgetsBinding.instance.addPostFrameCallback((_) => c.fitView());
  }

  @override
  void dispose() {
    _toastTimer?.cancel();
    c.dispose();
    super.dispose();
  }

  Future<void> _back() async {
    await c.saveNow();
    if (mounted) Navigator.pop(context);
  }

  Future<void> _import() async {
    final r = await Exporter.pickImage();
    if (r != null) c.importRasterAsLayer(r, 'Imported');
  }

  void _showTab(String tab) {
    setState(() => _tab = tab);
  }

  void _openSheet(String tab) {
    showPxSheet(
      context,
      SizedBox(
        height: MediaQuery.of(context).size.height * 0.62,
        child: _panel(tab),
      ),
      maxWidth: 480,
    );
  }

  void _pickTool() {
    showPxSheet(context, ToolPicker(c: c), maxWidth: 480);
  }

  Widget _panel(String tab) {
    switch (tab) {
      case 'color':
        return ColorPanel(c: c);
      case 'brush':
        return BrushPanel(c: c);
      case 'tools':
        return ToolOptionsPanel(c: c);
      case 'filters':
        return FiltersPanel(c: c);
      default:
        return LayersPanel(c: c);
    }
  }

  /// True while a text field has focus, so letter shortcuts and Space do not
  /// hijack typing.
  bool get _typing {
    final ctx = FocusManager.instance.primaryFocus?.context;
    return ctx != null &&
        ctx.findAncestorWidgetOfExactType<EditableText>() != null;
  }

  VoidCallback _g(VoidCallback f) => () {
    if (!_typing) f();
  };

  Map<ShortcutActivator, VoidCallback> _bindings() {
    final m = <ShortcutActivator, VoidCallback>{};
    void bind(ShortcutActivator a, VoidCallback f) => m[a] = _g(f);
    void key(LogicalKeyboardKey k, VoidCallback f) =>
        bind(SingleActivator(k), f);
    void ctrl(LogicalKeyboardKey k, VoidCallback f) =>
        bind(SingleActivator(k, control: true), f);

    // File and history
    ctrl(LogicalKeyboardKey.keyZ, c.undoAction);
    bind(
      const SingleActivator(
        LogicalKeyboardKey.keyZ,
        control: true,
        shift: true,
      ),
      c.redoAction,
    );
    ctrl(LogicalKeyboardKey.keyY, c.redoAction);
    ctrl(LogicalKeyboardKey.keyS, () {
      c.saveNow();
      c.toast(tr(context, 'Saved'));
    });
    ctrl(LogicalKeyboardKey.keyE, () => showExportSheet(context, c));
    ctrl(LogicalKeyboardKey.keyI, _import);

    // Tools
    key(LogicalKeyboardKey.keyB, () => c.setTool(ToolType.brush));
    key(LogicalKeyboardKey.keyE, () => c.setTool(ToolType.eraser));
    key(LogicalKeyboardKey.keyG, () => c.setTool(ToolType.fill));
    key(LogicalKeyboardKey.keyI, () => c.setTool(ToolType.picker));
    key(LogicalKeyboardKey.keyM, () => c.setTool(ToolType.select));
    key(LogicalKeyboardKey.keyV, () => c.setTool(ToolType.move));
    key(LogicalKeyboardKey.keyT, () => c.setTool(ToolType.text));
    ctrl(LogicalKeyboardKey.keyT, () => c.setTool(ToolType.transform));
    key(LogicalKeyboardKey.keyR, () => c.setTool(ToolType.shape));
    key(LogicalKeyboardKey.keyH, () => c.setTool(ToolType.hand));

    // Brush size
    key(LogicalKeyboardKey.bracketLeft, () {
      c.brushSize = (c.brushSize / 1.2).clamp(1, 400);
      c.notify();
    });
    key(LogicalKeyboardKey.bracketRight, () {
      c.brushSize = (c.brushSize * 1.2).clamp(1, 400);
      c.notify();
    });

    // View
    for (final k in [LogicalKeyboardKey.equal, LogicalKeyboardKey.numpadAdd]) {
      key(k, () => c.zoomBy(1.2));
      bind(SingleActivator(k, shift: true), () => c.zoomBy(1.2));
    }
    for (final k in [
      LogicalKeyboardKey.minus,
      LogicalKeyboardKey.numpadSubtract,
    ]) {
      key(k, () => c.zoomBy(1 / 1.2));
    }
    for (final k in [LogicalKeyboardKey.digit0, LogicalKeyboardKey.numpad0]) {
      key(k, c.fitView);
    }

    // Selection
    key(LogicalKeyboardKey.delete, c.deleteSelected);
    key(LogicalKeyboardKey.escape, () {
      if (c.transforming) {
        c.cancelTransform();
      } else {
        c.clearSelection();
      }
    });
    return m;
  }

  KeyEventResult _key(FocusNode node, KeyEvent e) {
    if (e.logicalKey == LogicalKeyboardKey.space) {
      if (_typing) return KeyEventResult.ignored;
      if (e is KeyDownEvent && _prevTool == null) {
        _prevTool = c.tool;
        c.setTool(ToolType.hand);
      } else if (e is KeyUpEvent && _prevTool != null) {
        c.setTool(_prevTool!);
        _prevTool = null;
      }
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final t = Px.of(context);
    final mq = MediaQuery.of(context);
    final desktop = mq.size.width >= kDesktopBreakpoint;
    final pad = mq.padding;

    // The free area the canvas fits into. Chrome (top bar, rail or toolbar,
    // side panel, sliders) sits outside it, so fit-to-screen centers the
    // document in the space that is actually visible.
    final free = desktop
        ? const EdgeInsets.fromLTRB(80, 76, 388, 214)
        : EdgeInsets.only(left: 72, top: pad.top + 64, bottom: pad.bottom + 84);

    return CallbackShortcuts(
      bindings: _bindings(),
      child: Focus(
        autofocus: true,
        onKeyEvent: _key,
        child: Scaffold(
          backgroundColor: t.bg,
          body: ListenableBuilder(
            listenable: c,
            builder: (context, _) {
              return Stack(
                children: [
                  Positioned(
                    left: free.left,
                    top: free.top,
                    right: free.right,
                    bottom: free.bottom,
                    child: Stack(
                      children: [
                        Positioned.fill(child: CanvasView(c: c)),
                        if (c.transforming) _TransformOverlay(c: c),
                      ],
                    ),
                  ),
                  if (desktop)
                    ..._desktopChrome(context)
                  else
                    ..._phoneChrome(context, pad),
                  if (c.doc.frames.length > 1)
                    Positioned(
                      left: free.left,
                      right: free.right,
                      bottom: free.bottom + 8,
                      child: Center(child: AnimationBar(c: c)),
                    ),
                  if (_toast != null)
                    Positioned(
                      top: free.top + 8,
                      left: free.left,
                      right: free.right,
                      child: Center(
                        child: GlassPanel(
                          radius: 999,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 10,
                          ),
                          child: Text(
                            _toast!,
                            style: Px.body(
                              context,
                              13,
                              weight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  TopBar _topBar(
    BuildContext context, {
    required bool compact,
    required bool desktop,
  }) {
    return TopBar(
      c: c,
      compact: compact,
      onBack: _back,
      onExport: () => showExportSheet(context, c),
      onImport: _import,
      onSettings: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => _settingsPage()),
      ),
      onShowTab: (tab) {
        if (desktop) {
          _showTab(tab);
        } else {
          _openSheet(tab);
        }
      },
    );
  }

  List<Widget> _desktopChrome(BuildContext context) {
    return [
      Positioned(
        top: 12,
        left: 0,
        right: 0,
        child: Center(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: _topBar(context, compact: false, desktop: true),
          ),
        ),
      ),
      Positioned(
        left: 12,
        top: 0,
        bottom: 0,
        child: Center(
          child: ToolRail(
            c: c,
            onColor: () => _showTab('color'),
            onBrush: () => _showTab('brush'),
          ),
        ),
      ),
      Positioned(
        right: 12,
        top: 70,
        bottom: 12,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _tabStrip(),
            const SizedBox(width: 8),
            SizedBox(width: 300, child: _panel(_tab)),
          ],
        ),
      ),
      Positioned(left: 80, bottom: 12, child: SliderDock(c: c)),
    ];
  }

  List<Widget> _phoneChrome(BuildContext context, EdgeInsets pad) {
    return [
      Positioned(
        top: pad.top + 8,
        left: 12,
        right: 12,
        child: _topBar(context, compact: true, desktop: false),
      ),
      Positioned(
        left: 8,
        top: pad.top + 72,
        bottom: pad.bottom + 96,
        child: QuickSliders(c: c),
      ),
      Positioned(
        left: 12,
        right: 12,
        bottom: pad.bottom + 12,
        child: PhoneToolbar(
          c: c,
          onTool: _pickTool,
          onColor: () => _openSheet('color'),
          onLayers: () => _openSheet('layers'),
          onFilters: () => _openSheet('filters'),
        ),
      ),
    ];
  }

  Widget _settingsPage() {
    return SettingsScreen(settings: widget.settings);
  }

  Widget _tabStrip() {
    final tabs = <(String, IconData, String)>[
      ('layers', Icons.layers_rounded, tr(context, 'Layers')),
      ('color', Icons.palette_rounded, tr(context, 'Color')),
      ('brush', Icons.brush_rounded, tr(context, 'Brushes')),
      ('tools', Icons.tune_rounded, tr(context, 'Tools')),
      ('filters', Icons.auto_awesome_rounded, tr(context, 'Filters')),
    ];
    return GlassPanel(
      radius: 999,
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 10),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (id, icon, label) in tabs) ...[
            GlassCircle(
              icon: icon,
              tooltip: label,
              size: 42,
              selected: _tab == id,
              onTap: () => _showTab(id),
            ),
            const SizedBox(height: 6),
          ],
        ],
      ),
    );
  }
}

class _TransformOverlay extends StatefulWidget {
  const _TransformOverlay({required this.c});
  final EditorController c;

  @override
  State<_TransformOverlay> createState() => _TransformOverlayState();
}

class _TransformOverlayState extends State<_TransformOverlay> {
  Affine? _start;
  Offset? _startCanvas;
  String _mode = 'move';

  EditorController get c => widget.c;

  Offset _center() => c.transformBounds.center;

  void _down(String mode, Offset screen) {
    _mode = mode;
    _start = c.transform;
    _startCanvas = c.screenToCanvas(screen);
  }

  void _update(Offset screen) {
    if (_start == null || _startCanvas == null) return;
    final cur = c.screenToCanvas(screen);
    final center = _center();
    switch (_mode) {
      case 'move':
        final d = cur - _startCanvas!;
        c.setTransform(_start!.translate(d.dx, d.dy));
      case 'scale':
        final d0 = (_startCanvas! - center).distance;
        final d1 = (cur - center).distance;
        if (d0 > 4) {
          final f = (d1 / d0).clamp(0.05, 40.0);
          c.setTransform(_start!.scale(f, f, center.dx, center.dy));
        }
      case 'rotate':
        final a0 = math.atan2(
          _startCanvas!.dy - center.dy,
          _startCanvas!.dx - center.dx,
        );
        final a1 = math.atan2(cur.dy - center.dy, cur.dx - center.dx);
        c.setTransform(
          _start!.rotate((a1 - a0) * 180 / math.pi, center.dx, center.dy),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Px.of(context);
    final b = c.transformBounds;
    final a = c.transform;
    Offset corner(double x, double y) {
      final cx = a.a * x + a.b * y + a.tx;
      final cy = a.c * x + a.d * y + a.ty;
      return c.canvasToScreen(Offset(cx, cy));
    }

    final corners = [
      corner(b.left, b.top),
      corner(b.right, b.top),
      corner(b.right, b.bottom),
      corner(b.left, b.bottom),
    ];
    final topCenter = corner(b.center.dx, b.top);
    final rotateAt = topCenter - const Offset(0, 44);
    return Positioned.fill(
      child: Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onPanDown: (d) => _down('move', d.globalPosition),
              onPanUpdate: (d) => _update(d.globalPosition),
            ),
          ),
          for (final p in corners)
            Positioned(
              left: p.dx - 12,
              top: p.dy - 12,
              child: GestureDetector(
                onPanDown: (d) => _down('scale', d.globalPosition),
                onPanUpdate: (d) => _update(d.globalPosition),
                child: Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: t.accent,
                    border: Border.all(color: t.pill, width: 2),
                  ),
                ),
              ),
            ),
          Positioned(
            left: rotateAt.dx - 12,
            top: rotateAt.dy - 12,
            child: GestureDetector(
              onPanDown: (d) => _down('rotate', d.globalPosition),
              onPanUpdate: (d) => _update(d.globalPosition),
              child: Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: t.pill,
                  border: Border.all(color: t.accent, width: 2),
                ),
                child: Icon(
                  Icons.rotate_right_rounded,
                  size: 14,
                  color: t.accent,
                ),
              ),
            ),
          ),
          Positioned(
            top: 8,
            left: 0,
            right: 0,
            child: Center(
              child: GlassPanel(
                radius: 999,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    PxPill(
                      label: tr(context, 'Apply'),
                      small: true,
                      onTap: c.commitTransform,
                    ),
                    const SizedBox(width: 8),
                    PxPill(
                      label: tr(context, 'Cancel'),
                      small: true,
                      filled: false,
                      onTap: c.cancelTransform,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
