import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

import '../core/raster.dart';
import '../core/stroke.dart';
import '../engine/brush.dart';
import '../engine/dabs.dart';
import '../engine/document.dart';
import '../engine/fill.dart';
import '../engine/filters.dart';
import '../engine/selection.dart';
import '../engine/transform.dart';
import 'persistence.dart';

enum ToolType { brush, eraser, fill, picker, select, transform, move, shape, text, hand }

enum SelectShape { rect, ellipse, lasso, wand }

enum ShapeKind { line, rect, ellipse, star }

enum RulerKind { none, line, symmetry }

class EditorController extends ChangeNotifier {
  EditorController({
    required this.doc,
    required this.projectId,
    required this.store,
  });

  final PaintDocument doc;
  final String projectId;
  final ProjectStore store;
  final UndoStack undo = UndoStack();

  ToolType tool = ToolType.brush;
  BrushDef brush = kBrushCatalog.first;
  double brushSize = 24;
  double brushOpacity = 1;
  int stabilizer = 2;
  bool pressureEnabled = true;
  double pressureGamma = 1;
  Color color = const Color(0xFF2A2622);
  List<Color> palette = const [
    Color(0xFF171512), Color(0xFF5B544C), Color(0xFF9C938A), Color(0xFFF4EFE6),
    Color(0xFFE4573D), Color(0xFFF2A03D), Color(0xFFF6D33C), Color(0xFF7FB069),
    Color(0xFF3E8E7E), Color(0xFF4A7FB5), Color(0xFF5A67C9), Color(0xFF8E5AA8),
    Color(0xFFD96C9F), Color(0xFFF6C9D4), Color(0xFF8A5A3B), Color(0xFFC9B79C),
  ];
  final List<Color> recent = [];

  SelectShape selectShape = SelectShape.rect;
  int wandTolerance = 32;
  int fillTolerance = 32;
  bool fillContiguous = true;
  ShapeKind shapeKind = ShapeKind.rect;
  bool shapeFill = false;
  double shapeWidth = 6;
  RulerKind ruler = RulerKind.none;
  int symmetryAxes = 2;
  bool grid = false;
  bool mirror = false;

  double zoom = 1;
  Offset pan = Offset.zero;
  double rotation = 0;
  Size viewport = Size.zero;

  List<Dab> liveDabs = [];
  BrushDef? liveBrush;
  Rect? liveShape;
  Rect? liveSelect;
  List<Offset> liveLasso = [];

  Raster? selection;
  List<Offset> selectionBoundary = [];

  bool transforming = false;
  Affine transform = const Affine.identity();
  Raster? _transformSource;
  Rect _transformBounds = Rect.zero;

  double _fps = 8;
  double get fps => _fps;
  set fps(double v) {
    _fps = v.clamp(1, 60);
    if (playing) {
      _playTimer?.cancel();
      _startPlayTimer();
    }
  }

  bool playing = false;
  bool onionSkin = true;
  Timer? _playTimer;

  bool timelapseEnabled = true;
  final List<Raster> timelapseFrames = [];

  void Function(Offset at)? onRequestText;
  void Function(String message)? onToast;

  int tick = 0;
  Timer? _saveTimer;
  bool _dirty = false;
  bool _strokeActive = false;
  final List<StrokePoint> _pts = [];
  late Stabilizer _stab;
  int _seed = 1;
  Offset? _moveLast;
  Offset? _downAt;

  void notify() {
    tick++;
    notifyListeners();
  }

  void toast(String m) => onToast?.call(m);

  // ---------- view ----------
  void fitView() {
    if (viewport.isEmpty) return;
    zoom = math.min(
            viewport.width / doc.width, viewport.height / doc.height) *
        0.9;
    pan = Offset(viewport.width / 2, viewport.height / 2);
    rotation = 0;
    notify();
  }

  void zoomBy(double f, [Offset? focal]) {
    final old = zoom;
    zoom = (zoom * f).clamp(0.02, 64);
    if (focal != null) {
      pan = focal + (pan - focal) * (zoom / old);
    }
    notify();
  }

  Offset screenToCanvas(Offset s) {
    var p = s - pan;
    if (rotation != 0) {
      final r = -rotation * math.pi / 180;
      p = Offset(p.dx * math.cos(r) - p.dy * math.sin(r),
          p.dx * math.sin(r) + p.dy * math.cos(r));
    }
    return p / zoom + Offset(doc.width / 2, doc.height / 2);
  }

  Offset canvasToScreen(Offset c) {
    var p = (c - Offset(doc.width / 2, doc.height / 2)) * zoom;
    if (rotation != 0) {
      final r = rotation * math.pi / 180;
      p = Offset(p.dx * math.cos(r) - p.dy * math.sin(r),
          p.dx * math.sin(r) + p.dy * math.cos(r));
    }
    return p + pan;
  }

  // ---------- strokes ----------
  BrushDef get effectiveBrush => tool == ToolType.eraser
      ? (brush.category == BrushCategory.eraser
          ? brush
          : brushById('eraser_hard'))
      : brush;

  void pointerDown(Offset canvas, double pressure) {
    _downAt = canvas;
    switch (tool) {
      case ToolType.brush:
      case ToolType.eraser:
        final layer = doc.activeLayer;
        if (layer.locked) {
          toast('Layer is locked');
          return;
        }
        undo.push(UndoStack.capture(doc, changedLayers: [layer.id]));
        _strokeActive = true;
        _stab = Stabilizer(stabilizer);
        _seed = DateTime.now().microsecondsSinceEpoch & 0xffff;
        _pts.clear();
        _pts.add(_stab.feed(StrokePoint(canvas.dx, canvas.dy,
            pressureEnabled ? pressure : 0.7)));
        liveBrush = effectiveBrush;
        liveDabs = _genDabs();
        notify();
      case ToolType.move:
        if (doc.activeLayer.locked) {
          toast('Layer is locked');
          return;
        }
        undo.push(UndoStack.capture(doc, changedLayers: [doc.activeLayer.id]));
        _moveLast = canvas;
        _strokeActive = true;
      case ToolType.select:
        _strokeActive = true;
        if (selectShape == SelectShape.lasso) {
          liveLasso = [canvas];
        } else {
          liveSelect = Rect.fromPoints(canvas, canvas);
        }
        notify();
      case ToolType.shape:
        _strokeActive = true;
        liveShape = Rect.fromPoints(canvas, canvas);
        notify();
      case ToolType.fill:
      case ToolType.picker:
      case ToolType.text:
      case ToolType.transform:
      case ToolType.hand:
        break;
    }
  }

  void pointerMove(Offset canvas, double pressure) {
    if (!_strokeActive) return;
    switch (tool) {
      case ToolType.brush:
      case ToolType.eraser:
        _pts.add(_stab.feed(StrokePoint(canvas.dx, canvas.dy,
            pressureEnabled ? pressure : 0.7)));
        liveDabs = _genDabs();
        notify();
      case ToolType.move:
        if (_moveLast != null) {
          final d = canvas - _moveLast!;
          _shiftLayer(doc.activeLayer, d.dx.round(), d.dy.round());
          _moveLast = canvas;
          notify();
        }
      case ToolType.select:
        if (selectShape == SelectShape.lasso) {
          liveLasso.add(canvas);
        } else {
          liveSelect = Rect.fromPoints(_downAt!, canvas);
        }
        notify();
      case ToolType.shape:
        liveShape = Rect.fromPoints(_downAt!, canvas);
        notify();
      default:
        break;
    }
  }

  Future<void> pointerUp(Offset canvas) async {
    if (!_strokeActive) {
      if (tool == ToolType.fill) await _doFill(canvas);
      if (tool == ToolType.picker) _doPick(canvas);
      if (tool == ToolType.text) onRequestText?.call(canvas);
      return;
    }
    _strokeActive = false;
    switch (tool) {
      case ToolType.brush:
      case ToolType.eraser:
        final layer = doc.activeLayer;
        final dabs = _withSymmetry(liveDabs);
        stampDabs(layer.raster, dabs, liveBrush!,
            mask: selection, alphaLock: layer.alphaLock);
        layer.bump();
        liveDabs = [];
        liveBrush = null;
        _afterCommit();
      case ToolType.move:
        _moveLast = null;
        _afterCommit();
      case ToolType.select:
        _commitSelect(canvas);
      case ToolType.shape:
        final r = liveShape;
        liveShape = null;
        if (r != null && (r.width > 1 || r.height > 1)) {
          await _commitShape(r);
        }
        notify();
      default:
        break;
    }
  }

  void cancelStroke() {
    _strokeActive = false;
    _pts.clear();
    liveDabs = [];
    liveBrush = null;
    liveShape = null;
    liveSelect = null;
    liveLasso = [];
    _moveLast = null;
    notify();
  }

  List<Dab> _genDabs() {
    var pts = _pts;
    if (ruler == RulerKind.line && pts.length > 1) {
      pts = [pts.first, pts.last];
    }
    return generateDabs(pts, effectiveBrush, brushSize, brushOpacity,
        color.toARGB32(),
        seed: _seed, pressureGamma: pressureGamma);
  }

  List<Dab> _withSymmetry(List<Dab> dabs) {
    if (ruler != RulerKind.symmetry || symmetryAxes < 2) return dabs;
    final cx = doc.width / 2, cy = doc.height / 2;
    final out = <Dab>[];
    for (final d in dabs) {
      out.add(d);
      for (var k = 1; k < symmetryAxes; k++) {
        final a = 2 * math.pi * k / symmetryAxes;
        final cos = math.cos(a), sin = math.sin(a);
        final dx = d.x - cx, dy = d.y - cy;
        out.add(Dab(cx + dx * cos - dy * sin, cy + dx * sin + dy * cos,
            d.size, d.angle + a * 180 / math.pi, d.opacity, d.r, d.g, d.b, d.sprite));
        out.add(Dab(cx + dx * cos + dy * sin, cy + dx * sin - dy * cos,
            d.size, -d.angle + a * 180 / math.pi, d.opacity, d.r, d.g, d.b, d.sprite));
      }
    }
    return out;
  }

  void _shiftLayer(PaintLayer layer, int dx, int dy) {
    if (dx == 0 && dy == 0) return;
    final src = layer.raster;
    final out = Raster(src.width, src.height);
    for (var y = 0; y < src.height; y++) {
      final sy = y - dy;
      if (sy < 0 || sy >= src.height) continue;
      for (var x = 0; x < src.width; x++) {
        final sx = x - dx;
        if (sx < 0 || sx >= src.width) continue;
        final si = src.idx(sx, sy), di = out.idx(x, y);
        out.bytes[di] = src.bytes[si];
        out.bytes[di + 1] = src.bytes[si + 1];
        out.bytes[di + 2] = src.bytes[si + 2];
        out.bytes[di + 3] = src.bytes[si + 3];
      }
    }
    src.bytes.setAll(0, out.bytes);
    layer.bump();
  }

  Future<void> _doFill(Offset at) async {
    final layer = doc.activeLayer;
    if (layer.locked) {
      toast('Layer is locked');
      return;
    }
    final x = at.dx.floor().clamp(0, doc.width - 1);
    final y = at.dy.floor().clamp(0, doc.height - 1);
    undo.push(UndoStack.capture(doc, changedLayers: [layer.id]));
    final job = FillJob(Uint8List.fromList(layer.raster.bytes), doc.width,
        doc.height, x, y, color.toARGB32(), fillTolerance, fillContiguous);
    final res = await compute(runFill, job);
    if (selection != null) {
      for (var i = 3; i < res.bytes.length; i += 4) {
        final m = selection!.bytes[i];
        if (m == 0) {
          res.bytes[i - 3] = layer.raster.bytes[i - 3];
          res.bytes[i - 2] = layer.raster.bytes[i - 2];
          res.bytes[i - 1] = layer.raster.bytes[i - 1];
          res.bytes[i] = layer.raster.bytes[i];
        }
      }
    }
    layer.raster.bytes.setAll(0, res.bytes);
    layer.bump();
    _afterCommit();
  }

  void _doPick(Offset at) {
    final comp = composite();
    final x = at.dx.floor().clamp(0, doc.width - 1);
    final y = at.dy.floor().clamp(0, doc.height - 1);
    final i = comp.idx(x, y);
    setColor(Color.fromARGB(comp.bytes[i + 3], comp.bytes[i], comp.bytes[i + 1],
        comp.bytes[i + 2]));
  }

  void _commitSelect(Offset at) {
    Raster? m;
    switch (selectShape) {
      case SelectShape.rect:
        if (liveSelect != null && liveSelect!.width > 2) {
          m = rectMask(doc.width, doc.height, liveSelect!);
        }
      case SelectShape.ellipse:
        if (liveSelect != null && liveSelect!.width > 2) {
          m = ellipseMask(doc.width, doc.height, liveSelect!);
        }
      case SelectShape.lasso:
        if (liveLasso.length > 2) {
          m = polygonMask(doc.width, doc.height, liveLasso);
        }
      case SelectShape.wand:
        m = wandMask(composite(), at.dx.floor().clamp(0, doc.width - 1),
            at.dy.floor().clamp(0, doc.height - 1), wandTolerance);
    }
    liveSelect = null;
    liveLasso = [];
    if (m != null && !maskIsEmpty(m)) {
      selection = m;
      selectionBoundary = maskBoundary(m);
    }
    notify();
  }

  void selectAll() {
    selection = rectMask(doc.width, doc.height,
        Rect.fromLTWH(0, 0, doc.width.toDouble(), doc.height.toDouble()));
    selectionBoundary = maskBoundary(selection!);
    notify();
  }

  void clearSelection() {
    selection = null;
    selectionBoundary = [];
    notify();
  }

  void invertSelection() {
    if (selection == null) return;
    invertMask(selection!);
    selectionBoundary = maskBoundary(selection!);
    notify();
  }

  void featherSelection(int r) {
    if (selection == null) return;
    featherMask(selection!, r);
    selectionBoundary = maskBoundary(selection!);
    notify();
  }

  void deleteSelected() {
    final layer = doc.activeLayer;
    if (selection == null || layer.locked) return;
    undo.push(UndoStack.capture(doc, changedLayers: [layer.id]));
    for (var i = 3; i < layer.raster.bytes.length; i += 4) {
      final m = selection!.bytes[i];
      if (m > 0) {
        layer.raster.bytes[i] =
            (layer.raster.bytes[i] * (255 - m) / 255).round();
      }
    }
    layer.bump();
    _afterCommit();
  }

  // ---------- transform ----------
  void beginTransform() {
    final layer = doc.activeLayer;
    if (layer.locked) {
      toast('Layer is locked');
      return;
    }
    if (selection != null) {
      _transformBounds = maskBounds(selection!);
      final b = _transformBounds;
      final src = Raster(b.width.toInt(), b.height.toInt());
      for (var y = 0; y < src.height; y++) {
        for (var x = 0; x < src.width; x++) {
          final si = layer.raster.idx(x + b.left.toInt(), y + b.top.toInt());
          final di = src.idx(x, y);
          for (var c = 0; c < 4; c++) {
            src.bytes[di + c] = layer.raster.bytes[si + c];
          }
        }
      }
      _transformSource = src;
    } else {
      _transformBounds =
          Rect.fromLTWH(0, 0, doc.width.toDouble(), doc.height.toDouble());
      _transformSource = layer.raster.clone();
    }
    transforming = true;
    transform = const Affine.identity();
    notify();
  }

  void setTransform(Affine a) {
    transform = a;
    notify();
  }

  void commitTransform() {
    if (!transforming || _transformSource == null) return;
    final layer = doc.activeLayer;
    undo.push(UndoStack.capture(doc, changedLayers: [layer.id]));
    final moved = transform.apply(_transformSource!);
    if (selection != null) {
      final b = _transformBounds;
      for (var y = 0; y < b.height.toInt(); y++) {
        for (var x = 0; x < b.width.toInt(); x++) {
          final i = layer.raster.idx(x + b.left.toInt(), y + b.top.toInt());
          layer.raster.bytes[i + 3] = 0;
        }
      }
      layer.raster.composite(moved, dx: b.left.toInt(), dy: b.top.toInt());
    } else {
      layer.raster.bytes.setAll(0, moved.bytes);
    }
    layer.bump();
    transforming = false;
    _transformSource = null;
    _afterCommit();
  }

  void cancelTransform() {
    transforming = false;
    _transformSource = null;
    notify();
  }

  Raster? get transformSource => _transformSource;
  Rect get transformBounds => _transformBounds;

  // ---------- shapes & text ----------
  Future<void> _commitShape(Rect r) async {
    final layer = doc.activeLayer;
    if (layer.locked) return;
    undo.push(UndoStack.capture(doc, changedLayers: [layer.id]));
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final paint = Paint()
      ..color = color
      ..style = shapeFill ? PaintingStyle.fill : PaintingStyle.stroke
      ..strokeWidth = shapeWidth
      ..isAntiAlias = true;
    switch (shapeKind) {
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
    final image = await recorder.endRecording().toImage(
        doc.width, doc.height);
    final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    image.dispose();
    if (data == null) return;
    final shapeRaster =
        Raster.fromBytes(doc.width, doc.height, data.buffer.asUint8List());
    layer.raster.composite(shapeRaster, mask: selection);
    layer.bump();
    _afterCommit();
  }

  Future<void> commitText(String text, double fontSize, String fontFamily,
      Offset at, {bool bold = false}) async {
    if (text.isEmpty) return;
    final layer = doc.activeLayer;
    if (layer.locked) return;
    undo.push(UndoStack.capture(doc, changedLayers: [layer.id]));
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: color,
          fontSize: fontSize,
          fontFamily: fontFamily,
          fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    tp.paint(canvas, at);
    final image = await recorder.endRecording().toImage(doc.width, doc.height);
    final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    image.dispose();
    if (data == null) return;
    layer.raster.composite(
        Raster.fromBytes(doc.width, doc.height, data.buffer.asUint8List()),
        mask: selection);
    layer.bump();
    _afterCommit();
  }

  // ---------- filters ----------
  Future<void> applyFilter(String name, Map<String, double> params) async {
    final layer = doc.activeLayer;
    if (layer.locked) {
      toast('Layer is locked');
      return;
    }
    undo.push(UndoStack.capture(doc, changedLayers: [layer.id]));
    final job = FilterJob(Uint8List.fromList(layer.raster.bytes), doc.width,
        doc.height, name, params);
    final out = await compute(runFilter, job);
    if (selection != null) {
      for (var i = 0; i < out.length; i += 4) {
        final m = selection!.bytes[i + 3] / 255;
        for (var c = 0; c < 4; c++) {
          layer.raster.bytes[i + c] = (out[i + c] * m +
                  layer.raster.bytes[i + c] * (1 - m))
              .round();
        }
      }
    } else {
      layer.raster.bytes.setAll(0, out);
    }
    layer.bump();
    _afterCommit();
  }

  // ---------- layers ----------
  void _structureUndo() => undo.push(UndoStack.capture(doc, changedLayers: []));

  void addLayer() {
    _structureUndo();
    final f = doc.frame;
    final l = PaintLayer(
        id: 'l${DateTime.now().microsecondsSinceEpoch}',
        name: 'Layer ${f.layers.length + 1}',
        raster: Raster(doc.width, doc.height));
    f.layers.insert(f.activeIndex + 1, l);
    f.activeIndex++;
    _afterCommit();
  }

  void deleteLayer() {
    final f = doc.frame;
    if (f.layers.length <= 1) {
      toast('Keep at least one layer');
      return;
    }
    _structureUndo();
    f.layers.removeAt(f.activeIndex);
    f.activeIndex = f.activeIndex.clamp(0, f.layers.length - 1);
    _afterCommit();
  }

  void duplicateLayer() {
    _structureUndo();
    final f = doc.frame;
    final src = f.active;
    final l = PaintLayer(
      id: 'l${DateTime.now().microsecondsSinceEpoch}',
      name: '${src.name} copy',
      raster: src.raster.clone(),
      opacity: src.opacity,
      blend: src.blend,
      visible: src.visible,
      locked: src.locked,
      alphaLock: src.alphaLock,
      clipped: src.clipped,
    );
    f.layers.insert(f.activeIndex + 1, l);
    f.activeIndex++;
    _afterCommit();
  }

  void mergeDown() {
    final f = doc.frame;
    if (f.activeIndex == 0) {
      toast('No layer below');
      return;
    }
    final upper = f.active;
    final lower = f.layers[f.activeIndex - 1];
    undo.push(UndoStack.capture(doc, changedLayers: [lower.id, upper.id]));
    lower.raster.composite(upper.raster,
        opacity: upper.opacity, mode: upper.blend);
    lower.bump();
    f.layers.removeAt(f.activeIndex);
    f.activeIndex--;
    _afterCommit();
  }

  void flatten() {
    undo.push(UndoStack.capture(doc));
    final comp = composite();
    final f = doc.frame;
    f.layers
      ..clear()
      ..add(PaintLayer(
          id: 'flat${DateTime.now().microsecondsSinceEpoch}',
          name: 'Flattened',
          raster: comp));
    f.activeIndex = 0;
    _afterCommit();
  }

  void moveLayer(int from, int to) {
    final f = doc.frame;
    if (from == to) return;
    _structureUndo();
    final l = f.layers.removeAt(from);
    f.layers.insert(to, l);
    f.activeIndex = to;
    _afterCommit();
  }

  void setActiveLayer(int i) {
    doc.frame.activeIndex = i.clamp(0, doc.layers.length - 1);
    notify();
  }

  void updateLayerProps(void Function(PaintLayer l) fn) {
    _structureUndo();
    fn(doc.activeLayer);
    _afterCommit();
  }

  void renameLayer(String name) {
    doc.activeLayer.name = name;
    notify();
  }

  // ---------- animation ----------
  void addFrame() {
    _structureUndo();
    doc.frames.insert(
        doc.frameIndex + 1,
        Frame(layers: [
          PaintLayer(
              id: 'l${DateTime.now().microsecondsSinceEpoch}',
              name: 'Layer 1',
              raster: Raster(doc.width, doc.height))
        ]));
    doc.frameIndex++;
    _afterCommit();
  }

  void duplicateFrame() {
    _structureUndo();
    final src = doc.frame;
    final f = Frame(
        layers: src.layers
            .map((l) => l.copyProps()..raster = l.raster.clone())
            .toList(),
        activeIndex: src.activeIndex);
    doc.frames.insert(doc.frameIndex + 1, f);
    doc.frameIndex++;
    _afterCommit();
  }

  void deleteFrame() {
    if (doc.frames.length <= 1) {
      toast('Keep at least one frame');
      return;
    }
    _structureUndo();
    doc.frames.removeAt(doc.frameIndex);
    doc.frameIndex = doc.frameIndex.clamp(0, doc.frames.length - 1);
    _afterCommit();
  }

  void gotoFrame(int i) {
    stopPlayback();
    doc.frameIndex = i.clamp(0, doc.frames.length - 1);
    notify();
  }

  void togglePlayback() {
    if (playing) {
      stopPlayback();
    } else {
      playing = true;
      _startPlayTimer();
    }
    notify();
  }

  void _startPlayTimer() {
    _playTimer = Timer.periodic(
        Duration(milliseconds: (1000 / _fps).round()), (_) {
      doc.frameIndex = (doc.frameIndex + 1) % doc.frames.length;
      notify();
    });
  }

  void stopPlayback() {
    playing = false;
    _playTimer?.cancel();
    _playTimer = null;
  }

  // ---------- composite / export ----------
  Raster composite({bool white = false}) {
    final out = Raster(doc.width, doc.height);
    if (white) {
      for (var i = 0; i < out.bytes.length; i += 4) {
        out.bytes[i] = 255;
        out.bytes[i + 1] = 255;
        out.bytes[i + 2] = 255;
        out.bytes[i + 3] = 255;
      }
    }
    final layers = doc.layers;
    for (var i = 0; i < layers.length; i++) {
      final l = layers[i];
      if (!l.visible) continue;
      if (l.clipped && i > 0) {
        final below = layers[i - 1];
        final tmp = below.raster.clone();
        tmp.composite(l.raster, opacity: l.opacity, mode: l.blend);
        for (var p = 3; p < tmp.bytes.length; p += 4) {
          tmp.bytes[p] = (tmp.bytes[p] * below.raster.bytes[p] / 255).round();
        }
        out.composite(tmp);
      } else {
        out.composite(l.raster, opacity: l.opacity, mode: l.blend);
      }
    }
    return out;
  }

  void _afterCommit() {
    doc.touch();
    _dirty = true;
    _captureTimelapse();
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(seconds: 2), saveNow);
    notify();
  }

  void _captureTimelapse() {
    if (!timelapseEnabled) return;
    final comp = composite(white: true);
    final w = 480;
    final h = (doc.height * w / doc.width).round().clamp(1, 4096);
    timelapseFrames.add(comp.resized(w, h));
    if (timelapseFrames.length > 900) timelapseFrames.removeAt(0);
  }

  Future<void> saveNow() async {
    if (!_dirty) return;
    _dirty = false;
    final comp = composite(white: true);
    final thumb = comp.resized(256, (doc.height * 256 / doc.width).round().clamp(1, 256));
    await store.save(doc, projectId, thumbnail: thumb);
  }

  void undoAction() {
    if (undo.undo(doc) != null) {
      _dirty = true;
      notify();
    }
  }

  void redoAction() {
    if (undo.redo(doc) != null) {
      _dirty = true;
      notify();
    }
  }

  void setTool(ToolType t) {
    if (transforming && t != ToolType.transform) cancelTransform();
    tool = t;
    if (t == ToolType.transform && !transforming) beginTransform();
    notify();
  }

  void setBrush(BrushDef b) {
    brush = b;
    if (b.category == BrushCategory.eraser) {
      tool = ToolType.eraser;
    } else if (tool == ToolType.eraser) {
      tool = ToolType.brush;
    }
    notify();
  }

  void setColor(Color c) {
    color = c;
    recent.remove(c);
    recent.insert(0, c);
    if (recent.length > 12) recent.removeLast();
    notify();
  }

  void importRasterAsLayer(Raster r, String name) {
    undo.push(UndoStack.capture(doc));
    final scaled = r.width == doc.width && r.height == doc.height
        ? r
        : r.resized(doc.width, doc.height);
    final f = doc.frame;
    f.layers.insert(
        f.activeIndex + 1,
        PaintLayer(
            id: 'imp${DateTime.now().microsecondsSinceEpoch}',
            name: name,
            raster: scaled));
    f.activeIndex++;
    _afterCommit();
  }

  @override
  void dispose() {
    _playTimer?.cancel();
    _saveTimer?.cancel();
    super.dispose();
  }
}