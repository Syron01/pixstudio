import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/blend.dart';
import '../../core/raster.dart';
import '../../core/stroke.dart';
import '../../engine/brush.dart';
import '../../engine/dabs.dart';
import '../../state/editor_controller.dart';
import '../glass.dart';
import '../l10n.dart';
import '../theme.dart';
import 'ibis_window.dart';

const String _favKey = 'brush_favorites';
const String _recentKey = 'brush_recent';
const int _maxRecentBrushes = 5;

/// Per-brush settings and sizes the user tuned, so switching back restores
/// them (ibis remembers thickness per brush).
final Map<String, BrushDef> _tuned = {};
final Map<String, double> _sizes = {};
final Map<String, double> _opacities = {};
Set<String> _favorites = <String>{};
bool _favLoaded = false;
List<String> _recentBrushIds = <String>[];
bool _recentLoaded = false;

double defaultSizeFor(BrushCategory c) => switch (c) {
  BrushCategory.pen => 7.5,
  BrushCategory.pencil => 4,
  BrushCategory.airbrush => 60,
  BrushCategory.marker => 20,
  BrushCategory.watercolor => 40,
  BrushCategory.oil => 30,
  BrushCategory.calligraphy => 12,
  BrushCategory.sketch => 6,
  BrushCategory.effect => 30,
  BrushCategory.smudge => 30,
  BrushCategory.blur => 40,
  BrushCategory.eraser => 30,
};

String fmtSize(double v) =>
    v < 100 ? v.toStringAsFixed(1) : v.round().toString();

void _recordRecentBrush(String id) {
  _recentBrushIds.remove(id);
  _recentBrushIds.insert(0, id);
  if (_recentBrushIds.length > _maxRecentBrushes) {
    _recentBrushIds.removeRange(_maxRecentBrushes, _recentBrushIds.length);
  }
}

/// Switches to [preset], saving the outgoing brush's size and opacity and
/// restoring the incoming one's (ibis-style per-brush memory).
void selectBrushPreset(EditorController c, BrushDef preset) {
  if (_recentBrushIds.isEmpty) {
    _recordRecentBrush(c.brush.id);
  }
  _sizes[c.brush.id] = c.brushSize;
  _opacities[c.brush.id] = c.brushOpacity;
  c.brushSize = _sizes[preset.id] ?? defaultSizeFor(preset.category);
  c.brushOpacity = _opacities[preset.id] ?? c.brushOpacity;
  c.setBrush(_tuned[preset.id] ?? preset);
  _recordRecentBrush(preset.id);
  _saveRecentBrushes();
}

Future<void> _loadFavorites() async {
  if (_favLoaded) return;
  _favLoaded = true;
  try {
    final p = await SharedPreferences.getInstance();
    _favorites = {...?p.getStringList(_favKey)};
  } catch (_) {}
}

Future<void> _saveFavorites() async {
  try {
    final p = await SharedPreferences.getInstance();
    await p.setStringList(_favKey, _favorites.toList());
  } catch (_) {}
}

Future<void> _loadRecentBrushes() async {
  if (_recentLoaded) return;
  _recentLoaded = true;
  try {
    final p = await SharedPreferences.getInstance();
    final saved = p.getStringList(_recentKey);
    if (saved != null && saved.isNotEmpty) {
      final known = {for (final b in kBrushCatalog) b.id};
      _recentBrushIds = [
        for (final id in saved)
          if (known.contains(id)) id,
      ].take(_maxRecentBrushes).toList();
    }
  } catch (_) {}
}

Future<void> _saveRecentBrushes() async {
  try {
    final p = await SharedPreferences.getInstance();
    await p.setStringList(_recentKey, _recentBrushIds);
  } catch (_) {}
}

class _BrushPreviewJob {
  const _BrushPreviewJob(
      this.brush, this.argb, this.size, this.opacity, this.w, this.h);

  final BrushDef brush;
  final int argb;
  final double size;
  final double opacity;
  final int w;
  final int h;
}

Uint8List _renderBrushPreviewBytes(_BrushPreviewJob job) {
  final w = job.w, h = job.h;
  final raster = Raster(w, h);
  final pts = <StrokePoint>[
    for (var i = 0; i <= 48; i++)
      StrokePoint(
        w * (0.06 + 0.86 * i / 48),
        h / 2 - math.sin(i / 48 * math.pi * 2) * h * 0.22,
        0.35 + 0.65 * math.sin(i / 48 * math.pi),
      ),
  ];
  final b = job.brush;
  if (b.erase || b.smudge > 0 || b.blurAmount > 0) {
    const check = 6;
    for (var y = 0; y < h; y++) {
      final cy = y ~/ check;
      for (var x = 0; x < w; x++) {
        final dark = (cy + (x ~/ check)).isEven;
        final i = (y * w + x) * 4;
        final v = dark ? 0x90 : 0xC8;
        raster.bytes[i] = v;
        raster.bytes[i + 1] = v;
        raster.bytes[i + 2] = v;
        raster.bytes[i + 3] = 255;
      }
    }
  }
  if (b.smudge > 0 || b.blurAmount > 0) {
    final base = brushById('dip_hard');
    stampDabs(
      raster,
      generateDabs(pts, base, job.size, 1, job.argb, seed: 3),
      base,
    );
  }
  stampDabs(
    raster,
    generateDabs(pts, b, job.size, job.opacity, job.argb, seed: 7),
    b,
  );
  return raster.bytes;
}

IconData categoryIcon(BrushCategory c) => switch (c) {
  BrushCategory.pen => Icons.edit_rounded,
  BrushCategory.pencil => Icons.create_outlined,
  BrushCategory.airbrush => Icons.blur_on_rounded,
  BrushCategory.marker => Icons.border_color_rounded,
  BrushCategory.watercolor => Icons.water_drop_outlined,
  BrushCategory.oil => Icons.format_paint_rounded,
  BrushCategory.calligraphy => Icons.draw_rounded,
  BrushCategory.sketch => Icons.gesture_rounded,
  BrushCategory.effect => Icons.auto_awesome_rounded,
  BrushCategory.smudge => Icons.back_hand_outlined,
  BrushCategory.blur => Icons.lens_blur_rounded,
  BrushCategory.eraser => Icons.auto_fix_normal_rounded,
};

String categoryName(BrushCategory c) => switch (c) {
  BrushCategory.pen => 'Pen',
  BrushCategory.pencil => 'Pencil',
  BrushCategory.airbrush => 'Airbrush',
  BrushCategory.marker => 'Marker',
  BrushCategory.watercolor => 'Watercolor',
  BrushCategory.oil => 'Oil',
  BrushCategory.calligraphy => 'Calligraphy',
  BrushCategory.sketch => 'Sketch',
  BrushCategory.effect => 'Effects',
  BrushCategory.smudge => 'Smudge',
  BrushCategory.blur => 'Blur',
  BrushCategory.eraser => 'Erasers',
};

/// ibis Paint "Brush (N)" window: preview strip, Basic/Favorites tabs with a
/// search button, black category column, white brush list with stroke
/// previews, and Thickness / Opacity sliders at the bottom.
class IbisBrushPanel extends StatefulWidget {
  const IbisBrushPanel({
    super.key,
    required this.c,
    this.onClose,
    this.onDrag,
  });
  final EditorController c;
  final VoidCallback? onClose;
  final ValueChanged<Offset>? onDrag;

  @override
  State<IbisBrushPanel> createState() => _IbisBrushPanelState();
}

class _IbisBrushPanelState extends State<IbisBrushPanel> {
  final Map<String, Future<ui.Image?>> _previews = {};
  final Map<String, ui.Image> _decoded = {};
  final List<Completer<void>> _waiters = [];
  int _activeJobs = 0;
  bool _disposed = false;
  final TextEditingController _search = TextEditingController();
  int _tab = 0; // 0 basic, 1 favorites
  BrushCategory? _cat; // null = All
  bool _searching = false;
  String _query = '';
  BrushDef? _details;

  EditorController get c => widget.c;

  @override
  void initState() {
    super.initState();
    _loadFavorites().then((_) {
      if (mounted) setState(() {});
    });
    _loadRecentBrushes().then((_) {
      if (_recentBrushIds.isEmpty) {
        _recordRecentBrush(c.brush.id);
      }
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _disposed = true;
    for (final w in _waiters) {
      if (!w.isCompleted) w.complete();
    }
    _waiters.clear();
    for (final img in _decoded.values) {
      img.dispose();
    }
    _decoded.clear();
    _previews.clear();
    _search.dispose();
    super.dispose();
  }

  List<BrushDef> _list() {
    final q = _query.trim().toLowerCase();
    return [
      for (final b in kBrushCatalog)
        if ((_tab == 0 || _favorites.contains(b.id)) &&
            (_cat == null || b.category == _cat) &&
            (q.isEmpty ||
                b.name.toLowerCase().contains(q) ||
                tr(context, b.name).toLowerCase().contains(q)))
          b,
    ];
  }

  String _previewKey(
      BrushDef b, double size, double opacity, int w, int h, Color color) {
    return '${b.id}:${color.toARGB32()}:${size.toStringAsFixed(1)}:${opacity.toStringAsFixed(2)}:$w:$h:${Object.hashAll([
      b.spacing,
      b.hardness,
      b.opacity,
      b.flow,
      b.sizeJitter,
      b.opacityJitter,
      b.angleJitter,
      b.scatter,
      b.aspect,
      b.angle,
      b.followDirection,
      b.pressureSize,
      b.pressureOpacity,
      b.minSizeRatio,
      b.smudge,
      b.blurAmount,
      b.texture,
      b.textureScale,
      b.edgeDarken,
      b.blend,
      b.erase,
      b.colorJitter,
      b.tip,
    ])}';
  }

  Future<void> _acquireSlot() async {
    if (_activeJobs < 3) {
      _activeJobs++;
      return;
    }
    final comp = Completer<void>();
    _waiters.add(comp);
    await comp.future;
    _activeJobs++;
  }

  void _releaseSlot() {
    _activeJobs = math.max(0, _activeJobs - 1);
    if (_waiters.isNotEmpty) {
      final next = _waiters.removeAt(0);
      if (!next.isCompleted) next.complete();
    }
  }

  void _evictCache() {
    while (_decoded.length > 160) {
      final oldestKey = _decoded.keys.first;
      final oldestImg = _decoded.remove(oldestKey);
      _previews.remove(oldestKey);
      if (oldestImg != null) {
        WidgetsBinding.instance
            .addPostFrameCallback((_) => oldestImg.dispose());
      }
    }
    while (_previews.length > 160) {
      final oldestKey = _previews.keys.first;
      _previews.remove(oldestKey);
      final img = _decoded.remove(oldestKey);
      if (img != null) {
        WidgetsBinding.instance
            .addPostFrameCallback((_) => img.dispose());
      }
    }
  }

  Future<ui.Image?> _preview(String key, BrushDef b, double size, double opacity,
      int w, int h, Color color) {
    final hit = _previews[key];
    if (hit != null) return hit;
    final f = _render(key, b, color, size, opacity, w, h);
    _previews[key] = f;
    _evictCache();
    return f;
  }

  Future<ui.Image?> _render(String key, BrushDef b, Color color, double size,
      double opacity, int w, int h) async {
    await _acquireSlot();
    try {
      final job = _BrushPreviewJob(b, color.toARGB32(), size, opacity, w, h);
      Uint8List bytes;
      if (_disposed) {
        _previews.remove(key);
        return null;
      }
      try {
        bytes = await compute(_renderBrushPreviewBytes, job);
      } catch (_) {
        bytes = _renderBrushPreviewBytes(job);
      }
      if (_disposed) {
        _previews.remove(key);
        return null;
      }
      final img = await Raster.fromBytes(w, h, bytes).toUiImage();
      if (_disposed || !_previews.containsKey(key)) {
        _previews.remove(key);
        img.dispose();
        return null;
      }
      _decoded[key] = img;
      _evictCache();
      return img;
    } finally {
      _releaseSlot();
    }
  }

  Widget _img(
      BrushDef b, double size, double opacity, int w, int h, Color color) {
    final key = _previewKey(b, size, opacity, w, h, color);
    final ready = _decoded[key];
    if (ready != null) {
      return RawImage(image: ready, fit: BoxFit.fill);
    }
    return FutureBuilder<ui.Image?>(
      future: _preview(key, b, size, opacity, w, h, color),
      builder: (_, s) => s.data == null
          ? const SizedBox.expand()
          : RawImage(image: s.data, fit: BoxFit.fill),
    );
  }

  void _toggleFav(String id) {
    setState(() {
      if (!_favorites.remove(id)) _favorites.add(id);
    });
    _saveFavorites();
  }

  // ---------------------------------------------------------------- parts

  Widget _hero(PxTokens t) {
    final b = c.brush;
    final compact = MediaQuery.sizeOf(context).height < 650;
    return Container(
      height: compact ? 50 : 92,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        color: t.well,
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: Padding(
              padding: EdgeInsets.fromLTRB(8, 4, 8, compact ? 18 : 26),
              child: _img(b, math.min(c.brushSize, 34).toDouble(),
                  c.brushOpacity, 360, 70, t.text),
            ),
          ),
          Positioned(
            left: 12,
            right: 12,
            bottom: compact ? 4 : 6,
            child: Text(
              tr(context, b.name),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Px.body(context, compact ? 14 : 17, color: t.text),
            ),
          ),
        ],
      ),
    );
  }

  Widget _tabs(PxTokens t) {
    return Row(
      children: [
        Expanded(
          child: PxSegmented(
            expand: true,
            labels: [tr(context, 'Basic'), tr(context, 'Favorites')],
            index: _tab,
            onChanged: (i) => setState(() => _tab = i),
          ),
        ),
        const SizedBox(width: 10),
        Tooltip(
          message: tr(context, 'Search brushes'),
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => setState(() {
                _searching = !_searching;
                if (!_searching) {
                  _query = '';
                  _search.clear();
                }
              }),
              child: Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                    shape: BoxShape.circle, color: t.pill),
                child: Icon(_searching ? Icons.close : Icons.search,
                    color: t.pillText, size: 22),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _recentStrip(PxTokens t) {
    final recent = [
      for (final id in _recentBrushIds) brushById(id),
    ];
    if (recent.isEmpty) return const SizedBox.shrink();
    final compact = MediaQuery.sizeOf(context).height < 650;
    return Padding(
      padding: EdgeInsets.only(top: compact ? 4 : 8),
      child: SizedBox(
        height: compact ? 38 : 44,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          physics: const BouncingScrollPhysics(),
          itemCount: recent.length + 1,
          separatorBuilder: (_, _) => const SizedBox(width: 6),
          itemBuilder: (_, i) {
            if (i == 0) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.only(right: 2),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.history_rounded, size: 15, color: t.muted),
                      const SizedBox(width: 4),
                      Text(
                        tr(context, 'Recent'),
                        style: Px.body(context, 11,
                            weight: FontWeight.w600, color: t.muted),
                      ),
                    ],
                  ),
                ),
              );
            }
            final b = recent[i - 1];
            final sel = c.brush.id == b.id;
            return MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => setState(() => selectBrushPreset(c, b)),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 44),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: sel ? t.accent : t.well,
                    borderRadius: BorderRadius.circular(999),
                    border: sel ? null : Border.all(color: t.panelBorder),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(categoryIcon(b.category),
                          size: 15, color: sel ? t.onAccent : t.muted),
                      const SizedBox(width: 6),
                      Text(
                        tr(context, b.name),
                        style: Px.body(
                          context,
                          12,
                          weight: sel ? FontWeight.w700 : FontWeight.w500,
                          color: sel ? t.onAccent : t.text,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _searchField() {
    final t = Px.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: TextField(
        controller: _search,
        autofocus: true,
        onChanged: (v) => setState(() => _query = v),
        style: Px.body(context, 15, color: t.text),
        cursorColor: t.accent,
        decoration: InputDecoration(
          isDense: true,
          filled: true,
          fillColor: t.well,
          hintText: tr(context, 'Search brushes'),
          hintStyle: Px.body(context, 15, color: t.muted),
          suffixIcon: _query.isEmpty
              ? null
              : SizedBox(
                  width: 44,
                  height: 44,
                  child: IconButton(
                    padding: EdgeInsets.zero,
                    tooltip: tr(context, 'Clear'),
                    icon: Icon(Icons.close, size: 18, color: t.muted),
                    onPressed: () => setState(() {
                      _search.clear();
                      _query = '';
                    }),
                  ),
                ),
          suffixIconConstraints:
              const BoxConstraints(minWidth: 44, minHeight: 44),
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: BorderSide.none,
          ),
        ),
      ),
    );
  }

  Widget _catItem(BrushCategory? cat, {required bool compact}) {
    final t = Px.of(context);
    final sel = _cat == cat;
    final color = sel ? t.text : t.muted;
    final label = Text(
      tr(context, cat == null ? 'All' : categoryName(cat)),
      textAlign: TextAlign.center,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: Px.body(context, 12,
          color: color, weight: sel ? FontWeight.w700 : FontWeight.w500),
    );
    final icon = Icon(cat == null ? Icons.bar_chart_rounded : categoryIcon(cat),
        color: color, size: compact ? 20 : 28);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => setState(() => _cat = cat),
        child: compact
            ? Container(
                constraints: const BoxConstraints(minHeight: 44, minWidth: 44),
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: sel ? t.panel : Colors.transparent,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [icon, const SizedBox(width: 6), label],
                ),
              )
            : ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 44),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Column(
                    children: [icon, const SizedBox(height: 4), label],
                  ),
                ),
              ),
      ),
    );
  }

  Widget _categories(PxTokens t) {
    return Container(
      width: 78,
      color: t.well,
      child: ListView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.symmetric(vertical: 4),
        children: [
          _catItem(null, compact: false),
          for (final cat in BrushCategory.values) _catItem(cat, compact: false),
        ],
      ),
    );
  }

  /// Narrow windows (small phones) swap the tall category rail for a
  /// horizontal chip strip so the brush list keeps its full width.
  Widget _categoriesStrip(PxTokens t) {
    return Container(
      color: t.well,
      height: 48,
      child: ListView(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        children: [
          _catItem(null, compact: true),
          for (final cat in BrushCategory.values) _catItem(cat, compact: true),
        ],
      ),
    );
  }

  Widget _row(PxTokens t, BrushDef preset) {
    final b = _tuned[preset.id] ?? preset;
    final sel = c.brush.id == preset.id;
    final fav = _favorites.contains(preset.id);
    final size = sel
        ? c.brushSize
        : (_sizes[preset.id] ?? defaultSizeFor(preset.category));
    Widget circle(IconData icon, String tip, VoidCallback onTap,
        {bool on = false}) {
      return Tooltip(
        message: tip,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            child: Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: on ? t.pill : t.well,
                boxShadow: const [
                  BoxShadow(
                      color: Color(0x22000000),
                      blurRadius: 3,
                      offset: Offset(0, 1)),
                ],
              ),
              child: Icon(icon, size: 22, color: on ? t.pillText : t.text),
            ),
          ),
        ),
      );
    }

    return RepaintBoundary(
      child: Material(
        color: sel ? t.well : t.panel,
        child: InkWell(
          onTap: () => setState(() => selectBrushPreset(c, preset)),
          child: Container(
            height: 68,
            padding: const EdgeInsets.only(left: 8, right: 6),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: SizedBox(
                              height: 34,
                              child: _img(b, math.min(size, 16).toDouble(), 1,
                                  220, 34, t.text),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            fmtSize(size),
                            style: Px.body(context, 14, color: t.muted),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Padding(
                        padding: const EdgeInsets.only(left: 2),
                        child: Text(
                          tr(context, preset.name),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Px.body(context, 14,
                              color: t.text,
                              weight: sel ? FontWeight.w700 : FontWeight.w500),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                circle(fav ? Icons.star_rounded : Icons.add,
                    tr(context, fav ? 'Remove from favorites' : 'Add to favorites'),
                    () => _toggleFav(preset.id),
                    on: fav),
                const SizedBox(width: 6),
                circle(Icons.chevron_right, tr(context, 'Brush settings'), () {
                  setState(() {
                    selectBrushPreset(c, preset);
                    _details = preset;
                  });
                }),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _list_(PxTokens t) {
    final list = _list();
    final empty = list.isEmpty
        ? Center(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                tr(
                    context,
                    _tab == 1
                        ? 'No favorites yet. Tap + on a brush.'
                        : 'No brushes match your search.'),
                textAlign: TextAlign.center,
                style: Px.body(context, 13, color: t.muted),
              ),
            ),
          )
        : ListView.builder(
            padding: EdgeInsets.zero,
            physics: const BouncingScrollPhysics(),
            itemExtent: 68,
            itemCount: list.length,
            itemBuilder: (_, i) => _row(t, list[i]),
          );
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Container(
        color: t.panel,
        child: LayoutBuilder(builder: (context, box) {
          if (box.maxWidth < 360) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _categoriesStrip(t),
                Expanded(child: empty),
              ],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _categories(t),
              Expanded(child: empty),
            ],
          );
        }),
      ),
    );
  }

  Widget _sliders(PxTokens t) {
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 6, 6),
      decoration: BoxDecoration(
        color: t.well,
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(8)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: PxSlider(
              label: tr(context, 'Thickness'),
              value: c.brushSize.clamp(0.5, 400).toDouble(),
              min: 0.5,
              max: 400,
              step: c.brushSize < 10 ? 0.5 : 1,
              format: (v) => '${fmtSize(v)}px',
              onChanged: (v) {
                c.brushSize = v;
                c.notify();
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: PxSlider(
              label: tr(context, 'Opacity'),
              value: c.brushOpacity,
              min: 0,
              max: 1,
              step: 0.01,
              checker: true,
              format: (v) => '${(v * 100).round()}%',
              onChanged: (v) {
                c.brushOpacity = v;
                c.notify();
              },
            ),
          ),
        ],
      ),
    );
  }

  String _blendName(BuildContext context, PixBlend m) {
    final en = switch (m) {
      PixBlend.normal => 'Normal',
      PixBlend.multiply => 'Multiply',
      PixBlend.screen => 'Screen',
      PixBlend.overlay => 'Overlay',
      PixBlend.darken => 'Darken',
      PixBlend.lighten => 'Lighten',
      PixBlend.colorDodge => 'Color Dodge',
      PixBlend.colorBurn => 'Color Burn',
      PixBlend.hardLight => 'Hard Light',
      PixBlend.softLight => 'Soft Light',
      PixBlend.difference => 'Difference',
      PixBlend.exclusion => 'Exclusion',
      PixBlend.hue => 'Hue',
      PixBlend.saturation => 'Saturation',
      PixBlend.color => 'Color',
      PixBlend.luminosity => 'Luminosity',
      PixBlend.add => 'Add',
      PixBlend.linearBurn => 'Linear Burn',
      PixBlend.darkerColor => 'Darker Color',
      PixBlend.lighterColor => 'Lighter Color',
      PixBlend.vividLight => 'Vivid Light',
      PixBlend.linearLight => 'Linear Light',
      PixBlend.pinLight => 'Pin Light',
      PixBlend.hardMix => 'Hard Mix',
      PixBlend.subtract => 'Subtract',
      PixBlend.divide => 'Divide',
      PixBlend.dissolve => 'Dissolve',
      PixBlend.behind => 'Behind',
    };
    return tr(context, en);
  }

  Widget _detailsView(PxTokens t, BrushDef preset) {
    final b = c.brush;
    void tune(BrushDef n) {
      _tuned[n.id] = n;
      c.setBrush(n);
    }

    Widget slider(Widget child) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 54),
            child: child,
          ),
        );

    Widget toggle(Widget child) => ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: child,
        );

    Widget stabilizerModes() {
      const modes = [
        (StabilizerMode.realtime, 'Real-time'),
        (StabilizerMode.postCorrection, 'Post-correction'),
        (StabilizerMode.rope, 'Lazy Rope'),
      ];
      Widget modeBtn(StabilizerMode mode, String label) {
        final sel = c.stabilizerMode == mode;
        return Material(
          color: sel ? t.panel : Colors.transparent,
          borderRadius: BorderRadius.circular(9),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () {
              c.stabilizerMode = mode;
              c.notify();
            },
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Center(
                  child: Text(
                    tr(context, label),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Px.body(
                      context,
                      12,
                      weight: sel ? FontWeight.w600 : FontWeight.w400,
                      color: sel ? t.text : t.muted,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      }

      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Container(
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: t.well,
            borderRadius: BorderRadius.circular(12),
          ),
          child: LayoutBuilder(builder: (context, box) {
            if (box.maxWidth >= 260) {
              return Row(
                children: [
                  for (final (mode, label) in modes)
                    Expanded(child: modeBtn(mode, label)),
                ],
              );
            }
            return SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final (mode, label) in modes) modeBtn(mode, label),
                ],
              ),
            );
          }),
        ),
      );
    }

    String pct(double v) => '${(v * 100).round()}%';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => setState(() => _details = null),
                child: ConstrainedBox(
                  constraints:
                      const BoxConstraints(minHeight: 44, minWidth: 64),
                  child: Row(children: [
                    Icon(Icons.chevron_left, color: t.link, size: 28),
                    Text(tr(context, 'Back'),
                        style: Px.body(context, 16, color: t.link)),
                  ]),
                ),
              ),
            ),
            const Spacer(),
            if (_tuned.containsKey(b.id))
              Material(
                color: t.pill,
                borderRadius: BorderRadius.circular(999),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => setState(() {
                    _tuned.remove(b.id);
                    c.setBrush(brushById(b.id));
                  }),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 44),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      child: Center(
                        widthFactor: 1,
                        child: Text(
                          tr(context, 'Reset'),
                          style: Px.body(context, 14, color: t.pillText),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        Expanded(
          child: ListView(
            physics: const BouncingScrollPhysics(),
            padding: EdgeInsets.zero,
            children: [
              slider(PxSlider(
                label: tr(context, 'Stabilizer'),
                value: c.stabilizer.toDouble().clamp(0, 10),
                min: 0,
                max: 10,
                step: 1,
                format: (v) => v.round().toString(),
                onChanged: (v) {
                  c.stabilizer = v.round();
                  c.notify();
                },
              )),
              stabilizerModes(),
              slider(PxSlider(
                label: tr(context, 'Pressure sensitivity'),
                value: c.pressureGamma.clamp(0.3, 2.5).toDouble(),
                min: 0.3,
                max: 2.5,
                step: 0.05,
                format: (v) => v.toStringAsFixed(2),
                onChanged: (v) {
                  c.pressureGamma = v;
                  c.notify();
                },
              )),
              slider(PxSlider(
                label: tr(context, 'Flow'),
                value: b.flow.clamp(0, 1).toDouble(),
                min: 0,
                max: 1,
                step: 0.01,
                format: pct,
                onChanged: (v) =>
                    setState(() => tune(c.brush.copyWith(flow: v))),
              )),
              slider(PxSlider(
                label: tr(context, 'Spacing'),
                value: b.spacing.clamp(0.02, 1).toDouble(),
                min: 0.02,
                max: 1,
                step: 0.01,
                format: pct,
                onChanged: (v) => setState(() => tune(c.brush.copyWith(spacing: v))),
              )),
              slider(PxSlider(
                label: tr(context, 'Hardness'),
                value: b.hardness,
                min: 0,
                max: 1,
                step: 0.01,
                format: pct,
                onChanged: (v) => setState(() => tune(c.brush.copyWith(hardness: v))),
              )),
              slider(PxSlider(
                label: tr(context, 'Min size ratio'),
                value: b.minSizeRatio.clamp(0, 1).toDouble(),
                min: 0,
                max: 1,
                step: 0.01,
                format: pct,
                onChanged: (v) =>
                    setState(() => tune(c.brush.copyWith(minSizeRatio: v))),
              )),
              slider(PxSlider(
                label: tr(context, 'Aspect ratio'),
                value: b.aspect.clamp(0.2, 5).toDouble(),
                min: 0.2,
                max: 5,
                step: 0.05,
                format: (v) => v.toStringAsFixed(2),
                onChanged: (v) =>
                    setState(() => tune(c.brush.copyWith(aspect: v))),
              )),
              slider(PxSlider(
                label: tr(context, 'Angle'),
                value: b.angle.clamp(0, 180).toDouble(),
                min: 0,
                max: 180,
                step: 1,
                format: (v) => '${v.round()}°',
                onChanged: (v) =>
                    setState(() => tune(c.brush.copyWith(angle: v))),
              )),
              slider(PxSlider(
                label: tr(context, 'Scatter'),
                value: b.scatter,
                min: 0,
                max: 1,
                step: 0.01,
                format: pct,
                onChanged: (v) => setState(() => tune(c.brush.copyWith(scatter: v))),
              )),
              slider(PxSlider(
                label: tr(context, 'Size jitter'),
                value: b.sizeJitter,
                min: 0,
                max: 1,
                step: 0.01,
                format: pct,
                onChanged: (v) => setState(() => tune(c.brush.copyWith(sizeJitter: v))),
              )),
              slider(PxSlider(
                label: tr(context, 'Opacity jitter'),
                value: b.opacityJitter,
                min: 0,
                max: 1,
                step: 0.01,
                format: pct,
                onChanged: (v) =>
                    setState(() => tune(c.brush.copyWith(opacityJitter: v))),
              )),
              slider(PxSlider(
                label: tr(context, 'Angle jitter'),
                value: b.angleJitter.clamp(0, 180).toDouble(),
                min: 0,
                max: 180,
                step: 1,
                format: (v) => '${v.round()}°',
                onChanged: (v) =>
                    setState(() => tune(c.brush.copyWith(angleJitter: v))),
              )),
              slider(PxSlider(
                label: tr(context, 'Color jitter'),
                value: b.colorJitter.clamp(0, 1).toDouble(),
                min: 0,
                max: 1,
                step: 0.01,
                format: pct,
                onChanged: (v) =>
                    setState(() => tune(c.brush.copyWith(colorJitter: v))),
              )),
              slider(PxSlider(
                label: tr(context, 'Texture strength'),
                value: b.texture.clamp(0, 1).toDouble(),
                min: 0,
                max: 1,
                step: 0.01,
                format: pct,
                onChanged: (v) =>
                    setState(() => tune(c.brush.copyWith(texture: v))),
              )),
              slider(PxSlider(
                label: tr(context, 'Texture scale'),
                value: b.textureScale.clamp(1, 20).toDouble(),
                min: 1,
                max: 20,
                step: 0.5,
                format: (v) => v.toStringAsFixed(1),
                onChanged: (v) =>
                    setState(() => tune(c.brush.copyWith(textureScale: v))),
              )),
              slider(PxSlider(
                label: tr(context, 'Edge darken'),
                value: b.edgeDarken.clamp(0, 1).toDouble(),
                min: 0,
                max: 1,
                step: 0.01,
                format: pct,
                onChanged: (v) =>
                    setState(() => tune(c.brush.copyWith(edgeDarken: v))),
              )),
              slider(PxSlider(
                label: tr(context, 'Smudge'),
                value: b.smudge.clamp(0, 1).toDouble(),
                min: 0,
                max: 1,
                step: 0.01,
                format: pct,
                onChanged: (v) =>
                    setState(() => tune(c.brush.copyWith(smudge: v))),
              )),
              slider(PxSlider(
                label: tr(context, 'Blur amount'),
                value: b.blurAmount.clamp(0, 2).toDouble(),
                min: 0,
                max: 2,
                step: 0.05,
                format: (v) => v.toStringAsFixed(2),
                onChanged: (v) =>
                    setState(() => tune(c.brush.copyWith(blurAmount: v))),
              )),
              toggle(
                Material(
                  color: Colors.transparent,
                  borderRadius: BorderRadius.circular(12),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () async {
                      final picked = await showPxSheet<PixBlend>(
                        context,
                        Builder(builder: (ctx) {
                          final t = Px.of(ctx);
                          return Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(tr(ctx, 'Blend mode'),
                                  style: Px.display(ctx, 16,
                                      weight: FontWeight.w600)),
                              const SizedBox(height: 8),
                              ConstrainedBox(
                                constraints: BoxConstraints(
                                  maxHeight: math.min(
                                      440,
                                      MediaQuery.sizeOf(ctx).height * 0.6),
                                ),
                                child: ListView(
                                  shrinkWrap: true,
                                  padding: EdgeInsets.zero,
                                  children: [
                                    for (final m in PixBlend.values)
                                      Material(
                                        color: Colors.transparent,
                                        borderRadius:
                                            BorderRadius.circular(12),
                                        child: InkWell(
                                          borderRadius:
                                              BorderRadius.circular(12),
                                          onTap: () => Navigator.pop(ctx, m),
                                          child: Padding(
                                            padding:
                                                const EdgeInsets.symmetric(
                                                    horizontal: 12,
                                                    vertical: 10),
                                            child: Row(
                                              children: [
                                                Expanded(
                                                  child: Text(
                                                    _blendName(ctx, m),
                                                    style: Px.body(
                                                      ctx,
                                                      13,
                                                      weight: m == b.blend
                                                          ? FontWeight.w700
                                                          : FontWeight.w400,
                                                      color: m == b.blend
                                                          ? t.accent
                                                          : t.text,
                                                    ),
                                                  ),
                                                ),
                                                if (m == b.blend)
                                                  Icon(Icons.check,
                                                      size: 16,
                                                      color: t.accent),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ],
                          );
                        }),
                      );
                      if (picked != null) {
                        setState(() => tune(c.brush.copyWith(blend: picked)));
                      }
                    },
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 44),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                tr(context, 'Blend mode'),
                                style: Px.body(context, 14, color: t.text),
                              ),
                            ),
                            Text(
                              _blendName(context, b.blend),
                              style: Px.body(context, 14, color: t.muted),
                            ),
                            const SizedBox(width: 4),
                            Icon(Icons.chevron_right,
                                size: 18, color: t.muted),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              toggle(IbisToggleRow(
                label: tr(context, 'Pressure: thickness'),
                value: b.pressureSize,
                onChanged: (v) =>
                    setState(() => tune(c.brush.copyWith(pressureSize: v))),
              )),
              toggle(IbisToggleRow(
                label: tr(context, 'Pressure: opacity'),
                value: b.pressureOpacity,
                onChanged: (v) =>
                    setState(() => tune(c.brush.copyWith(pressureOpacity: v))),
              )),
              toggle(IbisToggleRow(
                label: tr(context, 'Follow stroke direction'),
                value: b.followDirection,
                onChanged: (v) =>
                    setState(() => tune(c.brush.copyWith(followDirection: v))),
              )),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final t = Px.of(context);
        final count = _list().length;
        return IbisWindow(
          title: '${tr(context, 'Brush')} ($count)',
          onClose: widget.onClose,
          onDrag: widget.onDrag,
          trailing: IconButton(
            tooltip: tr(context, 'Brush settings'),
            icon: Icon(Icons.more_vert, color: t.text),
            onPressed: () => setState(() => _details = _details == null ? c.brush : null),
          ),
          child: Builder(builder: (ctx) {
            final compact = MediaQuery.sizeOf(ctx).height < 650;
            final gap = compact ? 6.0 : 10.0;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _hero(t),
                SizedBox(height: gap),
                if (_details != null)
                  Expanded(child: _detailsView(t, _details!))
                else ...[
                  _tabs(t),
                  if (_searching)
                    _searchField()
                  else if (_tab == 0)
                    _recentStrip(t),
                  SizedBox(height: gap),
                  Expanded(child: _list_(t)),
                ],
                _sliders(t),
              ],
            );
          }),
        );
      },
    );
  }
}
