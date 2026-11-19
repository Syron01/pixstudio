import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart'
    show Listenable, ValueListenable, compute;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../../core/blend.dart';
import '../../core/raster.dart';
import '../../engine/brush.dart';
import '../../engine/dabs.dart';
import '../../engine/document.dart';
import '../../platform/app_log.dart';
import '../../state/editor_controller.dart';
import '../l10n.dart';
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
  _ImgCache(this.latestVersion, this.latestRaster)
      : width = latestRaster.width,
        height = latestRaster.height;
  int latestVersion;
  Raster latestRaster;
  int width;
  int height;
  int decodedVersion = -1;
  int? inFlightVersion;
  int decodeGen = 0;
  int decodeFailures = 0;
  ui.Image? image;
}

class _PendingCommit {
  _PendingCommit({
    required this.layerId,
    required this.targetVersion,
    required this.dabs,
    required this.brush,
  });

  final String layerId;
  int targetVersion;
  final List<Dab> dabs;
  final BrushDef brush;
}

/// Reusable typed-data scratch buffers for `Canvas.drawRawAtlas` so 120Hz
/// stroke rendering performs zero per-frame List/RSTransform/Rect allocations.
class _DabAtlasScratch {
  int _capacity = 0;
  Float32List _rst = Float32List(0);
  Float32List _rects = Float32List(0);
  Int32List _colors = Int32List(0);

  void ensureCapacity(int count) {
    if (count <= _capacity) return;
    _capacity = math.max(256, count * 2);
    _rst = Float32List(_capacity * 4);
    _rects = Float32List(_capacity * 4);
    _colors = Int32List(_capacity);
  }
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
  final Map<(int, String), _ImgCache> _layers = {};
  final Map<DabSprite, ui.Image> _sprites = {};
  final Map<int, _OnionCache> _onion = {};
  ui.Image? _checker;
  late final Ticker _ants;
  final ValueNotifier<int> _antsNotifier = ValueNotifier<int>(0);
  final Map<int, Offset> _pointers = {};
  final Map<int, Offset> _lastPtrPos = {};
  final Map<int, int> _lastPtrMicros = {};
  final Map<int, double> _smoothedVelPressure = {};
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

  final ValueNotifier<Offset?> _cursorNotifier = ValueNotifier<Offset?>(null);
  final ValueNotifier<int> _gpuRevNotifier = ValueNotifier<int>(0);
  int _imageDecodeTick = 0;
  late Listenable _repaintListenable;
  final _DabAtlasScratch _atlasScratch = _DabAtlasScratch();

  // GPU copy of the selection mask so live dabs can be clipped exactly like
  // the commit path clips them.
  ui.Image? _selMaskImage;
  int _selMaskRev = -1;
  Raster? _selMaskSource;
  bool _selMaskLoading = false;

  // Zero-flicker queue of committed strokes awaiting raster->ui.Image decode
  final List<_PendingCommit> _pendingCommits = [];
  int _lastUndoSerial = 0;
  int _lastFrameIndex = 0;
  int _lastPickMicros = 0;
  bool _wasTransforming = false;
  final Map<String, int> _lastLayerVersions = {};

  EditorController get c => widget.c;

  void _onGpuDecoded() {
    _imageDecodeTick++;
    _gpuRevNotifier.value++;
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    _ants = createTicker((_) {
      if (c.selection != null ||
          c.liveSelect != null ||
          c.liveLasso.isNotEmpty) {
        // Repaints only the selection overlay, not the whole canvas.
        _antsNotifier.value++;
      }
    });
    // Only start ants ticker if selection is actually active
    if (c.selection != null || c.liveSelect != null || c.liveLasso.isNotEmpty) {
      _ants.start();
    }
    _lastUndoSerial = c.undoSerial;
    _lastFrameIndex = c.doc.frameIndex;
    _wasTransforming = c.transforming;
    for (final l in c.doc.layers) {
      _lastLayerVersions[l.id] = l.version;
    }
    _repaintListenable = Listenable.merge([
      c.strokeNotifier,
      _cursorNotifier,
      _gpuRevNotifier,
    ]);
    c.addListener(_onController);
    _makeChecker();
    // Prewarm sprite for current brush
    final sprite = getSprite(c.brush);
    sprite.image().then((img) {
      _sprites[sprite] = img;
      _onGpuDecoded();
    });
  }

  @override
  void didUpdateWidget(covariant CanvasView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.c != widget.c) {
      oldWidget.c.removeListener(_onController);
      _lastUndoSerial = widget.c.undoSerial;
      _lastFrameIndex = widget.c.doc.frameIndex;
      _wasTransforming = widget.c.transforming;
      _lastLayerVersions.clear();
      for (final l in widget.c.doc.layers) {
        _lastLayerVersions[l.id] = l.version;
      }
      _repaintListenable = Listenable.merge([
        widget.c.strokeNotifier,
        _cursorNotifier,
        _gpuRevNotifier,
      ]);
      widget.c.addListener(_onController);
      for (final entry in _layers.values) {
        _disposeImageDeferred(entry.image);
        entry.image = null;
      }
      _layers.clear();
      _pendingCommits.clear();
      for (final entry in _onion.values) {
        _disposeImageDeferred(entry.image);
        entry.image = null;
      }
      _onion.clear();
      _pruneDeadCaches();
    }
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
    if (mounted) {
      _checker = img;
      _onGpuDecoded();
    }
  }

  void _onController() {
    final curUndo = c.undoSerial;
    if (curUndo != _lastUndoSerial) {
      // An undo/redo occurred: discard uncommitted overlay dabs immediately so
      // undone/redone strokes don't linger while the restored raster decodes.
      _pendingCommits.clear();
    }
    _lastUndoSerial = curUndo;

    if (c.doc.frameIndex != _lastFrameIndex) {
      // Switched frame (gotoFrame): clear pending commits so previous frame's
      // uncommitted dabs don't leak into the new frame.
      _pendingCommits.clear();
      _lastFrameIndex = c.doc.frameIndex;
    }

    if (_wasTransforming && !c.transforming) {
      // Transform committed or cancelled: drop pending commits for active layer
      _pendingCommits.removeWhere((e) => e.layerId == c.doc.activeLayer.id);
    }
    _wasTransforming = c.transforming;

    for (final l in c.doc.layers) {
      final prevV = _lastLayerVersions[l.id];
      if (prevV != null && prevV != l.version && !_drawing) {
        // External layer modification (clearLayer, deleteSelected, cutSelection, commitTransform)
        _pendingCommits.removeWhere(
          (e) => e.layerId == l.id && l.version > e.targetVersion,
        );
      }
      _lastLayerVersions[l.id] = l.version;
    }

    _pruneDeadCaches();
    _pruneOnionCache();

    final hasSelect =
        c.selection != null || c.liveSelect != null || c.liveLasso.isNotEmpty;
    if (hasSelect && !_ants.isActive) {
      _ants.start();
    } else if (!hasSelect && _ants.isActive) {
      _ants.stop();
    }
    if (mounted) setState(() {});
  }

  void _pruneDeadCaches() {
    final liveKeys = <(int, String)>{
      for (var f = 0; f < c.doc.frames.length; f++)
        for (final l in c.doc.frames[f].layers) (f, l.id),
      if (c.transforming) (c.doc.frameIndex, '__tf'),
    };
    _layers.removeWhere((key, cache) {
      if (liveKeys.contains(key)) return false;
      _disposeImageDeferred(cache.image);
      cache.image = null;
      return true;
    });
    _onion.removeWhere((frameIdx, cache) {
      if (frameIdx >= 0 && frameIdx < c.doc.frames.length) return false;
      _disposeImageDeferred(cache.image);
      cache.image = null;
      return true;
    });
    final liveIds = <String>{
      for (final f in c.doc.frames)
        for (final l in f.layers) l.id,
      if (c.transforming) '__tf',
    };
    _pendingCommits.removeWhere((e) => !liveIds.contains(e.layerId));
  }

  /// Keeps at most three onion-skin textures around the current frame and
  /// caps their total bytes; unvisited frames used to pin GBs of GPU memory.
  void _pruneOnionCache() {
    if (_onion.isEmpty) return;
    final current = c.doc.frameIndex;
    final keys = _onion.keys.toList()
      ..sort((a, b) => (a - current).abs().compareTo((b - current).abs()));
    var kept = 0;
    var bytes = 0;
    for (final k in keys) {
      final cache = _onion[k]!;
      final img = cache.image;
      final size = img == null ? 0 : img.width * img.height * 4;
      kept++;
      bytes += size;
      if (kept > 3 || bytes > 96 * 1024 * 1024) {
        _disposeImageDeferred(cache.image);
        cache.image = null;
        _onion.remove(k);
        bytes -= size;
        kept--;
      }
    }
  }

  @override
  void dispose() {
    _ants.dispose();
    _antsNotifier.dispose();
    _pressTimer?.cancel();
    _quickShapeTimer?.cancel();
    c.removeListener(_onController);
    _cursorNotifier.dispose();
    _gpuRevNotifier.dispose();
    for (final entry in _layers.values) {
      entry.image?.dispose();
    }
    for (final entry in _onion.values) {
      entry.image?.dispose();
    }
    _selMaskImage?.dispose();
    _selMaskImage = null;
    _checker?.dispose();
    super.dispose();
  }

  void _disposeImageDeferred(ui.Image? img) {
    if (img == null) return;
    SchedulerBinding.instance.addPostFrameCallback((_) => img.dispose());
  }

  ui.Image? _layerImage(PaintLayer l) {
    final key = (c.doc.frameIndex, l.id);
    var cache = _layers[key];
    if (cache == null) {
      cache = _ImgCache(l.version, l.raster);
      _layers[key] = cache;
    } else {
      final sizeChanged =
          l.raster.width != cache.width || l.raster.height != cache.height;
      final rasterChanged = !identical(l.raster, cache.latestRaster);
      cache.latestVersion = l.version;
      cache.latestRaster = l.raster;
      if (sizeChanged) {
        cache.width = l.raster.width;
        cache.height = l.raster.height;
        cache.decodedVersion = -1;
        cache.inFlightVersion = null;
        cache.decodeGen++;
        cache.decodeFailures = 0;
        _disposeImageDeferred(cache.image);
        cache.image = null;
      } else if (rasterChanged) {
        cache.decodedVersion = -1;
        cache.inFlightVersion = null;
        cache.decodeGen++;
        cache.decodeFailures = 0;
        // Keep the last good texture until the replacement lands; dropping it
        // here made committed strokes flash to empty.
      }
    }
    if (cache.decodedVersion == l.version &&
        identical(cache.latestRaster, l.raster) &&
        cache.image != null) {
      return cache.image;
    }
    if (cache.inFlightVersion == null) {
      _startLayerDecode(key, cache);
    }
    return cache.image;
  }

  void _startLayerDecode((int, String) key, _ImgCache cache) {
    final requestedVersion = cache.latestVersion;
    final raster = cache.latestRaster;
    final gen = cache.decodeGen;
    cache.inFlightVersion = requestedVersion;
    raster
        .toUiImage(offThread: raster.byteLength > (8 << 20))
        .then<void>((img) {
      if (!mounted || _layers[key] != cache || gen != cache.decodeGen) {
        img.dispose();
        return;
      }
      cache.decodeFailures = 0;
      if ((requestedVersion == cache.latestVersion &&
              identical(raster, cache.latestRaster)) ||
          cache.image == null) {
        final old = cache.image;
        cache.image = img;
        cache.decodedVersion = requestedVersion;
        if (old != null && old != img) _disposeImageDeferred(old);
        _pendingCommits.removeWhere(
          (e) =>
              e.layerId == key.$2 && cache.decodedVersion >= e.targetVersion,
        );
      } else {
        img.dispose();
      }
      cache.inFlightVersion = null;
      if (cache.latestVersion != cache.decodedVersion ||
          !identical(cache.latestRaster, raster)) {
        _startLayerDecode(key, cache);
      }
      _onGpuDecoded();
    }, onError: (Object err, StackTrace st) {
      if (!mounted || _layers[key] != cache || gen != cache.decodeGen) return;
      cache.inFlightVersion = null;
      cache.decodeFailures++;
      AppLog.log('Layer texture decode failed', err, st);
      if (cache.decodeFailures > 3) return;
      Future<void>.delayed(Duration(milliseconds: 300 * cache.decodeFailures),
          () {
        if (!mounted || _layers[key] != cache || gen != cache.decodeGen) return;
        if (cache.inFlightVersion == null) _startLayerDecode(key, cache);
      });
    });
  }

  ui.Image? _spriteImage(DabSprite s) {
    final cached = _sprites[s];
    if (cached != null) return cached;
    s.image().then((img) {
      _sprites[s] = img;
      _onGpuDecoded();
    });
    return null;
  }

  /// GPU texture of the active selection mask, decoded lazily per revision.
  ui.Image? _selectionMaskImage() {
    final sel = c.selection;
    if (sel == null) {
      if (_selMaskImage != null) {
        _disposeImageDeferred(_selMaskImage);
        _selMaskImage = null;
      }
      _selMaskRev = -1;
      _selMaskSource = null;
      return null;
    }
    if (_selMaskImage != null &&
        _selMaskRev == c.selectionRev &&
        identical(_selMaskSource, sel)) {
      return _selMaskImage;
    }
    if (!_selMaskLoading) {
      _selMaskLoading = true;
      final rev = c.selectionRev;
      // The mask bytes are copied synchronously by toUiImage, so mutating the
      // mask later cannot corrupt the pending texture.
      sel.toUiImage().then((img) {
        _selMaskLoading = false;
        if (!mounted) {
          img.dispose();
          return;
        }
        if (!identical(c.selection, sel) || rev != c.selectionRev) {
          img.dispose();
          _onGpuDecoded();
          return;
        }
        final old = _selMaskImage;
        _selMaskImage = img;
        _selMaskRev = rev;
        _selMaskSource = sel;
        if (old != null && old != img) _disposeImageDeferred(old);
        _onGpuDecoded();
      }, onError: (Object err, StackTrace st) {
        _selMaskLoading = false;
        AppLog.log('Selection mask decode failed', err, st);
      });
    }
    return _selMaskImage;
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
      final tuples = [
        for (final l in frame.layers)
          (
            raster: l.raster,
            opacity: l.opacity,
            mode: l.blend,
            visible: l.visible,
            clipped: l.clipped,
          ),
      ];
      // Compositing this frame inside paint() froze the UI on large documents;
      // do it on a worker isolate instead.
      compute(_onionJob, (tuples, c.doc.width, c.doc.height))
          .then((comp) => comp.toUiImage(offThread: true))
          .then((img) {
        if (!mounted) {
          img.dispose();
          return;
        }
        if (cache != null && cache.sig == sig) {
          final old = cache.image;
          cache.image = img;
          cache.loading = false;
          if (old != null && old != img) _disposeImageDeferred(old);
          _onGpuDecoded();
        } else {
          img.dispose();
        }
      }, onError: (Object err, StackTrace st) {
        cache?.loading = false;
        AppLog.log('Onion skin composite failed', err, st);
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
      t == ToolType.fill ||
      t == ToolType.lassoFill ||
      t == ToolType.lassoEraser ||
      t == ToolType.liquify;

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
    if (!c.quickShapeEnabled || c.quickShapeSnapped) return;
    if (c.trySnapQuickShape()) {
      // The stroke is locked into the shape: a long-press eyedropper must not
      // fire after it and discard the snapped shape on release.
      _pressTimer?.cancel();
      _pressTimer = null;
      _pendingDown = null;
      if (mounted) setState(() {});
    } else {
      // Not enough points yet: keep watching while the user holds still.
      _restartQuickShapeTimer();
    }
  }

  /// Drops pending timers and aborts the press. Cancels an eyedropper in
  /// progress without applying the sampled colour unless [applyPick] is set.
  void _abandonPress({bool applyPick = false}) {
    _pressTimer?.cancel();
    _pressTimer = null;
    _cancelQuickShapeTimer();
    _pendingDown = null;
    if (_quickPicking) {
      _quickPicking = false;
      final prev = _prePickColor;
      _prePickColor = null;
      _loupeAt = null;
      if (applyPick) {
        c.endQuickPick();
      } else {
        if (prev != null) c.color = prev;
        c.cancelQuickPick();
      }
    }
  }

  void _onLongPress() {
    _pressTimer = null;
    _cancelQuickShapeTimer();
    final at = _pendingDown;
    if (at == null || !_drawing || c.quickShapeSnapped) return;
    _pendingDown = null;
    // Keep the in-progress stroke alive: releasing picks the colour, but any
    // further movement resumes drawing instead of losing the stroke.
    _prePickColor = c.color;
    _quickPicking = true;
    _loupeAt = _downScreen;
    _lastPickMicros = 0;
    c.startQuickPick(at);
    if (mounted) setState(() {});
  }

  void _down(PointerDownEvent e) {
    _pointers[e.pointer] = e.localPosition;
    _lastPtrPos[e.pointer] = e.localPosition;
    _lastPtrMicros[e.pointer] = e.timeStamp.inMicroseconds;
    _smoothedVelPressure[e.pointer] = 0.68;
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
      } else if (c.filtering || c.busyFilling) {
        // A filter/fill is still computing from an older pixel snapshot;
        // anything drawn now would be overwritten when the result lands.
      } else {
        final rulerHit = _hitRulerHandle(e.localPosition);
        if (rulerHit != _RulerDragMode.none) {
          _rulerDrag = rulerHit;
          _updateRulerDrag(canvas);
        } else {
          _drawing = true;
          _cursorNotifier.value = e.localPosition;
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
        _abandonPress();
        _drawing = false;
        _cursorNotifier.value = null;
        c.cancelStroke();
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

  double _pressure(PointerEvent e, {bool isMove = false}) {
    if (e.kind == PointerDeviceKind.stylus ||
        e.kind == PointerDeviceKind.invertedStylus) {
      if (e.pressure <= 0) return 0.5;
      final minP = e.pressureMin;
      final maxP = e.pressureMax;
      if (maxP > minP) {
        return ((e.pressure - minP) / (maxP - minP))
            .clamp(0.05, 1.0)
            .toDouble();
      }
      return e.pressure.clamp(0.05, 1.0).toDouble();
    }

    final isVariableTouch = e.kind == PointerDeviceKind.touch &&
        (e.pressureMax > 1.0 || (e.pressure > 0.0 && e.pressure < 1.0));
    if (isVariableTouch) {
      final minP = e.pressureMin;
      final maxP = e.pressureMax;
      if (maxP > minP) {
        return ((e.pressure - minP) / (maxP - minP))
            .clamp(0.05, 1.0)
            .toDouble();
      }
      return e.pressure.clamp(0.05, 1.0).toDouble();
    }

    // Mouse and fixed-pressure touch devices: derive subtle, natural
    // calligraphic velocity pressure (slow = ~0.82, fast flick = ~0.35),
    // EMA-smoothed with alpha = 0.3 to prevent jitter.
    final prevSmoothed = _smoothedVelPressure[e.pointer] ?? 0.68;
    if (!isMove) return prevSmoothed;

    final prevPos = _lastPtrPos[e.pointer];
    final prevUs = _lastPtrMicros[e.pointer];
    final curUs = e.timeStamp.inMicroseconds;
    if (prevPos == null || prevUs == null) {
      _lastPtrPos[e.pointer] = e.localPosition;
      _lastPtrMicros[e.pointer] = curUs;
      return prevSmoothed;
    }
    final dtUs = curUs - prevUs;
    if (dtUs <= 0) {
      _lastPtrPos[e.pointer] = e.localPosition;
      return prevSmoothed;
    }
    final dist = (e.localPosition - prevPos).distance;
    final speed = dist * 1e6 / dtUs;
    final t = ((speed - 120.0) / (1800.0 - 120.0)).clamp(0.0, 1.0);
    final target = 0.82 - (0.82 - 0.35) * t;
    final smoothed = (prevSmoothed * 0.7 + target * 0.3).clamp(0.35, 0.82);
    _lastPtrPos[e.pointer] = e.localPosition;
    _lastPtrMicros[e.pointer] = curUs;
    _smoothedVelPressure[e.pointer] = smoothed;
    return smoothed;
  }

  void _move(PointerMoveEvent e) {
    if (!_pointers.containsKey(e.pointer)) return;
    _pointers[e.pointer] = e.localPosition;
    if (_navigating && _pointers.length >= 2) {
      final pts = _pointers.values.toList();
      final center = (pts[0] + pts[1]) / 2;
      final dist = (pts[0] - pts[1]).distance;
      final angle = math.atan2(pts[0].dy - pts[1].dy, pts[0].dx - pts[1].dx);
      var dAngle = (angle - _lastAngle) * 180 / math.pi;
      if (dAngle > 180) dAngle -= 360;
      if (dAngle < -180) dAngle += 360;
      if ((center - _lastCenter).distance > 6 ||
          (dist - _lastDist).abs() > 6 ||
          dAngle.abs() > 1.5) {
        _tapMoved = true;
      }
      c.pan += center - _lastCenter;
      if (_lastDist > 0 && dist > 0) {
        final oldZoom = c.zoom;
        c.zoom = (c.zoom * (dist / _lastDist)).clamp(0.02, 64.0);
        c.pan = center + (c.pan - center) * (c.zoom / oldZoom);
      }
      _rawRotation += dAngle;
      final wasRotated = c.rotation.abs() >= 0.5;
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
      final isRotated = c.rotation.abs() >= 0.5;
      _lastCenter = center;
      _lastDist = dist;
      _lastAngle = angle;
      c.strokeNotifier.value++;
      if (wasRotated != isRotated) {
        c.notify();
      }
    } else if (_touchPanning) {
      c.pan += e.delta;
      _lastCenter = e.localPosition;
      c.strokeNotifier.value++;
    } else if (_navigating) {
      c.pan += e.localPosition - _lastCenter;
      _lastCenter = e.localPosition;
      c.strokeNotifier.value++;
    } else if (_rulerDrag != _RulerDragMode.none) {
      _updateRulerDrag(c.screenToCanvas(e.localPosition));
    } else if (_drawing) {
      _cursorNotifier.value = e.localPosition;
      final canvas = c.screenToCanvas(e.localPosition);
      if (_quickPicking) {
        if ((e.localPosition - _downScreen).distance > _kPressSlop) {
          // Movement wins over the eyedropper: resume the stroke untouched.
          _quickPicking = false;
          _loupeAt = null;
          final prev = _prePickColor;
          _prePickColor = null;
          if (prev != null) c.color = prev;
          c.cancelQuickPick();
          c.pointerMove(canvas, _pressure(e, isMove: true));
        } else {
          _loupeAt = e.localPosition;
          final now = DateTime.now().microsecondsSinceEpoch;
          if (now - _lastPickMicros >= 50000) {
            _lastPickMicros = now;
            c.updateQuickPick(canvas);
          }
        }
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
        c.pointerMove(canvas, _pressure(e, isMove: true));
      }
    }
  }

  void _up(PointerUpEvent e) {
    _pointers.remove(e.pointer);
    _lastPtrPos.remove(e.pointer);
    _lastPtrMicros.remove(e.pointer);
    _smoothedVelPressure.remove(e.pointer);
    if (_pointers.isEmpty) {
      _cursorNotifier.value = null;
      final wasNavigating = _navigating || _touchPanning;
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
          _abandonPress(applyPick: true);
          c.cancelStroke();
        } else {
          final hasLive = c.liveDabs.isNotEmpty && c.liveBrush != null;
          final layer = c.doc.activeLayer;
          final prevVersion = layer.version;
          _PendingCommit? pending;
          if (hasLive) {
            pending = _PendingCommit(
              layerId: layer.id,
              targetVersion: prevVersion + 1,
              dabs: List.of(c.liveDabs),
              brush: c.liveBrush!,
            );
            _pendingCommits.add(pending);
          }
          c.pointerUp(at);
          if (pending != null) {
            if (layer.version > prevVersion) {
              pending.targetVersion = layer.version;
            } else {
              _pendingCommits.remove(pending);
            }
          }
        }
      } else if (_gestureTap > 0 &&
          !_tapMoved &&
          DateTime.now().difference(_tapStart).inMilliseconds < 350) {
        if (_gestureTap == 2) {
          final can = c.undo.canUndo;
          c.undoAction();
          if (can) c.toast(tr(context, 'Undo'));
        }
        if (_gestureTap == 3) {
          final can = c.undo.canRedo;
          c.redoAction();
          if (can) c.toast(tr(context, 'Redo'));
        }
      } else if (wasNavigating) {
        c.notify();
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
    _lastPtrPos.remove(e.pointer);
    _lastPtrMicros.remove(e.pointer);
    _smoothedVelPressure.remove(e.pointer);
    if (_pointers.isEmpty) {
      _cursorNotifier.value = null;
      final wasNavigating = _navigating || _touchPanning;
      _touchPanning = false;
      _rulerDrag = _RulerDragMode.none;
      _cancelQuickShapeTimer();
      if (_drawing) {
        _drawing = false;
        _abandonPress();
        c.cancelStroke();
      } else if (wasNavigating) {
        c.notify();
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
                if (_cursorNotifier.value != null) {
                  _cursorNotifier.value = null;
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
                    _cursorNotifier.value = e.localPosition;
                  } else if (_cursorNotifier.value != null) {
                    _cursorNotifier.value = null;
                  }
                },
                behavior: HitTestBehavior.opaque,
                child: RepaintBoundary(
                  child: CustomPaint(
                    painter: _CanvasPainter(
                      c: c,
                      tokens: t,
                      repaint: _repaintListenable,
                      layerImage: _layerImage,
                      spriteImage: _spriteImage,
                      onionImage: _onionImage,
                      selectionImage: _selectionMaskImage,
                      checker: _checker,
                      tick: c.tick,
                      strokeTick: c.strokeNotifier.value,
                      cursorNotifier: _cursorNotifier,
                      pendingCommits: _pendingCommits,
                      atlasScratch: _atlasScratch,
                      imageDecodeTick: _imageDecodeTick,
                    ),
                    size: Size.infinite,
                  ),
                ),
              ),
            ),
            Positioned.fill(
              child: IgnorePointer(
                child: RepaintBoundary(
                  child: CustomPaint(
                    painter: _SelectionAntsPainter(
                      c: c,
                      repaint: _antsNotifier,
                    ),
                    size: Size.infinite,
                  ),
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
                        tr(context, c.quickShapeLabel ?? 'QuickShape'),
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
    required Listenable repaint,
    required this.layerImage,
    required this.spriteImage,
    required this.onionImage,
    required this.selectionImage,
    required this.checker,
    required this.tick,
    required this.strokeTick,
    required this.cursorNotifier,
    required this.pendingCommits,
    required this.atlasScratch,
    required this.imageDecodeTick,
  }) : super(repaint: repaint);

  final EditorController c;
  final PxTokens tokens;
  final ui.Image? Function(PaintLayer) layerImage;
  final ui.Image? Function(DabSprite) spriteImage;
  final ui.Image? Function(int) onionImage;
  final ui.Image? Function() selectionImage;
  final ui.Image? checker;
  final int tick;
  final int strokeTick;
  final ValueListenable<Offset?> cursorNotifier;
  final List<_PendingCommit> pendingCommits;
  final _DabAtlasScratch atlasScratch;
  final int imageDecodeTick;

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

      ui.Image? clipBaseImg;
      if (l.clipped && i > 0) {
        var baseIdx = i - 1;
        while (baseIdx > 0 && layers[baseIdx].clipped) {
          baseIdx--;
        }
        if (!layers[baseIdx].visible) continue;
        clipBaseImg = layerImage(layers[baseIdx]);
        if (clipBaseImg == null) continue;
      }

      final isActive = i == c.doc.frame.activeIndex;
      final isTransforming = c.transforming && isActive;
      final filterQuality = isTransforming
          ? (c.transformBilinear
              ? (c.zoom > 1.5 ? FilterQuality.medium : FilterQuality.low)
              : FilterQuality.none)
          : FilterQuality.low;
      final layerPaint = Paint()
        ..color = Color.fromRGBO(255, 255, 255, l.opacity)
        ..blendMode = pixBlendToUi[l.blend]!
        ..filterQuality = filterQuality;

      if (isTransforming) {
        final src = c.transformSource;
        if (src != null) {
          final simg = layerImage(
            PaintLayer(
              id: '__tf',
              name: '',
              raster: src,
              version: c.transformRev,
            ),
          );
          if (simg != null) {
            final tfOffset = c.selection != null
                ? c.transformBounds.topLeft
                : Offset.zero;
            canvas.saveLayer(bounds, layerPaint);
            // Keep the rest of the layer visible while transforming: draw the
            // layer, cut the lifted content out at its original spot, then
            // draw it at the transformed position.
            final baseImg = layerImage(l);
            if (baseImg != null) {
              canvas.drawImage(
                baseImg,
                Offset.zero,
                Paint()..filterQuality = FilterQuality.low,
              );
              canvas.drawImage(
                simg,
                tfOffset,
                Paint()..blendMode = ui.BlendMode.dstOut,
              );
            }
            canvas.save();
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
            canvas.drawImage(
              simg,
              tfOffset,
              Paint()..filterQuality = filterQuality,
            );
            canvas.restore();
            if (clipBaseImg != null) {
              canvas.drawImage(
                clipBaseImg,
                Offset.zero,
                Paint()..blendMode = ui.BlendMode.dstIn,
              );
            }
            canvas.restore();
          }
        }
        continue;
      }

      final img = layerImage(l);
      var hasPending = false;
      var pendingErase = false;
      var pendingBlend = false;
      for (final e in pendingCommits) {
        if (e.layerId == l.id) {
          hasPending = true;
          if (e.brush.erase) {
            pendingErase = true;
          } else if (e.brush.blend != PixBlend.normal) {
            pendingBlend = true;
          }
        }
      }
      final hasLive =
          isActive && c.liveDabs.isNotEmpty && c.liveBrush != null;
      final liveErase = hasLive && c.liveBrush!.erase;
      final liveBlend =
          hasLive && !liveErase && c.liveBrush!.blend != PixBlend.normal;
      // Live preview honours the masks the commit path applies (selection and
      // alpha lock); without them strokes visibly snap back on release.
      final selImg = (hasLive || hasPending) ? selectionImage() : null;
      final liveMasked =
          hasLive && (selImg != null || (l.alphaLock && img != null));

      // ZERO-GPU-ALLOCATION FAST PATH: If not clipped, not erasing, and
      // (no active/pending dabs OR normal blend at full opacity), draw
      // directly to canvas without calling saveLayer.
      final needsSaveLayer = clipBaseImg != null ||
          pendingErase ||
          liveErase ||
          pendingBlend ||
          liveBlend ||
          liveMasked ||
          ((hasPending || hasLive) &&
              (l.opacity < 0.999 || l.blend != PixBlend.normal));

      if (needsSaveLayer) {
        canvas.saveLayer(bounds, layerPaint);
      }
      if (img != null) {
        canvas.drawImage(
          img,
          Offset.zero,
          needsSaveLayer
              ? (Paint()..filterQuality = FilterQuality.low)
              : layerPaint,
        );
      }
      if (hasPending) {
        for (final e in pendingCommits) {
          if (e.layerId == l.id) {
            _drawDabsBatch(canvas, e.dabs, e.brush, spriteImage);
          }
        }
      }
      if (hasLive) {
        if (liveMasked) {
          canvas.saveLayer(
            bounds,
            Paint()
              ..blendMode = liveErase
                  ? ui.BlendMode.dstOut
                  : ui.BlendMode.srcOver,
          );
          _drawDabsBatch(canvas, c.liveDabs, c.liveBrush!, spriteImage,
              blendOverride: ui.BlendMode.srcOver);
          if (l.alphaLock && img != null) {
            canvas.drawImage(
              img,
              Offset.zero,
              Paint()..blendMode = ui.BlendMode.dstIn,
            );
          }
          if (selImg != null) {
            canvas.drawImage(
              selImg,
              Offset.zero,
              Paint()..blendMode = ui.BlendMode.dstIn,
            );
          }
          canvas.restore();
        } else {
          _drawDabsBatch(canvas, c.liveDabs, c.liveBrush!, spriteImage);
        }
      }
      if (clipBaseImg != null) {
        canvas.drawImage(
          clipBaseImg,
          Offset.zero,
          Paint()..blendMode = ui.BlendMode.dstIn,
        );
      }
      if (needsSaveLayer) {
        canvas.restore();
      }
    }

    if (c.grid) _drawGrid(canvas, bounds);
    _drawRulerGuides(canvas, bounds);
    _drawLiveShape(canvas);
    _drawTransform(canvas, bounds);
    canvas.restore();

    canvas.drawRect(
      bounds,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1 / c.zoom
        ..color = tokens.panelBorder,
    );
    _drawRopeTether(canvas);
    canvas.restore();

    // Procreate Brush Cursor Ring (matches Procreate iPad cursor ring)
    final cursorPos = cursorNotifier.value;
    if (c.showBrushCursor &&
        cursorPos != null &&
        (c.tool == ToolType.brush ||
            c.tool == ToolType.smudge ||
            c.tool == ToolType.eraser)) {
      final r = (c.brushSize * c.zoom) / 2;
      if (r >= 2.0) {
        canvas.drawCircle(
          cursorPos,
          r + 0.5,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.0
            ..color = const Color(0x66000000),
        );
        canvas.drawCircle(
          cursorPos,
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
    ui.Image? Function(DabSprite) spriteImage, {
    ui.BlendMode? blendOverride,
  }) {
    if (dabs.isEmpty) return;
    final isErase = brush.erase;
    final isSmudge = brush.smudge > 0 || brush.blurAmount > 0;
    final blend = blendOverride ??
        (isErase
            ? ui.BlendMode.dstOut
            : (isSmudge
                ? ui.BlendMode.srcOver
                : (pixBlendToUi[brush.blend] ?? ui.BlendMode.srcOver)));
    final paint = Paint()
      ..filterQuality = FilterQuality.low
      ..blendMode = blend;

    var start = 0;
    final total = dabs.length;
    while (start < total) {
      final sprite = dabs[start].sprite;
      var end = start + 1;
      while (end < total && dabs[end].sprite == sprite) {
        end++;
      }
      final img = sprite.syncImage ?? spriteImage(sprite);
      if (img != null) {
        _drawDabRun(
            canvas, dabs, start, end, img, blend, isErase, isSmudge, paint);
      }
      start = end;
    }
  }

  void _drawDabRun(
    Canvas canvas,
    List<Dab> dabs,
    int start,
    int end,
    ui.Image img,
    ui.BlendMode blend,
    bool isErase,
    bool isSmudge,
    Paint paint,
  ) {
    final count = end - start;
    if (count <= 0) return;
    final imgW = img.width.toDouble();
    final imgH = img.height.toDouble();
    final anchorX = imgW * 0.5;
    final anchorY = imgH * 0.5;
    const degToRad = math.pi / 180.0;

    try {
      atlasScratch.ensureCapacity(count);
      final rst = atlasScratch._rst;
      final rects = atlasScratch._rects;
      final colors = atlasScratch._colors;

      for (var i = 0; i < count; i++) {
        final d = dabs[start + i];
        final angleRad = d.angle * degToRad;
        final scale = d.size / imgW;
        final scos = math.cos(angleRad) * scale;
        final ssin = math.sin(angleRad) * scale;
        final j = i * 4;
        rst[j] = scos;
        rst[j + 1] = ssin;
        rst[j + 2] = d.x - scos * anchorX + ssin * anchorY;
        rst[j + 3] = d.y - ssin * anchorX - scos * anchorY;

        rects[j] = 0.0;
        rects[j + 1] = 0.0;
        rects[j + 2] = imgW;
        rects[j + 3] = imgH;

        if (isErase) {
          final a = (d.opacity * 255).round().clamp(0, 255);
          colors[i] = (a << 24) | 0x00FFFFFF;
        } else if (isSmudge) {
          final a = (d.opacity * 60).round().clamp(0, 255);
          colors[i] = (a << 24) |
              ((d.r & 0xFF) << 16) |
              ((d.g & 0xFF) << 8) |
              (d.b & 0xFF);
        } else {
          final a = (d.opacity * 255).round().clamp(0, 255);
          colors[i] = (a << 24) |
              ((d.r & 0xFF) << 16) |
              ((d.g & 0xFF) << 8) |
              (d.b & 0xFF);
        }
      }

      canvas.drawRawAtlas(
        img,
        Float32List.sublistView(rst, 0, count * 4),
        Float32List.sublistView(rects, 0, count * 4),
        Int32List.sublistView(colors, 0, count),
        ui.BlendMode.modulate,
        null,
        paint,
      );
    } catch (_) {
      final srcRect = Rect.fromLTWH(0, 0, imgW, imgH);
      for (var i = start; i < end; i++) {
        final d = dabs[i];
        canvas.save();
        canvas.translate(d.x, d.y);
        canvas.rotate(d.angle * degToRad);
        final half = d.size / 2;
        final dstRect = Rect.fromLTWH(-half, -half, d.size, d.size);
        final fallbackPaint = Paint()..filterQuality = FilterQuality.medium;
        if (isErase) {
          fallbackPaint
            ..blendMode = blend
            ..color = Colors.white.withValues(alpha: d.opacity);
        } else {
          final col = isSmudge
              ? Color.fromARGB((d.opacity * 60).round().clamp(0, 255), d.r, d.g, d.b)
              : Color.fromARGB((d.opacity * 255).round().clamp(0, 255), d.r, d.g, d.b);
          fallbackPaint
            ..blendMode = blend
            ..colorFilter = ColorFilter.mode(col, ui.BlendMode.srcIn);
        }
        canvas.drawImageRect(img, srcRect, dstRect, fallbackPaint);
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

  void _drawRopeTether(Canvas canvas) {
    final cursor = c.ropeCursor;
    final anchor = c.ropeAnchor;
    if (cursor == null || anchor == null) return;
    final delta = cursor - anchor;
    final dist = delta.distance;
    final z = c.zoom;
    final strokeW = 1.2 / z;

    if (dist > 0.5 / z) {
      final dir = delta / dist;
      final dash = 4.0 / z;
      final gap = 3.0 / z;
      final bgPaint = Paint()
        ..color = const Color(0x55000000)
        ..strokeWidth = strokeW + 0.8 / z
        ..strokeCap = StrokeCap.round;
      final fgPaint = Paint()
        ..color = const Color(0xBBFFFFFF)
        ..strokeWidth = strokeW
        ..strokeCap = StrokeCap.round;
      var d = 0.0;
      while (d < dist) {
        final end = math.min(d + dash, dist);
        final p0 = anchor + dir * d;
        final p1 = anchor + dir * end;
        canvas.drawLine(p0, p1, bgPaint);
        canvas.drawLine(p0, p1, fgPaint);
        d += dash + gap;
      }
    }

    canvas.drawCircle(
      anchor,
      3.0 / z,
      Paint()..color = const Color(0x88000000),
    );
    canvas.drawCircle(
      anchor,
      2.1 / z,
      Paint()..color = tokens.accent,
    );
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
      ..style = (c.shapeFill && c.shapeKind != ShapeKind.line)
          ? PaintingStyle.fill
          : PaintingStyle.stroke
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
      case ShapeKind.polygon:
      case ShapeKind.roundedRect:
      case ShapeKind.arrow:
      case ShapeKind.speechBubble:
        canvas.drawPath(
            shapePathFor(c.shapeKind, r,
                sides: c.polygonSides, corner: c.shapeCorner),
            paint);
    }
  }

  @override
  bool shouldRepaint(_CanvasPainter old) =>
      old.tick != tick ||
      old.strokeTick != strokeTick ||
      old.checker != checker ||
      old.tokens != tokens ||
      old.cursorNotifier != cursorNotifier ||
      old.imageDecodeTick != imageDecodeTick ||
      old.c != c;
}

/// Marching-ants selection overlay. Lives in its own RepaintBoundary with the
/// ant ticker as its repaint source, so the phase animation no longer repaints
/// every canvas layer each frame.
class _SelectionAntsPainter extends CustomPainter {
  _SelectionAntsPainter({required this.c, required this.repaint})
      : super(repaint: repaint);

  final EditorController c;
  final ValueListenable<int> repaint;

  @override
  void paint(Canvas canvas, Size size) {
    final hasSelect =
        c.selection != null || c.liveSelect != null || c.liveLasso.isNotEmpty;
    if (!hasSelect) return;
    canvas.save();
    canvas.translate(c.pan.dx, c.pan.dy);
    canvas.rotate(c.rotation * math.pi / 180);
    canvas.scale(c.zoom);
    if (c.mirror) canvas.scale(-1, 1);
    canvas.translate(-c.doc.width / 2, -c.doc.height / 2);
    canvas.clipRect(Rect.fromLTWH(
        0, 0, c.doc.width.toDouble(), c.doc.height.toDouble()));
    _drawSelection(canvas);
    canvas.restore();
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
      final phase = (repaint.value ~/ 2) % 8;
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
  bool shouldRepaint(_SelectionAntsPainter old) => true;
}

/// Off-thread onion-skin composite for one frame.
Raster _onionJob(
  (
    List<({Raster raster, double opacity, PixBlend mode, bool visible, bool clipped})>,
    int,
    int,
  ) job,
) =>
    compositeLayers(job.$1, width: job.$2, height: job.$3);
