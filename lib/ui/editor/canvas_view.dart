import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../../core/blend.dart';
import '../../core/raster.dart';
import '../../engine/brush.dart';
import '../../engine/dabs.dart';
import '../../engine/document.dart';
import '../../state/editor_controller.dart';
import '../theme.dart';

/// Hold this long without moving to turn a brush/eraser press into an
/// eyedropper.
const Duration _kLongPress = Duration(milliseconds: 450);

/// Finger travel (px) that cancels a pending long press and starts the stroke.
const double _kPressSlop = 6;

/// Screen radius (px) around a ruler handle that grabs it.
const double _kHandleHit = 22;

/// Stationary hold duration before a freehand stroke snaps into a QuickShape.
const Duration _kQuickShapeHold = Duration(milliseconds: 350);

/// Finger/stylus travel (logical px) that resets the QuickShape hold timer.
const double _kQuickShapeMoveSlop = 4.5;

enum _RulerDragMode { none, center, radiusX, radiusY }

class _ImgCache {
  _ImgCache(this.version);
  int version;
  ui.Image? image;
  bool loading = false;
}

class _OnionCache {
  _OnionCache(this.sig);
  String sig;
  ui.Image? image;
  bool loading = false;
}

class CanvasView extends StatefulWidget {
  const CanvasView({super.key, required this.c});
  final EditorController c;

  @override
  State<CanvasView> createState() => _CanvasViewState();
}

class _CanvasViewState extends State<CanvasView>
    with SingleTickerProviderStateMixin {
  final Map<String, _ImgCache> _layers = {};
  final Map<DabSprite, ui.Image> _sprites = {};
  final Map<int, _OnionCache> _onion = {};
  ui.Image? _checker;
  late final Ticker _ants;
  int _antPhase = 0;
  final Map<int, Offset> _pointers = {};
  bool _drawing = false;
  bool _navigating = false;
  bool _touchPanning = false;
  double _lastDist = 0;
  double _lastAngle = 0;
  double _rawRotation = 0;
  Offset _lastCenter = Offset.zero;
  bool _spaceDown = false;
  int _gestureTap = 0;
  bool _tapMoved = false;
  DateTime _tapStart = DateTime.now();

  // A brush/eraser press is held back until it moves or the long press fires,
  // so a long press can become an eyedropper without an undo step.
  Offset? _pendingDown;
  Offset _downScreen = Offset.zero;
  Timer? _pressTimer;
  Timer? _quickShapeTimer;
  Offset _quickShapeAnchor = Offset.zero;
  bool _quickPicking = false;
  Color? _prePickColor;
  Offset? _loupeAt;
  _RulerDragMode _rulerDrag = _RulerDragMode.none;
  Offset? _cursorPos;

  // Zero-flicker seamless layer commit state
  String? _pendingCommitLayerId;
  int? _pendingCommitVersion;
  List<Dab>? _pendingCommitDabs;
  BrushDef? _pendingCommitBrush;

  EditorController get c => widget.c;

  @override
  void initState() {
    super.initState();
    _ants = createTicker((_) {
      if (c.selection != null ||
          c.liveSelect != null ||
          c.liveLasso.isNotEmpty) {
        if (mounted) setState(() => _antPhase++);
      }
    });
    // Only start ants ticker if selection is actually active
    if (c.selection != null || c.liveSelect != null || c.liveLasso.isNotEmpty) {
      _ants.start();
    }
    c.addListener(_onController);
    c.strokeNotifier.addListener(_onStrokeUpdate);
    _makeChecker();
    // Prewarm sprite for current brush
    final sprite = getSprite(c.brush, c.brushSize);
    sprite.image().then((img) {
      _sprites[sprite] = img;
      if (mounted) setState(() {});
    });
  }

  void _onStrokeUpdate() {
    if (mounted) setState(() {});
  }

  Future<void> _makeChecker() async {
    final px = Uint8List(32 * 32 * 4);
    for (var y = 0; y < 32; y++) {
      for (var x = 0; x < 32; x++) {
        final dark = ((x ~/ 16) + (y ~/ 16)) % 2 == 0;
        final i = (y * 32 + x) * 4;
        final v = dark ? 227 : 255;
        px[i] = v;
        px[i + 1] = dark ? 221 : 255;
        px[i + 2] = dark ? 210 : 255;
        px[i + 3] = 255;
      }
    }
    final img = await decodeImageFromPixels(
      px,
      32,
      32,
      ui.PixelFormat.rgba8888,
    );
    if (mounted) setState(() => _checker = img);
  }

  void _onController() {
    final hasSelect = c.selection != null || c.liveSelect != null || c.liveLasso.isNotEmpty;
    if (hasSelect && !_ants.isActive) {
      _ants.start();
    } else if (!hasSelect && _ants.isActive) {
      _ants.stop();
    }
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _ants.dispose();
    _pressTimer?.cancel();
    _quickShapeTimer?.cancel();
    c.removeListener(_onController);
    c.strokeNotifier.removeListener(_onStrokeUpdate);
    for (final entry in _layers.values) {
      entry.image?.dispose();
    }
    for (final entry in _onion.values) {
      entry.image?.dispose();
    }
    _checker?.dispose();
    super.dispose();
  }

  void _disposeImageDeferred(ui.Image? img) {
    if (img == null) return;
    SchedulerBinding.instance.addPostFrameCallback((_) => img.dispose());
  }

  ui.Image? _layerImage(PaintLayer l) {
    var cache = _layers[l.id];
    if (cache != null && cache.version == l.version && cache.image != null) {
      return cache.image;
    }
    if (cache == null) {
      cache = _ImgCache(l.version);
      _layers[l.id] = cache;
    } else if (cache.version != l.version) {
      cache.version = l.version;
      cache.loading = false;
    }
    if (!cache.loading) {
      cache.loading = true;
      final requestedVersion = l.version;
      l.raster.toUiImage().then((img) {
        if (!mounted) {
          img.dispose();
          return;
        }
        if (cache != null && cache.version == requestedVersion) {
          final old = cache.image;
          cache.image = img;
          cache.loading = false;
          if (old != null && old != img) _disposeImageDeferred(old);
          if (_pendingCommitLayerId == l.id &&
              requestedVersion >= (_pendingCommitVersion ?? 0)) {
            _pendingCommitDabs = null;
            _pendingCommitBrush = null;
          }
          setState(() {});
        } else {
          img.dispose();
        }
      });
    }
    return cache.image;
  }

  ui.Image? _spriteImage(DabSprite s) {
    final cached = _sprites[s];
    if (cached != null) return cached;
    s.image().then((img) {
      _sprites[s] = img;
      if (mounted) setState(() {});
    });
    return null;
  }

  ui.Image? _onionImage(int frameIndex) {
    final frame = c.doc.frames[frameIndex];
    final sig = frame.layers
        .map((l) => '${l.id}:${l.version}:${l.visible}:${l.opacity}:${l.blend.index}')
        .join(',');
    var cache = _onion[frameIndex];
    if (cache != null && cache.sig == sig && cache.image != null) {
      return cache.image;
    }
    if (cache == null) {
      cache = _OnionCache(sig);
      _onion[frameIndex] = cache;
    } else if (cache.sig != sig) {
      cache.sig = sig;
      cache.loading = false;
    }
    if (!cache.loading) {
      cache.loading = true;
      final comp = Raster(c.doc.width, c.doc.height);
      for (final l in frame.layers) {
        if (l.visible) {
          comp.composite(l.raster, opacity: l.opacity, mode: l.blend);
        }
      }
      comp.toUiImage().then((img) {
        if (!mounted) {
          img.dispose();
          return;
        }
        if (cache != null && cache.sig == sig) {
          final old = cache.image;
          cache.image = img;
          cache.loading = false;
          if (old != null && old != img) _disposeImageDeferred(old);
          setState(() {});
        } else {
          img.dispose();
        }
      });
    }
    return cache.image;
  }

  _RulerDragMode _hitRulerHandle(Offset screen) {
    if (c.ruler == RulerKind.none || c.ruler == RulerKind.line) {
      return _RulerDragMode.none;
    }
    final ctr = c.rulerCenter;
    if ((c.canvasToScreen(ctr) - screen).distance <= _kHandleHit) {
      return _RulerDragMode.center;
    }
    if (c.ruler == RulerKind.circle || c.ruler == RulerKind.ellipse) {
      final rx = c.rulerRadii.width;
      final ry = c.ruler == RulerKind.circle ? rx : c.rulerRadii.height;
      if ((c.canvasToScreen(Offset(ctr.dx + rx, ctr.dy)) - screen).distance <=
          _kHandleHit) {
        return _RulerDragMode.radiusX;
      }
      if ((c.canvasToScreen(Offset(ctr.dx, ctr.dy + ry)) - screen).distance <=
          _kHandleHit) {
        return _RulerDragMode.radiusY;
      }
    }
    return _RulerDragMode.none;
  }

  void _updateRulerDrag(Offset canvas) {
    final ctr = c.rulerCenter;
    switch (_rulerDrag) {
      case _RulerDragMode.none:
        break;
      case _RulerDragMode.center:
        c.setRulerGeometry(center: canvas);
      case _RulerDragMode.radiusX:
        if (c.ruler == RulerKind.circle) {
          final r = math.max(8.0, (canvas - ctr).distance);
          c.setRulerGeometry(radii: Size(r, r));
        } else {
          final rx = math.max(8.0, (canvas.dx - ctr.dx).abs());
          c.setRulerGeometry(radii: Size(rx, c.rulerRadii.height));
        }
      case _RulerDragMode.radiusY:
        if (c.ruler == RulerKind.circle) {
          final r = math.max(8.0, (canvas - ctr).distance);
          c.setRulerGeometry(radii: Size(r, r));
        } else {
          final ry = math.max(8.0, (canvas.dy - ctr.dy).abs());
          c.setRulerGeometry(radii: Size(c.rulerRadii.width, ry));
        }
    }
  }

  bool _isPalmRejectedTool(ToolType t) =>
      t == ToolType.brush ||
      t == ToolType.smudge ||
      t == ToolType.eraser ||
      t == ToolType.shape ||
      t == ToolType.fill;

  void _cancelQuickShapeTimer() {
    _quickShapeTimer?.cancel();
    _quickShapeTimer = null;
  }

  void _restartQuickShapeTimer() {
    _cancelQuickShapeTimer();
    if (!c.quickShapeEnabled || c.quickShapeSnapped) return;
    _quickShapeTimer = Timer(_kQuickShapeHold, _onQuickShapeHold);
  }

  void _onQuickShapeHold() {
    _quickShapeTimer = null;
    if (!_drawing || _quickPicking) return;
    if (c.quickShapeEnabled && !c.quickShapeSnapped) {
      if (c.trySnapQuickShape() && mounted) {
        setState(() {});
      }
    }
  }

  /// Drops pending timers and ends an eyedropper in progress.
  void _abandonPress() {
    _pressTimer?.cancel();
    _pressTimer = null;
    _cancelQuickShapeTimer();
    _pendingDown = null;
    if (_quickPicking) {
      _quickPicking = false;
      _prePickColor = null;
      _loupeAt = null;
      c.endQuickPick();
    }
  }

  void _onLongPress() {
    _pressTimer = null;
    _cancelQuickShapeTimer();
    final at = _pendingDown;
    if (at == null || !_drawing) return;
    _pendingDown = null;
    // Cancel the initial tap dab and switch smoothly to eyedropper loupe
    c.cancelStroke();
    _prePickColor = c.color;
    _quickPicking = true;
    _loupeAt = _downScreen;
    c.startQuickPick(at);
    if (mounted) setState(() {});
  }

  void _down(PointerDownEvent e) {
    _pointers[e.pointer] = e.localPosition;
    if (_pointers.length == 1) {
      final canvas = c.screenToCanvas(e.localPosition);
      if (c.tool == ToolType.hand || _spaceDown || e.buttons == kSecondaryButton) {
        _navigating = true;
        _lastCenter = e.localPosition;
      } else if (c.palmRejection &&
          e.kind == PointerDeviceKind.touch &&
          _isPalmRejectedTool(c.tool)) {
        _touchPanning = true;
        _lastCenter = e.localPosition;
      } else {
        final rulerHit = _hitRulerHandle(e.localPosition);
        if (rulerHit != _RulerDragMode.none) {
          _rulerDrag = rulerHit;
          _updateRulerDrag(canvas);
        } else {
          _drawing = true;
          _cursorPos = e.localPosition;
          final pressure = _pressure(e);
          // Start stroke immediately with ZERO latency!
          c.pointerDown(canvas, pressure);
          if (c.tool == ToolType.brush ||
              c.tool == ToolType.smudge ||
              c.tool == ToolType.eraser) {
            _pendingDown = canvas;
            _downScreen = e.localPosition;
            _pressTimer?.cancel();
            _pressTimer = Timer(_kLongPress, _onLongPress);
            if (c.tool == ToolType.brush || c.tool == ToolType.eraser) {
              _quickShapeAnchor = e.localPosition;
              _restartQuickShapeTimer();
            }
          }
        }
      }
    } else if (_pointers.length == 2) {
      if (_drawing) {
        // A second finger turns the gesture into navigation: drop the
        // in-progress stroke so no half-applied preview stays behind.
        final started = !_quickPicking;
        _abandonPress();
        _drawing = false;
        if (started) c.cancelStroke();
      }
      _touchPanning = false;
      _rulerDrag = _RulerDragMode.none;
      _navigating = true;
      _gestureTap = 2;
      _tapMoved = false;
      _tapStart = DateTime.now();
      final pts = _pointers.values.toList();
      _lastCenter = (pts[0] + pts[1]) / 2;
      _lastDist = (pts[0] - pts[1]).distance;
      _lastAngle = math.atan2(pts[0].dy - pts[1].dy, pts[0].dx - pts[1].dx);
      _rawRotation = c.rotation;
    } else if (_pointers.length == 3) {
      _gestureTap = 3;
      _tapMoved = false;
      _tapStart = DateTime.now();
    }
  }

  double _pressure(PointerEvent e) {
    if (e.kind == PointerDeviceKind.mouse) return 0.6;
    return e.pressure <= 0 ? 0.5 : e.pressure.clamp(0.0, 1.0);
  }

  void _move(PointerMoveEvent e) {
    if (!_pointers.containsKey(e.pointer)) return;
    _pointers[e.pointer] = e.localPosition;
    if (_navigating && _pointers.length >= 2) {
      final pts = _pointers.values.toList();
      final center = (pts[0] + pts[1]) / 2;
      final dist = (pts[0] - pts[1]).distance;
      final angle = math.atan2(pts[0].dy - pts[1].dy, pts[0].dx - pts[1].dx);
      if ((center - _lastCenter).distance > 6 || (dist - _lastDist).abs() > 6) {
        _tapMoved = true;
      }
      c.pan += center - _lastCenter;
      if (_lastDist > 0) c.zoomBy(dist / _lastDist, center);
      var dAngle = (angle - _lastAngle) * 180 / math.pi;
      if (dAngle > 180) dAngle -= 360;
      if (dAngle < -180) dAngle += 360;
      _rawRotation += dAngle;
      if (c.snapEnabled) {
        final mod = (_rawRotation % 90).abs();
        if (mod <= 3.0 || (90.0 - mod).abs() <= 3.0) {
          c.rotation = (_rawRotation / 90.0).round() * 90.0;
        } else {
          c.rotation = _rawRotation;
        }
      } else {
        c.rotation = _rawRotation;
      }
      _lastCenter = center;
      _lastDist = dist;
      _lastAngle = angle;
      c.notify();
    } else if (_touchPanning) {
      c.pan += e.delta;
      _lastCenter = e.localPosition;
      c.notify();
    } else if (_navigating) {
      c.pan += e.localPosition - _lastCenter;
      _lastCenter = e.localPosition;
      c.notify();
    } else if (_rulerDrag != _RulerDragMode.none) {
      _updateRulerDrag(c.screenToCanvas(e.localPosition));
    } else if (_drawing) {
      _cursorPos = e.localPosition;
      final canvas = c.screenToCanvas(e.localPosition);
      if (_quickPicking) {
        _loupeAt = e.localPosition;
        c.updateQuickPick(canvas);
      } else {
        if (_pressTimer != null &&
            (e.localPosition - _downScreen).distance > _kPressSlop) {
          _pressTimer?.cancel();
          _pressTimer = null;
          _pendingDown = null;
        }
        if ((c.tool == ToolType.brush || c.tool == ToolType.eraser) &&
            c.quickShapeEnabled &&
            !c.quickShapeSnapped &&
            (e.localPosition - _quickShapeAnchor).distance >
                _kQuickShapeMoveSlop) {
          _quickShapeAnchor = e.localPosition;
          _restartQuickShapeTimer();
        }
        c.pointerMove(canvas, _pressure(e));
      }
    }
  }

  void _up(PointerUpEvent e) {
    _pointers.remove(e.pointer);
    if (_pointers.isEmpty) {
      _cursorPos = null;
      _touchPanning = false;
      _cancelQuickShapeTimer();
      if (_rulerDrag != _RulerDragMode.none) {
        _rulerDrag = _RulerDragMode.none;
      } else if (_drawing) {
        _drawing = false;
        _pressTimer?.cancel();
        _pressTimer = null;
        _pendingDown = null;
        final at = c.screenToCanvas(e.localPosition);
        if (_quickPicking) {
          _abandonPress();
        } else {
          if (c.liveDabs.isNotEmpty && c.liveBrush != null) {
            _pendingCommitLayerId = c.doc.activeLayer.id;
            _pendingCommitVersion = c.doc.activeLayer.version + 1;
            _pendingCommitDabs = List.of(c.liveDabs);
            _pendingCommitBrush = c.liveBrush;
          }
          c.pointerUp(at);
        }
      } else if (_gestureTap > 0 &&
          !_tapMoved &&
          DateTime.now().difference(_tapStart).inMilliseconds < 350) {
        if (_gestureTap == 2) c.undoAction();
        if (_gestureTap == 3) c.redoAction();
      }
      _gestureTap = 0;
      _navigating = false;
    } else if (_pointers.length == 1) {
      _lastCenter = _pointers.values.first;
      _lastDist = 0;
    }
  }

  void _cancel(PointerCancelEvent e) {
    _pointers.remove(e.pointer);
    if (_pointers.isEmpty) {
      _cursorPos = null;
      _touchPanning = false;
      _rulerDrag = _RulerDragMode.none;
      _cancelQuickShapeTimer();
      if (_drawing) {
        _drawing = false;
        final started = !_quickPicking;
        _abandonPress();
        if (started) c.cancelStroke();
      }
      _gestureTap = 0;
      _navigating = false;
    } else if (_pointers.length == 1) {
      _lastCenter = _pointers.values.first;
      _lastDist = 0;
    }
  }

  void _signal(PointerSignalEvent e) {
    if (e is PointerScrollEvent) {
      c.zoomBy(e.scrollDelta.dy < 0 ? 1.1 : 1 / 1.1, e.localPosition);
    }
  }

  void setSpace(bool down) {
    _spaceDown = down;
  }

  @override
  Widget build(BuildContext context) {
    final t = Px.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        c.viewport = constraints.biggest;
        return Stack(
          fit: StackFit.expand,
          children: [
            MouseRegion(
              onExit: (_) {
                if (_cursorPos != null && mounted) {
                  setState(() => _cursorPos = null);
                }
              },
              child: Listener(
                onPointerDown: _down,
                onPointerMove: _move,
                onPointerUp: _up,
                onPointerCancel: _cancel,
                onPointerSignal: _signal,
                onPointerHover: (e) {
                  if (c.showBrushCursor &&
                      (c.tool == ToolType.brush ||
                          c.tool == ToolType.smudge ||
                          c.tool == ToolType.eraser)) {
                    setState(() => _cursorPos = e.localPosition);
                  } else if (_cursorPos != null) {
                    setState(() => _cursorPos = null);
                  }
                },
                behavior: HitTestBehavior.opaque,
                child: CustomPaint(
                painter: _CanvasPainter(
                  c: c,
                  tokens: t,
                  layerImage: _layerImage,
                  spriteImage: _spriteImage,
                  onionImage: _onionImage,
                  checker: _checker,
                  antPhase: _antPhase,
                  tick: c.tick,
                  strokeTick: c.strokeNotifier.value,
                  cursorPos: _cursorPos,
                  pendingCommitLayerId: _pendingCommitLayerId,
                  pendingCommitDabs: _pendingCommitDabs,
                  pendingCommitBrush: _pendingCommitBrush,
                ),
                size: Size.infinite,
              ),
            ),
            ),
            if (c.quickShapeSnapped)
              Positioned(
                top: 12,
                left: 0,
                right: 0,
                child: IgnorePointer(
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: t.chip,
                        borderRadius: BorderRadius.circular(999),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x28000000),
                            blurRadius: 10,
                            offset: Offset(0, 3),
                          ),
                        ],
                      ),
                      child: Text(
                        c.quickShapeLabel ?? 'QuickShape',
                        style: TextStyle(
                          color: t.text,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0.2,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            if (_quickPicking && c.quickPickColor != null && _loupeAt != null)
              _loupe(constraints.biggest, c.quickPickColor!),
          ],
        );
      },
    );
  }

  /// Dual-color swatch of the colour under a long-press eyedropper (top) and
  /// the prior colour (bottom), shown above the finger (or below it when there
  /// is no room).
  Widget _loupe(Size vp, Color color) {
    const size = 68.0;
    final at = _loupeAt!;
    var top = at.dy - size - 36;
    if (top < 8) top = at.dy + 36;
    final maxLeft = math.max(8.0, vp.width - size - 8);
    final maxTop = math.max(8.0, vp.height - size - 8);
    final left = math.min(math.max(at.dx - size / 2, 8.0), maxLeft);
    top = math.min(math.max(top, 8.0), maxTop);
    return Positioned(
      left: left,
      top: top,
      child: IgnorePointer(
        child: _QuickPickLoupe(
          newColor: color,
          prevColor: _prePickColor ?? color,
          size: size,
        ),
      ),
    );
  }
}

class _QuickPickLoupe extends StatelessWidget {
  const _QuickPickLoupe({
    required this.newColor,
    required this.prevColor,
    this.size = 68.0,
  });

  final Color newColor;
  final Color prevColor;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(color: Color(0x99000000), blurRadius: 8),
        ],
      ),
      child: CustomPaint(
        painter: _QuickPickLoupePainter(
          newColor: newColor,
          prevColor: prevColor,
        ),
        size: Size.square(size),
      ),
    );
  }
}

class _QuickPickLoupePainter extends CustomPainter {
  const _QuickPickLoupePainter({
    required this.newColor,
    required this.prevColor,
  });

  final Color newColor;
  final Color prevColor;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final center = rect.center;
    final radius = math.min(size.width, size.height) / 2;

    canvas.save();
    canvas.clipPath(Path()..addOval(rect));

    // Checkerboard backing for semi-transparent colours.
    const cell = 8.0;
    final lightPaint = Paint()..color = const Color(0xFFFFFFFF);
    final darkPaint = Paint()..color = const Color(0xFFE3DDD2);
    for (var y = 0.0; y < size.height; y += cell) {
      for (var x = 0.0; x < size.width; x += cell) {
        final isDark = ((x ~/ cell) + (y ~/ cell)) % 2 == 0;
        canvas.drawRect(
          Rect.fromLTWH(x, y, cell, cell),
          isDark ? darkPaint : lightPaint,
        );
      }
    }

    // Top half = newly sampled colour, bottom half = pre-pick colour.
    canvas.drawRect(
      Rect.fromLTRB(0, 0, size.width, size.height / 2),
      Paint()..color = newColor,
    );
    canvas.drawRect(
      Rect.fromLTRB(0, size.height / 2, size.width, size.height),
      Paint()..color = prevColor,
    );

    // Subtle divider between top and bottom halves.
    canvas.drawLine(
      Offset(0, size.height / 2),
      Offset(size.width, size.height / 2),
      Paint()
        ..color = const Color(0x33000000)
        ..strokeWidth = 1.0,
    );
    canvas.restore();

    // Crisp white outer ring with subtle dark rim.
    canvas.drawCircle(
      center,
      radius - 1.5,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.0
        ..color = Colors.white,
    );
    canvas.drawCircle(
      center,
      radius - 0.5,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8
        ..color = const Color(0x44000000),
    );
  }

  @override
  bool shouldRepaint(_QuickPickLoupePainter old) =>
      old.newColor != newColor || old.prevColor != prevColor;
}

class _CanvasPainter extends CustomPainter {
  _CanvasPainter({
    required this.c,
    required this.tokens,
    required this.layerImage,
    required this.spriteImage,
    required this.onionImage,
    required this.checker,
    required this.antPhase,
    required this.tick,
    required this.strokeTick,
    this.cursorPos,
    this.pendingCommitLayerId,
    this.pendingCommitDabs,
    this.pendingCommitBrush,
  });

  final EditorController c;
  final PxTokens tokens;
  final ui.Image? Function(PaintLayer) layerImage;
  final ui.Image? Function(DabSprite) spriteImage;
  final ui.Image? Function(int) onionImage;
  final ui.Image? checker;
  final int antPhase;
  final int tick;
  final int strokeTick;
  final Offset? cursorPos;
  final String? pendingCommitLayerId;
  final List<Dab>? pendingCommitDabs;
  final BrushDef? pendingCommitBrush;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawColor(tokens.canvasBg, ui.BlendMode.srcOver);
    canvas.save();
    canvas.translate(c.pan.dx, c.pan.dy);
    canvas.rotate(c.rotation * math.pi / 180);
    canvas.scale(c.zoom);
    if (c.mirror) canvas.scale(-1, 1);
    canvas.translate(-c.doc.width / 2, -c.doc.height / 2);
    final bounds = Rect.fromLTWH(
      0,
      0,
      c.doc.width.toDouble(),
      c.doc.height.toDouble(),
    );

    canvas.save();
    canvas.clipRect(bounds);
    if (c.paperTemplate != PaperTemplate.none || c.paperWarmTint) {
      canvas.drawRect(
        bounds,
        Paint()
          ..color = c.paperWarmTint ? const Color(0xFFFAF5E8) : Colors.white,
      );
      if (c.paperTemplate != PaperTemplate.none) {
        _drawPaperTemplate(canvas, bounds);
      }
    } else {
      _drawChecker(canvas, bounds);
    }

    if (c.onionSkin && !c.playing && c.doc.frames.length > 1) {
      final prev = c.doc.frameIndex - 1;
      if (prev >= 0) {
        final img = onionImage(prev);
        if (img != null) {
          canvas.drawImage(
            img,
            Offset.zero,
            Paint()
              ..color = const Color(0x50E4573D)
              ..blendMode = ui.BlendMode.modulate,
          );
        }
      }
    }

    final layers = c.doc.layers;
    for (var i = 0; i < layers.length; i++) {
      final l = layers[i];
      if (!l.visible) continue;
      final img = layerImage(l);
      final paint = Paint()
        ..color = Colors.white.withValues(alpha: l.opacity)
        ..blendMode = pixBlendToUi[l.blend]!
        ..filterQuality = FilterQuality.low;

      if (c.transforming && i == c.doc.frame.activeIndex) {
        final src = c.transformSource;
        if (src != null) {
          final simg = layerImage(
            PaintLayer(id: '__tf', name: '', raster: src),
          );
          if (simg != null) {
            canvas.save();
            final b = c.transformBounds;
            final a = c.transform;
            canvas.transform(
              Float64List.fromList([
                a.a,
                a.c,
                0,
                0,
                a.b,
                a.d,
                0,
                0,
                0,
                0,
                1,
                0,
                a.tx,
                a.ty,
                0,
                1,
              ]),
            );
            canvas.drawImage(simg, b.topLeft, paint);
            canvas.restore();
          }
        }
        continue;
      }

      // Direct in-layer active stroke drawing:
      // ZERO-GPU-ALLOCATION FAST PATH: If not erasing and opacity == 1,
      // draw directly to canvas without calling saveLayer (prevents GPU offscreen flush).
      if (i == c.doc.frame.activeIndex) {
        final dabsToDraw = c.liveDabs.isNotEmpty
            ? c.liveDabs
            : (pendingCommitLayerId == l.id ? pendingCommitDabs : null);
        final brushToDraw = c.liveBrush ?? pendingCommitBrush;
        final needsSaveLayer = (brushToDraw?.erase ?? false) || l.opacity < 0.999;

        if (needsSaveLayer) {
          canvas.saveLayer(bounds, paint);
        }
        if (img != null) {
          canvas.drawImage(img, Offset.zero, needsSaveLayer ? (Paint()..filterQuality = FilterQuality.low) : paint);
        }
        if (dabsToDraw != null && dabsToDraw.isNotEmpty && brushToDraw != null) {
          _drawDabsBatch(canvas, dabsToDraw, brushToDraw, spriteImage);
        }
        if (needsSaveLayer) {
          canvas.restore();
        }
        continue;
      }

      if (l.clipped && i > 0) {
        final below = layerImage(layers[i - 1]);
        if (below != null) {
          canvas.saveLayer(bounds, Paint());
          if (img != null) canvas.drawImage(img, Offset.zero, paint);
          canvas.drawImage(
            below,
            Offset.zero,
            Paint()..blendMode = ui.BlendMode.dstIn,
          );
          canvas.restore();
          continue;
        }
      }
      if (img != null) {
        canvas.drawImage(img, Offset.zero, paint);
      }
    }

    if (c.grid) _drawGrid(canvas, bounds);
    _drawRulerGuides(canvas, bounds);
    _drawLiveShape(canvas);
    _drawSelection(canvas);
    _drawTransform(canvas, bounds);
    canvas.restore();

    canvas.drawRect(
      bounds,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1 / c.zoom
        ..color = tokens.panelBorder,
    );
    canvas.restore();

    // Procreate Brush Cursor Ring (matches Procreate iPad cursor ring)
    if (c.showBrushCursor &&
        cursorPos != null &&
        (c.tool == ToolType.brush ||
            c.tool == ToolType.smudge ||
            c.tool == ToolType.eraser)) {
      final r = (c.brushSize * c.zoom) / 2;
      if (r >= 2.0) {
        canvas.drawCircle(
          cursorPos!,
          r + 0.5,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.0
            ..color = const Color(0x66000000),
        );
        canvas.drawCircle(
          cursorPos!,
          r,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.2
            ..color = const Color(0xEEFFFFFF),
        );
      }
    }
  }

  void _drawDabsBatch(
    Canvas canvas,
    List<Dab> dabs,
    BrushDef brush,
    ui.Image? Function(DabSprite) spriteImage,
  ) {
    if (dabs.isEmpty) return;
    final firstSprite = dabs.first.sprite;
    final img = firstSprite.syncImage ?? spriteImage(firstSprite);
    if (img == null) return;

    final isErase = brush.erase;
    final isSmudge = brush.smudge > 0 || brush.blurAmount > 0;
    final n = dabs.length;

    try {
      final rect = Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble());
      final rects = List<Rect>.filled(n, rect);
      final transforms = List<RSTransform>.generate(n, (i) {
        final d = dabs[i];
        final angleRad = d.angle * math.pi / 180;
        final scale = d.size / img.width;
        return RSTransform.fromComponents(
          rotation: angleRad,
          scale: scale,
          anchorX: img.width / 2,
          anchorY: img.height / 2,
          translateX: d.x,
          translateY: d.y,
        );
      });

      final colors = List<Color>.generate(n, (i) {
        final d = dabs[i];
        if (isErase) {
          return Color.fromARGB((d.opacity * 255).round().clamp(0, 255), 255, 255, 255);
        } else if (isSmudge) {
          return Color.fromARGB((d.opacity * 60).round().clamp(0, 255), d.r, d.g, d.b);
        } else {
          return Color.fromARGB((d.opacity * 255).round().clamp(0, 255), d.r, d.g, d.b);
        }
      });

      canvas.drawAtlas(
        img,
        transforms,
        rects,
        colors,
        ui.BlendMode.modulate,
        null,
        Paint()
          ..filterQuality = FilterQuality.low
          ..blendMode = isErase ? ui.BlendMode.dstOut : ui.BlendMode.srcOver,
      );
    } catch (_) {
      // Direct draw fallback
      for (final d in dabs) {
        canvas.save();
        canvas.translate(d.x, d.y);
        canvas.rotate(d.angle * math.pi / 180);
        final half = d.size / 2;
        final rect = Rect.fromLTWH(-half, -half, d.size, d.size);
        final paint = Paint()..filterQuality = FilterQuality.medium;
        if (isErase) {
          paint
            ..blendMode = ui.BlendMode.dstOut
            ..color = Colors.white.withValues(alpha: d.opacity);
        } else {
          final col = isSmudge
              ? Color.fromARGB((d.opacity * 60).round().clamp(0, 255), d.r, d.g, d.b)
              : Color.fromARGB((d.opacity * 255).round().clamp(0, 255), d.r, d.g, d.b);
          paint
            ..blendMode = ui.BlendMode.srcOver
            ..colorFilter = ColorFilter.mode(col, ui.BlendMode.srcIn);
        }
        canvas.drawImageRect(
          img,
          Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
          rect,
          paint,
        );
        canvas.restore();
      }
    }
  }

  void _drawChecker(Canvas canvas, Rect bounds) {
    if (checker != null) {
      canvas.drawRect(
        bounds,
        Paint()
          ..shader = ui.ImageShader(
            checker!,
            ui.TileMode.repeated,
            ui.TileMode.repeated,
            Matrix4.identity().storage,
          ),
      );
    } else {
      canvas.drawRect(bounds, Paint()..color = Colors.white);
    }
  }

  void _drawPaperTemplate(Canvas canvas, Rect bounds) {
    final w = bounds.width;
    final h = bounds.height;
    final sw = 1 / c.zoom;
    final ink = Paint()
      ..color = const Color(0x4D6482A0)
      ..style = PaintingStyle.stroke
      ..strokeWidth = sw;
    final majorInk = Paint()
      ..color = const Color(0x80547290)
      ..style = PaintingStyle.stroke
      ..strokeWidth = sw;
    final marginInk = Paint()
      ..color = const Color(0x7AD9534F)
      ..style = PaintingStyle.stroke
      ..strokeWidth = sw;

    switch (c.paperTemplate) {
      case PaperTemplate.none:
        break;
      case PaperTemplate.ruled:
        const step = 48.0;
        for (var y = step; y < h; y += step) {
          canvas.drawLine(Offset(0, y), Offset(w, y), ink);
        }
        final marginX = w * 0.12;
        canvas.drawLine(Offset(marginX, 0), Offset(marginX, h), marginInk);
      case PaperTemplate.grid:
        const step = 40.0;
        for (var i = 1; i * step < w; i++) {
          final x = i * step;
          canvas.drawLine(
            Offset(x, 0),
            Offset(x, h),
            i % 5 == 0 ? majorInk : ink,
          );
        }
        for (var i = 1; i * step < h; i++) {
          final y = i * step;
          canvas.drawLine(
            Offset(0, y),
            Offset(w, y),
            i % 5 == 0 ? majorInk : ink,
          );
        }
      case PaperTemplate.dotted:
        const step = 40.0;
        final dotPaint = Paint()
          ..color = const Color(0x666482A0)
          ..style = PaintingStyle.fill;
        final r = 1.4 / c.zoom;
        for (var x = step; x < w; x += step) {
          for (var y = step; y < h; y += step) {
            canvas.drawCircle(Offset(x, y), r, dotPaint);
          }
        }
      case PaperTemplate.cornell:
        const step = 48.0;
        final cueX = w * 0.25;
        final summaryY = h * 0.85;
        for (var y = step; y < summaryY; y += step) {
          canvas.drawLine(Offset(0, y), Offset(w, y), ink);
        }
        canvas.drawLine(Offset(cueX, 0), Offset(cueX, summaryY), majorInk);
        canvas.drawLine(Offset(0, summaryY), Offset(w, summaryY), majorInk);
      case PaperTemplate.isometric:
        const stepX = 48.0;
        final slope = math.tan(math.pi / 6);
        final stepY = 2 * stepX * slope;
        for (var x = stepX; x < w; x += stepX) {
          canvas.drawLine(Offset(x, 0), Offset(x, h), ink);
        }
        final startNeg = (-(w * slope) / stepY).floor() * stepY;
        for (var y0 = startNeg; y0 <= h; y0 += stepY) {
          canvas.drawLine(Offset(0, y0), Offset(w, y0 + w * slope), ink);
        }
        for (var y0 = 0.0; y0 <= h + w * slope; y0 += stepY) {
          canvas.drawLine(Offset(0, y0), Offset(w, y0 - w * slope), ink);
        }
    }
  }

  void _drawGrid(Canvas canvas, Rect bounds) {
    final paint = Paint()
      ..color = const Color(0x30000000)
      ..strokeWidth = 1 / c.zoom;
    const step = 64.0;
    for (var x = 0.0; x <= bounds.right; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, bounds.bottom), paint);
    }
    for (var y = 0.0; y <= bounds.bottom; y += step) {
      canvas.drawLine(Offset(0, y), Offset(bounds.right, y), paint);
    }
  }

  /// Draws the active ruler's guides plus its centre handle. Everything is in
  /// canvas pixels, so it follows the view's zoom and rotation. Lines get a
  /// dark halo under the accent stroke so they read on any colour.
  void _drawRulerGuides(Canvas canvas, Rect bounds) {
    final g = c.rulerGuide;
    if (g.kind == RulerKind.none || g.kind == RulerKind.line) return;
    final z = c.zoom;
    final ctr = g.center;
    final reach = math.max(bounds.width, bounds.height) * 3;
    final path = Path();
    switch (g.kind) {
      case RulerKind.symmetry:
      case RulerKind.kaleidoscope:
        for (var k = 0; k < g.count; k++) {
          final a = math.pi * k / g.count;
          final dx = math.cos(a) * reach, dy = math.sin(a) * reach;
          path
            ..moveTo(ctr.dx - dx, ctr.dy - dy)
            ..lineTo(ctr.dx + dx, ctr.dy + dy);
        }
      case RulerKind.mirror:
        if (g.axis != MirrorAxis.horizontal) {
          path
            ..moveTo(ctr.dx, ctr.dy - reach)
            ..lineTo(ctr.dx, ctr.dy + reach);
        }
        if (g.axis != MirrorAxis.vertical) {
          path
            ..moveTo(ctr.dx - reach, ctr.dy)
            ..lineTo(ctr.dx + reach, ctr.dy);
        }
      case RulerKind.circle:
      case RulerKind.ellipse:
        // A circle uses the width for both semi-axes, matching the snap.
        final rx = g.radii.width;
        final ry = g.kind == RulerKind.circle ? g.radii.width : g.radii.height;
        path.addOval(Rect.fromCenter(center: ctr, width: rx * 2, height: ry * 2));
      case RulerKind.vanishing:
        for (var k = 0; k < g.count; k++) {
          final a = 2 * math.pi * k / g.count;
          path
            ..moveTo(ctr.dx, ctr.dy)
            ..lineTo(ctr.dx + math.cos(a) * reach, ctr.dy + math.sin(a) * reach);
        }
        path
          ..moveTo(ctr.dx - reach, ctr.dy)
          ..lineTo(ctr.dx + reach, ctr.dy);
      case RulerKind.none:
      case RulerKind.line:
        break;
    }
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3 / z
        ..color = const Color(0xB3000000),
    );
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1 / z
        ..color = tokens.accent,
    );

    // Centre handle: drag it to move the ruler (see _rulerDrag).
    canvas.drawCircle(ctr, 7 / z, Paint()..color = const Color(0xFF000000));
    canvas.drawCircle(ctr, 5 / z, Paint()..color = tokens.accent);

    if (g.kind == RulerKind.circle || g.kind == RulerKind.ellipse) {
      final rx = g.radii.width;
      final ry = g.kind == RulerKind.circle ? rx : g.radii.height;
      final rightHandle = Offset(ctr.dx + rx, ctr.dy);
      final bottomHandle = Offset(ctr.dx, ctr.dy + ry);
      final halo = Paint()..color = const Color(0xFF000000);
      final fill = Paint()..color = tokens.accent;
      canvas.drawCircle(rightHandle, 6 / z, halo);
      canvas.drawCircle(rightHandle, 4 / z, fill);
      canvas.drawCircle(bottomHandle, 6 / z, halo);
      canvas.drawCircle(bottomHandle, 4 / z, fill);
    }
  }

  void _drawTransform(Canvas canvas, Rect bounds) {
    if (!c.transforming) return;
    if (!c.snapGuideX && !c.snapGuideY) return;
    final paint = Paint()
      ..color = const Color(0xFF00C2FF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5 / c.zoom;
    if (c.snapGuideX) {
      final cx = c.doc.width / 2;
      canvas.drawLine(Offset(cx, 0), Offset(cx, bounds.height), paint);
    }
    if (c.snapGuideY) {
      final cy = c.doc.height / 2;
      canvas.drawLine(Offset(0, cy), Offset(bounds.width, cy), paint);
    }
  }

  void _drawLiveShape(Canvas canvas) {
    final r = c.liveShape;
    if (r == null) return;
    final paint = Paint()
      ..color = c.color
      ..style = c.shapeFill ? PaintingStyle.fill : PaintingStyle.stroke
      ..strokeWidth = c.shapeWidth
      ..isAntiAlias = true;
    switch (c.shapeKind) {
      case ShapeKind.line:
        canvas.drawLine(r.topLeft, r.bottomRight, paint);
      case ShapeKind.rect:
        canvas.drawRect(r, paint);
      case ShapeKind.ellipse:
        canvas.drawOval(r, paint);
      case ShapeKind.star:
        final path = Path();
        final cx = r.center.dx, cy = r.center.dy;
        final ro = math.min(r.width, r.height) / 2;
        final ri = ro * 0.45;
        for (var i = 0; i < 10; i++) {
          final a = -math.pi / 2 + i * math.pi / 5;
          final rad = i.isEven ? ro : ri;
          final p = Offset(cx + rad * math.cos(a), cy + rad * math.sin(a));
          if (i == 0) {
            path.moveTo(p.dx, p.dy);
          } else {
            path.lineTo(p.dx, p.dy);
          }
        }
        path.close();
        canvas.drawPath(path, paint);
    }
  }

  void _drawSelection(Canvas canvas) {
    final lineBlack = Paint()
      ..color = const Color(0xFF171512)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5 / c.zoom;
    final lineWhite = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5 / c.zoom;
    final fillBlack = Paint()..color = const Color(0xFF171512);
    final fillWhite = Paint()..color = Colors.white;
    if (c.liveSelect != null) {
      final r = c.liveSelect!;
      if (c.selectShape == SelectShape.ellipse) {
        canvas.drawOval(r, lineBlack);
        canvas.drawOval(r, lineWhite);
      } else {
        canvas.drawRect(r, lineBlack);
        canvas.drawRect(r, lineWhite);
      }
    }
    if (c.liveLasso.length > 1) {
      final path = Path()..moveTo(c.liveLasso.first.dx, c.liveLasso.first.dy);
      for (final p in c.liveLasso.skip(1)) {
        path.lineTo(p.dx, p.dy);
      }
      canvas.drawPath(path, lineWhite);
    }
    if (c.selection != null && c.selectionBoundary.isNotEmpty) {
      final phase = (antPhase ~/ 2) % 8;
      for (final p in c.selectionBoundary) {
        final on = ((p.dx + p.dy + phase) ~/ 4) % 2 == 0;
        canvas.drawRect(
          Rect.fromLTWH(p.dx, p.dy, 1, 1),
          on ? fillWhite : fillBlack,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_CanvasPainter old) =>
      old.tick != tick ||
      old.strokeTick != strokeTick ||
      old.antPhase != antPhase ||
      old.cursorPos != cursorPos ||
      old.c != c;
}
