import 'dart:math' as math;
import 'dart:typed_data';

import '../core/blend.dart';
import '../core/raster.dart';

class PaintLayer {
  PaintLayer({
    required this.id,
    required this.name,
    required this.raster,
    this.opacity = 1,
    this.blend = PixBlend.normal,
    this.visible = true,
    this.locked = false,
    this.alphaLock = false,
    this.clipped = false,
    this.version = 0,
  });

  static int _globalRev = 0;

  final String id;
  String name;
  Raster raster;
  double opacity;
  PixBlend blend;
  bool visible;
  bool locked;
  bool alphaLock;
  bool clipped;
  int version;

  /// Advances [version] using a process-wide monotonic revision so restored
  /// layers from [UndoStack] can never collide with cached GPU images.
  void bump() => version = ++_globalRev;

  PaintLayer copyProps() => PaintLayer(
        id: id,
        name: name,
        raster: raster,
        opacity: opacity,
        blend: blend,
        visible: visible,
        locked: locked,
        alphaLock: alphaLock,
        clipped: clipped,
        version: version,
      );
}

class Frame {
  Frame({required this.layers, this.activeIndex = 0});
  List<PaintLayer> layers;
  int activeIndex;

  PaintLayer get active => layers[activeIndex.clamp(0, layers.length - 1)];
}

class PaintDocument {
  PaintDocument({
    required this.width,
    required this.height,
    required this.frames,
    this.name = 'Untitled',
    this.frameIndex = 0,
    DateTime? created,
  }) : created = created ?? DateTime.now();

  int width;
  int height;
  List<Frame> frames;
  int frameIndex;
  String name;
  DateTime created;
  DateTime modified = DateTime.now();

  Frame get frame => frames[frameIndex.clamp(0, frames.length - 1)];
  PaintLayer get activeLayer => frame.active;
  List<PaintLayer> get layers => frame.layers;

  void touch() => modified = DateTime.now();

  /// Pre-edit state of an open layer-property or structure group, or null.
  UndoEntry? openPropertyGroup;

  /// Begins a property edit group if one is not already open.
  void beginPropertyGroup() {
    openPropertyGroup ??= UndoStack.capture(this, changedLayers: const []);
  }

  /// Ends and returns the open property group snapshot, or null if none was open.
  UndoEntry? endPropertyGroup() {
    final group = openPropertyGroup;
    openPropertyGroup = null;
    return group;
  }

  /// Discards any open property group without committing.
  void cancelPropertyGroup() {
    openPropertyGroup = null;
  }

  /// Updates properties of [layer] (defaults to [activeLayer]) with [fn],
  /// snapshotting for undo/redo if [undo] is supplied. If [openPropertyGroup]
  /// is active, the edit joins the open group without creating a separate step.
  void updateLayerProps(
    void Function(PaintLayer l) fn, {
    PaintLayer? layer,
    UndoStack? undo,
  }) {
    final target = layer ?? activeLayer;
    if (undo != null && openPropertyGroup == null) {
      undo.push(UndoStack.capture(this, changedLayers: const []));
    }
    fn(target);
    target.bump();
    touch();
  }

  /// Safely renames [layer] (or [activeLayer] if null), optionally snapshotting to [undo].
  void renameLayer(String newName, {PaintLayer? layer, UndoStack? undo}) {
    updateLayerProps((l) => l.name = newName, layer: layer, undo: undo);
  }

  /// Safely sets opacity on [layer] (or [activeLayer] if null), optionally snapshotting to [undo].
  void setLayerOpacity(double opacity, {PaintLayer? layer, UndoStack? undo}) {
    updateLayerProps((l) => l.opacity = opacity.clamp(0.0, 1.0),
        layer: layer, undo: undo);
  }
}

class RegionSnapshot {
  RegionSnapshot(this.x0, this.y0, this.w, this.h, this.bytes);

  final int x0;
  final int y0;
  final int w;
  final int h;
  final Uint8List bytes;
}

class _LayerState {
  _LayerState(this.props, this.raster);
  final PaintLayer props;
  final Raster raster;
}

class _FrameState {
  _FrameState(this.layers, this.activeIndex);
  final List<_LayerState> layers;
  final int activeIndex;
}

class UndoEntry {
  UndoEntry._(
    this._frames,
    this.width,
    this.height,
    this.frameIndex,
    this.pixels,
    this.regions,
    this.byteSize,
  );
  final List<_FrameState> _frames;
  final int width;
  final int height;
  final int frameIndex;
  final Map<String, Uint8List> pixels;
  final Map<String, RegionSnapshot> regions;
  final int byteSize;
}

/// Snapshot-based undo with a memory budget (all features free; budget is
/// device RAM protection, not a paywall).
class UndoStack {
  UndoStack({int? budgetBytes})
      : _budgetBytes = budgetBytes ?? defaultBudgetBytes;

  /// Default budget in bytes (768 MB), updated when user settings change.
  static int defaultBudgetBytes = 768 * 1024 * 1024;

  int _budgetBytes;
  int get budgetBytes => _budgetBytes;
  set budgetBytes(int bytes) {
    _budgetBytes = math.max(0, bytes);
    _enforceBudget();
  }

  /// RAM-aware ceiling: huge canvases and many layers must not let undo history
  /// grow into OOM territory, no matter what the user picked in settings.
  static int recommendedBudgetBytes(int width, int height, int layerCount) {
    final full = width * height * 4;
    final dynamicBudget =
        math.max(96 * 1024 * 1024, full * (layerCount < 1 ? 1 : layerCount) * 4);
    return dynamicBudget < defaultBudgetBytes
        ? dynamicBudget
        : defaultBudgetBytes;
  }

  final List<UndoEntry> _undo = [];
  final List<UndoEntry> _redo = [];
  int _used = 0;

  bool get canUndo => _undo.isNotEmpty;
  bool get canRedo => _redo.isNotEmpty;
  int get undoCount => _undo.length;
  int get redoCount => _redo.length;
  int get usedBytes => _used;

  static String _key(int fi, String id) => '$fi\u0000$id';

  static List<_FrameState> _snapshotFrames(PaintDocument doc) => doc.frames
      .map((f) => _FrameState(
          f.layers.map((l) => _LayerState(l.copyProps(), l.raster)).toList(),
          f.activeIndex))
      .toList();

  static UndoEntry capture(PaintDocument doc, {Iterable<String>? changedLayers}) {
    final frames = _snapshotFrames(doc);
    final pixels = <String, Uint8List>{};
    var size = 0;
    if (changedLayers == null) {
      for (var fi = 0; fi < doc.frames.length; fi++) {
        for (final l in doc.frames[fi].layers) {
          pixels[_key(fi, l.id)] = Uint8List.fromList(l.raster.bytes);
          size += l.raster.byteLength;
        }
      }
    } else {
      final ids = changedLayers.toSet();
      if (ids.isNotEmpty && doc.frames.isNotEmpty) {
        final activeFi = doc.frameIndex.clamp(0, doc.frames.length - 1);
        final matched = <String>{};
        for (final l in doc.frames[activeFi].layers) {
          if (ids.contains(l.id)) {
            pixels[_key(activeFi, l.id)] = Uint8List.fromList(l.raster.bytes);
            size += l.raster.byteLength;
            matched.add(l.id);
          }
        }
        if (matched.length < ids.length) {
          for (var fi = 0; fi < doc.frames.length; fi++) {
            if (fi == activeFi) continue;
            for (final l in doc.frames[fi].layers) {
              if (ids.contains(l.id) && !matched.contains(l.id)) {
                pixels[_key(fi, l.id)] = Uint8List.fromList(l.raster.bytes);
                size += l.raster.byteLength;
              }
            }
          }
        }
      }
    }
    return UndoEntry._(
        frames, doc.width, doc.height, doc.frameIndex, pixels, const {}, size);
  }

  /// Captures only the pixels inside `(x0, y0)..(x1, y1)` inclusive for [layerId],
  /// making brush strokes 10x–100x faster and smaller in RAM than full-layer copies.
  static UndoEntry captureRegion(
    PaintDocument doc,
    String layerId,
    int x0,
    int y0,
    int x1,
    int y1,
  ) {
    final cx0 = math.max(0, math.min(x0, doc.width - 1));
    final cy0 = math.max(0, math.min(y0, doc.height - 1));
    final cx1 = math.max(0, math.min(x1, doc.width - 1));
    final cy1 = math.max(0, math.min(y1, doc.height - 1));
    if (cx0 > cx1 || cy0 > cy1 || doc.frames.isEmpty) {
      return capture(doc, changedLayers: const []);
    }
    final rw = cx1 - cx0 + 1;
    final rh = cy1 - cy0 + 1;
    if (rw * rh * 2 >= doc.width * doc.height) {
      return capture(doc, changedLayers: [layerId]);
    }
    final activeFi = doc.frameIndex.clamp(0, doc.frames.length - 1);
    PaintLayer? target;
    var targetFi = activeFi;
    for (final l in doc.frames[activeFi].layers) {
      if (l.id == layerId) {
        target = l;
        break;
      }
    }
    if (target == null) {
      for (var fi = 0; fi < doc.frames.length; fi++) {
        if (fi == activeFi) continue;
        for (final l in doc.frames[fi].layers) {
          if (l.id == layerId) {
            target = l;
            targetFi = fi;
            break;
          }
        }
        if (target != null) break;
      }
    }
    if (target == null) {
      return capture(doc, changedLayers: const []);
    }
    final frames = _snapshotFrames(doc);
    final patch = _extractRegion(target.raster, cx0, cy0, rw, rh);
    return UndoEntry._(
      frames,
      doc.width,
      doc.height,
      doc.frameIndex,
      const {},
      {_key(targetFi, layerId): RegionSnapshot(cx0, cy0, rw, rh, patch)},
      patch.length,
    );
  }

  static Uint8List _extractRegion(Raster r, int x0, int y0, int rw, int rh) {
    final patch = Uint8List(rw * rh * 4);
    final rowBytes = rw * 4;
    final srcStride = r.width * 4;
    final src = r.bytes;
    final baseX = x0 * 4;
    for (var y = 0; y < rh; y++) {
      final srcOff = (y0 + y) * srcStride + baseX;
      final dstOff = y * rowBytes;
      patch.setRange(dstOff, dstOff + rowBytes, src, srcOff);
    }
    return patch;
  }

  static void _applyRegion(Raster r, RegionSnapshot reg) {
    final rw = math.min(reg.w, r.width - reg.x0);
    final rh = math.min(reg.h, r.height - reg.y0);
    if (rw <= 0 || rh <= 0) return;
    final copyBytes = rw * 4;
    final srcRowBytes = reg.w * 4;
    final dstStride = r.width * 4;
    final dst = r.bytes;
    final baseX = reg.x0 * 4;
    for (var y = 0; y < rh; y++) {
      final dstOff = (reg.y0 + y) * dstStride + baseX;
      final srcOff = y * srcRowBytes;
      dst.setRange(dstOff, dstOff + copyBytes, reg.bytes, srcOff);
    }
  }

  static UndoEntry _captureCounterpart(PaintDocument doc, UndoEntry target) {
    if (target.regions.isNotEmpty) {
      final frames = _snapshotFrames(doc);
      final regions = <String, RegionSnapshot>{};
      var size = 0;
      for (var fi = 0; fi < doc.frames.length; fi++) {
        for (final l in doc.frames[fi].layers) {
          final key = _key(fi, l.id);
          final reg = target.regions[key] ?? target.regions[l.id];
          if (reg != null) {
            final patch =
                _extractRegion(l.raster, reg.x0, reg.y0, reg.w, reg.h);
            regions[key] =
                RegionSnapshot(reg.x0, reg.y0, reg.w, reg.h, patch);
            size += patch.length;
          }
        }
      }
      return UndoEntry._(frames, doc.width, doc.height, doc.frameIndex,
          const {}, regions, size);
    }
    if (target.pixels.isNotEmpty) {
      final frames = _snapshotFrames(doc);
      final pixels = <String, Uint8List>{};
      var size = 0;
      for (var fi = 0; fi < doc.frames.length; fi++) {
        for (final l in doc.frames[fi].layers) {
          final key = _key(fi, l.id);
          if (target.pixels.containsKey(key) ||
              target.pixels.containsKey(l.id)) {
            pixels[key] = Uint8List.fromList(l.raster.bytes);
            size += l.raster.byteLength;
          }
        }
      }
      return UndoEntry._(frames, doc.width, doc.height, doc.frameIndex, pixels,
          const {}, size);
    }
    return capture(doc, changedLayers: const []);
  }

  void _enforceBudget() {
    while (_used > _budgetBytes && _undo.length > 1) {
      final removed = _undo.removeAt(0);
      _used -= removed.byteSize;
    }
    while (_used > _budgetBytes && _redo.isNotEmpty) {
      final removed = _redo.removeAt(0);
      _used -= removed.byteSize;
    }
    if (_used < 0) _used = 0;
  }

  void push(UndoEntry e) {
    for (final r in _redo) {
      _used -= r.byteSize;
    }
    _redo.clear();
    _undo.add(e);
    _used += e.byteSize;
    _enforceBudget();
  }

  /// Drops the most recent undo entry if nothing was actually committed yet.
  void discardLast() {
    if (_undo.isEmpty) return;
    _used -= _undo.removeLast().byteSize;
    if (_used < 0) _used = 0;
  }

  void restore(PaintDocument doc, UndoEntry e) {
    doc.cancelPropertyGroup();
    final oldLayers = <String, PaintLayer>{
      for (var fi = 0; fi < doc.frames.length; fi++)
        for (final l in doc.frames[fi].layers) _key(fi, l.id): l,
    };
    doc.width = e.width;
    doc.height = e.height;
    doc.frames = e._frames
        .map((f) => Frame(
            layers: f.layers
                .map((s) => s.props.copyProps()..raster = s.raster)
                .toList(),
            activeIndex: f.activeIndex))
        .toList();
    doc.frameIndex = e.frameIndex.clamp(0, doc.frames.length - 1);
    for (var fi = 0; fi < doc.frames.length; fi++) {
      for (final l in doc.frames[fi].layers) {
        final key = _key(fi, l.id);
        final old = oldLayers[key];
        var changed = old == null || !identical(old.raster, l.raster);
        final saved = e.pixels[key] ?? e.pixels[l.id];
        if (saved != null) {
          if (l.raster.bytes.length != saved.length ||
              l.raster.width != e.width ||
              l.raster.height != e.height) {
            l.raster =
                Raster.fromBytes(e.width, e.height, Uint8List.fromList(saved));
          } else {
            l.raster.bytes.setAll(0, saved);
          }
          changed = true;
        } else {
          final reg = e.regions[key] ?? e.regions[l.id];
          if (reg != null) {
            _applyRegion(l.raster, reg);
            changed = true;
          }
        }
        if (!changed && old != null) {
          changed = old.name != l.name ||
              old.opacity != l.opacity ||
              old.blend != l.blend ||
              old.visible != l.visible ||
              old.locked != l.locked ||
              old.alphaLock != l.alphaLock ||
              old.clipped != l.clipped;
        }
        if (changed) {
          l.bump();
        } else if (old != null) {
          // Keep the live version so cached GPU textures stay valid: re-decoding
          // every layer on undo is what made 4K documents freeze.
          l.version = old.version;
        }
      }
    }
    doc.touch();
  }

  UndoEntry? undo(PaintDocument doc) {
    if (_undo.isEmpty) return null;
    doc.cancelPropertyGroup();
    final e = _undo.removeLast();
    _used -= e.byteSize;
    final current = _captureCounterpart(doc, e);
    restore(doc, e);
    _redo.add(current);
    _used += current.byteSize;
    _enforceBudget();
    return e;
  }

  UndoEntry? redo(PaintDocument doc) {
    if (_redo.isEmpty) return null;
    doc.cancelPropertyGroup();
    final e = _redo.removeLast();
    _used -= e.byteSize;
    final current = _captureCounterpart(doc, e);
    restore(doc, e);
    _undo.add(current);
    _used += current.byteSize;
    _enforceBudget();
    return e;
  }

  void clear() {
    _undo.clear();
    _redo.clear();
    _used = 0;
  }
}