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
  });

  final String id;
  String name;
  Raster raster;
  double opacity;
  PixBlend blend;
  bool visible;
  bool locked;
  bool alphaLock;
  bool clipped;
  int version = 0;

  void bump() => version++;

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

  final int width;
  final int height;
  List<Frame> frames;
  int frameIndex;
  String name;
  DateTime created;
  DateTime modified = DateTime.now();

  Frame get frame => frames[frameIndex.clamp(0, frames.length - 1)];
  PaintLayer get activeLayer => frame.active;
  List<PaintLayer> get layers => frame.layers;

  void touch() => modified = DateTime.now();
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
  UndoEntry._(this._frames, this.frameIndex, this.pixels, this.byteSize);
  final List<_FrameState> _frames;
  final int frameIndex;
  final Map<String, Uint8List> pixels;
  final int byteSize;
}

/// Snapshot-based undo with a memory budget (all features free; budget is
/// device RAM protection, not a paywall).
class UndoStack {
  UndoStack({this.budgetBytes = 768 * 1024 * 1024});
  final int budgetBytes;
  final List<UndoEntry> _undo = [];
  final List<UndoEntry> _redo = [];
  int _used = 0;

  bool get canUndo => _undo.isNotEmpty;
  bool get canRedo => _redo.isNotEmpty;
  int get undoCount => _undo.length;

  static UndoEntry capture(PaintDocument doc, {Iterable<String>? changedLayers}) {
    final frames = doc.frames
        .map((f) => _FrameState(
            f.layers.map((l) => _LayerState(l.copyProps(), l.raster)).toList(),
            f.activeIndex))
        .toList();
    final pixels = <String, Uint8List>{};
    var size = 0;
    final ids = changedLayers?.toSet() ??
        doc.frames.expand((f) => f.layers).map((l) => l.id).toSet();
    for (final f in doc.frames) {
      for (final l in f.layers) {
        if (ids.contains(l.id)) {
          pixels[l.id] = Uint8List.fromList(l.raster.bytes);
          size += l.raster.byteLength;
        }
      }
    }
    return UndoEntry._(frames, doc.frameIndex, pixels, size);
  }

  void push(UndoEntry e) {
    _undo.add(e);
    _used += e.byteSize;
    _redo.clear();
    while (_used > budgetBytes && _undo.length > 1) {
      _used -= _undo.removeAt(0).byteSize;
    }
  }

  void restore(PaintDocument doc, UndoEntry e) {
    doc.frames = e._frames
        .map((f) => Frame(
            layers: f.layers
                .map((s) => s.props..raster = s.raster)
                .toList(),
            activeIndex: f.activeIndex))
        .toList();
    doc.frameIndex = e.frameIndex;
    for (final f in doc.frames) {
      for (final l in f.layers) {
        final saved = e.pixels[l.id];
        if (saved != null) {
          l.raster.bytes.setAll(0, saved);
          l.bump();
        }
      }
    }
  }

  UndoEntry? undo(PaintDocument doc) {
    if (_undo.isEmpty) return null;
    final current = capture(doc);
    final e = _undo.removeLast();
    _used -= e.byteSize;
    restore(doc, e);
    _redo.add(current);
    return e;
  }

  UndoEntry? redo(PaintDocument doc) {
    if (_redo.isEmpty) return null;
    final current = capture(doc);
    final e = _redo.removeLast();
    restore(doc, e);
    _undo.add(current);
    _used += current.byteSize;
    return e;
  }

  void clear() {
    _undo.clear();
    _redo.clear();
    _used = 0;
  }
}