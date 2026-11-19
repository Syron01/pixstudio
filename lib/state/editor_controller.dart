import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

import '../core/blend.dart';
import '../core/raster.dart';
import '../core/stroke.dart';
import '../engine/brush.dart';
import '../engine/dabs.dart';
import '../engine/document.dart';
import '../engine/fill.dart';
import '../engine/filters.dart';
import '../engine/liquify.dart';
import '../engine/rulers.dart';
import '../engine/selection.dart';
import '../engine/transform.dart';
import '../platform/app_log.dart';
import 'persistence.dart';

enum ToolType { brush, smudge, eraser, fill, picker, select, transform, move, shape, text, hand, lassoFill, lassoEraser, liquify }

enum SelectShape { rect, ellipse, lasso, wand }

enum ShapeKind { line, rect, ellipse, star, polygon, roundedRect, arrow, speechBubble }

/// Drawing rulers. Appended values only: the UI indexes by position.
enum RulerKind {
  none,
  line,
  symmetry, // N-fold radial (rotational) symmetry
  circle, // strokes snap to a circle around [EditorController.rulerCenter]
  ellipse, // strokes snap to an ellipse
  mirror, // reflect across a vertical and/or horizontal line
  kaleidoscope, // dihedral: N rotations plus N mirror images
  vanishing, // 1-point perspective: strokes snap to rays from a vanishing point
}

/// Which mirror lines a [RulerKind.mirror] ruler uses.
enum MirrorAxis { vertical, horizontal, both }

/// Stabilizer behaviour. Real-time smooths as you draw (adds lag). Post-
/// correction draws the raw path and smooths it when the stroke ends. Rope
/// pulls the brush along a virtual taut string.
enum StabilizerMode { realtime, postCorrection, rope }

/// What the fill tool samples when it decides where the fill goes.
enum FillReference { currentLayer, allLayers }

/// GoodNotes-style structured paper background overlays rendered cleanly
/// beneath artwork without modifying layer pixels.
enum PaperTemplate { none, ruled, grid, dotted, cornell, isometric }

/// Geometry a canvas needs to draw the active ruler guides. All values are in
/// canvas (document) pixels.
class RulerGuide {
  const RulerGuide({
    required this.kind,
    required this.center,
    required this.radii,
    required this.axis,
    required this.count,
  });

  final RulerKind kind;

  /// Circle/ellipse centre, mirror-axis origin, radial centre, or the
  /// vanishing point for [RulerKind.vanishing].
  final Offset center;

  /// Semi-axes for circle/ellipse. For a circle both are equal.
  final Size radii;

  /// Mirror lines used by [RulerKind.mirror].
  final MirrorAxis axis;

  /// Symmetry count for symmetry/kaleidoscope, guide count for vanishing.
  final int count;
}

/// Fixed pressure used when pressure sensitivity is switched off.
const double kFixedPressure = 0.7;

class EditorController extends ChangeNotifier {
  EditorController({
    required this.doc,
    required this.projectId,
    required this.store,
    int? undoBudgetBytes,
    int? undoBudgetMB,
  }) : undo = UndoStack(
          budgetBytes: undoBudgetBytes ??
              (undoBudgetMB != null
                  ? undoBudgetMB * 1024 * 1024
                  : 768 * 1024 * 1024),
        );

  final PaintDocument doc;
  final String projectId;
  final ProjectStore store;
  final UndoStack undo;

  /// Pre-edit state of the open layer-property group, or null.
  UndoEntry? _layerPropsGroup;
  bool _layerPropsGroupUpdated = false;

  ToolType tool = ToolType.brush;
  BrushDef brush = kBrushCatalog.first;
  double brushSize = 24;
  double brushOpacity = 1;
  int stabilizer = 2;
  StabilizerMode stabilizerMode = StabilizerMode.realtime;
  bool fadeIn = false;
  bool fadeOut = false;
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
  FillReference fillReference = FillReference.currentLayer;
  int fillGapClose = 0;
  bool fillAntialias = true;
  int fillExpansion = 0;
  bool fillOutside = false;
  bool fillErase = false;
  bool wandContiguous = true;
  ShapeKind shapeKind = ShapeKind.rect;
  bool shapeFill = false;
  double shapeWidth = 6;
  int polygonSides = 6;
  double shapeCorner = 24;
  LiquifyMode liquifyMode = LiquifyMode.push;
  double liquifyStrength = 0.7;
  RulerKind ruler = RulerKind.none;
  int symmetryAxes = 2;
  MirrorAxis rulerMirrorAxis = MirrorAxis.vertical;
  int vanishingGuides = 24;
  Offset? _rulerCenter;
  Size? _rulerRadii;
  bool grid = false;
  bool focusMode = false;
  PaperTemplate paperTemplate = PaperTemplate.none;
  bool paperWarmTint = false;
  bool mirror = false;
  bool palmRejection = false;
  Raster? referenceImage;
  bool showBrushCursor = true;
  bool rightHanded = false;
  bool procreateMode = true;
  bool quickShapeEnabled = true;
  bool quickShapeSnapped = false;
  String? quickShapeLabel;
  bool snapEnabled = true;
  bool snapGuideX = false;
  bool snapGuideY = false;
  final ValueNotifier<int> strokeNotifier = ValueNotifier<int>(0);

  double zoom = 1;
  Offset pan = Offset.zero;
  double rotation = 0;
  Size viewport = Size.zero;

  List<Dab> liveDabs = [];
  BrushDef? liveBrush;
  Offset? ropeCursor;
  Offset? ropeAnchor;
  Rect? liveShape;
  Rect? liveSelect;
  List<Offset> liveLasso = [];

  Raster? selection;
  List<Offset> selectionBoundary = [];

  /// Bumped whenever [selection]'s pixels change, so GPU mask caches refresh.
  int selectionRev = 0;
  Raster? _clipboard;
  Offset _clipboardOffset = Offset.zero;
  bool get hasClipboard => _clipboard != null;

  /// Colour sampled by an in-progress long-press eyedropper, or null.
  Color? quickPickColor;

  bool transforming = false;
  int transformRev = 0;
  Affine transform = const Affine.identity();
  bool transformUniform = true;
  bool transformBilinear = true;
  Raster? _transformSource;
  Rect _transformBounds = Rect.zero;

  double _fps = 8;
  double get fps => _fps;
  set fps(double v) {
    _fps = math.min(60.0, math.max(1.0, v));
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

  /// Called with the new palette after [setPalette], so the app can persist it.
  void Function(List<Color> palette)? onPaletteChanged;

  int tick = 0;
  Timer? _saveTimer;
  Timer? _saveMaxTimer;
  Timer? _timelapseTimer;
  bool _timelapseBusy = false;
  static const int timelapseMaxBytes = 64 * 1024 * 1024;
  int _timelapseBytes = 0;
  bool _timelapseCapWarned = false;
  bool _dirty = false;
  bool _saveFailToastShown = false;
  bool _disposed = false;
  Future<bool> _saveChain = Future.value(true);
  int _lastLiveGenMicros = 0;

  /// Bumped only by real undo/redo actions, so a freshly committed stroke is
  /// never mistaken for an undo and blanked from the canvas overlay.
  int undoSerial = 0;

  /// Fired after a successful disk save (cloud sync hooks in here).
  void Function()? onSaved;

  bool get hasUnsavedChanges => _dirty;
  bool _strokeActive = false;
  bool _moveChanged = false;
  Uint8List? _moveOriginalBytes;
  String? _moveLayerId;
  Offset? _liquifyLast;
  Offset _liquifyPending = Offset.zero;
  Uint8List? _liquifyOriginalBytes;
  String? _liquifyLayerId;
  bool _liquifyChanged = false;
  int _lastLiquifyMicros = 0;
  final List<StrokePoint> _pts = [];
  final List<StrokePoint> _raw = [];
  late Stabilizer _stab;
  late RopeStabilizer _rope;
  StrokeDabStream? _dabStream;
  int _streamSyncedCount = 0;
  bool _hasTipDab = false;
  List<StrokePoint>? _quickShapedPts;
  int _seed = 1;
  Offset? _moveLast;
  Offset? _downAt;
  ToolType? _quickPickPrevTool;

  void notify() {
    tick++;
    notifyListeners();
  }

  void toast(String m) => onToast?.call(m);

  // ---------- rulers ----------
  /// Ruler centre in canvas pixels. Defaults to the canvas centre.
  Offset get rulerCenter =>
      _rulerCenter ?? Offset(doc.width / 2, doc.height / 2);

  /// Ellipse semi-axes in canvas pixels. Defaults to 30% of the short side.
  Size get rulerRadii {
    if (_rulerRadii != null) return _rulerRadii!;
    final r = math.min(doc.width, doc.height) * 0.3;
    return Size(r, r);
  }

  RulerKind get rulerKind => ruler;

  /// What a canvas should draw for the current ruler.
  RulerGuide get rulerGuide => RulerGuide(
        kind: ruler,
        center: rulerCenter,
        radii: rulerRadii,
        axis: rulerMirrorAxis,
        count: ruler == RulerKind.vanishing ? vanishingGuides : symmetryAxes,
      );

  /// Updates ruler geometry. [resetCenter] puts the centre back on the canvas
  /// middle. Radii are clamped to at least 4px.
  void setRulerGeometry({
    Offset? center,
    Size? radii,
    bool resetCenter = false,
    MirrorAxis? mirrorAxis,
    int? guides,
  }) {
    if (resetCenter) _rulerCenter = null;
    if (center != null) _rulerCenter = center;
    if (radii != null) {
      _rulerRadii = Size(math.max(4.0, radii.width), math.max(4.0, radii.height));
    }
    if (mirrorAxis != null) rulerMirrorAxis = mirrorAxis;
    if (guides != null) vanishingGuides = math.min(96, math.max(4, guides));
    notify();
  }

  // ---------- view & paper ----------
  void toggleFocusMode() {
    focusMode = !focusMode;
    notify();
  }

  void setPaperTemplate(PaperTemplate t, {bool? warmTint}) {
    paperTemplate = t;
    if (warmTint != null) paperWarmTint = warmTint;
    notify();
  }

  void resetRotation() {
    rotation = 0;
    notify();
  }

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
    p = p / zoom;
    if (mirror) p = Offset(-p.dx, p.dy);
    return p + Offset(doc.width / 2, doc.height / 2);
  }

  Offset canvasToScreen(Offset c) {
    var p = c - Offset(doc.width / 2, doc.height / 2);
    if (mirror) p = Offset(-p.dx, p.dy);
    p = p * zoom;
    if (rotation != 0) {
      final r = rotation * math.pi / 180;
      p = Offset(p.dx * math.cos(r) - p.dy * math.sin(r),
          p.dx * math.sin(r) + p.dy * math.cos(r));
    }
    return p + pan;
  }

  // ---------- strokes ----------
  BrushDef get effectiveBrush {
    if (tool == ToolType.eraser) {
      return brush.category == BrushCategory.eraser
          ? brush
          : brushById('eraser_hard');
    }
    if (tool == ToolType.smudge) {
      return brush.copyWith(
        id: '${brush.id}_smudge',
        smudge: brush.smudge > 0 ? brush.smudge : 0.85,
        erase: false,
      );
    }
    return brush;
  }

  /// Pressure used for a stroke point. With pressure off every point gets the
  /// same fixed value, so size and opacity do not follow the pen.
  double _pressureFor(double p) =>
      pressureEnabled ? p.clamp(0.0, 1.0).toDouble() : kFixedPressure;

  StrokePoint _strokePoint(Offset c, double pressure) =>
      StrokePoint(c.dx, c.dy, _pressureFor(pressure));

  void pointerDown(Offset canvas, double pressure) {
    _downAt = canvas;
    switch (tool) {
      case ToolType.brush:
      case ToolType.smudge:
      case ToolType.eraser:
        final layer = doc.activeLayer;
        if (layer.locked) {
          toast('Layer is locked');
          return;
        }
        _strokeActive = true;
        quickShapeSnapped = false;
        quickShapeLabel = null;
        _quickShapedPts = null;
        _stab = Stabilizer(stabilizer);
        _rope = RopeStabilizer(stabilizer);
        _seed = DateTime.now().microsecondsSinceEpoch & 0xffff;
        _raw.clear();
        _pts.clear();
        final p0 = _strokePoint(canvas, pressure);
        _raw.add(p0);
        final StrokePoint sm0;
        switch (stabilizerMode) {
          case StabilizerMode.realtime:
            ropeCursor = null;
            ropeAnchor = null;
            sm0 = _stab.feed(p0);
          case StabilizerMode.rope:
            sm0 = _rope.feed(p0);
            ropeCursor = stabilizer > 0 ? _rope.cursor?.offset : null;
            ropeAnchor = stabilizer > 0 ? _rope.anchor?.offset : null;
          case StabilizerMode.postCorrection:
            ropeCursor = null;
            ropeAnchor = null;
            sm0 = p0;
        }
        _pts.add(sm0);
        liveBrush = effectiveBrush;
        _hasTipDab = false;
        if (_canStreamLiveDabs) {
          final fadeLen = math.max(4.0, brushSize * 4);
          _dabStream = StrokeDabStream(
            liveBrush!,
            brushSize,
            brushOpacity,
            color.toARGB32(),
            seed: _seed,
            pressureGamma: pressureGamma,
            fadeInPx: fadeIn ? fadeLen : 0,
          )..addPoint(sm0);
          _streamSyncedCount = _dabStream!.dabs.length;
          liveDabs = List<Dab>.from(_dabStream!.dabs);
        } else {
          _dabStream = null;
          _streamSyncedCount = 0;
          _lastLiveGenMicros = 0;
          liveDabs = _genDabs();
        }
        strokeNotifier.value++;
      case ToolType.move:
        if (doc.activeLayer.locked) {
          toast('Layer is locked');
          return;
        }
        _moveOriginalBytes = Uint8List.fromList(doc.activeLayer.raster.bytes);
        _moveLayerId = doc.activeLayer.id;
        undo.push(UndoStack.capture(doc, changedLayers: [doc.activeLayer.id]));
        _moveLast = canvas;
        _moveChanged = false;
        _strokeActive = true;
      case ToolType.liquify:
        final layer = doc.activeLayer;
        if (layer.locked) {
          toast('Layer is locked');
          return;
        }
        undo.push(UndoStack.capture(doc, changedLayers: [layer.id]));
        _liquifyOriginalBytes = Uint8List.fromList(layer.raster.bytes);
        _liquifyLayerId = layer.id;
        _liquifyLast = canvas;
        _liquifyPending = Offset.zero;
        _liquifyChanged = false;
        _lastLiquifyMicros = 0;
        _strokeActive = true;
      case ToolType.select:
        _strokeActive = true;
        if (selectShape == SelectShape.lasso) {
          liveLasso = [canvas];
        } else {
          liveSelect = Rect.fromPoints(canvas, canvas);
        }
        notify();
      case ToolType.lassoFill:
      case ToolType.lassoEraser:
        if (doc.activeLayer.locked) {
          toast('Layer is locked');
          return;
        }
        _strokeActive = true;
        liveLasso = [canvas];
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
      case ToolType.smudge:
      case ToolType.eraser:
        if (quickShapeSnapped) return;
        final p = _strokePoint(canvas, pressure);
        _raw.add(p);
        final StrokePoint smoothed;
        switch (stabilizerMode) {
          case StabilizerMode.realtime:
            smoothed = _stab.feed(p);
          case StabilizerMode.rope:
            smoothed = _rope.feed(p);
            ropeCursor = _rope.cursor?.offset;
            ropeAnchor = stabilizer > 0 ? _rope.anchor?.offset : null;
          case StabilizerMode.postCorrection:
            smoothed = p;
        }
        _pts.add(smoothed);
        if (_dabStream != null) {
          if (_hasTipDab && liveDabs.isNotEmpty) {
            liveDabs.removeLast();
            _hasTipDab = false;
          }
          _dabStream!.addPoint(smoothed);
          final streamDabs = _dabStream!.dabs;
          if (fadeIn &&
              _streamSyncedCount <= 1 &&
              streamDabs.length > 1 &&
              liveDabs.isNotEmpty) {
            liveDabs[0] = streamDabs[0];
          }
          if (_streamSyncedCount < streamDabs.length) {
            liveDabs.addAll(streamDabs.sublist(_streamSyncedCount));
            _streamSyncedCount = streamDabs.length;
          }
          if (streamDabs.isNotEmpty) {
            final lastDab = streamDabs.last;
            if ((smoothed.x - lastDab.x).abs() +
                    (smoothed.y - lastDab.y).abs() >
                0.01) {
              liveDabs.add(_dabStream!.previewTip(smoothed));
              _hasTipDab = true;
            }
          }
        } else {
          // Rulers used to regenerate the whole stroke on every pointer move
          // (O(n²)); 30 regenerations per second is visually identical and far
          // cheaper on long strokes.
          final now = DateTime.now().microsecondsSinceEpoch;
          if (now - _lastLiveGenMicros >= 33000) {
            _lastLiveGenMicros = now;
            liveDabs = _genDabs();
          }
        }
        strokeNotifier.value++;
        // NOTE: We only notify strokeNotifier during active moves to prevent
        // rebuilding the entire UI chrome at 120Hz.
      case ToolType.move:
        if (_moveLast != null) {
          final d = canvas - _moveLast!;
          final dx = d.dx.round(), dy = d.dy.round();
          if (dx != 0 || dy != 0) {
            _shiftLayer(doc.activeLayer, dx, dy);
            _moveChanged = true;
            _moveLast = canvas;
            strokeNotifier.value++;
          }
        }
      case ToolType.liquify:
        final last = _liquifyLast;
        if (last == null) break;
        _liquifyPending += canvas - last;
        _liquifyLast = canvas;
        final now = DateTime.now().microsecondsSinceEpoch;
        if (now - _lastLiquifyMicros < 33000) break;
        if (_liquifyPending.distance < 0.5) break;
        _lastLiquifyMicros = now;
        final delta = _liquifyPending;
        _liquifyPending = Offset.zero;
        final layer = doc.activeLayer;
        applyLiquifyDab(
          layer.raster,
          center: canvas,
          delta: delta,
          radius: brushSize / 2,
          strength: liquifyStrength,
          mode: liquifyMode,
        );
        layer.raster.touch();
        layer.bump();
        _liquifyChanged = true;
        strokeNotifier.value++;
      case ToolType.select:
        if (selectShape == SelectShape.lasso) {
          liveLasso.add(canvas);
        } else {
          liveSelect = Rect.fromPoints(_downAt!, canvas);
        }
        notify();
      case ToolType.lassoFill:
      case ToolType.lassoEraser:
        liveLasso.add(canvas);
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
      case ToolType.smudge:
      case ToolType.eraser:
        final layer = doc.activeLayer;
        final activeBrush = liveBrush;
        ropeCursor = null;
        ropeAnchor = null;
        if (_quickShapedPts == null && _raw.isNotEmpty) {
          final List<StrokePoint> tail;
          if (stabilizerMode == StabilizerMode.realtime) {
            tail = _stab.finish(_raw.last);
          } else if (stabilizerMode == StabilizerMode.rope && stabilizer > 0) {
            tail = _rope.finish(_raw.last);
          } else {
            tail = const [];
          }
          if (tail.isNotEmpty) {
            _pts.addAll(tail);
          }
        }
        // Commit regenerates the dabs so post-correction and fade-out apply.
        final dabs = _quickShapedPts != null ? liveDabs : _genDabs(commit: true);
        if (activeBrush != null && dabs.isNotEmpty) {
          final (x0, y0, x1, y1) = _dabsDirtyRect(dabs, activeBrush);
          if (x0 <= x1 && y0 <= y1) {
            undo.push(UndoStack.captureRegion(doc, layer.id, x0, y0, x1, y1));
            stampDabs(layer.raster, dabs, activeBrush,
                mask: selection, alphaLock: layer.alphaLock);
            layer.bump();
          }
        }
        _raw.clear();
        _dabStream = null;
        _streamSyncedCount = 0;
        _hasTipDab = false;
        _quickShapedPts = null;
        quickShapeSnapped = false;
        quickShapeLabel = null;
        liveDabs = [];
        liveBrush = null;
        strokeNotifier.value++;
        if (activeBrush != null && dabs.isNotEmpty) {
          _afterCommit();
        } else {
          notify();
        }
      case ToolType.move:
        _moveLast = null;
        if (_moveChanged) {
          _afterCommit();
        } else {
          undo.discardLast();
          notify();
        }
        _moveChanged = false;
        _moveOriginalBytes = null;
        _moveLayerId = null;
      case ToolType.liquify:
        _liquifyLast = null;
        _liquifyPending = Offset.zero;
        _liquifyOriginalBytes = null;
        _liquifyLayerId = null;
        if (_liquifyChanged) {
          _liquifyChanged = false;
          _afterCommit();
        } else {
          undo.discardLast();
          notify();
        }
      case ToolType.select:
        await _commitSelect(canvas);
      case ToolType.lassoFill:
      case ToolType.lassoEraser:
        _commitLassoPaint(erase: tool == ToolType.lassoEraser);
      case ToolType.shape:
        final r = liveShape;
        if (r != null && (r.width > 1 || r.height > 1)) {
          try {
            await _commitShape(r);
          } finally {
            liveShape = null;
            notify();
          }
        } else {
          liveShape = null;
          notify();
        }
      default:
        break;
    }
  }

  (int, int, int, int) _dabsDirtyRect(List<Dab> dabs, BrushDef b) {
    var minX = doc.width, minY = doc.height, maxX = -1, maxY = -1;
    final blurPad = b.blurAmount > 0 ? 16 : 2;
    for (final d in dabs) {
      final half = d.size * 0.5 + blurPad;
      final x0 = (d.x - half).floor();
      final y0 = (d.y - half).floor();
      final x1 = (d.x + half).ceil();
      final y1 = (d.y + half).ceil();
      if (x0 < minX) minX = x0;
      if (y0 < minY) minY = y0;
      if (x1 > maxX) maxX = x1;
      if (y1 > maxY) maxY = y1;
    }
    minX = minX.clamp(0, doc.width - 1);
    minY = minY.clamp(0, doc.height - 1);
    maxX = maxX.clamp(0, doc.width - 1);
    maxY = maxY.clamp(0, doc.height - 1);
    return (minX, minY, maxX, maxY);
  }

  void cancelStroke() {
    if ((tool == ToolType.move || tool == ToolType.liquify) && _strokeActive) {
      final orig = tool == ToolType.liquify
          ? _liquifyOriginalBytes
          : _moveOriginalBytes;
      final id = tool == ToolType.liquify ? _liquifyLayerId : _moveLayerId;
      if (orig != null && id != null) {
        for (final l in doc.layers) {
          if (l.id == id) {
            l.raster.bytes.setAll(0, orig);
            l.bump();
            break;
          }
        }
      }
      undo.discardLast();
    }
    _moveChanged = false;
    _moveOriginalBytes = null;
    _moveLayerId = null;
    _liquifyLast = null;
    _liquifyPending = Offset.zero;
    _liquifyOriginalBytes = null;
    _liquifyLayerId = null;
    _liquifyChanged = false;
    _strokeActive = false;
    _pts.clear();
    _raw.clear();
    _dabStream = null;
    _streamSyncedCount = 0;
    _hasTipDab = false;
    _quickShapedPts = null;
    quickShapeSnapped = false;
    quickShapeLabel = null;
    liveDabs = [];
    liveBrush = null;
    ropeCursor = null;
    ropeAnchor = null;
    liveShape = null;
    liveSelect = null;
    liveLasso = [];
    _moveLast = null;
    strokeNotifier.value++;
    notify();
  }

  bool get _canStreamLiveDabs => ruler == RulerKind.none;

  /// Attempts to snap the active freehand brush/eraser stroke into a crisp
  /// QuickShape (Line, Circle, Ellipse, or Rectangle) when held steady.
  bool trySnapQuickShape() {
    if (!_strokeActive || !quickShapeEnabled || quickShapeSnapped) return false;
    if (tool != ToolType.brush && tool != ToolType.eraser) return false;
    final pts = _pts;
    if (pts.length < 4) return false;

    final avgP = pts.fold<double>(0, (s, p) => s + p.pressure) / pts.length;
    final pStart = pts.first.offset;
    final pEnd = pts.last.offset;

    var minX = double.infinity, minY = double.infinity;
    var maxX = double.negativeInfinity, maxY = double.negativeInfinity;
    for (final p in pts) {
      if (p.x < minX) minX = p.x;
      if (p.y < minY) minY = p.y;
      if (p.x > maxX) maxX = p.x;
      if (p.y > maxY) maxY = p.y;
    }
    final bw = maxX - minX;
    final bh = maxY - minY;
    final diag = math.sqrt(bw * bw + bh * bh);
    if (diag < 24) return false;

    final chord = pEnd - pStart;
    final chordLen = chord.distance;
    List<StrokePoint>? snapped;
    String? label;

    // 1. Closed shape check (circle / ellipse / rectangle) when ends meet.
    final closeThresh = math.max(24.0, diag * 0.24);
    if (chordLen <= closeThresh && bw >= 16 && bh >= 16) {
      final cx = (minX + maxX) / 2;
      final cy = (minY + maxY) / 2;
      final rx = bw / 2;
      final ry = bh / 2;

      var ellipseErr = 0.0;
      var rectErr = 0.0;
      for (final p in pts) {
        final nx = (p.x - cx) / rx;
        final ny = (p.y - cy) / ry;
        final radial = math.sqrt(nx * nx + ny * ny);
        ellipseErr += (radial - 1.0).abs();

        final dxEdge = math.min((p.x - minX).abs(), (maxX - p.x).abs()) / rx;
        final dyEdge = math.min((p.y - minY).abs(), (maxY - p.y).abs()) / ry;
        rectErr += math.min(dxEdge, dyEdge);
      }
      ellipseErr /= pts.length;
      rectErr /= pts.length;

      if (rectErr < ellipseErr && rectErr < 0.20) {
        label = 'Rectangle';
        snapped = _sampleRectPoints(Rect.fromLTRB(minX, minY, maxX, maxY), avgP);
      } else if (ellipseErr < 0.28) {
        final aspect = rx / ry;
        final isCircle = snapEnabled && aspect >= 0.78 && aspect <= 1.28;
        final urx = isCircle ? (rx + ry) / 2 : rx;
        final ury = isCircle ? urx : ry;
        label = isCircle ? 'Circle' : 'Ellipse';
        snapped = _sampleEllipsePoints(Offset(cx, cy), urx, ury, avgP);
      }
    }

    // 2. Straight line check if not snapped to a closed shape.
    if (snapped == null && chordLen >= 24) {
      final ux = chord.dx / chordLen;
      final uy = chord.dy / chordLen;
      var maxDev = 0.0;
      for (final p in pts) {
        final dx = p.x - pStart.dx;
        final dy = p.y - pStart.dy;
        final cross = (dx * uy - dy * ux).abs();
        if (cross > maxDev) maxDev = cross;
      }
      if (maxDev <= math.max(10.0, chordLen * 0.08)) {
        var endPt = pEnd;
        if (snapEnabled) {
          final rawAngle = math.atan2(chord.dy, chord.dx);
          const step = math.pi / 12; // 15 deg
          final nearest = (rawAngle / step).round() * step;
          if ((rawAngle - nearest).abs() <= (4.0 * math.pi / 180.0)) {
            endPt = Offset(
              pStart.dx + math.cos(nearest) * chordLen,
              pStart.dy + math.sin(nearest) * chordLen,
            );
          }
        }
        label = 'Line';
        snapped = _sampleLinePoints(pStart, endPt, avgP);
      }
    }

    if (snapped == null) return false;
    _quickShapedPts = snapped;
    quickShapeSnapped = true;
    quickShapeLabel = label;
    final fadeLen = math.max(4.0, brushSize * 4);
    final guided = _rulerPoints(snapped);
    final rawDabs = generateDabs(
      guided,
      liveBrush ?? effectiveBrush,
      brushSize,
      brushOpacity,
      color.toARGB32(),
      seed: _seed,
      pressureGamma: pressureGamma,
      fadeInPx: fadeIn ? fadeLen : 0,
      fadeOutPx: fadeOut ? fadeLen : 0,
    );
    liveDabs = _rulerDabs(rawDabs);
    strokeNotifier.value++;
    notify();
    return true;
  }

  List<StrokePoint> _sampleLinePoints(Offset a, Offset b, double p) {
    final dist = (b - a).distance;
    final steps = math.max(2, (dist / 4).ceil());
    return [
      for (var i = 0; i <= steps; i++)
        StrokePoint(
          a.dx + (b.dx - a.dx) * (i / steps),
          a.dy + (b.dy - a.dy) * (i / steps),
          p,
        ),
    ];
  }

  List<StrokePoint> _sampleEllipsePoints(
      Offset c, double rx, double ry, double p) {
    final perim = 2 * math.pi * math.max(rx, ry);
    final steps = math.max(24, (perim / 4).ceil());
    return [
      for (var i = 0; i <= steps; i++)
        StrokePoint(
          c.dx + rx * math.cos(2 * math.pi * i / steps),
          c.dy + ry * math.sin(2 * math.pi * i / steps),
          p,
        ),
    ];
  }

  List<StrokePoint> _sampleRectPoints(Rect r, double p) {
    final corners = [r.topLeft, r.topRight, r.bottomRight, r.bottomLeft, r.topLeft];
    final out = <StrokePoint>[];
    for (var k = 0; k < 4; k++) {
      final seg = _sampleLinePoints(corners[k], corners[k + 1], p);
      if (k > 0) seg.removeAt(0);
      out.addAll(seg);
    }
    return out;
  }

  /// Builds the dabs for the current stroke. [commit] is true when the stroke
  /// is finished: post-correction smoothing and fade-out only apply then.
  List<Dab> _genDabs({bool commit = false}) {
    var pts = _pts;
    if (commit &&
        stabilizerMode == StabilizerMode.postCorrection &&
        stabilizer > 0) {
      pts = smoothPathCentered(_raw, stabilizer);
    }
    pts = _rulerPoints(pts);
    final fadeLen = math.max(4.0, brushSize * 4);
    final dabs = generateDabs(pts, effectiveBrush, brushSize, brushOpacity,
        color.toARGB32(),
        seed: _seed,
        pressureGamma: pressureGamma,
        fadeInPx: fadeIn ? fadeLen : 0,
        fadeOutPx: commit && fadeOut ? fadeLen : 0);
    return _rulerDabs(dabs);
  }

  /// Constrains stroke points to the active ruler's guide.
  List<StrokePoint> _rulerPoints(List<StrokePoint> pts) {
    switch (ruler) {
      case RulerKind.line:
        if (pts.length > 1) return [pts.first, pts.last];
        return pts;
      case RulerKind.circle:
      case RulerKind.ellipse:
        final c = rulerCenter;
        final radii = rulerRadii;
        final rx = radii.width;
        final ry = ruler == RulerKind.circle ? radii.width : radii.height;
        return [
          for (final p in pts)
            _withOffset(p, projectOntoEllipse(p.offset, c, rx, ry)),
        ];
      case RulerKind.vanishing:
        final vp = rulerCenter;
        return [
          for (final p in pts)
            _withOffset(p, snapToVanishingRay(p.offset, vp, vanishingGuides)),
        ];
      case RulerKind.none:
      case RulerKind.symmetry:
      case RulerKind.mirror:
      case RulerKind.kaleidoscope:
        return pts;
    }
  }

  static StrokePoint _withOffset(StrokePoint p, Offset o) =>
      StrokePoint(o.dx, o.dy, p.pressure);

  /// Expands dabs by the symmetry group of the active ruler.
  List<Dab> _rulerDabs(List<Dab> dabs) {
    final c = rulerCenter;
    switch (ruler) {
      case RulerKind.symmetry:
        return applySymOps(dabs, c, rotationalOps(symmetryAxes));
      case RulerKind.kaleidoscope:
        return applySymOps(dabs, c, kaleidoscopeOps(symmetryAxes));
      case RulerKind.mirror:
        final ops = switch (rulerMirrorAxis) {
          MirrorAxis.vertical => reflectionOps(vertical: true, horizontal: false),
          MirrorAxis.horizontal => reflectionOps(vertical: false, horizontal: true),
          MirrorAxis.both => reflectionOps(vertical: true, horizontal: true),
        };
        return applySymOps(dabs, c, ops);
      case RulerKind.none:
      case RulerKind.line:
      case RulerKind.circle:
      case RulerKind.ellipse:
      case RulerKind.vanishing:
        return dabs;
    }
  }

  void _shiftLayer(PaintLayer layer, int dx, int dy) {
    if (dx == 0 && dy == 0) return;
    final src = layer.raster;
    final w = src.width, h = src.height;
    final out = Uint8List(src.byteLength);
    final copyX0 = math.max(0, dx);
    final copyX1 = math.min(w, w + dx);
    if (copyX0 < copyX1) {
      final rowBytes = (copyX1 - copyX0) * 4;
      final srcStride = w * 4;
      final sx0 = copyX0 - dx;
      for (var y = 0; y < h; y++) {
        final sy = y - dy;
        if (sy < 0 || sy >= h) continue;
        final dstOff = y * srcStride + copyX0 * 4;
        final srcOff = sy * srcStride + sx0 * 4;
        out.setRange(dstOff, dstOff + rowBytes, src.bytes, srcOff);
      }
    }
    src.bytes.setAll(0, out);
    layer.bump();
  }

  bool _filling = false;

  /// True while a fill is being computed; the canvas should ignore drawing
  /// input because the result is applied over an older pixel snapshot.
  bool get busyFilling => _filling;

  Future<void> fillAt(Offset at) => _doFill(at);

  Future<void> _doFill(Offset at) async {
    if (_filling) return;
    final layer = doc.activeLayer;
    if (layer.locked) {
      toast('Layer is locked');
      return;
    }
    if (transforming) cancelTransform();
    _filling = true;
    try {
      final x = at.dx.floor().clamp(0, doc.width - 1);
      final y = at.dy.floor().clamp(0, doc.height - 1);
      final allLayers = fillReference == FillReference.allLayers;
      Uint8List? reference;
      if (allLayers) {
        // "All layers" decides the region from the composite; building it on
        // the UI thread froze 4K canvases, so compose off-thread first.
        final comp = await compute(
            _compositeRefJob, (_layerTuples(), doc.width, doc.height));
        if (_disposed || layer != doc.activeLayer || layer.locked) return;
        reference = comp.bytes;
      }
      final startVersion = layer.version;
      final job = FillJob(
          allLayers ? Uint8List(0) : Uint8List.fromList(layer.raster.bytes),
          doc.width,
          doc.height,
          x,
          y,
          color.toARGB32(),
          fillTolerance,
          fillContiguous,
          reference: reference,
          gapClose: fillGapClose,
          antialias: fillAntialias,
          expansion: fillExpansion.clamp(-10, 10),
          outside: fillOutside);
      final Uint8List mask;
      try {
        final out = await compute(fillMask, job);
        mask = out.isEmpty ? Uint8List(0) : out.coverage;
      } catch (err, st) {
        AppLog.log('Fill failed', err, st);
        toast('Fill failed');
        return;
      }
      if (mask.isEmpty ||
          _disposed ||
          layer != doc.activeLayer ||
          layer.locked) {
        return;
      }
      if (layer.version != startVersion) {
        // The layer changed while the fill was computing; its snapshot is stale.
        toast('Layer changed, try again');
        return;
      }
      undo.push(UndoStack.capture(doc, changedLayers: [layer.id]));
      final sel = selection;
      final raster = layer.raster;
      if (fillErase) {
        // Bucket eraser: reduce destination alpha by the fill coverage.
        for (var p = 0; p < mask.length; p++) {
          var a = mask[p];
          if (a == 0) continue;
          final b = p * 4;
          if (sel != null) a = a * sel.bytes[b + 3] ~/ 255;
          if (a == 0) continue;
          final da = raster.bytes[b + 3];
          if (da == 0) continue;
          raster.bytes[b + 3] = (da * (255 - a) + 127) ~/ 255;
          if (a == 255) {
            raster.bytes[b] = 0;
            raster.bytes[b + 1] = 0;
            raster.bytes[b + 2] = 0;
          }
        }
        layer.bump();
        _afterCommit();
        return;
      }
      final argb = color.toARGB32();
      final fr = (argb >> 16) & 255, fg = (argb >> 8) & 255, fb = argb & 255;
      final fa = (argb >> 24) & 255;
      final cov = mask;
      for (var p = 0; p < cov.length; p++) {
        var a = cov[p];
        if (a == 0) continue;
        if (sel != null) a = a * sel.bytes[p * 4 + 3] ~/ 255;
        if (a == 0) continue;
        final px = p % doc.width;
        final py = p ~/ doc.width;
        final idx = (py * doc.width + px) * 4;
        final da = raster.bytes[idx + 3];
        if (layer.alphaLock && da == 0) continue;
        final alpha = a * fa ~/ 255;
        if (alpha == 0) continue;
        if (layer.alphaLock) {
          // Strictly preserve destination alpha: do NOT increase alpha on semi-transparent pixels!
          final sa = alpha;
          if (sa == 255) {
            raster.bytes[idx] = fr;
            raster.bytes[idx + 1] = fg;
            raster.bytes[idx + 2] = fb;
          } else {
            final invSa = 255 - sa;
            final t0 = fr * sa + raster.bytes[idx] * invSa + 128;
            final t1 = fg * sa + raster.bytes[idx + 1] * invSa + 128;
            final t2 = fb * sa + raster.bytes[idx + 2] * invSa + 128;
            raster.bytes[idx] = (t0 + (t0 >> 8)) >> 8;
            raster.bytes[idx + 1] = (t1 + (t1 >> 8)) >> 8;
            raster.bytes[idx + 2] = (t2 + (t2 >> 8)) >> 8;
          }
          // Destination alpha raster.bytes[idx + 3] is strictly preserved!
        } else {
          raster.blendPixel(px, py, fr, fg, fb, alpha);
        }
      }
      layer.bump();
      _afterCommit();
    } finally {
      _filling = false;
    }
  }

  /// Colour of the visible composite at [at], or null when that pixel is
  /// fully transparent.
  /// Walks the layer stack for the single pixel instead of compositing the
  /// whole document (a full composite per sample point churned ~16MB per pick).
  Color? pickColorAt(Offset at) {
    final x = at.dx.floor().clamp(0, doc.width - 1);
    final y = at.dy.floor().clamp(0, doc.height - 1);
    final sample = Raster(1, 1);
    final layers = doc.layers;
    for (var li = 0; li < layers.length; li++) {
      final l = layers[li];
      if (!l.visible) continue;
      final si = l.raster.idx(x, y);
      var a = l.raster.bytes[si + 3];
      if (a == 0) continue;
      if (l.clipped && li > 0) {
        var baseIdx = li - 1;
        while (baseIdx > 0 && layers[baseIdx].clipped) {
          baseIdx--;
        }
        final below = layers[baseIdx];
        if (!below.visible) continue;
        final ma = below.raster.bytes[below.raster.idx(x, y) + 3];
        if (ma == 0) continue;
        final ta = a * ma + 128;
        a = (ta + (ta >> 8)) >> 8;
        if (a == 0) continue;
      }
      sample.blendPixelMode(0, 0, l.raster.bytes[si], l.raster.bytes[si + 1],
          l.raster.bytes[si + 2], a, l.blend,
          opacity: l.opacity);
    }
    final b = sample.bytes;
    if (b[3] == 0) return null;
    return Color.fromARGB(b[3], b[0], b[1], b[2]);
  }

  void _doPick(Offset at) {
    final c = pickColorAt(at);
    if (c == null) {
      toast('Nothing to pick here');
      return;
    }
    setColor(c);
  }

  /// Starts a long-press eyedropper. When a stroke is still in progress the
  /// tool and stroke are kept alive: releasing applies the colour, while
  /// moving keeps drawing instead of destroying the stroke.
  void startQuickPick(Offset at) {
    if (transforming) return;
    _quickPickPrevTool ??= tool;
    if (!_strokeActive) tool = ToolType.picker;
    updateQuickPick(at);
  }

  /// Moves the long-press eyedropper sample point (drag while held).
  void updateQuickPick(Offset at) {
    if (_quickPickPrevTool == null) return;
    final c = pickColorAt(at);
    if (c != null) {
      quickPickColor = c;
      color = c;
    }
    notify();
  }

  /// Ends the long-press eyedropper. Records the picked colour in recents and
  /// restores the tool that was active before.
  void endQuickPick() {
    final prev = _quickPickPrevTool;
    if (prev == null) return;
    _quickPickPrevTool = null;
    if (quickPickColor != null) setColor(color);
    quickPickColor = null;
    tool = prev;
    notify();
  }

  /// Aborts the eyedropper without applying the sampled colour (used when the
  /// finger keeps moving and the stroke resumes).
  void cancelQuickPick() {
    final prev = _quickPickPrevTool;
    if (prev == null) return;
    _quickPickPrevTool = null;
    quickPickColor = null;
    tool = prev;
    notify();
  }

  Future<void> _commitSelect(Offset at) async {
    Raster? m;
    switch (selectShape) {
      case SelectShape.rect:
        if (liveSelect != null && _isDragArea(liveSelect!)) {
          m = rectMask(doc.width, doc.height, liveSelect!);
        }
      case SelectShape.ellipse:
        if (liveSelect != null && _isDragArea(liveSelect!)) {
          m = ellipseMask(doc.width, doc.height, liveSelect!);
        }
      case SelectShape.lasso:
        if (liveLasso.length > 2) {
          m = polygonMask(doc.width, doc.height, liveLasso);
        }
      case SelectShape.wand:
        final cx = at.dx.floor().clamp(0, doc.width - 1);
        final cy = at.dy.floor().clamp(0, doc.height - 1);
        // Compositing and flooding a full-size canvas is heavy on tablets;
        // run it off the UI thread.
        m = await compute(_wandSelectJob, (
          layers: _layerTuples(),
          w: doc.width,
          h: doc.height,
          x: cx,
          y: cy,
          tol: wandTolerance,
          contiguous: wandContiguous,
        ));
        if (_disposed) return;
    }
    liveSelect = null;
    liveLasso = [];
    if (m != null && !maskIsEmpty(m)) {
      selection = m;
      selectionBoundary = maskBoundary(m);
    } else {
      // A tap that selects nothing deselects, as in most paint apps.
      selection = null;
      selectionBoundary = [];
    }
    selectionRev++;
    notify();
  }

  static bool _isDragArea(Rect r) => r.width >= 2 && r.height >= 2;

  /// ibis-style Lasso Fill / Lasso Eraser: the lasso path is filled (or
  /// erased) immediately on release, without leaving a selection behind.
  void _commitLassoPaint({required bool erase}) {
    final pts = List<Offset>.of(liveLasso);
    liveLasso = [];
    if (pts.length < 3) {
      notify();
      return;
    }
    final layer = doc.activeLayer;
    if (layer.locked) {
      toast('Layer is locked');
      notify();
      return;
    }
    if (transforming) cancelTransform();
    final mask = polygonMask(doc.width, doc.height, pts);
    if (maskIsEmpty(mask)) {
      notify();
      return;
    }
    final b = maskBounds(mask);
    undo.push(UndoStack.captureRegion(doc, layer.id, b.left.floor(),
        b.top.floor(), b.right.ceil() - 1, b.bottom.ceil() - 1));
    final sel = selection;
    final cov = mask.bytes;
    final raster = layer.raster;
    final argb = color.toARGB32();
    final fr = (argb >> 16) & 255, fg = (argb >> 8) & 255, fb = argb & 255;
    final fa = (argb >> 24) & 255;
    for (var i = 0; i < cov.length; i += 4) {
      var a = cov[i + 3];
      if (a == 0) continue;
      if (sel != null) a = a * sel.bytes[i + 3] ~/ 255;
      if (a == 0) continue;
      if (erase) {
        final da = raster.bytes[i + 3];
        if (da == 0) continue;
        raster.bytes[i + 3] = (da * (255 - a) + 127) ~/ 255;
        if (a == 255) {
          raster.bytes[i] = 0;
          raster.bytes[i + 1] = 0;
          raster.bytes[i + 2] = 0;
        }
      } else {
        if (layer.alphaLock && raster.bytes[i + 3] == 0) continue;
        final alpha = a * fa ~/ 255;
        if (alpha == 0) continue;
        if (layer.alphaLock) {
          final invSa = 255 - alpha;
          final t0 = fr * alpha + raster.bytes[i] * invSa + 128;
          final t1 = fg * alpha + raster.bytes[i + 1] * invSa + 128;
          final t2 = fb * alpha + raster.bytes[i + 2] * invSa + 128;
          raster.bytes[i] = (t0 + (t0 >> 8)) >> 8;
          raster.bytes[i + 1] = (t1 + (t1 >> 8)) >> 8;
          raster.bytes[i + 2] = (t2 + (t2 >> 8)) >> 8;
        } else {
          final p = i ~/ 4;
          raster.blendPixel(p % doc.width, p ~/ doc.width, fr, fg, fb, alpha);
        }
      }
    }
    layer.bump();
    _afterCommit();
  }

  /// Grows ([px] > 0) or shrinks ([px] < 0) the active selection edge.
  void expandSelection(int px) {
    if (selection == null || px == 0) return;
    expandMask(selection!, px);
    selectionBoundary = maskBoundary(selection!);
    selectionRev++;
    notify();
  }

  void selectAll() {
    selection = rectMask(doc.width, doc.height,
        Rect.fromLTWH(0, 0, doc.width.toDouble(), doc.height.toDouble()));
    selectionBoundary = maskBoundary(selection!);
    selectionRev++;
    notify();
  }

  /// Removes the selection (no pixels change).
  void deselect() => clearSelection();

  void clearSelection() {
    selection = null;
    selectionBoundary = [];
    selectionRev++;
    notify();
  }

  /// Inverts the selection. With no selection this selects everything.
  void invertSelection() {
    if (selection == null) {
      selectAll();
      return;
    }
    invertMask(selection!);
    selectionBoundary = maskBoundary(selection!);
    selectionRev++;
    notify();
  }

  void featherSelection(int r) {
    if (selection == null) return;
    featherMask(selection!, r);
    selectionBoundary = maskBoundary(selection!);
    selectionRev++;
    notify();
  }

  /// Erases the selected pixels on the active layer ("clear" content).
  void deleteSelected() {
    final layer = doc.activeLayer;
    if (selection == null || layer.locked) return;
    if (transforming) cancelTransform();
    undo.push(UndoStack.capture(doc, changedLayers: [layer.id]));
    clearMasked(layer.raster, selection!);
    layer.bump();
    _afterCommit();
  }

  /// Copies the selected pixels (or active layer if no selection) to the clipboard.
  bool copySelection() {
    final layer = doc.activeLayer;
    if (selection != null) {
      final b = maskBounds(selection!);
      if (b.isEmpty) return false;
      _clipboard = extractMaskedBounds(layer.raster, selection!, b);
      _clipboardOffset = b.topLeft;
    } else {
      _clipboard = layer.raster.clone();
      _clipboardOffset = Offset.zero;
    }
    notify();
    return true;
  }

  /// Copies the selection (or active layer) to clipboard and clears the source.
  bool cutSelection() {
    final layer = doc.activeLayer;
    if (layer.locked) {
      toast('Layer is locked');
      return false;
    }
    if (transforming) cancelTransform();
    if (!copySelection()) return false;
    undo.push(UndoStack.capture(doc, changedLayers: [layer.id]));
    if (selection != null) {
      clearMasked(layer.raster, selection!);
    } else {
      layer.raster.clear();
    }
    layer.bump();
    _afterCommit();
    return true;
  }

  /// Pastes clipboard contents onto a new layer above the active layer.
  bool pasteClipboard({bool enterTransform = false}) {
    final clip = _clipboard;
    if (clip == null) return false;
    return _pasteRaster(clip, _clipboardOffset,
        enterTransform: enterTransform);
  }

  bool _pasteRaster(Raster clip, Offset offset,
      {required bool enterTransform}) {
    _structureUndo();
    final canvasRaster = Raster(doc.width, doc.height);
    canvasRaster.composite(
      clip,
      dx: offset.dx.round(),
      dy: offset.dy.round(),
    );
    final f = doc.frame;
    f.layers.insert(
      f.activeIndex + 1,
      PaintLayer(
        id: 'paste${DateTime.now().microsecondsSinceEpoch}',
        name: 'Pasted',
        raster: canvasRaster,
      ),
    );
    f.activeIndex++;
    if (enterTransform) {
      selection = null;
      selectionBoundary = [];
      selectionRev++;
      _afterCommit();
      beginTransform();
    } else {
      _afterCommit();
    }
    return true;
  }

  /// Duplicates the current selection (or active layer) onto a new layer.
  /// Unlike cut/copy this never touches the user's clipboard.
  bool duplicateSelection({bool enterTransform = false}) {
    final layer = doc.activeLayer;
    final Raster clip;
    final Offset offset;
    if (selection != null) {
      final b = maskBounds(selection!);
      if (b.isEmpty) return false;
      clip = extractMaskedBounds(layer.raster, selection!, b);
      offset = b.topLeft;
    } else {
      clip = layer.raster.clone();
      offset = Offset.zero;
    }
    return _pasteRaster(clip, offset, enterTransform: enterTransform);
  }

  // ---------- transform ----------
  void beginTransform() {
    if (_strokeActive) cancelStroke();
    final layer = doc.activeLayer;
    if (layer.locked) {
      toast('Layer is locked');
      return;
    }
    if (selection != null) {
      final b = maskBounds(selection!);
      if (b.isEmpty) {
        _transformBounds =
            Rect.fromLTWH(0, 0, doc.width.toDouble(), doc.height.toDouble());
        _transformSource = layer.raster.clone();
      } else {
        _transformBounds = b;
        _transformSource = extractMaskedBounds(layer.raster, selection!, b);
      }
    } else {
      final content = rasterOpaqueBounds(layer.raster);
      _transformBounds = (content != null && !content.isEmpty)
          ? content
          : Rect.fromLTWH(0, 0, doc.width.toDouble(), doc.height.toDouble());
      _transformSource = layer.raster.clone();
    }
    transforming = true;
    transformRev++;
    transform = const Affine.identity();
    snapGuideX = false;
    snapGuideY = false;
    notify();
  }

  static Offset _mapPoint(Affine m, Offset p) =>
      Offset(m.a * p.dx + m.b * p.dy + m.tx, m.c * p.dx + m.d * p.dy + m.ty);

  void setTransform(Affine a) {
    setTransformWithSnap(a, allowSnap: false);
  }

  void setTransformWithSnap(Affine a, {bool allowSnap = true}) {
    snapGuideX = false;
    snapGuideY = false;
    var next = a;
    if (allowSnap && snapEnabled) {
      final tc = _mapPoint(next, _transformBounds.center);
      final targetX = doc.width / 2;
      final targetY = doc.height / 2;
      final thresh = (10.0 / zoom.clamp(0.25, 4.0)).clamp(5.0, 18.0);
      var dx = 0.0;
      var dy = 0.0;
      if ((tc.dx - targetX).abs() <= thresh) {
        dx = targetX - tc.dx;
        snapGuideX = true;
      }
      if ((tc.dy - targetY).abs() <= thresh) {
        dy = targetY - tc.dy;
        snapGuideY = true;
      }
      if (dx != 0 || dy != 0) {
        next = next.translate(dx, dy);
      }
    }
    transform = next;
    notify();
  }

  void transformFlipH() {
    if (!transforming) return;
    final c = _mapPoint(transform, _transformBounds.center);
    transform = transform.scale(-1, 1, c.dx, c.dy);
    notify();
  }

  void transformFlipV() {
    if (!transforming) return;
    final c = _mapPoint(transform, _transformBounds.center);
    transform = transform.scale(1, -1, c.dx, c.dy);
    notify();
  }

  void transformRotate90({bool cw = true}) {
    if (!transforming) return;
    final c = _mapPoint(transform, _transformBounds.center);
    transform = transform.rotate(cw ? 90 : -90, c.dx, c.dy);
    notify();
  }

  void transformCenter() {
    if (!transforming) return;
    final c = _mapPoint(transform, _transformBounds.center);
    final dx = doc.width / 2 - c.dx;
    final dy = doc.height / 2 - c.dy;
    transform = transform.translate(dx, dy);
    snapGuideX = true;
    snapGuideY = true;
    notify();
  }

  void transformFitToCanvas() {
    if (!transforming || _transformBounds.isEmpty) return;
    final scale = math.min(
      doc.width / _transformBounds.width,
      doc.height / _transformBounds.height,
    );
    final bc = _transformBounds.center;
    transform = const Affine.identity()
        .translate(doc.width / 2 - bc.dx, doc.height / 2 - bc.dy)
        .scale(scale, scale, doc.width / 2, doc.height / 2);
    snapGuideX = true;
    snapGuideY = true;
    notify();
  }

  void transformNudge(double dx, double dy) {
    if (!transforming) return;
    transform = transform.translate(dx, dy);
    snapGuideX = false;
    snapGuideY = false;
    notify();
  }

  void resetTransform() {
    transform = const Affine.identity();
    snapGuideX = false;
    snapGuideY = false;
    notify();
  }

  void commitTransform() {
    if (!transforming || _transformSource == null) return;
    final layer = doc.activeLayer;
    undo.push(UndoStack.capture(doc, changedLayers: [layer.id]));
    if (selection != null) {
      final b = _transformBounds;
      final moved = transform.applyAt(
          _transformSource!, doc.width, doc.height, b.left, b.top,
          bilinear: transformBilinear);
      clearMasked(layer.raster, selection!);
      layer.raster.composite(moved);
    } else {
      final moved =
          transform.apply(_transformSource!, bilinear: transformBilinear);
      layer.raster.bytes.setAll(0, moved.bytes);
    }
    layer.bump();
    transforming = false;
    _transformSource = null;
    snapGuideX = false;
    snapGuideY = false;
    _afterCommit();
  }

  void cancelTransform() {
    transforming = false;
    _transformSource = null;
    snapGuideX = false;
    snapGuideY = false;
    notify();
  }

  Raster? get transformSource => _transformSource;
  Rect get transformBounds => _transformBounds;

  void _compositeWithAlphaLock(
    Raster dst,
    Raster src, {
    Raster? mask,
    required bool alphaLock,
  }) {
    if (!alphaLock) {
      dst.composite(src, mask: mask);
      return;
    }
    final dstBytes = dst.bytes;
    final srcBytes = src.bytes;
    final maskBytes = mask?.bytes;
    final len = dstBytes.length;
    for (var i = 0; i < len; i += 4) {
      final da = dstBytes[i + 3];
      if (da == 0) continue;
      var sa = srcBytes[i + 3];
      if (sa == 0) continue;
      if (maskBytes != null) {
        final ma = maskBytes[i + 3];
        if (ma == 0) continue;
        final t = sa * ma + 128;
        sa = (t + (t >> 8)) >> 8;
        if (sa == 0) continue;
      }
      final sr = srcBytes[i];
      final sg = srcBytes[i + 1];
      final sb = srcBytes[i + 2];
      if (sa == 255) {
        dstBytes[i] = sr;
        dstBytes[i + 1] = sg;
        dstBytes[i + 2] = sb;
      } else {
        final invSa = 255 - sa;
        final t0 = sr * sa + dstBytes[i] * invSa + 128;
        final t1 = sg * sa + dstBytes[i + 1] * invSa + 128;
        final t2 = sb * sa + dstBytes[i + 2] * invSa + 128;
        dstBytes[i] = (t0 + (t0 >> 8)) >> 8;
        dstBytes[i + 1] = (t1 + (t1 >> 8)) >> 8;
        dstBytes[i + 2] = (t2 + (t2 >> 8)) >> 8;
      }
      // dstBytes[i + 3] (destination alpha) is preserved
    }
  }

  // ---------- shapes & text ----------
  Future<void> _commitShape(Rect r) async {
    final layerIndex = doc.frame.activeIndex;
    if (layerIndex < 0 || layerIndex >= doc.layers.length) return;
    final layer = doc.layers[layerIndex];
    if (layer.locked) return;
    final startVersion = layer.version;
    final imgW = doc.width;
    final imgH = doc.height;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final paint = Paint()
      ..color = color
      // A line has no interior: fill style would rasterize nothing.
      ..style = (shapeFill && shapeKind != ShapeKind.line)
          ? PaintingStyle.fill
          : PaintingStyle.stroke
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
      case ShapeKind.polygon:
      case ShapeKind.roundedRect:
      case ShapeKind.arrow:
      case ShapeKind.speechBubble:
        canvas.drawPath(
            shapePathFor(shapeKind, r, sides: polygonSides, corner: shapeCorner),
            paint);
    }
    final image = await recorder.endRecording().toImage(imgW, imgH);
    final data =
        await image.toByteData(format: ui.ImageByteFormat.rawStraightRgba);
    image.dispose();
    if (data == null) return;
    if (_disposed ||
        layerIndex >= doc.layers.length ||
        doc.layers[layerIndex] != layer ||
        layer.locked ||
        layer.version != startVersion ||
        imgW != doc.width ||
        imgH != doc.height) {
      return;
    }
    undo.push(UndoStack.capture(doc, changedLayers: [layer.id]));
    final shapeRaster =
        Raster.fromBytes(doc.width, doc.height, data.buffer.asUint8List());
    _compositeWithAlphaLock(layer.raster, shapeRaster,
        mask: selection, alphaLock: layer.alphaLock);
    layer.bump();
    _afterCommit();
  }

  Future<void> commitText(
    String text,
    double fontSize,
    String fontFamily,
    Offset at, {
    bool bold = false,
    bool italic = false,
    Color? stickyColor,
  }) async {
    if (text.isEmpty) return;
    final layerIndex = doc.frame.activeIndex;
    if (layerIndex < 0 || layerIndex >= doc.layers.length) return;
    final layer = doc.layers[layerIndex];
    if (layer.locked) return;
    final startVersion = layer.version;
    final imgW = doc.width;
    final imgH = doc.height;
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: color,
          fontSize: fontSize,
          fontFamily: fontFamily,
          fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
          fontStyle: italic ? FontStyle.italic : FontStyle.normal,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    if (stickyColor != null) {
      final padH = math.max(14.0, fontSize * 0.36);
      final padV = math.max(10.0, fontSize * 0.28);
      final radius = Radius.circular(math.max(12.0, fontSize * 0.24));
      final cardRect = Rect.fromLTWH(
        at.dx,
        at.dy,
        tp.size.width + padH * 2,
        tp.size.height + padV * 2,
      );
      final cardRRect = RRect.fromRectAndRadius(cardRect, radius);
      canvas.drawRRect(
        cardRRect.shift(const Offset(0, 3)),
        Paint()
          ..color = const Color(0x22000000)
          ..maskFilter = const ui.MaskFilter.blur(ui.BlurStyle.normal, 6),
      );
      canvas.drawRRect(cardRRect, Paint()..color = stickyColor);
      canvas.drawRRect(
        cardRRect,
        Paint()
          ..color = const Color(0x1F000000)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
      tp.paint(canvas, Offset(at.dx + padH, at.dy + padV));
    } else {
      tp.paint(canvas, at);
    }
    final image = await recorder.endRecording().toImage(imgW, imgH);
    final data =
        await image.toByteData(format: ui.ImageByteFormat.rawStraightRgba);
    image.dispose();
    if (data == null) return;
    if (_disposed ||
        layerIndex >= doc.layers.length ||
        doc.layers[layerIndex] != layer ||
        layer.locked ||
        layer.version != startVersion ||
        imgW != doc.width ||
        imgH != doc.height) {
      return;
    }
    undo.push(UndoStack.capture(doc, changedLayers: [layer.id]));
    final textRaster =
        Raster.fromBytes(doc.width, doc.height, data.buffer.asUint8List());
    _compositeWithAlphaLock(layer.raster, textRaster,
        mask: selection, alphaLock: layer.alphaLock);
    layer.bump();
    _afterCommit();
  }

  // ---------- filters ----------
  bool _filtering = false;

  /// True while a filter is running off-thread; the UI disables Apply.
  bool get filtering => _filtering;

  Future<void> applyFilter(String name, Map<String, double> params) async {
    if (_filtering) return;
    final layer = doc.activeLayer;
    if (layer.locked) {
      toast('Layer is locked');
      return;
    }
    if (transforming) cancelTransform();
    if (rasterOpaqueBounds(layer.raster) == null) {
      toast('Active layer is empty');
      return;
    }
    _filtering = true;
    notify();
    try {
      final startVersion = layer.version;
      final job = FilterJob(Uint8List.fromList(layer.raster.bytes), doc.width,
          doc.height, name, params);
      final out = await compute(runFilter, job);
      if (_disposed || layer != doc.activeLayer || layer.locked) return;
      if (layer.version != startVersion) {
        // Pixels changed while the filter ran; writing the stale result would
        // silently overwrite them.
        toast('Layer changed, try again');
        return;
      }
      undo.push(UndoStack.capture(doc, changedLayers: [layer.id]));
      if (selection != null) {
        final selBytes = selection!.bytes;
        for (var i = 0; i < out.length; i += 4) {
          final da = layer.raster.bytes[i + 3];
          if (layer.alphaLock && da == 0) continue;
          final m = selBytes[i + 3] / 255.0;
          if (m == 0) continue;
          final channels = layer.alphaLock ? 3 : 4;
          for (var c = 0; c < channels; c++) {
            layer.raster.bytes[i + c] = (out[i + c] * m +
                    layer.raster.bytes[i + c] * (1.0 - m))
                .round();
          }
        }
      } else {
        if (layer.alphaLock) {
          for (var i = 0; i < out.length; i += 4) {
            final da = layer.raster.bytes[i + 3];
            if (da == 0) continue;
            layer.raster.bytes[i] = out[i];
            layer.raster.bytes[i + 1] = out[i + 1];
            layer.raster.bytes[i + 2] = out[i + 2];
          }
        } else {
          layer.raster.bytes.setAll(0, out);
        }
      }
      layer.bump();
      _afterCommit();
    } catch (err, st) {
      AppLog.log('Filter failed: $name', err, st);
      toast('Filter failed');
    } finally {
      _filtering = false;
      if (!_disposed) notify();
    }
  }

  // ---------- layers ----------
  void _structureUndo() => undo.push(UndoStack.capture(doc, changedLayers: []));

  void addLayer() {
    if (playing) stopPlayback();
    if (_strokeActive) cancelStroke();
    if (transforming) cancelTransform();
    _structureUndo();
    final f = doc.frame;
    final estimated = doc.width * doc.height * 4 * (f.layers.length + 1);
    if (estimated > 600 * 1024 * 1024) {
      toast('Large canvas: layer memory is getting high.');
    }
    final l = PaintLayer(
        id: 'l${DateTime.now().microsecondsSinceEpoch}',
        name: 'Layer ${f.layers.length + 1}',
        raster: Raster(doc.width, doc.height));
    f.layers.insert(f.activeIndex + 1, l);
    f.activeIndex++;
    _afterCommit();
  }

  /// ibis "Add Layer from Canvas": freezes the current visible composite into
  /// a new layer above the active one.
  void addLayerFromCanvas() {
    if (playing) stopPlayback();
    if (_strokeActive) cancelStroke();
    if (transforming) cancelTransform();
    _structureUndo();
    final img = composite();
    final f = doc.frame;
    f.layers.insert(
      f.activeIndex + 1,
      PaintLayer(
        id: 'fromcanvas${DateTime.now().microsecondsSinceEpoch}',
        name: 'From canvas',
        raster: img,
      ),
    );
    f.activeIndex++;
    _afterCommit();
  }

  void deleteLayer() {
    if (playing) stopPlayback();
    if (_strokeActive) cancelStroke();
    if (transforming) cancelTransform();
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
    if (playing) stopPlayback();
    if (_strokeActive) cancelStroke();
    if (transforming) cancelTransform();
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
    if (playing) stopPlayback();
    if (_strokeActive) cancelStroke();
    if (transforming) cancelTransform();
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
    if (playing) stopPlayback();
    if (_strokeActive) cancelStroke();
    if (transforming) cancelTransform();
    _structureUndo();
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
    if (playing) stopPlayback();
    if (_strokeActive) cancelStroke();
    if (transforming) cancelTransform();
    final f = doc.frame;
    if (from == to) return;
    if (from < 0 || from >= f.layers.length) return;
    final target = to.clamp(0, f.layers.length - 1);
    if (target == from) return;
    _structureUndo();
    final active = f.activeIndex;
    final l = f.layers.removeAt(from);
    f.layers.insert(target, l);
    // Keep the active layer attached to its pixels while the stack shifts.
    if (active == from) {
      f.activeIndex = target;
    } else if (from < active && target >= active) {
      f.activeIndex = active - 1;
    } else if (from > active && target <= active) {
      f.activeIndex = active + 1;
    }
    _afterCommit();
  }

  void setActiveLayer(int i) {
    if (playing) stopPlayback();
    if (_strokeActive) cancelStroke();
    if (transforming) cancelTransform();
    doc.frame.activeIndex = i.clamp(0, doc.layers.length - 1);
    notify();
  }

  /// Applies [fn] to the active layer's properties (opacity, blend, flags).
  /// Inside a [beginLayerPropsEdit] group the change joins the group's undo
  /// entry; otherwise it gets its own entry.
  void updateLayerProps(void Function(PaintLayer l) fn) {
    if (_layerPropsGroup == null) {
      _structureUndo();
    } else {
      _layerPropsGroupUpdated = true;
    }
    fn(doc.activeLayer);
    _afterCommit();
  }

  /// Opens an undo group for layer property edits, such as an opacity drag.
  /// Every [updateLayerProps] call until [endLayerPropsEdit] becomes one undo
  /// entry. Does nothing if a group is already open.
  void beginLayerPropsEdit() {
    if (_layerPropsGroup != null) return;
    _layerPropsGroup = UndoStack.capture(doc, changedLayers: const []);
    _layerPropsGroupUpdated = false;
  }

  /// Closes the group opened by [beginLayerPropsEdit]. Pushes one undo entry
  /// if any property changed in between. Safe to call without a group.
  void endLayerPropsEdit() {
    final group = _layerPropsGroup;
    if (group == null) return;
    final changed = _layerPropsGroupUpdated;
    _layerPropsGroup = null;
    _layerPropsGroupUpdated = false;
    if (changed) undo.push(group);
  }

  /// Makes the active layer fully transparent. Undoable. Locked layers are
  /// left alone.
  void clearLayer() {
    if (_strokeActive) cancelStroke();
    if (transforming) cancelTransform();
    final layer = doc.activeLayer;
    if (layer.locked) {
      toast('Layer is locked');
      return;
    }
    // Snapshot the pixels first so undo restores them, then wipe the layer.
    undo.push(UndoStack.capture(doc, changedLayers: [layer.id]));
    layer.raster.bytes.fillRange(0, layer.raster.bytes.length, 0);
    layer.bump();
    _afterCommit();
  }

  /// Mirrors the active layer's pixels horizontally. Undoable; locked layers are skipped.
  void flipLayerHorizontal() => flipLayer(horizontal: true);

  /// Mirrors the active layer's pixels. Undoable; locked layers are skipped.
  void flipLayer({bool horizontal = true}) {
    if (_strokeActive) cancelStroke();
    if (transforming) cancelTransform();
    final layer = doc.activeLayer;
    if (layer.locked) {
      toast('Layer is locked');
      return;
    }
    undo.push(UndoStack.capture(doc, changedLayers: [layer.id]));
    layer.raster.flip(horizontal: horizontal, vertical: !horizontal);
    layer.bump();
    _afterCommit();
  }

  /// Mirrors every layer of all frames (canvas flip). Undoable.
  void flipCanvas({bool horizontal = true}) {
    if (_strokeActive) cancelStroke();
    if (transforming) cancelTransform();
    undo.push(UndoStack.capture(doc));
    for (final f in doc.frames) {
      for (final l in f.layers) {
        l.raster.flip(horizontal: horizontal, vertical: !horizontal);
        l.bump();
      }
    }
    _afterCommit();
  }

  /// Resizes or crops the document canvas to [newW] x [newH].
  /// When [resample] is true, every layer is bilinearly rescaled; otherwise
  /// layers are cropped or padded according to [align]. Undoable.
  void resizeCanvas(
    int newW,
    int newH, {
    bool resample = false,
    Alignment align = Alignment.center,
  }) {
    if (newW < 1 || newH < 1) return;
    final oldW = doc.width;
    final oldH = doc.height;
    if (newW == oldW && newH == oldH) return;
    if (_strokeActive) cancelStroke();
    if (transforming) cancelTransform();
    undo.push(UndoStack.capture(doc, changedLayers: const []));
    final dx = ((newW - oldW) * (align.x + 1) / 2).round();
    final dy = ((newH - oldH) * (align.y + 1) / 2).round();
    doc.width = newW;
    doc.height = newH;
    for (final f in doc.frames) {
      for (final l in f.layers) {
        l.raster = resample
            ? l.raster.resized(newW, newH)
            : (Raster(newW, newH)..composite(l.raster, dx: dx, dy: dy));
        l.bump();
      }
    }
    selection = null;
    selectionBoundary = [];
    selectionRev++;
    fitView();
    _afterCommit();
  }

  void renameLayer(String name) {
    doc.activeLayer.name = name;
    _markDirty();
    notify();
  }

  // ---------- animation ----------
  void addFrame() {
    stopPlayback();
    if (_strokeActive) cancelStroke();
    if (transforming) cancelTransform();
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
    stopPlayback();
    if (_strokeActive) cancelStroke();
    if (transforming) cancelTransform();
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
    stopPlayback();
    if (_strokeActive) cancelStroke();
    if (transforming) cancelTransform();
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
    if (_strokeActive) cancelStroke();
    if (transforming) cancelTransform();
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
    Raster? baseRaster;
    for (var i = 0; i < layers.length; i++) {
      final l = layers[i];
      if (l.clipped && i > 0) {
        // Clip to the chain's base layer alpha, matching the canvas painting
        // model (a hidden base hides its clipped children).
        if (!l.visible || baseRaster == null) continue;
        out.composite(l.raster,
            opacity: l.opacity, mode: l.blend, mask: baseRaster);
      } else {
        if (!l.visible) {
          if (!l.clipped) baseRaster = null;
          continue;
        }
        baseRaster = l.raster;
        out.composite(l.raster, opacity: l.opacity, mode: l.blend);
      }
    }
    return out;
  }

  void _afterCommit() {
    doc.touch();
    _captureTimelapse();
    _markDirty();
    notify();
  }

  /// Flags unsaved changes and (re)starts the autosave debounce. The separate
  /// max-wait timer guarantees a save even while strokes keep resetting the
  /// debounce, which used to lose whole sessions.
  void _markDirty() {
    _dirty = true;
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(seconds: 2), saveNow);
    _saveMaxTimer ??= Timer(const Duration(seconds: 8), () {
      _saveMaxTimer = null;
      saveNow();
    });
  }

  List<({Raster raster, double opacity, PixBlend mode, bool visible, bool clipped})>
      _layerTuples() => [
        for (final l in doc.frame.layers)
          (
            raster: l.raster,
            opacity: l.opacity,
            mode: l.blend,
            visible: l.visible,
            clipped: l.clipped,
          ),
      ];

  void _captureTimelapse() {
    if (!timelapseEnabled) return;
    _timelapseTimer?.cancel();
    // Commits arrive in bursts; a longer debounce collapses them into one
    // capture instead of copying every layer almost every frame.
    _timelapseTimer = Timer(const Duration(milliseconds: 350), _runTimelapse);
  }

  Future<void> _runTimelapse() async {
    if (_disposed || !timelapseEnabled || _timelapseBusy) return;
    _timelapseBusy = true;
    try {
      const w = 480;
      final h = (doc.height * w / doc.width).round().clamp(1, 4096);
      // Rasters are snapshotted by the isolate message itself; cloning here
      // duplicated every visible layer on the UI thread (the 120ms stutter).
      final layers = _layerTuples();
      final frame = await compute(
        _timelapseJob,
        (layers, w, h),
      );
      if (_disposed) return;
      timelapseFrames.add(frame);
      _timelapseBytes += frame.byteLength;
      while (timelapseFrames.length > 900) {
        _timelapseBytes -= timelapseFrames.removeAt(0).byteLength;
      }
      while (_timelapseBytes > timelapseMaxBytes && timelapseFrames.length > 1) {
        _timelapseBytes -= timelapseFrames.removeAt(0).byteLength;
        if (!_timelapseCapWarned) {
          _timelapseCapWarned = true;
          toast('Timelapse memory limit reached. Old frames are recycled.');
        }
      }
      if (_timelapseBytes < 0) _timelapseBytes = 0;
    } finally {
      _timelapseBusy = false;
    }
  }

  /// Saves the project if there are unsaved changes. Saves run one at a time,
  /// in order. The dirty flag clears only once the save has started, and a
  /// failed save sets it again, so the next change or call retries. Never
  /// throws. Returns true if saved or already clean, false if save threw.
  Future<bool> saveNow() {
    _saveChain = _saveChain.then((_) => _saveOnce(), onError: (_) => _saveOnce());
    return _saveChain;
  }

  Future<bool> _saveOnce() async {
    if (!_dirty) return true;
    // Clear the flag and snapshot in one synchronous block, so any edit made
    // after this point sets the flag again and gets saved next time.
    _dirty = false;
    try {
      final tw = math.min(256, doc.width);
      final th = (doc.height * tw / doc.width).round().clamp(1, 256);
      final thumb = compositeScaled(_layerTuples(), tw, th, white: true);
      await store.save(doc, projectId, thumbnail: thumb);
      if (!_dirty) {
        _saveMaxTimer?.cancel();
        _saveMaxTimer = null;
      }
      _saveFailToastShown = false;
      onSaved?.call();
      return true;
    } catch (e, st) {
      _dirty = true;
      AppLog.log('Project save failed', e, st);
      if (!_disposed && !_saveFailToastShown) {
        _saveFailToastShown = true;
        toast('Autosave failed. Changes are kept and will retry.');
      }
      return false;
    }
  }

  void undoAction() {
    if (_strokeActive) cancelStroke();
    if (transforming) cancelTransform();
    if (undo.undo(doc) != null) {
      undoSerial++;
      _markDirty();
      notify();
    }
  }

  void redoAction() {
    if (_strokeActive) cancelStroke();
    if (transforming) cancelTransform();
    if (undo.redo(doc) != null) {
      undoSerial++;
      _markDirty();
      notify();
    }
  }

  void setTool(ToolType t) {
    if (playing) stopPlayback();
    if (_strokeActive) cancelStroke();
    if (transforming && t != ToolType.transform) cancelTransform();
    tool = t;
    if (t == ToolType.transform && !transforming) beginTransform();
    notify();
  }

  void setBrush(BrushDef b) {
    if (_strokeActive) cancelStroke();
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

  /// Replaces the user palette and reports it to [onPaletteChanged].
  void setPalette(List<Color> colors) {
    palette = List<Color>.unmodifiable(colors);
    onPaletteChanged?.call(palette);
    notify();
  }

  void importRasterAsLayer(Raster r, String name) {
    _structureUndo();
    // Maintain aspect ratio proportionally; never stretch or distort
    final scale = math.min(doc.width / r.width, doc.height / r.height);
    final useScale = scale < 1.0 ? scale : 1.0;
    final targetW = math.max(1, (r.width * useScale).round());
    final targetH = math.max(1, (r.height * useScale).round());
    final fitted = (targetW == r.width && targetH == r.height)
        ? r
        : r.resized(targetW, targetH);

    final canvasRaster = Raster(doc.width, doc.height);
    final dx = ((doc.width - targetW) / 2).round();
    final dy = ((doc.height - targetH) / 2).round();
    canvasRaster.composite(fitted, dx: dx, dy: dy);

    final f = doc.frame;
    f.layers.insert(
        f.activeIndex + 1,
        PaintLayer(
            id: 'imp${DateTime.now().microsecondsSinceEpoch}',
            name: name,
            raster: canvasRaster));
    f.activeIndex++;
    _afterCommit();
  }

  @override
  void dispose() {
    _disposed = true;
    _playTimer?.cancel();
    _saveTimer?.cancel();
    _saveMaxTimer?.cancel();
    _timelapseTimer?.cancel();
    // Flush unsaved work instead of dropping it with the timer.
    if (_dirty) unawaited(saveNow());
    strokeNotifier.dispose();
    super.dispose();
  }
}

Raster _timelapseJob(
  (
    List<({Raster raster, double opacity, PixBlend mode, bool visible, bool clipped})>,
    int,
    int,
  ) job,
) =>
    compositeScaled(job.$1, job.$2, job.$3, white: true);

/// Off-thread reference composite for "all layers" fills.
Raster _compositeRefJob(
  (
    List<({Raster raster, double opacity, PixBlend mode, bool visible, bool clipped})>,
    int,
    int,
  ) job,
) =>
    compositeLayers(job.$1, width: job.$2, height: job.$3);

/// Off-thread magic-wand selection: composite the frame, then flood it.
Raster _wandSelectJob(
  ({
    List<({Raster raster, double opacity, PixBlend mode, bool visible, bool clipped})> layers,
    int w,
    int h,
    int x,
    int y,
    int tol,
    bool contiguous,
  }) job,
) {
  final comp = compositeLayers(job.layers, width: job.w, height: job.h);
  return job.contiguous
      ? wandMask(comp, job.x, job.y, job.tol)
      : wandMaskGlobal(comp, job.x, job.y, job.tol);
}

/// Path for the richer ibis-style shape kinds (polygon, rounded rectangle,
/// arrow, speech bubble), shared by the live preview and the committed shape.
Path shapePathFor(ShapeKind kind, Rect r,
    {int sides = 6, double corner = 24}) {
  switch (kind) {
    case ShapeKind.polygon:
      final path = Path();
      final cx = r.center.dx, cy = r.center.dy;
      final rx = r.width / 2, ry = r.height / 2;
      final n = sides.clamp(3, 12);
      for (var i = 0; i < n; i++) {
        final a = -math.pi / 2 + i * 2 * math.pi / n;
        final p = Offset(cx + rx * math.cos(a), cy + ry * math.sin(a));
        if (i == 0) {
          path.moveTo(p.dx, p.dy);
        } else {
          path.lineTo(p.dx, p.dy);
        }
      }
      return path..close();
    case ShapeKind.roundedRect:
      final rr = math.max(0.0, math.min(corner, math.min(r.width, r.height) / 2));
      return Path()
        ..addRRect(RRect.fromRectAndRadius(r, Radius.circular(rr)));
    case ShapeKind.arrow:
      final shaftTop = r.top + r.height * 0.3;
      final shaftBottom = r.top + r.height * 0.7;
      final headX = r.left + r.width * 0.62;
      return Path()
        ..moveTo(r.left, shaftTop)
        ..lineTo(headX, shaftTop)
        ..lineTo(headX, r.top)
        ..lineTo(r.right, r.center.dy)
        ..lineTo(headX, r.bottom)
        ..lineTo(headX, shaftBottom)
        ..lineTo(r.left, shaftBottom)
        ..close();
    case ShapeKind.speechBubble:
      final bodyH = r.height * 0.78;
      final body = RRect.fromRectAndRadius(
          Rect.fromLTWH(r.left, r.top, r.width, bodyH),
          Radius.circular(math.min(24.0, bodyH / 3)));
      final path = Path()..addRRect(body);
      path.addPath(
        Path()
          ..moveTo(r.left + r.width * 0.22, r.top + bodyH)
          ..lineTo(r.left + r.width * 0.36, r.top + bodyH)
          ..lineTo(r.left + r.width * 0.18, r.bottom)
          ..close(),
        Offset.zero,
      );
      return path;
    default:
      return Path()..addRect(r);
  }
}
