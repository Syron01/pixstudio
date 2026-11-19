import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../engine/transform.dart';
import '../../platform/export.dart';
import '../../state/editor_controller.dart';
import '../../state/persistence.dart';
import '../../state/settings_controller.dart';
import '../dialogs/export_sheet.dart';
import '../dialogs/text_dialog.dart';
import '../glass.dart';
import '../l10n.dart';
import '../panels/animation_bar.dart';
import '../panels/color_panel.dart';
import '../panels/filters_panel.dart';
import '../panels/ibis_brush_panel.dart';
import '../panels/ibis_window.dart';
import '../panels/layers_panel.dart';
import '../panels/tool_options_panel.dart';
import '../settings/settings_screen.dart';
import '../theme.dart';
import 'canvas_view.dart';
import 'ibis_chrome.dart';
import 'procreate_chrome.dart';

class EditorScreen extends StatefulWidget {
  const EditorScreen({super.key, required this.c, required this.settings});
  final EditorController c;
  final SettingsController settings;

  @override
  State<EditorScreen> createState() => _EditorScreenState();
}

class _EditorScreenState extends State<EditorScreen> with WidgetsBindingObserver {
  /// The one open floating window: tool / brush / layers / color / options.
  String? _win;
  Offset? _winPos;

  /// The popover anchored under the top chips: stabilizer / ruler.
  String? _bubble;
  bool _fx = false;
  bool _quickMenuOpen = false;
  bool _hidden = false;
  bool _slidersOff = false;
  String? _toast;
  Timer? _toastTimer;
  ToolType? _spacePrevTool;
  ToolType? _sidebarPrevTool;
  final GlobalKey _canvasBoxKey = GlobalKey();

  EditorController get c => widget.c;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Restore paper template and warm tint if persisted on doc
    if (c.doc.paperTemplate != 'none') {
      try {
        c.paperTemplate = PaperTemplate.values.byName(c.doc.paperTemplate);
      } catch (_) {}
    }
    c.paperWarmTint = c.doc.paperWarmTint;
    c.addListener(_syncDocPaper);

    widget.settings.addListener(_onSettings);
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

  void _syncDocPaper() {
    c.doc.paperTemplate = c.paperTemplate.name;
    c.doc.paperWarmTint = c.paperWarmTint;
  }

  void _onSettings() {
    if (c.procreateMode != widget.settings.procreateMode) {
      c.procreateMode = widget.settings.procreateMode;
      c.notify();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    c.removeListener(_syncDocPaper);
    widget.settings.removeListener(_onSettings);
    _toastTimer?.cancel();
    c.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      // Android can kill a backgrounded app without warning; flush now.
      unawaited(c.saveNow());
    }
  }

  Future<void> _back() async {
    _syncDocPaper();
    var ok = await c.saveNow();
    while (ok && c.hasUnsavedChanges) {
      ok = await c.saveNow();
    }
    if (!mounted) return;
    while (!ok) {
      final choice = await showDialog<String>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => AlertDialog(
          title: Text(tr(ctx, 'Save failed')),
          content:
              Text(tr(ctx, 'Changes could not be saved. What do you want to do?')),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, 'stay'),
              child: Text(tr(ctx, 'Stay')),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, 'discard'),
              child: Text(tr(ctx, 'Exit anyway')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, 'retry'),
              child: Text(tr(ctx, 'Retry')),
            ),
          ],
        ),
      );
      if (!mounted) return;
      if (choice == 'discard') break;
      if (choice != 'retry') return;
      ok = await c.saveNow();
      while (ok && c.hasUnsavedChanges) {
        ok = await c.saveNow();
      }
      if (!mounted) return;
    }
    if (mounted) Navigator.pop(context);
  }

  Future<void> _import() async {
    final r = await Exporter.pickImage();
    if (r != null) c.importRasterAsLayer(r, 'Imported');
  }

  void _handleColorDrop(Color color, Offset globalOffset) {
    final box = _canvasBoxKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null) return;
    final local = box.globalToLocal(globalOffset);
    final canvasPt = c.screenToCanvas(local);
    if (canvasPt.dx >= 0 &&
        canvasPt.dx <= c.doc.width &&
        canvasPt.dy >= 0 &&
        canvasPt.dy <= c.doc.height) {
      c.setColor(color);
      c.fillAt(canvasPt);
    }
  }

  // ---------- windows ----------

  void _openWin(String win) {
    setState(() {
      _bubble = null;
      _fx = false;
      _quickMenuOpen = false;
      _win = _win == win ? null : win;
      _winPos = null;
    });
  }

  void _closeWin() => setState(() => _win = null);

  void _toggleBubble(String b) {
    setState(() {
      _win = null;
      _quickMenuOpen = false;
      _bubble = _bubble == b ? null : b;
    });
  }

  void _toggleFx() {
    setState(() {
      _win = null;
      _bubble = null;
      _quickMenuOpen = false;
      _fx = !_fx;
    });
  }

  void _toggleQuickMenu() {
    setState(() {
      _win = null;
      _bubble = null;
      _fx = false;
      _quickMenuOpen = !_quickMenuOpen;
    });
  }

  void _closeQuickMenu() {
    if (_quickMenuOpen) {
      setState(() => _quickMenuOpen = false);
    }
  }

  /// After a tool is picked: drawing tools go straight to the canvas (with
  /// the slider rows), every other tool opens its settings window, ibis-style.
  void _afterToolPick() {
    setState(() {
      if (c.tool == ToolType.brush ||
          c.tool == ToolType.smudge ||
          c.tool == ToolType.eraser) {
        _win = null;
      } else {
        _win = 'options';
        _winPos = null;
      }
    });
  }

  void _pickedTool(ToolType t) {
    c.setTool(t);
    _afterToolPick();
  }

  (Size, Offset) _winGeometry(Size screen, EdgeInsets pad) {
    final phone = screen.width < 600;
    final hMargin = math.max(12.0, math.max(pad.left, pad.right));
    final topBarEnd = pad.top + 56.0;
    final bottomSafeEnd =
        screen.height - math.max(pad.bottom, 4.0) - (c.procreateMode ? 16.0 : 64.0);
    var w = phone
        ? math.max(200.0, screen.width - 2 * hMargin)
        : switch (_win) {
            'tool' => 320.0,
            'brush' => 480.0,
            'layers' => 500.0,
            'color' => 400.0,
            'reference' => 380.0,
            _ => 360.0,
          };
    w = math.min(w, math.max(200.0, screen.width - 2 * hMargin));
    final availH = math.max(200.0, bottomSafeEnd - topBarEnd);
    var h = switch (_win) {
      'tool' => 460.0,
      'color' => 600.0,
      'reference' => 420.0,
      _ => 560.0,
    };
    h = math.min(h, availH);
    final defX = (!phone && c.procreateMode)
        ? (c.rightHanded ? hMargin : screen.width - w - hMargin)
        : (screen.width - w) / 2;
    final def = Offset(
      defX,
      topBarEnd + math.max(0.0, (bottomSafeEnd - topBarEnd - h) / 2),
    );
    final pos = _winPos ?? def;
    final maxX = phone ? hMargin : math.max(hMargin, screen.width - w - hMargin);
    final maxY = math.max(topBarEnd, bottomSafeEnd - h);
    final clamped = Offset(
      pos.dx.clamp(hMargin, maxX).toDouble(),
      pos.dy.clamp(topBarEnd, maxY).toDouble(),
    );
    return (Size(w, h), clamped);
  }

  void _dragWin(Offset delta, Size screen, EdgeInsets pad) {
    final phone = screen.width < 600;
    final g = _winGeometry(screen, pad);
    final p = g.$2 + delta;
    final hMargin = math.max(12.0, math.max(pad.left, pad.right));
    final topBarEnd = pad.top + 56.0;
    final bottomSafeEnd =
        screen.height - math.max(pad.bottom, 4.0) - (c.procreateMode ? 16.0 : 64.0);
    final maxX = phone ? hMargin : math.max(hMargin, screen.width - g.$1.width - hMargin);
    final maxY = math.max(topBarEnd, bottomSafeEnd - g.$1.height);
    setState(() {
      _winPos = Offset(
        p.dx.clamp(hMargin, maxX).toDouble(),
        p.dy.clamp(topBarEnd, maxY).toDouble(),
      );
    });
  }

  Widget _winBody(Size screen, EdgeInsets pad) {
    void close() => _closeWin();
    void drag(Offset d) => _dragWin(d, screen, pad);
    switch (_win) {
      case 'tool':
        return IbisWindow(
          title: tr(context, 'Tools'),
          onClose: close,
          onDrag: drag,
          child: IbisToolPicker(c: c, onPick: _afterToolPick),
        );
      case 'brush':
        return IbisBrushPanel(c: c, onClose: close, onDrag: drag);
      case 'layers':
        return LayersPanel(c: c, onClose: close, onDrag: drag, onImport: _import);
      case 'color':
        return ColorPanel(c: c, onClose: close, onDrag: drag);
      case 'reference':
        return _ReferenceWindow(c: c, onClose: close, onDrag: drag);
      default:
        return IbisWindow(
          title: _toolTitle(context, c.tool),
          onClose: close,
          onDrag: drag,
          child: ToolOptionsPanel(c: c),
        );
    }
  }

  String _toolTitle(BuildContext context, ToolType tool) {
    switch (tool) {
      case ToolType.brush:
        return tr(context, 'Brush');
      case ToolType.smudge:
        return tr(context, 'Smudge');
      case ToolType.eraser:
        return tr(context, 'Eraser');
      case ToolType.fill:
        return tr(context, 'Fill');
      case ToolType.picker:
        return tr(context, 'Eyedropper');
      case ToolType.select:
        return tr(context, 'Selection');
      case ToolType.transform:
        return tr(context, 'Transform');
      case ToolType.move:
        return tr(context, 'Move');
      case ToolType.shape:
        return tr(context, 'Shapes');
      case ToolType.text:
        return tr(context, 'Text');
      case ToolType.hand:
        return tr(context, 'Hand');
      case ToolType.lassoFill:
        return tr(context, 'Lasso fill');
      case ToolType.lassoEraser:
        return tr(context, 'Lasso eraser');
      case ToolType.liquify:
        return tr(context, 'Liquify pen');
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
    ctrl(LogicalKeyboardKey.keyS, () async {
      final ok = await (c.saveNow() as dynamic);
      if (!mounted) return;
      if (ok != false) {
        c.toast(tr(context, 'Saved'));
      }
    });
    ctrl(LogicalKeyboardKey.keyE, () => showExportSheet(context, c));
    ctrl(LogicalKeyboardKey.keyI, _import);

    // Tools
    key(LogicalKeyboardKey.keyB, () => c.setTool(ToolType.brush));
    key(LogicalKeyboardKey.keyS, () => c.setTool(ToolType.smudge));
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

    // Selection and dismissal
    key(LogicalKeyboardKey.delete, c.deleteSelected);
    key(LogicalKeyboardKey.escape, () {
      if (_win != null || _bubble != null || _fx || _quickMenuOpen) {
        setState(() {
          _win = null;
          _bubble = null;
          _fx = false;
          _quickMenuOpen = false;
        });
      } else if (c.focusMode) {
        c.toggleFocusMode();
      } else if (c.transforming) {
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
      if (e is KeyDownEvent && _spacePrevTool == null) {
        _spacePrevTool = c.tool;
        c.setTool(ToolType.hand);
      } else if (e is KeyUpEvent && _spacePrevTool != null) {
        c.setTool(_spacePrevTool!);
        _spacePrevTool = null;
      }
      return KeyEventResult.handled;
    }
    if (c.transforming && !_typing) {
      if (e is KeyDownEvent &&
          (e.logicalKey == LogicalKeyboardKey.enter ||
              e.logicalKey == LogicalKeyboardKey.numpadEnter)) {
        c.commitTransform();
        return KeyEventResult.handled;
      }
      if (e is KeyDownEvent || e is KeyRepeatEvent) {
        final step = HardwareKeyboard.instance.isShiftPressed ? 10.0 : 1.0;
        switch (e.logicalKey) {
          case LogicalKeyboardKey.arrowUp:
            c.transformNudge(0, -step);
            return KeyEventResult.handled;
          case LogicalKeyboardKey.arrowDown:
            c.transformNudge(0, step);
            return KeyEventResult.handled;
          case LogicalKeyboardKey.arrowLeft:
            c.transformNudge(-step, 0);
            return KeyEventResult.handled;
          case LogicalKeyboardKey.arrowRight:
            c.transformNudge(step, 0);
            return KeyEventResult.handled;
        }
      }
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final t = Px.of(context);
    final mq = MediaQuery.of(context);
    final screen = mq.size;
    final pad = mq.padding;

    final sideSafe = math.max(12.0, math.max(pad.left, pad.right));

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        if (_win != null || _bubble != null || _fx || _quickMenuOpen) {
          setState(() {
            _win = null;
            _bubble = null;
            _fx = false;
            _quickMenuOpen = false;
          });
          return;
        }
        if (c.focusMode) {
          c.toggleFocusMode();
          return;
        }
        await _back();
      },
      child: CallbackShortcuts(
        bindings: _bindings(),
        child: Focus(
          autofocus: true,
          onKeyEvent: _key,
          child: Scaffold(
            backgroundColor: t.bg,
            body: ListenableBuilder(
              listenable: c,
              builder: (context, _) {
                final brushLike = c.tool == ToolType.brush ||
                    c.tool == ToolType.smudge ||
                    c.tool == ToolType.eraser;
                final slidersOn =
                    brushLike && !_hidden && !_slidersOff && !_fx && !c.focusMode;
                // The free area the canvas fits into, so fit-to-screen never hides the
                // document under the chrome.
                final free = c.focusMode
                    ? EdgeInsets.zero
                    : c.procreateMode
                        ? EdgeInsets.only(
                            top: pad.top + 48,
                            bottom: pad.bottom + 8 + (_fx ? kFxDockHeight : 0),
                            left: c.rightHanded ? 8 : (pad.left + 54),
                            right: c.rightHanded ? (pad.right + 54) : 8,
                          )
                        : EdgeInsets.only(
                            top: pad.top + (_hidden ? 8 : 52),
                            bottom: pad.bottom +
                                (_hidden
                                    ? 8
                                    : 56 +
                                        (slidersOn ? 92 : 0) +
                                        (_fx ? kFxDockHeight : 0)),
                          );
                return Stack(
                  children: [
                    Positioned(
                      left: free.left,
                      top: free.top,
                      right: free.right,
                      bottom: free.bottom,
                      child: Stack(
                        key: _canvasBoxKey,
                        children: [
                          Positioned.fill(child: CanvasView(c: c)),
                          if (c.transforming) _TransformOverlay(c: c),
                        ],
                      ),
                    ),
                    if (!c.focusMode && c.procreateMode) ...[
                      // Flagship Procreate Studio Top Bar
                      Positioned(
                        top: 0,
                        left: 0,
                        right: 0,
                        child: ProcreateTopBar(
                          c: c,
                          actionsOpen: _bubble == 'actions',
                          adjustmentsOpen: _fx,
                          quickMenuOpen: _quickMenuOpen,
                          layersOpen: _win == 'layers',
                          colorOpen: _win == 'color',
                          onGallery: _back,
                          onActions: () => _toggleBubble('actions'),
                          onAdjustments: _toggleFx,
                          onQuickMenu: _toggleQuickMenu,
                          onSelection: () {
                            if (c.tool == ToolType.select) {
                              _openWin('options');
                            } else {
                              c.setTool(ToolType.select);
                            }
                          },
                          onTransform: () {
                            if (c.transforming) {
                              c.commitTransform();
                            } else {
                              c.setTool(ToolType.transform);
                            }
                          },
                          onBrush: () {
                            if (c.tool == ToolType.brush) {
                              _openWin('brush');
                            } else {
                              c.setTool(ToolType.brush);
                            }
                          },
                          onSmudge: () {
                            if (c.tool == ToolType.smudge) {
                              _openWin('brush');
                            } else {
                              c.setTool(ToolType.smudge);
                            }
                          },
                          onEraser: () {
                            if (c.tool == ToolType.eraser) {
                              _openWin('brush');
                            } else {
                              c.setTool(ToolType.eraser);
                            }
                          },
                          onLayers: () => _openWin('layers'),
                          onColor: () => _openWin('color'),
                          onColorDrop: _handleColorDrop,
                        ),
                      ),
                      // Flagship Procreate Floating Sidebar (vertically centered)
                      Positioned(
                        top: pad.top + 56,
                        bottom: pad.bottom + 16,
                        left: c.rightHanded ? null : math.max(8.0, pad.left + 8),
                        right: c.rightHanded ? math.max(8.0, pad.right + 8) : null,
                        child: Align(
                          alignment: c.rightHanded
                              ? Alignment.centerRight
                              : Alignment.centerLeft,
                          child: ProcreateSidebar(
                            c: c,
                            pickerActive: c.tool == ToolType.picker,
                            onModify: () {
                              if (c.tool == ToolType.picker) {
                                c.setTool(_sidebarPrevTool ?? ToolType.brush);
                                _sidebarPrevTool = null;
                              } else {
                                _sidebarPrevTool = c.tool;
                                c.setTool(ToolType.picker);
                                c.toast(tr(context, 'Eyedropper'));
                              }
                            },
                          ),
                        ),
                      ),
                    ] else if (!c.focusMode) ...[
                      if (!_hidden) ...[
                        Positioned(
                          top: pad.top + 4,
                          left: sideSafe,
                          right: sideSafe,
                          child: IbisTopChips(
                            c: c,
                            fxOpen: _fx,
                            onTool: _pickedTool,
                            onStabilizer: () => _toggleBubble('stabilizer'),
                            onRuler: () => _toggleBubble('ruler'),
                            onFx: _toggleFx,
                            onReference: () => _openWin('reference'),
                            onImport: _import,
                            onMore: () => showEditorMoreMenu(
                              context,
                              c,
                              onImport: _import,
                              onExport: () => showExportSheet(context, c),
                              onSettings: () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                    builder: (_) => Scaffold(
                                        body: SettingsScreen(
                                            settings: widget.settings))),
                              ),
                              onAnimation: () {
                                if (c.doc.frames.length <= 1) {
                                  c.addFrame();
                                } else {
                                  c.togglePlayback();
                                }
                              },
                            ),
                          ),
                        ),
                        if (slidersOn)
                          Positioned(
                            left: 0,
                            right: 0,
                            bottom: pad.bottom + 56,
                            child: IbisSliderRows(c: c),
                          ),
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: 0,
                          child: IbisBottomBar(
                            c: c,
                            onTool: () => _openWin('tool'),
                            onBrush: () => _openWin('brush'),
                            onSize: () =>
                                setState(() => _slidersOff = !_slidersOff),
                            onColor: () => _openWin('color'),
                            onHide: () => setState(() => _hidden = true),
                            onLayers: () => _openWin('layers'),
                            onBack: _back,
                          ),
                        ),
                      ] else
                        Positioned(
                          right: 12,
                          bottom: pad.bottom + 12,
                          child: IbisChip(
                            icon: Icons.keyboard_double_arrow_up_rounded,
                            tooltip: tr(context, 'Show controls'),
                            onTap: () => setState(() => _hidden = false),
                          ),
                        ),
                    ],
                    if (!c.focusMode && _fx)
                      Positioned(
                        left: c.procreateMode && !c.rightHanded ? free.left : 0,
                        right: c.procreateMode && c.rightHanded ? free.right : 0,
                        bottom: pad.bottom + ((c.procreateMode || _hidden) ? 8 : 56),
                        child: FxDock(
                            c: c, onClose: () => setState(() => _fx = false)),
                      ),
                    if (!c.focusMode && _bubble != null)
                      _bubbleWidget(screen, pad, sideSafe),
                    if (!c.focusMode && _win != null) _positionedWin(screen, pad),
                    if (!c.focusMode && c.transforming)
                      _buildTransformActionBar(pad, free, sideSafe),
                    if (!c.focusMode && c.doc.frames.length > 1)
                      Positioned(
                        left: sideSafe,
                        right: sideSafe,
                        bottom: free.bottom + 8,
                        child: Center(child: AnimationBar(c: c)),
                      ),
                    if (!c.focusMode &&
                        _win == null &&
                        !c.transforming &&
                        (c.selection != null ||
                            (c.hasClipboard && c.tool == ToolType.select)))
                      _buildSelectionPill(pad, free, sideSafe),
                    if (!c.focusMode &&
                        c.rotation.abs() > 0.5 &&
                        _win == null &&
                        !c.transforming)
                      Positioned(
                        top: free.top + (_toast != null ? 48 : 6),
                        left: sideSafe,
                        right: sideSafe,
                        child: Center(
                          child: Tooltip(
                            message: tr(context, 'Reset view'),
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: c.resetRotation,
                              child: GlassPanel(
                                radius: 999,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 8,
                                ),
                                child: Text(
                                  '${c.rotation.round()}° ↺',
                                  style: Px.body(
                                    context,
                                    12,
                                    weight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    if (_quickMenuOpen && !c.focusMode)
                      _buildQuickMenuOverlay(screen, sideSafe),
                    if (c.focusMode)
                      Positioned(
                        top: pad.top + 8,
                        left: c.rightHanded ? null : sideSafe,
                        right: c.rightHanded ? sideSafe : null,
                        child: Tooltip(
                          message: tr(context, 'Exit focus'),
                          child: Material(
                            color: Colors.transparent,
                            borderRadius: BorderRadius.circular(999),
                            clipBehavior: Clip.antiAlias,
                            child: InkWell(
                              onTap: c.toggleFocusMode,
                              borderRadius: BorderRadius.circular(999),
                              child: GlassPanel(
                                radius: 999,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 10,
                                ),
                                child: ConstrainedBox(
                                  constraints: const BoxConstraints(minHeight: 24),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.fullscreen_exit_rounded,
                                        size: 18,
                                        color: t.text,
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        tr(context, 'Exit focus'),
                                        style: Px.body(
                                          context,
                                          13,
                                          weight: FontWeight.w600,
                                          color: t.text,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    if (_toast != null)
                      Positioned(
                        top: (c.focusMode ? pad.top : free.top) + 8,
                        left: sideSafe,
                        right: sideSafe,
                        child: Center(
                          child: GlassPanel(
                            radius: 999,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 20,
                              vertical: 10,
                            ),
                            child: Text(
                              tr(context, _toast!),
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
      ),
    );
  }

  Widget _buildQuickMenuOverlay(Size screen, double sideSafe) {
    final t = Px.of(context);
    final cardW = math.min(320.0, screen.width - 2 * sideSafe);

    Widget cell(IconData icon, String label, VoidCallback onTap) {
      return Expanded(
        child: Material(
          color: t.well.withValues(alpha: 0.85),
          borderRadius: BorderRadius.circular(14),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Container(
              constraints: const BoxConstraints(minHeight: 44),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, size: 20, color: t.text),
                  const SizedBox(height: 6),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: Px.body(
                      context,
                      12,
                      weight: FontWeight.w600,
                      color: t.text,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Positioned.fill(
      child: Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _closeQuickMenu,
              child: ColoredBox(
                color: Colors.black.withValues(alpha: 0.32),
              ),
            ),
          ),
          Center(
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: sideSafe),
              child: SizedBox(
                width: cardW,
                child: GlassPanel(
                  radius: 26,
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          cell(
                            Icons.content_copy_rounded,
                            tr(context, 'Copy'),
                            () {
                              _closeQuickMenu();
                              if (c.copySelection()) {
                                c.toast(tr(context, 'Copied'));
                              }
                            },
                          ),
                          const SizedBox(width: 8),
                          cell(
                            Icons.content_paste_rounded,
                            tr(context, 'Paste'),
                            () {
                              _closeQuickMenu();
                              c.pasteClipboard(enterTransform: true);
                            },
                          ),
                          const SizedBox(width: 8),
                          cell(
                            Icons.flip_rounded,
                            tr(context, 'Flip H'),
                            () {
                              _closeQuickMenu();
                              c.flipLayerHorizontal();
                            },
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          cell(
                            Icons.layers_clear_rounded,
                            tr(context, 'Clear layer'),
                            () {
                              _closeQuickMenu();
                              c.clearLayer();
                            },
                          ),
                          const SizedBox(width: 8),
                          cell(
                            Icons.fit_screen_rounded,
                            tr(context, 'Fit canvas'),
                            () {
                              _closeQuickMenu();
                              c.fitView();
                            },
                          ),
                          const SizedBox(width: 8),
                          cell(
                            Icons.fullscreen_rounded,
                            tr(context, 'Focus mode'),
                            () {
                              _closeQuickMenu();
                              c.toggleFocusMode();
                            },
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTransformActionBar(
      EdgeInsets pad, EdgeInsets free, double sideSafe) {
    final t = Px.of(context);
    Widget opBtn(
      IconData icon,
      String label,
      VoidCallback onTap, {
      bool selected = false,
      bool primary = false,
    }) {
      final bg = primary
          ? t.accent
          : (selected
              ? t.accent.withValues(alpha: 0.22)
              : t.well.withValues(alpha: 0.72));
      final fg = primary ? t.onAccent : (selected ? t.accent : t.text);
      return Material(
        color: bg,
        borderRadius: BorderRadius.circular(999),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 44, minWidth: 44),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 15, color: fg),
                const SizedBox(width: 4),
                Text(
                  label,
                  style: Px.body(
                    context,
                    12,
                    weight: FontWeight.w600,
                    color: fg,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final btns = [
      opBtn(
        c.transformUniform ? Icons.lock_outline_rounded : Icons.lock_open_rounded,
        c.transformUniform ? tr(context, 'Uniform') : tr(context, 'Freeform'),
        () {
          c.transformUniform = !c.transformUniform;
          c.notify();
        },
        selected: c.transformUniform,
      ),
      opBtn(Icons.restart_alt_rounded, tr(context, 'Reset'), c.resetTransform),
      opBtn(Icons.fit_screen_rounded, tr(context, 'Fit'), c.transformFitToCanvas),
      opBtn(Icons.filter_center_focus_rounded, tr(context, 'Center'),
          c.transformCenter),
      opBtn(Icons.flip_rounded, tr(context, 'Flip H'), c.transformFlipH),
      opBtn(Icons.swap_vert_rounded, tr(context, 'Flip V'), c.transformFlipV),
      opBtn(Icons.rotate_right_rounded, '90°', c.transformRotate90),
      opBtn(
        Icons.straighten_rounded,
        tr(context, 'Snap'),
        () {
          c.snapEnabled = !c.snapEnabled;
          c.notify();
        },
        selected: c.snapEnabled,
      ),
      opBtn(Icons.close_rounded, tr(context, 'Cancel'), c.cancelTransform),
      opBtn(
        Icons.check_rounded,
        tr(context, 'Done'),
        c.commitTransform,
        primary: true,
      ),
    ];

    return Positioned(
      bottom: free.bottom + 10,
      left: sideSafe,
      right: sideSafe,
      child: Center(
        child: GlassPanel(
          radius: 999,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < btns.length; i++) ...[
                  if (i > 0) const SizedBox(width: 6),
                  btns[i],
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSelectionPill(EdgeInsets pad, EdgeInsets free, double sideSafe) {
    final hasSel = c.selection != null;
    final bottomOffset = (c.procreateMode
            ? (pad.bottom + (_fx ? kFxDockHeight + 14 : 14))
            : (free.bottom + 8)) +
        (c.doc.frames.length > 1 ? 56 : 0);

    Widget chip(
      IconData icon,
      String label,
      VoidCallback onTap, {
      bool highlighted = false,
    }) {
      final t = Px.of(context);
      return Material(
        color: highlighted ? t.accent : t.well.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(999),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 44),
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  icon,
                  size: 15,
                  color: highlighted ? t.onAccent : t.text,
                ),
                const SizedBox(width: 5),
                Text(
                  label,
                  style: Px.body(
                    context,
                    12,
                    weight: FontWeight.w600,
                    color: highlighted ? t.onAccent : t.text,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final chips = hasSel
        ? <Widget>[
            chip(Icons.content_copy_rounded, tr(context, 'Copy'), () {
              if (c.copySelection()) c.toast(tr(context, 'Copied'));
            }),
            chip(Icons.content_cut_rounded, tr(context, 'Cut'), () {
              c.cutSelection();
            }),
            if (c.hasClipboard)
              chip(Icons.content_paste_rounded, tr(context, 'Paste'), () {
                c.pasteClipboard(enterTransform: true);
              }),
            chip(Icons.copy_all_rounded, tr(context, 'Dup'), () {
              c.duplicateSelection(enterTransform: true);
            }),
            chip(Icons.open_with_rounded, tr(context, 'Transform'), () {
              c.beginTransform();
            }),
            chip(Icons.backspace_outlined, tr(context, 'Clear'), () {
              c.deleteSelected();
            }),
            chip(Icons.deselect_rounded, tr(context, 'Deselect'), () {
              c.clearSelection();
            }),
          ]
        : <Widget>[
            chip(
              Icons.content_paste_rounded,
              tr(context, 'Paste'),
              () => c.pasteClipboard(enterTransform: true),
              highlighted: true,
            ),
            chip(Icons.select_all_rounded, tr(context, 'All'), c.selectAll),
          ];

    return Positioned(
      bottom: bottomOffset,
      left: sideSafe,
      right: sideSafe,
      child: Center(
        child: GlassPanel(
          radius: 999,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < chips.length; i++) ...[
                  if (i > 0) const SizedBox(width: 6),
                  chips[i],
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _positionedWin(Size screen, EdgeInsets pad) {
    final g = _winGeometry(screen, pad);
    return Positioned(
      left: g.$2.dx,
      top: g.$2.dy,
      width: g.$1.width,
      height: g.$1.height,
      child: _winBody(screen, pad),
    );
  }

  Widget _bubbleWidget(Size screen, EdgeInsets pad, double sideSafe) {
    final phone = screen.width < 600;
    if (_bubble == 'actions') {
      final sheet = ProcreateActionsSheet(
        c: c,
        onClose: () => setState(() => _bubble = null),
        onExport: () => showExportSheet(context, c),
        onImport: _import,
        onReference: () => _openWin('reference'),
        onTools: () => _openWin('tool'),
        onRuler: () => _toggleBubble('ruler'),
        onStabilizer: () => _toggleBubble('stabilizer'),
        onQuickMenu: _toggleQuickMenu,
        onToggleLayout: (v) {
          c.procreateMode = v;
          widget.settings.set('procreateMode', v);
          c.notify();
          WidgetsBinding.instance.addPostFrameCallback((_) => c.fitView());
        },
        onSettings: () => Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) =>
                Scaffold(body: SettingsScreen(settings: widget.settings)),
          ),
        ),
      );
      return phone
          ? Positioned(
              left: sideSafe,
              right: sideSafe,
              top: pad.top + 54,
              child: Center(child: sheet),
            )
          : Positioned(
              left: sideSafe,
              top: pad.top + 54,
              child: sheet,
            );
    }

    final t = Px.of(context);
    final width = math.min(340.0, screen.width - 2 * sideSafe);
    final isStab = _bubble == 'stabilizer';
    Widget header(String title) => Row(
          children: [
            Expanded(
              child: Text(title,
                  style: Px.body(context, 17, weight: FontWeight.w700)),
            ),
            GestureDetector(
              onTap: () => setState(() => _bubble = null),
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Icon(Icons.close, size: 20, color: t.text),
              ),
            ),
          ],
        );
    final body = isStab
        ? Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              header(tr(context, 'Stabilizer')),
              const SizedBox(height: 8),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      PxSlider(
                        label: tr(context, 'Stabilizer'),
                        value: c.stabilizer.toDouble(),
                        min: 0,
                        max: 10,
                        step: 1,
                        format: (v) => v.round().toString(),
                        onChanged: (v) {
                          c.stabilizer = v.round();
                          c.notify();
                        },
                      ),
                      const SizedBox(height: 10),
                      PxSegmented(
                        expand: true,
                        labels: [
                          tr(context, 'Real-time'),
                          tr(context, 'Post-correction'),
                          tr(context, 'Lazy Rope'),
                        ],
                        icons: const [
                          Icons.bolt,
                          Icons.tune,
                          Icons.gesture_rounded,
                        ],
                        index: StabilizerMode.values.indexOf(c.stabilizerMode),
                        onChanged: (i) {
                          c.stabilizerMode = StabilizerMode.values[i];
                          c.notify();
                        },
                      ),
                      const SizedBox(height: 8),
                      IbisToggleRow(
                        label: tr(context, 'Fade in'),
                        value: c.fadeIn,
                        onChanged: (v) {
                          c.fadeIn = v;
                          c.notify();
                        },
                      ),
                      IbisToggleRow(
                        label: tr(context, 'Fade out'),
                        value: c.fadeOut,
                        onChanged: (v) {
                          c.fadeOut = v;
                          c.notify();
                        },
                      ),
                      const SizedBox(height: 6),
                      IbisToggleRow(
                        label: tr(context, 'Pressure'),
                        value: c.pressureEnabled,
                        onChanged: (v) {
                          c.pressureEnabled = v;
                          c.notify();
                        },
                      ),
                      PxSlider(
                        label: tr(context, 'Pressure sensitivity'),
                        value: c.pressureGamma.clamp(0.3, 2.5),
                        min: 0.3,
                        max: 2.5,
                        step: 0.05,
                        format: (v) => v.toStringAsFixed(2),
                        onChanged: (v) {
                          c.pressureGamma = v;
                          c.notify();
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ],
          )
        : Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              header(tr(context, 'Ruler')),
              const SizedBox(height: 8),
              Flexible(
                child: SingleChildScrollView(child: RulerPicker(c: c)),
              ),
            ],
          );
    final bubble = ConstrainedBox(
      constraints: BoxConstraints(maxHeight: screen.height * 0.62),
      child: SizedBox(
        width: width,
        child: IbisBubble(
          arrowX: isStab ? 110 : 242,
          child: body,
        ),
      ),
    );
    return phone
        ? Positioned(
            top: pad.top + 54,
            left: sideSafe,
            right: sideSafe,
            child: Center(child: bubble),
          )
        : Positioned(
            top: pad.top + 54,
            left: sideSafe,
            width: width,
            child: bubble,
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
  String? _activeMode;
  int _activePointers = 0;
  double _baseScale = 1.0;
  double _baseRotation = 0.0;
  int _signX = 0;
  int _signY = 0;
  Offset _handleSrc = Offset.zero;

  EditorController get c => widget.c;

  Offset _toLocal(Offset global) {
    final box = context.findRenderObject() as RenderBox?;
    return box != null ? box.globalToLocal(global) : global;
  }

  static Offset _map(Affine m, Offset p) => m.applyPoint(p.dx, p.dy);

  static Affine _scaleLocal(Affine m, double sx, double sy, Offset srcCenter) =>
      Affine(
        m.a * sx,
        m.b * sy,
        m.c * sx,
        m.d * sy,
        m.tx + m.a * srcCenter.dx * (1 - sx) + m.b * srcCenter.dy * (1 - sy),
        m.ty + m.c * srcCenter.dx * (1 - sx) + m.d * srcCenter.dy * (1 - sy),
      );

  static Affine _rotateWorld(Affine m, double deg, Offset worldPivot) {
    final r = deg * math.pi / 180.0;
    final cos = math.cos(r);
    final sin = math.sin(r);
    final cx = worldPivot.dx;
    final cy = worldPivot.dy;
    return Affine(
      m.a * cos - m.c * sin,
      m.b * cos - m.d * sin,
      m.a * sin + m.c * cos,
      m.b * sin + m.d * cos,
      cx + (m.tx - cx) * cos - (m.ty - cy) * sin,
      cy + (m.tx - cx) * sin + (m.ty - cy) * cos,
    );
  }

  void _endDrag() {
    if (_activeMode == null && _start == null) return;
    setState(() {
      _activeMode = null;
      _start = null;
      _startCanvas = null;
      _activePointers = 0;
      _baseScale = 1.0;
      _baseRotation = 0.0;
    });
  }

  void _downHandle(
    String mode,
    Offset global, {
    int signX = 0,
    int signY = 0,
    Offset handleSrc = Offset.zero,
  }) {
    setState(() {
      _activeMode = mode;
      _start = c.transform;
      _startCanvas = c.screenToCanvas(_toLocal(global));
      _signX = signX;
      _signY = signY;
      _handleSrc = handleSrc;
    });
  }

  void _updateHandle(Offset global) {
    final s = _start;
    final startCanvas = _startCanvas;
    if (s == null || startCanvas == null) return;
    final cur = c.screenToCanvas(_toLocal(global));
    final b = c.transformBounds;
    final srcCenter = b.center;
    final worldCenter = _map(s, srcCenter);

    switch (_activeMode) {
      case 'corner':
        if (c.transformUniform) {
          final cornerWorld = _map(s, _handleSrc);
          final diag = cornerWorld - worldCenter;
          final d0 = startCanvas - worldCenter;
          final d1 = cur - worldCenter;
          var f = 1.0;
          if (diag.distance > 2.0) {
            final u = diag / diag.distance;
            final proj0 = d0.dx * u.dx + d0.dy * u.dy;
            final proj1 = d1.dx * u.dx + d1.dy * u.dy;
            if (proj0.abs() > 2.0) {
              f = (proj1 / proj0).clamp(0.05, 40.0);
            } else if (d0.distance > 2.0) {
              f = (d1.distance / d0.distance).clamp(0.05, 40.0);
            }
          } else if (d0.distance > 2.0) {
            f = (d1.distance / d0.distance).clamp(0.05, 40.0);
          }
          c.setTransform(_scaleLocal(s, f, f, srcCenter));
        } else {
          final det = s.det;
          final hw = b.width / 2;
          final hh = b.height / 2;
          if (det.abs() < 1e-8 || hw < 1e-4 || hh < 1e-4) return;
          final delta = cur - startCanvas;
          final dSrcX = (s.d * delta.dx - s.b * delta.dy) / det;
          final dSrcY = (-s.c * delta.dx + s.a * delta.dy) / det;
          final sx = (1.0 + dSrcX / (_signX * hw)).clamp(0.05, 40.0);
          final sy = (1.0 + dSrcY / (_signY * hh)).clamp(0.05, 40.0);
          c.setTransform(_scaleLocal(s, sx, sy, srcCenter));
        }
      case 'edge':
        final det = s.det;
        final hw = b.width / 2;
        final hh = b.height / 2;
        if (det.abs() < 1e-8 || hw < 1e-4 || hh < 1e-4) return;
        final delta = cur - startCanvas;
        final dSrcX = (s.d * delta.dx - s.b * delta.dy) / det;
        final dSrcY = (-s.c * delta.dx + s.a * delta.dy) / det;
        final sx = _signX != 0
            ? (1.0 + dSrcX / (_signX * hw)).clamp(0.05, 40.0)
            : 1.0;
        final sy = _signY != 0
            ? (1.0 + dSrcY / (_signY * hh)).clamp(0.05, 40.0)
            : 1.0;
        c.setTransform(_scaleLocal(s, sx, sy, srcCenter));
      case 'rotate':
        final a0 = math.atan2(
          startCanvas.dy - worldCenter.dy,
          startCanvas.dx - worldCenter.dx,
        );
        final a1 = math.atan2(
          cur.dy - worldCenter.dy,
          cur.dx - worldCenter.dx,
        );
        var deltaDeg = (a1 - a0) * 180.0 / math.pi;
        while (deltaDeg > 180) {
          deltaDeg -= 360;
        }
        while (deltaDeg < -180) {
          deltaDeg += 360;
        }
        if (c.snapEnabled) {
          final baseDeg = math.atan2(s.c, s.a) * 180.0 / math.pi;
          final snappedTotal = ((baseDeg + deltaDeg) / 15.0).round() * 15.0;
          deltaDeg = snappedTotal - baseDeg;
        }
        c.setTransform(_rotateWorld(s, deltaDeg, worldCenter));
    }
  }

  void _onBodyScaleStart(ScaleStartDetails d) {
    setState(() {
      _activePointers = d.pointerCount;
      _activeMode = d.pointerCount >= 2 ? 'pinch' : 'move';
      _start = c.transform;
      _startCanvas = c.screenToCanvas(_toLocal(d.focalPoint));
      _baseScale = 1.0;
      _baseRotation = 0.0;
    });
  }

  void _onBodyScaleUpdate(ScaleUpdateDetails d) {
    if (_start == null || _startCanvas == null) return;
    if (d.pointerCount != _activePointers) {
      setState(() {
        _activePointers = d.pointerCount;
        _activeMode = d.pointerCount >= 2 ? 'pinch' : 'move';
        _start = c.transform;
        _startCanvas = c.screenToCanvas(_toLocal(d.focalPoint));
        _baseScale = d.scale;
        _baseRotation = d.rotation;
      });
      return;
    }
    final cur = c.screenToCanvas(_toLocal(d.focalPoint));
    final isMulti = d.pointerCount >= 2 ||
        (d.scale - _baseScale).abs() > 0.001 ||
        (d.rotation - _baseRotation).abs() > 0.001;
    if (isMulti) {
      final relScale =
          (_baseScale > 0.001 ? d.scale / _baseScale : d.scale).clamp(0.05, 40.0);
      var rotDeg = (d.rotation - _baseRotation) * 180.0 / math.pi;
      if (c.mirror) rotDeg = -rotDeg;
      var next = _start!.scale(relScale, relScale, _startCanvas!.dx, _startCanvas!.dy);
      if (rotDeg.abs() > 0.01) {
        next = _rotateWorld(next, rotDeg, _startCanvas!);
      }
      final delta = cur - _startCanvas!;
      c.setTransformWithSnap(next.translate(delta.dx, delta.dy));
    } else {
      final delta = cur - _startCanvas!;
      c.setTransformWithSnap(_start!.translate(delta.dx, delta.dy));
    }
  }

  static SystemMouseCursor _resizeCursor(Offset outward) {
    if (outward.distanceSquared < 1e-4) return SystemMouseCursors.resizeLeftRight;
    final deg = (math.atan2(outward.dy, outward.dx) * 180.0 / math.pi) % 180.0;
    if (deg < 22.5 || deg >= 157.5) return SystemMouseCursors.resizeLeftRight;
    if (deg < 67.5) return SystemMouseCursors.resizeUpLeftDownRight;
    if (deg < 112.5) return SystemMouseCursors.resizeUpDown;
    return SystemMouseCursors.resizeUpRightDownLeft;
  }

  String _readoutText() {
    final a = c.transform;
    final sx = math.sqrt(a.a * a.a + a.c * a.c);
    final sy = math.sqrt(a.b * a.b + a.d * a.d);
    var deg = math.atan2(a.c, a.a) * 180.0 / math.pi;
    if (deg > 180) deg -= 360;
    if (deg <= -180) deg += 360;
    if (deg.abs() < 0.05) deg = 0;

    final scaleLabel = (sx - sy).abs() < 0.01
        ? '${(sx * 100).round()}%'
        : '${(sx * 100).round()}% × ${(sy * 100).round()}%';

    if (_activeMode == 'move' && _start != null) {
      final b = c.transformBounds;
      final d = _map(a, b.center) - _map(_start!, b.center);
      final dx = d.dx.round();
      final dy = d.dy.round();
      return '${dx >= 0 ? '+$dx' : '$dx'}, ${dy >= 0 ? '+$dy' : '$dy'} px';
    }
    if (_activeMode == 'rotate') {
      return '${deg.toStringAsFixed(1)}°';
    }
    if (_activeMode == 'pinch') {
      return '${deg.toStringAsFixed(1)}°  •  $scaleLabel';
    }
    return deg.abs() > 0.1
        ? '$scaleLabel  •  ${deg.toStringAsFixed(1)}°'
        : scaleLabel;
  }

  Widget _buildHandle({
    required Offset at,
    required SystemMouseCursor cursor,
    required Widget visual,
    required void Function(Offset global) onDown,
    required void Function(Offset global) onUpdate,
  }) {
    return Positioned(
      left: at.dx - 22,
      top: at.dy - 22,
      width: 44,
      height: 44,
      child: MouseRegion(
        cursor: cursor,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onPanDown: (d) => onDown(d.globalPosition),
          onPanUpdate: (d) => onUpdate(d.globalPosition),
          onPanEnd: (_) => _endDrag(),
          onPanCancel: _endDrag,
          child: Center(child: visual),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Px.of(context);
    final b = c.transformBounds;
    final a = c.transform;
    Offset pt(double x, double y) => c.canvasToScreen(_map(a, Offset(x, y)));

    final corners = [
      pt(b.left, b.top),
      pt(b.right, b.top),
      pt(b.right, b.bottom),
      pt(b.left, b.bottom),
    ];
    final cornerSpecs = [
      (-1, -1, Offset(b.left, b.top)),
      (1, -1, Offset(b.right, b.top)),
      (1, 1, Offset(b.right, b.bottom)),
      (-1, 1, Offset(b.left, b.bottom)),
    ];
    final edgeSpecs = [
      (0, -1, pt(b.center.dx, b.top), corners[1] - corners[0]),
      (1, 0, pt(b.right, b.center.dy), corners[2] - corners[1]),
      (0, 1, pt(b.center.dx, b.bottom), corners[3] - corners[2]),
      (-1, 0, pt(b.left, b.center.dy), corners[0] - corners[3]),
    ];

    final screenCenter = pt(b.center.dx, b.center.dy);
    final topCenter = pt(b.center.dx, b.top);
    final bottomCenter = pt(b.center.dx, b.bottom);
    var topOut = topCenter - bottomCenter;
    topOut = topOut.distance > 1e-4
        ? topOut / topOut.distance
        : const Offset(0, -1);
    final rawRotateAt = topCenter + topOut * 44.0;

    final guideXTop = c.canvasToScreen(Offset(c.doc.width / 2, 0));
    final guideXBottom =
        c.canvasToScreen(Offset(c.doc.width / 2, c.doc.height.toDouble()));
    final guideYLeft = c.canvasToScreen(Offset(0, c.doc.height / 2));
    final guideYRight =
        c.canvasToScreen(Offset(c.doc.width.toDouble(), c.doc.height / 2));

    return Positioned.fill(
      child: LayoutBuilder(
        builder: (context, constraints) {
          const safeX = 28.0;
          const safeTop = 28.0;
          const safeBottom = 76.0;
          final maxX = math.max(safeX, constraints.maxWidth - safeX);
          final maxY = math.max(safeTop, constraints.maxHeight - safeBottom);
          final rotateAt = Offset(
            rawRotateAt.dx.clamp(safeX, maxX).toDouble(),
            rawRotateAt.dy.clamp(safeTop, maxY).toDouble(),
          );

          final cornerVisual = Container(
            width: 14,
            height: 14,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: t.accent,
              border: Border.all(color: t.pill, width: 2),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.28),
                  blurRadius: 5,
                  spreadRadius: 0.5,
                ),
              ],
            ),
          );

          return Stack(
            children: [
              Positioned.fill(
                child: MouseRegion(
                  cursor: _activeMode == 'move'
                      ? SystemMouseCursors.grabbing
                      : SystemMouseCursors.grab,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onScaleStart: _onBodyScaleStart,
                    onScaleUpdate: _onBodyScaleUpdate,
                    onScaleEnd: (_) => _endDrag(),
                  ),
                ),
              ),
              Positioned.fill(
                child: IgnorePointer(
                  child: CustomPaint(
                    painter: _TransformGuidesPainter(
                      corners: corners,
                      topCenter: topCenter,
                      rotateAt: rotateAt,
                      accent: t.accent,
                      snapX: c.snapGuideX,
                      snapY: c.snapGuideY,
                      guideXTop: guideXTop,
                      guideXBottom: guideXBottom,
                      guideYLeft: guideYLeft,
                      guideYRight: guideYRight,
                    ),
                  ),
                ),
              ),
              for (var i = 0; i < 4; i++)
                _buildHandle(
                  at: corners[i],
                  cursor: _resizeCursor(corners[i] - screenCenter),
                  visual: cornerVisual,
                  onDown: (g) => _downHandle(
                    'corner',
                    g,
                    signX: cornerSpecs[i].$1,
                    signY: cornerSpecs[i].$2,
                    handleSrc: cornerSpecs[i].$3,
                  ),
                  onUpdate: _updateHandle,
                ),
              for (final edge in edgeSpecs)
                _buildHandle(
                  at: edge.$3,
                  cursor: _resizeCursor(edge.$3 - screenCenter),
                  visual: Transform.rotate(
                    angle: math.atan2(edge.$4.dy, edge.$4.dx),
                    child: Container(
                      width: 16,
                      height: 8,
                      decoration: BoxDecoration(
                        color: t.pill,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: t.accent, width: 1.8),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.25),
                            blurRadius: 4,
                            spreadRadius: 0.3,
                          ),
                        ],
                      ),
                    ),
                  ),
                  onDown: (g) => _downHandle(
                    'edge',
                    g,
                    signX: edge.$1,
                    signY: edge.$2,
                  ),
                  onUpdate: _updateHandle,
                ),
              _buildHandle(
                at: rotateAt,
                cursor: SystemMouseCursors.click,
                visual: Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: t.pill,
                    border: Border.all(color: t.accent, width: 2),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.28),
                        blurRadius: 5,
                        spreadRadius: 0.5,
                      ),
                    ],
                  ),
                  child: Icon(
                    Icons.rotate_right_rounded,
                    size: 14,
                    color: t.accent,
                  ),
                ),
                onDown: (g) => _downHandle('rotate', g),
                onUpdate: _updateHandle,
              ),
              if (_activeMode != null)
                Positioned(
                  top: 12,
                  left: 12,
                  right: 12,
                  child: IgnorePointer(
                    child: Center(
                      child: GlassPanel(
                        radius: 999,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 6),
                        child: Text(
                          _readoutText(),
                          style: Px.body(
                            context,
                            12,
                            weight: FontWeight.w600,
                            color: t.text,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _TransformGuidesPainter extends CustomPainter {
  const _TransformGuidesPainter({
    required this.corners,
    required this.topCenter,
    required this.rotateAt,
    required this.accent,
    required this.snapX,
    required this.snapY,
    required this.guideXTop,
    required this.guideXBottom,
    required this.guideYLeft,
    required this.guideYRight,
  });

  final List<Offset> corners;
  final Offset topCenter;
  final Offset rotateAt;
  final Color accent;
  final bool snapX;
  final bool snapY;
  final Offset guideXTop;
  final Offset guideXBottom;
  final Offset guideYLeft;
  final Offset guideYRight;

  @override
  void paint(Canvas canvas, Size size) {
    final boxPaint = Paint()
      ..color = accent.withValues(alpha: 0.78)
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke;

    if (corners.length == 4) {
      final path = Path()
        ..moveTo(corners[0].dx, corners[0].dy)
        ..lineTo(corners[1].dx, corners[1].dy)
        ..lineTo(corners[2].dx, corners[2].dy)
        ..lineTo(corners[3].dx, corners[3].dy)
        ..close();
      canvas.drawPath(path, boxPaint);
      canvas.drawLine(topCenter, rotateAt, boxPaint);
    }

    if (snapX || snapY) {
      final snapPaint = Paint()
        ..color = const Color(0xFF0A84FF)
        ..strokeWidth = 1.5;
      if (snapX) canvas.drawLine(guideXTop, guideXBottom, snapPaint);
      if (snapY) canvas.drawLine(guideYLeft, guideYRight, snapPaint);
    }
  }

  @override
  bool shouldRepaint(_TransformGuidesPainter old) =>
      snapX != old.snapX ||
      snapY != old.snapY ||
      topCenter != old.topCenter ||
      rotateAt != old.rotateAt ||
      corners != old.corners ||
      accent != old.accent;
}

class _ReferenceWindow extends StatefulWidget {
  const _ReferenceWindow({
    required this.c,
    required this.onClose,
    required this.onDrag,
  });

  final EditorController c;
  final VoidCallback onClose;
  final ValueChanged<Offset> onDrag;

  @override
  State<_ReferenceWindow> createState() => _ReferenceWindowState();
}

class _ReferenceWindowState extends State<_ReferenceWindow> {
  ui.Image? _refUi;

  @override
  void initState() {
    super.initState();
    _loadUi();
  }

  @override
  void dispose() {
    _refUi?.dispose();
    _refUi = null;
    super.dispose();
  }

  void _loadUi() {
    final ref = widget.c.referenceImage;
    if (ref != null) {
      ref.toUiImage().then((img) {
        if (!mounted || widget.c.referenceImage != ref) {
          img.dispose();
          return;
        }
        _refUi?.dispose();
        setState(() => _refUi = img);
      });
    } else {
      _refUi?.dispose();
      _refUi = null;
    }
  }

  Future<void> _pick() async {
    final r = await Exporter.pickImage();
    if (r != null) {
      widget.c.referenceImage = r;
      _loadUi();
    }
  }

  void _clear() {
    _refUi?.dispose();
    setState(() {
      widget.c.referenceImage = null;
      _refUi = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = Px.of(context);
    final ref = widget.c.referenceImage;
    return IbisWindow(
      title: tr(context, 'Reference'),
      onClose: widget.onClose,
      onDrag: widget.onDrag,
      trailing: ref != null
          ? Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: tr(context, 'Clear reference'),
                  icon: Icon(CupertinoIcons.trash, size: 18, color: t.muted),
                  onPressed: _clear,
                ),
                IconButton(
                  tooltip: tr(context, 'Load reference'),
                  icon: Icon(CupertinoIcons.photo, size: 18, color: t.text),
                  onPressed: _pick,
                ),
              ],
            )
          : null,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: ColoredBox(
          color: t.well,
          child: ref == null
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(CupertinoIcons.photo_on_rectangle,
                          size: 40, color: t.muted),
                      const SizedBox(height: 12),
                      PxPill(
                        label: tr(context, 'Load reference'),
                        icon: CupertinoIcons.plus,
                        small: true,
                        onTap: _pick,
                      ),
                    ],
                  ),
                )
              : _refUi == null
                  ? const Center(
                      child: SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    )
                  : InteractiveViewer(
                      minScale: 0.2,
                      maxScale: 6.0,
                      child: Center(
                        child: RawImage(
                          image: _refUi,
                          fit: BoxFit.contain,
                        ),
                      ),
                    ),
        ),
      ),
    );
  }
}
