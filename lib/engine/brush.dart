import '../core/blend.dart';

enum TipShape { round, flat, chisel, blade, spray, star, noise }

enum BrushCategory {
  pen,
  pencil,
  airbrush,
  marker,
  watercolor,
  oil,
  calligraphy,
  sketch,
  effect,
  smudge,
  blur,
  eraser,
}

class BrushDef {
  const BrushDef({
    required this.id,
    required this.name,
    required this.category,
    this.tip = TipShape.round,
    this.spacing = 0.05,
    this.hardness = 0.85,
    this.opacity = 1,
    this.flow = 1,
    this.sizeJitter = 0,
    this.opacityJitter = 0,
    this.angleJitter = 0,
    this.scatter = 0,
    this.aspect = 1,
    this.angle = 0,
    this.followDirection = false,
    this.pressureSize = true,
    this.pressureOpacity = false,
    this.minSizeRatio = 0.25,
    this.smudge = 0,
    this.blurAmount = 0,
    this.texture = 0,
    this.textureScale = 6,
    this.edgeDarken = 0,
    this.blend = PixBlend.normal,
    this.erase = false,
    this.colorJitter = 0,
  });

  final String id;
  final String name;
  final BrushCategory category;
  final TipShape tip;
  final double spacing;
  final double hardness;
  final double opacity;
  final double flow;
  final double sizeJitter;
  final double opacityJitter;
  final double angleJitter;
  final double scatter;
  final double aspect;
  final double angle;
  final bool followDirection;
  final bool pressureSize;
  final bool pressureOpacity;
  final double minSizeRatio;
  final double smudge;
  final double blurAmount;
  final double texture;
  final double textureScale;
  final double edgeDarken;
  final PixBlend blend;
  final bool erase;
  final double colorJitter;

  BrushDef copyWith({
    String? id,
    String? name,
    BrushCategory? category,
    TipShape? tip,
    double? spacing,
    double? hardness,
    double? opacity,
    double? flow,
    double? sizeJitter,
    double? opacityJitter,
    double? angleJitter,
    double? scatter,
    double? aspect,
    double? angle,
    bool? followDirection,
    bool? pressureSize,
    bool? pressureOpacity,
    double? minSizeRatio,
    double? smudge,
    double? blurAmount,
    double? texture,
    double? textureScale,
    double? edgeDarken,
    PixBlend? blend,
    bool? erase,
    double? colorJitter,
  }) =>
      BrushDef(
        id: id ?? this.id,
        name: name ?? this.name,
        category: category ?? this.category,
        tip: tip ?? this.tip,
        spacing: spacing ?? this.spacing,
        hardness: hardness ?? this.hardness,
        opacity: opacity ?? this.opacity,
        flow: flow ?? this.flow,
        sizeJitter: sizeJitter ?? this.sizeJitter,
        opacityJitter: opacityJitter ?? this.opacityJitter,
        angleJitter: angleJitter ?? this.angleJitter,
        scatter: scatter ?? this.scatter,
        aspect: aspect ?? this.aspect,
        angle: angle ?? this.angle,
        followDirection: followDirection ?? this.followDirection,
        pressureSize: pressureSize ?? this.pressureSize,
        pressureOpacity: pressureOpacity ?? this.pressureOpacity,
        minSizeRatio: minSizeRatio ?? this.minSizeRatio,
        smudge: smudge ?? this.smudge,
        blurAmount: blurAmount ?? this.blurAmount,
        texture: texture ?? this.texture,
        textureScale: textureScale ?? this.textureScale,
        edgeDarken: edgeDarken ?? this.edgeDarken,
        blend: blend ?? this.blend,
        erase: erase ?? this.erase,
        colorJitter: colorJitter ?? this.colorJitter,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'category': category.name,
        'tip': tip.name,
        'spacing': spacing,
        'hardness': hardness,
        'opacity': opacity,
        'flow': flow,
        'sizeJitter': sizeJitter,
        'opacityJitter': opacityJitter,
        'angleJitter': angleJitter,
        'scatter': scatter,
        'aspect': aspect,
        'angle': angle,
        'followDirection': followDirection,
        'pressureSize': pressureSize,
        'pressureOpacity': pressureOpacity,
        'minSizeRatio': minSizeRatio,
        'smudge': smudge,
        'blurAmount': blurAmount,
        'texture': texture,
        'textureScale': textureScale,
        'edgeDarken': edgeDarken,
        'blend': blend.name,
        'erase': erase,
        'colorJitter': colorJitter,
      };

  factory BrushDef.fromJson(Map<String, dynamic> j) {
    BrushCategory parseCategory(dynamic v) {
      if (v is int && v >= 0 && v < BrushCategory.values.length) {
        return BrushCategory.values[v];
      }
      if (v is String) {
        for (final c in BrushCategory.values) {
          if (c.name == v) return c;
        }
      }
      return BrushCategory.pen;
    }

    TipShape parseTip(dynamic v) {
      if (v is int && v >= 0 && v < TipShape.values.length) {
        return TipShape.values[v];
      }
      if (v is String) {
        for (final t in TipShape.values) {
          if (t.name == v) return t;
        }
      }
      return TipShape.round;
    }

    PixBlend parseBlend(dynamic v) {
      if (v is int && v >= 0 && v < PixBlend.values.length) {
        return PixBlend.values[v];
      }
      if (v is String) {
        for (final b in PixBlend.values) {
          if (b.name == v) return b;
        }
      }
      return PixBlend.normal;
    }

    return BrushDef(
      id: (j['id'] as String?) ?? '',
      name: (j['name'] as String?) ?? '',
      category: parseCategory(j['category']),
      tip: parseTip(j['tip']),
      spacing: (j['spacing'] as num?)?.toDouble() ?? 0.05,
      hardness: (j['hardness'] as num?)?.toDouble() ?? 0.85,
      opacity: (j['opacity'] as num?)?.toDouble() ?? 1.0,
      flow: (j['flow'] as num?)?.toDouble() ?? 1.0,
      sizeJitter: (j['sizeJitter'] as num?)?.toDouble() ?? 0.0,
      opacityJitter: (j['opacityJitter'] as num?)?.toDouble() ?? 0.0,
      angleJitter: (j['angleJitter'] as num?)?.toDouble() ?? 0.0,
      scatter: (j['scatter'] as num?)?.toDouble() ?? 0.0,
      aspect: (j['aspect'] as num?)?.toDouble() ?? 1.0,
      angle: (j['angle'] as num?)?.toDouble() ?? 0.0,
      followDirection: (j['followDirection'] as bool?) ?? false,
      pressureSize: (j['pressureSize'] as bool?) ?? true,
      pressureOpacity: (j['pressureOpacity'] as bool?) ?? false,
      minSizeRatio: (j['minSizeRatio'] as num?)?.toDouble() ?? 0.25,
      smudge: (j['smudge'] as num?)?.toDouble() ?? 0.0,
      blurAmount: (j['blurAmount'] as num?)?.toDouble() ?? 0.0,
      texture: (j['texture'] as num?)?.toDouble() ?? 0.0,
      textureScale: (j['textureScale'] as num?)?.toDouble() ?? 6.0,
      edgeDarken: (j['edgeDarken'] as num?)?.toDouble() ?? 0.0,
      blend: parseBlend(j['blend']),
      erase: (j['erase'] as bool?) ?? false,
      colorJitter: (j['colorJitter'] as num?)?.toDouble() ?? 0.0,
    );
  }

  Map<String, dynamic> toMap() => toJson();
  factory BrushDef.fromMap(Map<String, dynamic> map) => BrushDef.fromJson(map);
}

const _pen = BrushCategory.pen;
const _pencil = BrushCategory.pencil;
const _air = BrushCategory.airbrush;
const _marker = BrushCategory.marker;
const _wc = BrushCategory.watercolor;
const _oil = BrushCategory.oil;
const _cal = BrushCategory.calligraphy;
const _sk = BrushCategory.sketch;
const _fx = BrushCategory.effect;
const _sm = BrushCategory.smudge;
const _bl = BrushCategory.blur;
const _er = BrushCategory.eraser;

/// The full free brush library. Every brush is available to everyone.
const List<BrushDef> kBrushCatalog = [
  // ---- Pens ----
  BrushDef(id: 'dip_hard', name: 'Dip Pen (Hard)', category: _pen, hardness: 0.98, spacing: 0.04, minSizeRatio: 0.1),
  BrushDef(id: 'dip_soft', name: 'Dip Pen (Soft)', category: _pen, hardness: 0.82, spacing: 0.04, minSizeRatio: 0.15),
  BrushDef(id: 'genius_pen', name: 'Genius Pen', category: _pen, hardness: 0.96, spacing: 0.04, minSizeRatio: 0.08, pressureOpacity: true),
  BrushDef(id: 'love_pen', name: 'Love Pen', category: _pen, tip: TipShape.star, hardness: 0.8, spacing: 0.35, sizeJitter: 0.3, scatter: 0.2, pressureSize: true),
  BrushDef(id: 'manga_pen', name: 'Manga Pen', category: _pen, hardness: 0.99, spacing: 0.04, minSizeRatio: 0.05),
  BrushDef(id: 'g_pen', name: 'G Pen', category: _pen, hardness: 0.96, spacing: 0.04, minSizeRatio: 0.08),
  BrushDef(id: 'mapping_pen', name: 'Mapping Pen', category: _pen, hardness: 0.98, spacing: 0.04, minSizeRatio: 0.05),
  BrushDef(id: 'maru', name: 'Maru Pen', category: _pen, hardness: 0.98, spacing: 0.04, minSizeRatio: 0.1),
  BrushDef(id: 'school', name: 'School Pen', category: _pen, hardness: 0.9, spacing: 0.05, pressureSize: false),
  BrushDef(id: 'ballpoint', name: 'Ballpoint', category: _pen, hardness: 0.9, spacing: 0.05, pressureSize: false, opacity: 0.85, texture: 0.15),
  BrushDef(id: 'fineliner', name: 'Fineliner', category: _pen, hardness: 0.95, spacing: 0.05, pressureSize: false),
  BrushDef(id: 'technical', name: 'Technical Pen', category: _pen, hardness: 1, spacing: 0.04, pressureSize: false),
  BrushDef(id: 'brush_pen', name: 'Brush Pen', category: _pen, hardness: 0.8, spacing: 0.04, minSizeRatio: 0.05, pressureOpacity: true),
  BrushDef(id: 'fude', name: 'Fude Pen', category: _pen, hardness: 0.75, spacing: 0.04, minSizeRatio: 0.1, tip: TipShape.flat, aspect: 1.6, followDirection: true),
  BrushDef(id: 'rusty', name: 'Rusty Pen', category: _pen, hardness: 0.8, spacing: 0.06, texture: 0.6, textureScale: 10, opacityJitter: 0.3),
  BrushDef(id: 'dot_pen', name: 'Dot Pen', category: _pen, hardness: 0.95, spacing: 0.5, pressureSize: false),
  // ---- Pencils ----
  BrushDef(id: 'hb', name: 'HB Pencil', category: _pencil, hardness: 0.55, spacing: 0.04, texture: 0.5, opacity: 0.8, pressureOpacity: true),
  BrushDef(id: '2b', name: '2B Pencil', category: _pencil, hardness: 0.45, spacing: 0.04, texture: 0.6, opacity: 0.85, pressureOpacity: true),
  BrushDef(id: '4b', name: '4B Pencil', category: _pencil, hardness: 0.35, spacing: 0.04, texture: 0.7, opacity: 0.9, pressureOpacity: true, sizeJitter: 0.1),
  BrushDef(id: '6b', name: '6B Pencil', category: _pencil, hardness: 0.25, spacing: 0.04, texture: 0.8, opacity: 0.95, pressureOpacity: true, sizeJitter: 0.15),
  BrushDef(id: 'mechanical', name: 'Mechanical Pencil', category: _pencil, hardness: 0.7, spacing: 0.04, texture: 0.3, opacity: 0.75, pressureSize: false),
  BrushDef(id: 'colored', name: 'Colored Pencil', category: _pencil, hardness: 0.5, spacing: 0.04, texture: 0.55, opacity: 0.8, pressureOpacity: true),
  BrushDef(id: 'charcoal', name: 'Charcoal', category: _pencil, hardness: 0.2, spacing: 0.05, texture: 0.85, textureScale: 4, opacity: 0.9, sizeJitter: 0.2, angleJitter: 20),
  BrushDef(id: 'pastel', name: 'Pastel', category: _pencil, hardness: 0.15, spacing: 0.05, texture: 0.7, textureScale: 5, opacity: 0.85, angleJitter: 15),
  BrushDef(id: 'oil_pastel', name: 'Oil Pastel', category: _pencil, hardness: 0.35, spacing: 0.05, texture: 0.75, textureScale: 4, opacity: 0.95, smudge: 0.3),
  BrushDef(id: 'crayon', name: 'Crayon', category: _pencil, hardness: 0.4, spacing: 0.05, texture: 0.8, textureScale: 3, opacity: 0.9, sizeJitter: 0.1),
  BrushDef(id: 'chalk', name: 'Chalk', category: _pencil, hardness: 0.3, spacing: 0.05, texture: 0.9, textureScale: 3, opacity: 0.85, scatter: 0.1),
  BrushDef(id: 'graphite', name: 'Graphite', category: _pencil, hardness: 0.5, spacing: 0.05, texture: 0.4, opacity: 0.7, tip: TipShape.flat, aspect: 2, angle: 40),
  BrushDef(id: 'rough_pencil', name: 'Rough Pencil', category: _pencil, hardness: 0.4, spacing: 0.06, texture: 0.7, scatter: 0.25, opacityJitter: 0.4, sizeJitter: 0.3),
  // ---- Airbrush ----
  BrushDef(id: 'air_soft', name: 'Soft Airbrush', category: _air, hardness: 0.05, spacing: 0.05, opacity: 0.35, pressureOpacity: true),
  BrushDef(id: 'air_hard', name: 'Hard Airbrush', category: _air, hardness: 0.5, spacing: 0.05, opacity: 0.6, pressureOpacity: true),
  BrushDef(id: 'air_triangle', name: 'Triangle Airbrush', category: _air, hardness: 0.15, spacing: 0.05, opacity: 0.4, tip: TipShape.chisel, aspect: 1.5, pressureOpacity: true),
  BrushDef(id: 'air_trapezoid', name: 'Trapezoid Airbrush', category: _air, hardness: 0.2, spacing: 0.05, opacity: 0.45, tip: TipShape.blade, aspect: 2.0, pressureOpacity: true),
  BrushDef(id: 'spray_can', name: 'Spray Can', category: _air, tip: TipShape.spray, hardness: 0.3, spacing: 0.08, opacity: 0.5, scatter: 0.2),
  BrushDef(id: 'mist', name: 'Mist', category: _air, hardness: 0.02, spacing: 0.06, opacity: 0.15, pressureOpacity: true),
  BrushDef(id: 'glow_spray', name: 'Glow Spray', category: _air, hardness: 0.05, spacing: 0.05, opacity: 0.3, blend: PixBlend.add),
  BrushDef(id: 'tone_air', name: 'Tone Airbrush', category: _air, hardness: 0.1, spacing: 0.05, opacity: 0.25, texture: 0.5, textureScale: 14),
  // ---- Markers ----
  BrushDef(id: 'marker', name: 'Marker', category: _marker, hardness: 0.85, spacing: 0.05, opacity: 0.9, pressureSize: false, blend: PixBlend.multiply),
  BrushDef(id: 'felt_tip', name: 'Felt Tip', category: _marker, hardness: 0.85, spacing: 0.05, opacity: 0.95, pressureSize: false),
  BrushDef(id: 'highlighter', name: 'Highlighter', category: _marker, hardness: 0.7, spacing: 0.05, opacity: 0.4, pressureSize: false, tip: TipShape.chisel, aspect: 2.4, angle: 30, blend: PixBlend.multiply),
  BrushDef(id: 'alcohol', name: 'Alcohol Marker', category: _marker, hardness: 0.6, spacing: 0.05, opacity: 0.7, pressureSize: false, blend: PixBlend.multiply, edgeDarken: 0.3),
  BrushDef(id: 'dual_marker', name: 'Dual Marker', category: _marker, hardness: 0.75, spacing: 0.05, opacity: 0.85, tip: TipShape.chisel, aspect: 2, followDirection: true, blend: PixBlend.multiply),
  BrushDef(id: 'whiteboard', name: 'Whiteboard', category: _marker, hardness: 0.9, spacing: 0.05, opacity: 0.9, pressureSize: false, tip: TipShape.chisel, aspect: 2.2, angle: 45),
  BrushDef(id: 'ink_marker', name: 'Ink Marker', category: _marker, hardness: 0.95, spacing: 0.04, opacity: 1, pressureSize: false),
  // ---- Watercolor & Acrylic ----
  BrushDef(id: 'acrylic_smooth', name: 'Acrylic (Smooth)', category: _wc, hardness: 0.8, spacing: 0.05, opacity: 0.92, smudge: 0.25),
  BrushDef(id: 'acrylic_vibrant', name: 'Acrylic (Vibrant)', category: _wc, hardness: 0.75, spacing: 0.05, opacity: 0.98, edgeDarken: 0.3),
  BrushDef(id: 'wc_wet', name: 'Watercolor (Wet)', category: _wc, hardness: 0.25, spacing: 0.05, opacity: 0.5, edgeDarken: 0.6, texture: 0.3, pressureOpacity: true, blend: PixBlend.multiply),
  BrushDef(id: 'wc_dry', name: 'Watercolor (Dry)', category: _wc, hardness: 0.45, spacing: 0.05, opacity: 0.65, edgeDarken: 0.4, texture: 0.6, blend: PixBlend.multiply),
  BrushDef(id: 'wash', name: 'Wash', category: _wc, hardness: 0.1, spacing: 0.06, opacity: 0.3, edgeDarken: 0.5, blend: PixBlend.multiply),
  BrushDef(id: 'gouache', name: 'Gouache', category: _wc, hardness: 0.6, spacing: 0.05, opacity: 0.85, texture: 0.25, edgeDarken: 0.2),
  BrushDef(id: 'ink_wash', name: 'Ink Wash', category: _wc, hardness: 0.2, spacing: 0.05, opacity: 0.45, edgeDarken: 0.7, texture: 0.4, blend: PixBlend.multiply),
  BrushDef(id: 'bleed', name: 'Bleed', category: _wc, hardness: 0.15, spacing: 0.07, opacity: 0.35, scatter: 0.15, edgeDarken: 0.5, blend: PixBlend.multiply),
  // ---- Oil ----
  BrushDef(id: 'oil', name: 'Oil Brush', category: _oil, hardness: 0.5, spacing: 0.04, opacity: 0.9, texture: 0.4, textureScale: 4, tip: TipShape.flat, aspect: 1.8, followDirection: true),
  BrushDef(id: 'thick_oil', name: 'Thick Oil', category: _oil, hardness: 0.6, spacing: 0.04, opacity: 1, texture: 0.5, textureScale: 3, tip: TipShape.flat, aspect: 2, followDirection: true, angleJitter: 6),
  BrushDef(id: 'palette_knife', name: 'Palette Knife', category: _oil, hardness: 0.85, spacing: 0.04, opacity: 1, tip: TipShape.blade, aspect: 3.5, followDirection: true, texture: 0.2),
  BrushDef(id: 'impasto', name: 'Impasto', category: _oil, hardness: 0.7, spacing: 0.04, opacity: 1, texture: 0.7, textureScale: 2.5, sizeJitter: 0.15, tip: TipShape.flat, aspect: 1.6, followDirection: true),
  BrushDef(id: 'dry_brush', name: 'Dry Brush', category: _oil, hardness: 0.4, spacing: 0.05, opacity: 0.8, texture: 0.9, textureScale: 5, tip: TipShape.flat, aspect: 2.4, followDirection: true, opacityJitter: 0.3),
  // ---- Calligraphy ----
  BrushDef(id: 'flat_brush', name: 'Flat Brush', category: _cal, hardness: 0.85, spacing: 0.04, tip: TipShape.chisel, aspect: 3, angle: 40, pressureSize: false),
  BrushDef(id: 'italic', name: 'Italic', category: _cal, hardness: 0.9, spacing: 0.04, tip: TipShape.chisel, aspect: 3.4, angle: 45, pressureSize: false),
  BrushDef(id: 'gothic', name: 'Gothic', category: _cal, hardness: 0.95, spacing: 0.04, tip: TipShape.chisel, aspect: 3.8, angle: 30, pressureSize: false),
  BrushDef(id: 'brush_script', name: 'Brush Script', category: _cal, hardness: 0.7, spacing: 0.04, tip: TipShape.flat, aspect: 2, angle: 50, minSizeRatio: 0.1),
  // ---- Sketch ----
  BrushDef(id: 'rough', name: 'Rough', category: _sk, hardness: 0.5, spacing: 0.08, scatter: 0.3, opacityJitter: 0.4, sizeJitter: 0.3, texture: 0.5),
  BrushDef(id: 'scribble', name: 'Scribble', category: _sk, hardness: 0.6, spacing: 0.1, scatter: 0.5, angleJitter: 60, opacityJitter: 0.5, sizeJitter: 0.4),
  BrushDef(id: 'hatch', name: 'Hatch', category: _sk, hardness: 0.8, spacing: 0.1, tip: TipShape.blade, aspect: 4, angle: 45, pressureSize: false, opacity: 0.8),
  BrushDef(id: 'crosshatch', name: 'Crosshatch', category: _sk, hardness: 0.8, spacing: 0.12, tip: TipShape.blade, aspect: 4, angleJitter: 90, pressureSize: false, opacity: 0.7),
  // ---- Effects & Lights ----
  BrushDef(id: 'light_ring', name: 'Light Ring', category: _fx, tip: TipShape.round, hardness: 0.1, spacing: 0.08, opacity: 0.65, blend: PixBlend.add, pressureOpacity: true),
  BrushDef(id: 'sparkle', name: 'Star Sparkle', category: _fx, tip: TipShape.star, hardness: 0.6, spacing: 0.6, sizeJitter: 0.5, angleJitter: 45, opacityJitter: 0.3, pressureSize: false, blend: PixBlend.add),
  BrushDef(id: 'glow', name: 'Neon Glow', category: _fx, hardness: 0.1, spacing: 0.05, opacity: 0.5, blend: PixBlend.add, pressureOpacity: true),
  BrushDef(id: 'stipple', name: 'Stipple', category: _fx, tip: TipShape.spray, hardness: 0.9, spacing: 0.15, scatter: 0.4, sizeJitter: 0.6, pressureSize: false, opacity: 0.9),
  BrushDef(id: 'grain', name: 'Grain', category: _fx, tip: TipShape.noise, hardness: 0.4, spacing: 0.06, texture: 0.9, textureScale: 8, opacity: 0.7),
  BrushDef(id: 'fur', name: 'Fur / Hair', category: _fx, hardness: 0.7, spacing: 0.07, scatter: 0.35, sizeJitter: 0.5, angleJitter: 30, tip: TipShape.blade, aspect: 3, followDirection: true, opacity: 0.8),
  BrushDef(id: 'grass', name: 'Grass', category: _fx, hardness: 0.75, spacing: 0.12, scatter: 0.4, sizeJitter: 0.5, angleJitter: 25, tip: TipShape.blade, aspect: 4, angle: 90, opacity: 0.85),
  BrushDef(id: 'pixel', name: 'Pixel 1px', category: _fx, hardness: 1, spacing: 0.25, pressureSize: false, tip: TipShape.chisel, aspect: 1),
  BrushDef(id: 'confetti', name: 'Confetti', category: _fx, tip: TipShape.chisel, hardness: 0.9, spacing: 0.5, scatter: 0.6, sizeJitter: 0.6, angleJitter: 180, colorJitter: 40, pressureSize: false),
  // ---- Smudge ----
  BrushDef(id: 'smudge_soft', name: 'Smudge (Soft)', category: _sm, hardness: 0.15, spacing: 0.05, smudge: 0.75, opacity: 0.65, pressureOpacity: true),
  BrushDef(id: 'smudge_finger', name: 'Smudge (Finger)', category: _sm, hardness: 0.4, spacing: 0.05, smudge: 0.85, opacity: 0.7, pressureOpacity: true),
  BrushDef(id: 'smudge_brush', name: 'Smudge (Brush)', category: _sm, hardness: 0.55, spacing: 0.05, smudge: 0.7, opacity: 0.8, tip: TipShape.flat, aspect: 1.8, followDirection: true),
  BrushDef(id: 'smudge_detail', name: 'Smudge (Detail)', category: _sm, hardness: 0.7, spacing: 0.04, smudge: 0.9, opacity: 0.9, minSizeRatio: 0.15),
  // ---- Blur ----
  BrushDef(id: 'blur_brush', name: 'Blur', category: _bl, hardness: 0.3, spacing: 0.08, blurAmount: 1, opacity: 0.6),
  BrushDef(id: 'blur_soft', name: 'Soft Blur', category: _bl, hardness: 0.1, spacing: 0.1, blurAmount: 0.5, opacity: 0.5),
  // ---- Erasers ----
  BrushDef(id: 'eraser_hard', name: 'Hard Eraser', category: _er, hardness: 0.97, spacing: 0.05, erase: true),
  BrushDef(id: 'eraser_soft', name: 'Soft Eraser', category: _er, hardness: 0.28, spacing: 0.05, erase: true, pressureOpacity: true),
  BrushDef(id: 'eraser_kneaded', name: 'Kneaded Eraser', category: _er, hardness: 0.2, spacing: 0.06, erase: true, opacity: 0.5, texture: 0.5, pressureOpacity: true),
  BrushDef(id: 'eraser_block', name: 'Block Eraser', category: _er, hardness: 1, spacing: 0.06, erase: true, pressureSize: false, tip: TipShape.chisel, aspect: 2, angle: 0),
];

BrushDef brushById(String id) =>
    kBrushCatalog.firstWhere((b) => b.id == id, orElse: () => kBrushCatalog.first);