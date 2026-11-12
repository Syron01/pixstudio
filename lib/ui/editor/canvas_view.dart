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

  void _down(PointerDownEvent e) {
    _pointers[e.pointer] = e.localPosition;
    if (_pointers.length == 1) {
      final canvas = c.screenToCanvas(e.localPosition);
      if (c.tool == ToolType.hand ||
          _spaceDown ||
          e.buttons == kSecondaryButton) {
        _navigating = true;
        _lastCenter = e.localPosition;
      } else {
        _drawing = true;
        c.pointerDown(canvas, _pressure(e));
      }
    } else if (_pointers.length == 2) {
      if (_drawing) {
        // A second finger turns the gesture into navigation: drop the
        // in-progress stroke so no half-applied preview stays behind.
        _drawing = false;
        c.cancelStroke();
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
    } else if (_drawing) {
      c.pointerMove(c.screenToCanvas(e.localPosition), _pressure(e));
    }
  }

  void _up(PointerUpEvent e) {
    _pointers.remove(e.pointer);
    if (_pointers.isEmpty) {
      if (_drawing) {
        _drawing = false;
        c.pointerUp(c.screenToCanvas(e.localPosition));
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
      if (_drawing) {
        _drawing = false;
        c.cancelStroke();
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
        return Listener(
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
        );
      },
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
    if (c.ruler == RulerKind.symmetry) _drawSymmetry(canvas, bounds);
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

  void _drawSymmetry(Canvas canvas, Rect bounds) {
    final paint = Paint()
      ..color = const Color(0x60FF9EBB)
      ..strokeWidth = 1 / c.zoom;
    final cx = bounds.center.dx, cy = bounds.center.dy;
    for (var k = 0; k < c.symmetryAxes; k++) {
      final a = math.pi * k / c.symmetryAxes;
      final dx = math.cos(a) * bounds.width, dy = math.sin(a) * bounds.height;
      canvas.drawLine(
        Offset(cx - dx, cy - dy),
        Offset(cx + dx, cy + dy),
        paint,
      );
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
      canvas.drawRect(c.liveSelect!, lineBlack);
      canvas.drawRect(c.liveSelect!, lineWhite);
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
