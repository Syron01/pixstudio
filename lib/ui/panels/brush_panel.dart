import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/raster.dart';
import '../../core/stroke.dart';
import '../../engine/brush.dart';
import '../../engine/dabs.dart';
import '../../state/editor_controller.dart';
import '../glass.dart';
import '../l10n.dart';
import '../theme.dart';

String _pct(double v) => '${(v * 100).round()}%';

const String _favKey = 'brush_favorites';

/// Brush settings the user tuned this session, keyed by brush id. Re-selecting
/// a tuned brush restores its settings.
final Map<String, BrushDef> _tuned = {};

/// Starred brush ids, persisted across launches.
Set<String> _favorites = <String>{};
bool _favLoaded = false;

Future<void> _loadFavorites() async {
  if (_favLoaded) return;
  _favLoaded = true;
  try {
    final prefs = await SharedPreferences.getInstance();
    _favorites = {...?prefs.getStringList(_favKey)};
  } catch (_) {
    // Storage unavailable: favorites stay session-only.
  }
}

Future<void> _saveFavorites() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_favKey, _favorites.toList());
  } catch (_) {
    // Storage unavailable: favorites stay session-only.
  }
}

enum _Scope { category, all, favorites }

class BrushPanel extends StatefulWidget {
  const BrushPanel({super.key, required this.c, this.onClose});

  final EditorController c;
  final VoidCallback? onClose;

  @override
  State<BrushPanel> createState() => _BrushPanelState();
}

class _BrushPanelState extends State<BrushPanel> {
  final Map<String, Future<ui.Image>> _previews = {};
  final TextEditingController _search = TextEditingController();
  _Scope _scope = _Scope.category;
  late BrushCategory _cat;
  String _query = '';
  bool _advancedOpen = false;

  @override
  void initState() {
    super.initState();
    _cat = widget.c.brush.category;
    _loadFavorites().then((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    for (final f in _previews.values) {
      f.then((img) => img.dispose());
    }
    _previews.clear();
    _search.dispose();
    super.dispose();
  }

  String _categoryLabel(BuildContext context, BrushCategory cat) {
    final en = switch (cat) {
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
    return tr(context, en);
  }

  BrushDef _effective(BrushDef preset) => _tuned[preset.id] ?? preset;

  void _select(EditorController c, BrushDef preset) {
    c.setBrush(_effective(preset));
  }

  void _tune(EditorController c, BrushDef next) {
    _tuned[next.id] = next;
    c.setBrush(next);
  }

  void _reset(EditorController c, BrushDef b) {
    _tuned.remove(b.id);
    c.setBrush(brushById(b.id));
  }

  void _toggleFavorite(String id) {
    setState(() {
      if (_favorites.contains(id)) {
        _favorites.remove(id);
      } else {
        _favorites.add(id);
      }
    });
    _saveFavorites();
  }

  void _setScope(_Scope scope, {BrushCategory? cat}) {
    setState(() {
      _scope = scope;
      if (cat != null) _cat = cat;
      _query = '';
      _search.clear();
    });
  }

  bool _matches(BuildContext context, BrushDef b, String q) {
    return b.name.toLowerCase().contains(q) ||
        tr(context, b.name).toLowerCase().contains(q) ||
        _categoryLabel(context, b.category).toLowerCase().contains(q);
  }

  List<BrushDef> _visibleBrushes(BuildContext context) {
    final q = _query.trim().toLowerCase();
    if (q.isNotEmpty) {
      return [
        for (final b in kBrushCatalog)
          if (_matches(context, b, q)) b,
      ];
    }
    switch (_scope) {
      case _Scope.all:
        return kBrushCatalog;
      case _Scope.favorites:
        return [
          for (final b in kBrushCatalog)
            if (_favorites.contains(b.id)) b,
        ];
      case _Scope.category:
        return [
          for (final b in kBrushCatalog)
            if (b.category == _cat) b,
        ];
    }
  }

  // ---------- live previews ----------

  Future<ui.Image> _preview(
    BrushDef b,
    EditorController c, {
    required double size,
    required double opacity,
    required int w,
    required int h,
  }) {
    final color = c.color;
    final key = '${b.id}:${color.toARGB32()}:$size:$opacity:$w:$h:${Object.hash(
      b.spacing,
      b.hardness,
      b.opacity,
      b.scatter,
      b.sizeJitter,
      b.opacityJitter,
      b.angleJitter,
      b.texture,
      b.textureScale,
      b.aspect,
      b.angle,
      b.minSizeRatio,
      b.edgeDarken,
      b.smudge,
      b.blurAmount,
    )}';
    final hit = _previews[key];
    if (hit != null) return hit;
    final f = _renderPreview(b, color, size, opacity, w, h);
    _previews[key] = f;
    // Evicted images are left to GC: a visible RawImage may still hold one.
    if (_previews.length > 160) _previews.remove(_previews.keys.first);
    return f;
  }

  Future<ui.Image> _renderPreview(
      BrushDef b, Color color, double size, double opacity, int w, int h) {
    final raster = Raster(w, h);
    final k = w / 120;
    final pts = <StrokePoint>[
      for (var i = 0; i <= 48; i++)
        StrokePoint(
          (12 + i / 48 * 96) * k,
          h / 2 + math.sin(i / 48 * math.pi * 2) * 8 * (h / 48),
          0.3 + 0.7 * math.sin(i / 48 * math.pi),
        ),
    ];
    // Erase/smudge/blur act on existing pixels; give them a substrate.
    if (b.erase || b.smudge > 0 || b.blurAmount > 0) {
      for (var i = 0; i < raster.bytes.length; i += 4) {
        raster.bytes[i] = 0x8A;
        raster.bytes[i + 1] = 0x83;
        raster.bytes[i + 2] = 0x78;
        raster.bytes[i + 3] = 255;
      }
    }
    if (b.smudge > 0 || b.blurAmount > 0) {
      final base = brushById('dip_hard');
      stampDabs(
          raster,
          generateDabs(pts, base, size, 1, color.toARGB32(), seed: 7),
          base);
    }
    final dabs =
        generateDabs(pts, b, size, opacity, color.toARGB32(), seed: 7);
    stampDabs(raster, dabs, b);
    return raster.toUiImage();
  }

  // ---------- widgets ----------

  Widget _header(BuildContext context, PxTokens t, int count) {
    return Row(
      children: [
        Expanded(
          child: Row(
            children: [
              Flexible(
                child: Text(
                  tr(context, 'Brushes'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Px.display(context, 18, weight: FontWeight.w600),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '$count',
                style: Px.body(context, 11,
                    weight: FontWeight.w600, color: t.muted),
              ),
            ],
          ),
        ),
        if (widget.onClose != null)
          SizedBox(
            width: 44,
            height: 44,
            child: IconButton(
              padding: EdgeInsets.zero,
              tooltip: tr(context, 'Close'),
              icon: Icon(Icons.close, size: 20, color: t.text),
              onPressed: widget.onClose,
            ),
          ),
      ],
    );
  }

  Widget _searchField(BuildContext context, PxTokens t) {
    return TextField(
      controller: _search,
      onChanged: (v) => setState(() => _query = v),
      style: Px.body(context, 13),
      cursorColor: t.accent,
      decoration: InputDecoration(
        isDense: true,
        hintText: tr(context, 'Search brushes'),
        hintStyle: Px.body(context, 13, color: t.muted),
        prefixIcon: Icon(Icons.search, size: 18, color: t.muted),
        prefixIconConstraints:
            const BoxConstraints(minWidth: 44, minHeight: 44),
        suffixIcon: _query.isEmpty
            ? null
            : SizedBox(
                width: 44,
                height: 44,
                child: IconButton(
                  padding: EdgeInsets.zero,
                  tooltip: tr(context, 'Clear'),
                  icon: Icon(Icons.close, size: 16, color: t.muted),
                  onPressed: () => setState(() {
                    _search.clear();
                    _query = '';
                  }),
                ),
              ),
        suffixIconConstraints:
            const BoxConstraints(minWidth: 44, minHeight: 44),
        contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
        filled: true,
        fillColor: t.panel,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(999),
          borderSide: BorderSide(color: t.panelBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(999),
          borderSide: BorderSide(color: t.panelBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(999),
          borderSide: BorderSide(color: t.accent),
        ),
      ),
    );
  }

  Widget _chip(BuildContext context, PxTokens t, String label, IconData? icon,
      bool selected, VoidCallback onTap) {
    final fill = selected ? t.accent : t.well;
    final fg = selected ? t.onAccent : t.text;
    return Material(
      color: fill,
      borderRadius: BorderRadius.circular(999),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsets.symmetric(horizontal: 14),
          alignment: Alignment.center,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 14, color: fg),
                const SizedBox(width: 6),
              ],
              Text(
                label,
                style: Px.body(context, 12, weight: FontWeight.w600, color: fg),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _scopeChips(BuildContext context, PxTokens t) {
    final items = <Widget>[
      _chip(context, t, tr(context, 'Favorites'), Icons.star_rounded,
          _scope == _Scope.favorites && _query.isEmpty,
          () => _setScope(_Scope.favorites)),
      _chip(context, t, tr(context, 'All'), null,
          _scope == _Scope.all && _query.isEmpty,
          () => _setScope(_Scope.all)),
      for (final cat in BrushCategory.values)
        _chip(
            context,
            t,
            _categoryLabel(context, cat),
            null,
            _scope == _Scope.category && _cat == cat && _query.isEmpty,
            () => _setScope(_Scope.category, cat: cat)),
    ];
    return SizedBox(
      height: 44,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: items.length,
        separatorBuilder: (_, _) => const SizedBox(width: 6),
        itemBuilder: (_, i) => items[i],
      ),
    );
  }

  Widget _grid(BuildContext context, PxTokens t, EditorController c,
      List<BrushDef> list,
      {bool shrinkWrap = false}) {
    if (list.isEmpty) {
      final message = _query.trim().isNotEmpty
          ? tr(context, 'No brushes match your search.')
          : tr(context, 'No favorites yet. Tap the star on a brush.');
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text(message,
              textAlign: TextAlign.center,
              style: Px.body(context, 12, color: t.muted)),
        ),
      );
    }
    return GridView.builder(
      shrinkWrap: shrinkWrap,
      physics: shrinkWrap ? const NeverScrollableScrollPhysics() : null,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        childAspectRatio: 1.45,
      ),
      itemCount: list.length,
      itemBuilder: (context, i) => _card(context, t, c, list[i]),
    );
  }

  Widget _card(BuildContext context, PxTokens t, EditorController c,
      BrushDef preset) {
    final b = _effective(preset);
    final selected = c.brush.id == preset.id;
    final fav = _favorites.contains(preset.id);
    final name = tr(context, preset.name);
    return Stack(
      children: [
        Positioned.fill(
          child: Material(
            color: selected ? t.accent.withValues(alpha: 0.10) : t.panel,
            borderRadius: BorderRadius.circular(14),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => _select(c, preset),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: selected ? t.accent : t.panelBorder,
                    width: selected ? 1.5 : 1,
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(6, 6, 6, 6),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Container(
                          clipBehavior: Clip.antiAlias,
                          decoration: BoxDecoration(
                            color: _paper,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: FutureBuilder<ui.Image>(
                            future: _preview(b, c,
                                size: 14, opacity: 1, w: 120, h: 48),
                            builder: (context, snap) {
                              final img = snap.data;
                              if (img == null) return const SizedBox.shrink();
                              return RawImage(
                                  image: img, fit: BoxFit.contain);
                            },
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Px.body(context, 11,
                            weight: FontWeight.w600,
                            color: selected ? t.text : t.muted),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        Positioned(
          top: 0,
          right: 0,
          child: SizedBox(
            width: 44,
            height: 44,
            child: IconButton(
              padding: EdgeInsets.zero,
              iconSize: 18,
              tooltip: fav
                  ? tr(context, 'Remove from favorites')
                  : tr(context, 'Add to favorites'),
              icon: Icon(
                fav ? Icons.star_rounded : Icons.star_outline_rounded,
                color: fav ? t.accent : t.muted,
              ),
              onPressed: () => _toggleFavorite(preset.id),
            ),
          ),
        ),
      ],
    );
  }

  /// Paper tone behind previews so dark strokes stay legible on dark themes.
  static const Color _paper = Color(0xFFFBF8F3);

  Widget _hero(BuildContext context, PxTokens t, EditorController c) {
    final b = c.brush;
    return Container(
      height: 62,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: _paper,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: t.panelBorder),
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: FutureBuilder<ui.Image>(
              future: _preview(b, c,
                  size: math.min(c.brushSize, 40).toDouble(),
                  opacity: c.brushOpacity,
                  w: 240,
                  h: 56),
              builder: (context, snap) {
                final img = snap.data;
                if (img == null) return const SizedBox.shrink();
                return RawImage(image: img, fit: BoxFit.contain);
              },
            ),
          ),
          Positioned(
            left: 10,
            top: 6,
            child: Text(
              tr(context, b.name),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Px.body(context, 11,
                  weight: FontWeight.w600, color: const Color(0xFF6B6259)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _advanced(BuildContext context, PxTokens t, EditorController c,
      BrushDef b) {
    final tuned = _tuned.containsKey(b.id);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Material(
                color: Colors.transparent,
                borderRadius: BorderRadius.circular(12),
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => setState(() => _advancedOpen = !_advancedOpen),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 44),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Row(
                        children: [
                          Icon(Icons.tune, size: 16, color: t.muted),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              tr(context, 'Advanced'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Px.body(context, 13,
                                  weight: FontWeight.w600),
                            ),
                          ),
                          const SizedBox(width: 6),
                          AnimatedRotation(
                            turns: _advancedOpen ? 0.5 : 0,
                            duration: const Duration(milliseconds: 200),
                            child: Icon(Icons.expand_more,
                                size: 18, color: t.muted),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            if (tuned) ...[
              const SizedBox(width: 8),
              Material(
                color: t.well,
                borderRadius: BorderRadius.circular(999),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => _reset(c, b),
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 44),
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    alignment: Alignment.center,
                    child: Text(
                      tr(context, 'Reset'),
                      style: Px.body(context, 12,
                          weight: FontWeight.w600, color: t.text),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
        AnimatedCrossFade(
          duration: const Duration(milliseconds: 220),
          sizeCurve: Curves.easeOutCubic,
          crossFadeState: _advancedOpen
              ? CrossFadeState.showSecond
              : CrossFadeState.showFirst,
          firstChild: const SizedBox.shrink(),
          secondChild: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PxSlider(
                value: b.spacing,
                min: 0.02,
                max: 1,
                label: tr(context, 'Spacing'),
                format: (v) => v.toStringAsFixed(2),
                onChanged: (v) => _tune(c, c.brush.copyWith(spacing: v)),
              ),
              const SizedBox(height: 8),
              PxSlider(
                value: b.hardness,
                min: 0,
                max: 1,
                label: tr(context, 'Hardness'),
                format: _pct,
                onChanged: (v) => _tune(c, c.brush.copyWith(hardness: v)),
              ),
              const SizedBox(height: 8),
              PxSlider(
                value: b.scatter,
                min: 0,
                max: 1,
                label: tr(context, 'Scatter'),
                format: _pct,
                onChanged: (v) => _tune(c, c.brush.copyWith(scatter: v)),
              ),
              const SizedBox(height: 8),
              PxSlider(
                value: b.sizeJitter,
                min: 0,
                max: 1,
                label: tr(context, 'Size jitter'),
                format: _pct,
                onChanged: (v) => _tune(c, c.brush.copyWith(sizeJitter: v)),
              ),
              const SizedBox(height: 8),
              PxSlider(
                value: b.opacityJitter,
                min: 0,
                max: 1,
                label: tr(context, 'Opacity jitter'),
                format: _pct,
                onChanged: (v) =>
                    _tune(c, c.brush.copyWith(opacityJitter: v)),
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ],
    );
  }

  Widget _stabilizerModes(
      BuildContext context, PxTokens t, EditorController c) {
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

    return Container(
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
    );
  }

  Widget _controls(BuildContext context, PxTokens t, EditorController c) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _hero(context, t, c),
        const SizedBox(height: 10),
        PxSlider(
          value: c.brushSize.clamp(1, 400).toDouble(),
          min: 1,
          max: 400,
          label: tr(context, 'Size'),
          format: (v) => '${v.round()} px',
          onChanged: (v) {
            c.brushSize = v;
            c.notify();
          },
        ),
        const SizedBox(height: 8),
        PxSlider(
          value: c.brushOpacity.clamp(0, 1).toDouble(),
          min: 0,
          max: 1,
          label: tr(context, 'Opacity'),
          format: _pct,
          onChanged: (v) {
            c.brushOpacity = v;
            c.notify();
          },
        ),
        const SizedBox(height: 8),
        PxSlider(
          value: c.stabilizer.toDouble().clamp(0, 10),
          min: 0,
          max: 10,
          label: tr(context, 'Stabilizer'),
          format: (v) => v.round().toString(),
          onChanged: (v) {
            c.stabilizer = v.round();
            c.notify();
          },
        ),
        const SizedBox(height: 6),
        _stabilizerModes(context, t, c),
        const SizedBox(height: 4),
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Row(
            children: [
              Expanded(
                child: Text(tr(context, 'Pressure'),
                    style: Px.body(context, 13, weight: FontWeight.w600)),
              ),
              Switch(
                value: c.pressureEnabled,
                activeTrackColor: t.accent,
                thumbColor: WidgetStatePropertyAll<Color>(t.text),
                onChanged: (v) {
                  c.pressureEnabled = v;
                  c.notify();
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 4),
        PxSlider(
          value: c.pressureGamma.clamp(0.3, 2.5).toDouble(),
          min: 0.3,
          max: 2.5,
          step: 0.05,
          label: tr(context, 'Pressure sensitivity'),
          format: (v) => v.toStringAsFixed(2),
          onChanged: (v) {
            c.pressureGamma = v;
            c.notify();
          },
        ),
        _advanced(context, t, c, c.brush),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.c,
      builder: (context, _) {
        final t = Px.of(context);
        final c = widget.c;
        final compact = MediaQuery.sizeOf(context).width < 600;
        return LayoutBuilder(builder: (context, box) {
          final finite = box.maxHeight.isFinite;
          final list = _visibleBrushes(context);
          final header = _header(context, t, list.length);
          final search = _searchField(context, t);
          final chips = _scopeChips(context, t);
          final controls = _controls(context, t, c);
          final Widget body;
          if (finite && !compact) {
            // Desktop column: the grid takes the spare height and the
            // controls scroll inside a capped band at the bottom.
            final cap = box.maxHeight * (_advancedOpen ? 0.62 : 0.5);
            body = Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                header,
                const SizedBox(height: 10),
                search,
                const SizedBox(height: 8),
                chips,
                const SizedBox(height: 10),
                Expanded(child: _grid(context, t, c, list)),
                const SizedBox(height: 10),
                ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: cap),
                  child: SingleChildScrollView(child: controls),
                ),
              ],
            );
          } else {
            // Phone sheet or unbounded height: one scrolling column.
            body = SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  header,
                  const SizedBox(height: 10),
                  search,
                  const SizedBox(height: 8),
                  chips,
                  const SizedBox(height: 10),
                  _grid(context, t, c, list, shrinkWrap: true),
                  const SizedBox(height: 12),
                  controls,
                ],
              ),
            );
          }
          return GlassPanel(
            padding: EdgeInsets.all(compact ? 12 : 16),
            child: body,
          );
        });
      },
    );
  }
}
