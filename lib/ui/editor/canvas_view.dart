import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../../core/blend.dart';
import '../../core/raster.dart';
import '../../engine/dabs.dart';
import '../../engine/document.dart';
import '../../state/editor_controller.dart';
import '../theme.dart';

/// Hold this long without moving to turn a brush/eraser press into an
/// eyedropper.
const Duration _kLongPress = Duration(milliseconds: 450);

/// Finger travel (px) that cancels a pending long press and starts the stroke.
const double _kPressSlop = 6;

/// Screen radius (px) around the ruler centre that grabs the handle.
const double _kHandleHit = 22;

class _ImgCache {
  _ImgCache(this.version);
  int version;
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
  final Map<int, ui.Image> _onion = {};
  ui.Image? _checker;
  late final Ticker _ants;
  int _antPhase = 0;
  final Map<int, Offset> _pointers = {};
  bool _drawing = false;
  bool _navigating = false;
  double _lastDist = 0;
  double _lastAngle = 0;
  Offset _lastCenter = Offset.zero;
  bool _spaceDown = false;
  int _gestureTap = 0;
  bool _tapMoved = false;
  DateTime _tapStart = DateTime.now();

  // A brush/eraser press is held back until it moves or the long press fires,
  // so a long press can become an eyedropper without an undo step.
  Offset? _pendingDown;
  double _pendingPressure = 0;
  Offset _downScreen = Offset.zero;
  Timer? _pressTimer;
  bool _quickPicking = false;
  Offset? _loupeAt;
  bool _handleDrag = false;

  EditorController get c => widget.c;

  @override
  void initState() {
    super.initState();
    _ants = createTicker((_) {
      if (c.selection != null ||
          c.liveSelect != null ||
          c.liveLasso.isNotEmpty) {
        setState(() => _antPhase++);
      }
    });
    _ants.start();
    c.addListener(_onController);
    _makeChecker();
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
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _ants.dispose();
    _pressTimer?.cancel();
    c.removeListener(_onController);
    super.dispose();
  }

  ui.Image? _layerImage(PaintLayer l) {
    final cache = _layers[l.id];
    if (cache != null && cache.version == l.version && cache.image != null) {
      return cache.image;
    }
    if (cache == null || cache.version != l.version) {
      _layers[l.id] = _ImgCache(l.version);
    }
    final entry = _layers[l.id]!;
    if (!entry.loading) {
      entry.loading = true;
      l.raster.toUiImage().then((img) {
        entry.image = img;
        entry.loading = false;
        if (mounted) setState(() {});
      });
    }
    return entry.image;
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
    final cached = _onion[frameIndex];
    if (cached != null) return cached;
    final frame = c.doc.frames[frameIndex];
    final comp = Raster(c.doc.width, c.doc.height);
    for (final l in frame.layers) {
      if (l.visible) {
        comp.composite(l.raster, opacity: l.opacity, mode: l.blend);
      }
    }
    comp.toUiImage().then((img) {
      _onion[frameIndex] = img;
      if (mounted) setState(() {});
    });
    return null;
  }

  bool _overRulerHandle(Offset screen) {
    if (c.ruler == RulerKind.none || c.ruler == RulerKind.line) return false;
    return (c.canvasToScreen(c.rulerCenter) - screen).distance <= _kHandleHit;
  }

  /// Drops a held-back press and ends an eyedropper in progress.
  void _abandonPress() {
    _pressTimer?.cancel();
    _pressTimer = null;
    _pendingDown = null;
    if (_quickPicking) {
      _quickPicking = false;
      _loupeAt = null;
      c.endQuickPick();
    }
  }

  void _onLongPress() {
    _pressTimer = null;
    final at = _pendingDown;
    if (at == null || !_drawing) return;
    _pendingDown = null;
    _quickPicking = true;
    _loupeAt = _downScreen;
    c.startQuickPick(at);
  }

  void _down(PointerDownEvent e) {
    _pointers[e.pointer] = e.localPosition;
    if (_pointers.length == 1) {
      final canvas = c.screenToCanvas(e.localPosition);
      if (c.tool == ToolType.hand ||
          _spaceDown ||
          e.buttons == kSecondaryButton) {
        _navigating = true;
        _lastCenter = e.localPosition;
      } else if (_overRulerHandle(e.localPosition)) {
        _handleDrag = true;
        c.setRulerGeometry(center: canvas);
      } else {
        _drawing = true;
        final pressure = _pressure(e);
        if (c.tool == ToolType.brush || c.tool == ToolType.eraser) {
          _pendingDown = canvas;
          _pendingPressure = pressure;
          _downScreen = e.localPosition;
          _pressTimer?.cancel();
          _pressTimer = Timer(_kLongPress, _onLongPress);
        } else {
          c.pointerDown(canvas, pressure);
        }
      }
    } else if (_pointers.length == 2) {
      if (_drawing) {
        // A second finger turns the gesture into navigation: drop the
        // in-progress stroke so no half-applied preview stays behind.
        final started = _pendingDown == null && !_quickPicking;
        _abandonPress();
        _drawing = false;
        if (started) c.cancelStroke();
      }
      _navigating = true;
      _gestureTap = 2;
      _tapMoved = false;
      _tapStart = DateTime.now();
      final pts = _pointers.values.toList();
      _lastCenter = (pts[0] + pts[1]) / 2;
      _lastDist = (pts[0] - pts[1]).distance;
      _lastAngle = math.atan2(pts[0].dy - pts[1].dy, pts[0].dx - pts[1].dx);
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
      c.rotation += (angle - _lastAngle) * 180 / math.pi;
      _lastCenter = center;
      _lastDist = dist;
      _lastAngle = angle;
      c.notify();
    } else if (_navigating) {
      c.pan += e.localPosition - _lastCenter;
      _lastCenter = e.localPosition;
      c.notify();
    } else if (_handleDrag) {
      c.setRulerGeometry(center: c.screenToCanvas(e.localPosition));
    } else if (_drawing) {
      final canvas = c.screenToCanvas(e.localPosition);
      if (_quickPicking) {
        _loupeAt = e.localPosition;
        c.updateQuickPick(canvas);
      } else if (_pendingDown != null) {
        if ((e.localPosition - _downScreen).distance <= _kPressSlop) return;
        _pressTimer?.cancel();
        _pressTimer = null;
        c.pointerDown(_pendingDown!, _pendingPressure);
        _pendingDown = null;
        c.pointerMove(canvas, _pressure(e));
      } else {
        c.pointerMove(canvas, _pressure(e));
      }
    }
  }

  void _up(PointerUpEvent e) {
    _pointers.remove(e.pointer);
    if (_pointers.isEmpty) {
      if (_handleDrag) {
        _handleDrag = false;
      } else if (_drawing) {
        _drawing = false;
        final at = c.screenToCanvas(e.localPosition);
        if (_quickPicking) {
          _abandonPress();
        } else if (_pendingDown != null) {
          // Tap or short press that never moved: start and end the stroke now.
          _pressTimer?.cancel();
          _pressTimer = null;
          c.pointerDown(_pendingDown!, _pendingPressure);
          _pendingDown = null;
          c.pointerUp(at);
        } else {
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
      _handleDrag = false;
      if (_drawing) {
        _drawing = false;
        final started = _pendingDown == null && !_quickPicking;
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
            Listener(
              onPointerDown: _down,
              onPointerMove: _move,
              onPointerUp: _up,
              onPointerCancel: _cancel,
              onPointerSignal: _signal,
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
                ),
                size: Size.infinite,
              ),
            ),
            if (_quickPicking && c.quickPickColor != null && _loupeAt != null)
              _loupe(constraints.biggest, c.quickPickColor!),
          ],
        );
      },
    );
  }

  /// Swatch of the colour under a long-press eyedropper, shown above the
  /// finger (or below it when there is no room).
  Widget _loupe(Size vp, Color color) {
    const size = 64.0;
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
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 3),
            boxShadow: const [
              BoxShadow(color: Color(0x99000000), blurRadius: 8),
            ],
          ),
        ),
      ),
    );
  }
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
  });

  final EditorController c;
  final PxTokens tokens;
  final ui.Image? Function(PaintLayer) layerImage;
  final ui.Image? Function(DabSprite) spriteImage;
  final ui.Image? Function(int) onionImage;
  final ui.Image? checker;
  final int antPhase;
  final int tick;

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
    _drawChecker(canvas, bounds);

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

    canvas.saveLayer(bounds, Paint());
    final layers = c.doc.layers;
    for (var i = 0; i < layers.length; i++) {
      final l = layers[i];
      if (!l.visible) continue;
      final img = layerImage(l);
      if (img == null) continue;
      final paint = Paint()
        ..color = Colors.white.withValues(alpha: l.opacity)
        ..blendMode = pixBlendToUi[l.blend]!
        ..filterQuality = FilterQuality.medium;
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
            canvas.translate(b.left, b.top);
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
            canvas.drawImage(simg, Offset.zero, paint);
            canvas.restore();
          }
        }
        continue;
      }
      if (l.clipped && i > 0) {
        final below = layerImage(layers[i - 1]);
        if (below != null) {
          canvas.saveLayer(bounds, Paint());
          canvas.drawImage(img, Offset.zero, paint);
          canvas.drawImage(
            below,
            Offset.zero,
            Paint()..blendMode = ui.BlendMode.dstIn,
          );
          canvas.restore();
          continue;
        }
      }
      canvas.drawImage(img, Offset.zero, paint);
    }

    final live = c.liveBrush;
    if (live != null && c.liveDabs.isNotEmpty) {
      for (final d in c.liveDabs) {
        final img = spriteImage(d.sprite);
        if (img == null) continue;
        canvas.save();
        canvas.translate(d.x, d.y);
        canvas.rotate(d.angle * math.pi / 180);
        final half = d.size / 2;
        final rect = Rect.fromLTWH(-half, -half, d.size, d.size);
        final paint = Paint();
        if (live.erase) {
          paint
            ..blendMode = ui.BlendMode.dstOut
            ..color = Colors.white.withValues(alpha: d.opacity);
        } else if (live.smudge > 0 || live.blurAmount > 0) {
          paint
            ..blendMode = ui.BlendMode.srcOver
            ..color = Color.fromARGB((d.opacity * 60).round(), d.r, d.g, d.b);
        } else {
          paint
            ..blendMode = ui.BlendMode.modulate
            ..color = Color.fromARGB((d.opacity * 255).round(), d.r, d.g, d.b);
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
    canvas.restore();

    if (c.grid) _drawGrid(canvas, bounds);
    _drawRulerGuides(canvas, bounds);
    _drawSelection(canvas);
    canvas.restore();

    canvas.drawRect(
      bounds,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1 / c.zoom
        ..color = tokens.panelBorder,
    );
    canvas.restore();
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

    // Centre handle: drag it to move the ruler (see _handleDrag).
    canvas.drawCircle(ctr, 7 / z, Paint()..color = const Color(0xFF000000));
    canvas.drawCircle(ctr, 5 / z, Paint()..color = tokens.accent);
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
      old.tick != tick || old.antPhase != antPhase || old.c != c;
}
