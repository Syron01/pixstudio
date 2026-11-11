# ibis Paint X — Complete Feature Inventory
## Parity research for PixStudio (Flutter) — target: ALL premium features free

- **Research date:** 2026-11-12
- **App version covered:** ibis Paint X **14.1.5** (Google Play listing, Nov 4, 2026); feature baseline **Ver.14.1.0** (Sep 7, 2026) plus the official Premium feature list "as of August 2026"
- **Method:** official ibispaint.com numbered lectures ("How to use ibisPaint"), official New Feature archive (Ver.3.2.0 → 14.1.0), official version-history page, official FAQ (ssl.ibis.ne.jp), App Store / Google Play listings, official ibis press releases, community guides/threads. Conflicts between sources are flagged in §11.
- **Citation style:** `L<n>` = official lecture `https://ibispaint.com/lecture/index.jsp?no=<n>&lang=en` (full index in Appendix A). `S<n>` = other sources (Appendix B).

**Tag legend**

| Tag | Meaning |
|---|---|
| `[FREE]` | Available in free ibis Paint X (ads may exist elsewhere in the app) |
| `[ADS]` | Free only through ad-gating (watch a video ad to unlock temporarily) |
| `[PREMIUM]` | Requires Premium Membership (subscription) — or, on Windows/Mac, the one-off **Pro Upgrade** for most tool-level features. "Smart" features additionally consume Smart Credits (§8.5) |

> Desktop note: Windows/Mac free tier is **Demo Mode (1 hour/day)**. The $62.99 one-off **Pro Upgrade** unlocks most premium *tools*; the Premium *subscription* adds cloud/AI/animation-audio/3D-pose/premium content on top. Details in §8.4.

---

## 0. Product family & pricing at a glance

| Product / tier | Platform | Price | What it gives |
|---|---|---|---|
| ibis Paint X (free) | iOS, Android, Huawei AppGallery | $0 | Full basic feature set; banner ads; ad-gated brushes; limits: Vector 1 h/day, 5 brush-pattern imports, 64 MB cloud, small animation canvases |
| ibisPaint (paid app) | iOS, Android, Huawei | one-off app purchase | Identical features to X, **no ads**. Premium rights are NOT shared between X and paid app |
| Ad Removal Upgrade | X only (mobile) | **$15.99 one-off** | Removes banner ads + video-ad brush gating permanently. Does **not** unlock Premium features |
| Premium Membership (mobile + Windows) | iOS/Android/Huawei/Windows | **$4.49/mo**, **$27.99/yr** | All premium features (§8.2). Trial: 7 days (monthly), ~1 month (yearly; 30 days on Google Play) |
| Premium Membership (Mac) | macOS | **$4.99/mo**, **$29.99/yr** | Same; Mac pricing slightly higher |
| Demo Mode (free desktop) | Windows, Mac | $0 | **1 hour/day** usage limit |
| Pro Upgrade | Windows, Mac | **$62.99 one-off** | Unlimited time + most premium tools (§8.4) |
| Smart Credits | all | consumable packs | Watercolor filter 1.50 pt/use; Relief HQ 1.00 pt/use. Non-members can buy credits; members get monthly refill |

- "Prime Membership" was **renamed to "Premium Membership" in Ver.14.0.0 (Mar 31, 2026)**. Older docs/videos say "Prime".
- Publisher: **ibis inc.** (Tokyo Stock Exchange Growth, ticker 9343; founded May 11, 2000; CEO Eiji Kamiya). **500M+ cumulative downloads**, 19 languages. OS minimums: iOS 15+, Android 7+, Windows 10 version 2004+, macOS 11+. (S1, S2, S3, L26, L183)

---

## 1. Drawing tools

### 1.1 Toolbar layout [FREE]
- **Main toolbar:** Brush/Eraser toggle, Tool Selector, Tool Properties, Color, Fullscreen, Undo, Redo, Layer, Back. (L04)
- **Top-right cluster:** View menu, Selection Area, Stabilizer, Shape, Ruler, Material. (L04, L168)
- Tool Select window position configurable: **Left / Right / Popup**, 1–3 columns. (L81)
- Brush size & opacity **quick sliders** always available on the toolbar. (L118)

### 1.2 Tool Selector — full tool list

| Tool | Tier | Key parameters / notes |
|---|---|---|
| Brush | [FREE] (some brushes [ADS]) | See §2 |
| Eraser | [FREE] | Same engine as brush; any brush can act as eraser |
| Smudge | [FREE] | Brush-based smudging |
| Blur | [FREE] | Brush-based local blur |
| Magic Wand | [FREE] | Reference: opacity / color boundary; Strength; Expansion |
| Lasso | [FREE] | Freehand selection |
| Bucket (Fill) | [FREE]; Surrounding Fill [PREMIUM] | §1.5 |
| Transform | [FREE] | §1.4 |
| Filter (FX) | [FREE] core; some [PREMIUM]/[SMART] | §4 |
| Special Pen | mixed — "Some of the Special Pen tools" are [PREMIUM] (official list does not name which) | §1.8 |
| Vector | [FREE] **1 h/day** on mobile; unlimited [PREMIUM]; Advanced Vector Features [PREMIUM] | §1.9 |
| Text | [FREE] (some fonts [PREMIUM]) | §1.10 |
| Frame Divider | [FREE] | §1.11 |
| Eyedropper | [FREE] | Long-press Quick Eyedropper (delay configurable, L198); from canvas, layer, or Reference Window; right-click on desktop |
| Canvas | [FREE] | Rotate / flip / resize canvas operations |

Sources: L04, L82, L154, L26, L183.

### 1.3 Selection system [FREE]
- Magic Wand + Lasso selections; **Selection Layer** (paint a selection in pink, L24).
- **Color Range** selection: up to **5 reference points**, Fuzziness, Range. (L162)
- **Expand / Contract** selection by pixels. (L169)
- Cut / Copy / Paste (L52); **Contents Layer Selection** ("Select Opacity" — select a layer's non-transparent pixels, added 12.2.0, L195).
- Selections can be saved/loaded via Selection Layers; selection area visible as marching-ants overlay.

### 1.4 Transform tool [FREE] (L154)
Three modes:
1. **Translate / Scale** — numeric X, Y, Zoom, Angle; **Repeat** (stamp-transform); target = current layer or whole canvas; **6 interpolation methods**: Nearest Neighbor, Average Pixel, Bilinear, Bicubic, Lanczos2, Lanczos3.
2. **Perspective Form** — 4-corner warp; Repeat modes Off / Inner / Horizon / Full; Phase X/Y (used for tiling textures in perspective).
3. **Mesh Form** — grid warp; Division X/Y, Draw Order, Smoothness.
- Free rotate / flip H/V; two-finger canvas rotation is separate (view-only).
- **Undo/Redo per transform operation added in 14.1.0** (before that, transform was commit-only). (S4)

### 1.5 Bucket / Fill [FREE] (L82)
Parameters: Strength, Expansion (default **1.5 px**), Gap Recognition, Unpainted Recognition, Continuous Filling, Under Line, Boundary Color / Boundary Opacity, Reference Layer = Current / Specific / Canvas.
- **Surrounding Fill / Surrounding Eraser** (fill/erase enclosed regions across the canvas, e.g. undercoat workflow) = **[PREMIUM]** (added 13.0.0; L196, L26).
- Eraser Bucket can make backgrounds transparent (L13).

### 1.6 Rulers — 8 types [FREE] (L43–L48, L89, L90)

| Ruler | Notes |
|---|---|
| Straight | Snap lines to a guide |
| Circular | Snap to circle |
| Elliptical | Snap to ellipse |
| Radial | Vanishing-point lines |
| Mirror | Symmetry across an axis |
| Kaleidoscope | Division count + Phase (multi-axis symmetry) |
| Array | Grid up to **10×10**, perspective support, "lock work cell" |
| Perspective Array | 1/2/3-point perspective, Face Selection; combine with Radial ruler for vanishing points |

- **Customizable ruler colors added 14.1.0**. (S4)
- Brush Shape tab can bind pattern angle to Elliptical ruler center / Array ruler (billboard, Fixed Thickness, Array in Perspective). (L118)

### 1.7 Shape tools [FREE] basic; Smart Shape & "Advanced Shape Tools" [PREMIUM] (L214)
Shapes: **Line, Rectangle, Rounded Rectangle (13.1.0), Circle, Ellipse, Regular Polygon, Bezier, Polyline, Thin Arrow (14.0.0), Speech Bubble (14.0.0)**.
- Options: Draw Line by Brush (use current brush for the outline), Fill, Antialiasing; shapes remain editable after drawing.
- **Smart Shape [PREMIUM]** (14.1.0): draw freehand, long-press to snap into a clean shape; activation delay **0.1–5.0 s**, correction strength levels, shape priority settings. (S4)
- Premium list also names "**Advanced Shape Tools**" without enumerating which options (L26/L183) — treat the whole shape option set as parity target.
- 14.1.0 made the Shape tool an independent, easier-to-use tool. (S4)

### 1.8 Special Pens (L138–L141; added 8.0.0)

| Pen | Tier | Parameters |
|---|---|---|
| Liquify | [FREE]* | Drag / Shrink / Expand / Smoothen / Revert; Strength |
| Lasso Fill | [FREE]* | Fill a freehand region |
| Lasso Eraser | [FREE]* | Erase a freehand region; **Erase All Layers** option |
| Copy Pen | [FREE]* | Relative / Fixed source, Copy Zoom, Jitter of Copy Angle |
| Parallel Gradation Pen | [FREE]* | Add / Overwrite (14.0.0) |
| Concentric Gradation Pen | [FREE]* | Add / Overwrite (14.0.0) |
| Surrounding Eraser | [PREMIUM] | With Surrounding Fill (13.0.0) |

\* Official premium list says only "**Some of the Special Pen tools**" are premium without naming them (L26, L183). Exact split unverified — for parity, implement all.

### 1.9 Vector tool & Vector Layers (L191)
- **Vector Layer** added 12.0.0: resolution-independent strokes.
- Mobile free tier: **Vector tool usable up to 1 hour per day**; unlimited with Premium. (L26 tier table)
- **Advanced Vector Features [PREMIUM]** (official list does not enumerate; includes the advanced node/path editing set).
- 13.1.0: **Vector Eraser**, editable **Bezier handles**. (S4)
- Vector layers rasterize on PSD export; alpha lock not available on vector layers. (L119, L156)

### 1.10 Text tool [FREE] (L37; added 4.0.0)
Vertical writing, alignment, stroke (outline), background, letter/line spacing, character order, font selection. **3,000+ downloadable fonts**, some **[PREMIUM]** ("Premium fonts"). Text layers rasterize for PSD export.

### 1.11 Frame Divider (manga panels) [FREE] (L38; added 4.2.0)
Margins, frame thickness, border/fill color, draggable handles, manga manuscript presets (L170). Multi-page comic publishing to Online Gallery (L157).

### 1.12 Screen tones, Materials, 3D
- **46 screen tones** [FREE]; applied via layer blend mode "**Screen Tone**"; density controlled by layer brightness. (L29; added 3.6.0)
- **Material tool** [FREE]: **30,000+ materials**, searchable, downloadable; place/transform on canvas. (L42)
- **3D Materials** (14.1.0): people & objects; **placing is free; applying pose materials / posing & editing is [PREMIUM]** ("You can use 3D materials, but applying pose materials is a Premium feature", L183). Object mode / Camera mode, light source. 3D Layer type added 14.1.0.
- "Premium materials" collection [PREMIUM]; "Premium Canvas papers" [PREMIUM] (L163).

### 1.13 View / canvas interaction tools [FREE]
- View menu (L168): zoom display **Smooth / Pixelated**, rotate view, flip view (mirror check via "Invert Canvas Horizontally", L10), fullscreen.
- **Reference Window** (9.4.0, L166): floating reference image; **Reference mode + Canvas mode**; eyedropper can sample from it.
- **Grid** (L171): **two independent grids**, interval, color, position.
- Canvas background color customization = **[PREMIUM]** (L180); free options: white / transparent light / transparent dark / Paper Canvas.

---

## 2. Brush system

### 2.1 Counts & sourcing

| Metric | Number | Source / status |
|---|---|---|
| Brushes (incl. community-shared) | **130,000+** | App Store & Google Play listings, Nov 2026 (S2, S3) |
| Brushes (older official figure) | 47,000+ | about.jsp (S1) — outdated |
| Built-in "Basic" brush count | not published | unverified — no official enumeration |
| Materials | 30,000+ | S1–S3 |
| Fonts | 3,000+ | S1–S3 |
| Screen tones | 46 | L29 |
| Brush parameters | 77 (at Custom Brush launch 6.0.0) | S4 archive |
| Drawing engine | "120 fps" stroke rendering (marketing) | S1 |

- Brush discovery: in-app search (L175), **QR codes** for brush install/export (14.0.0; L137, L152), Online Gallery releases (L155).
- **Ad-gated brushes [ADS]:** certain brushes require watching a video ad; **each view unlocks 4 hours of use**. Ad Removal Upgrade / Premium makes them permanently ad-free. Official note: "A brush exclusively designed for a premium member may be added in future." (L26, S5 FAQ)
- **Custom Brush editor [FREE]** (6.0.0, L104): unlimited saved custom brushes, full parameter access.
- **Original Brush Patterns** (import your own pattern images, 13.0.0, L200): free tier limited to **5 imports**; in X further loads are ad-gated; **unlimited [PREMIUM]**. (L26 tier table)

### 2.2 Brush categories (Basic tab, reorganized in 14.0.0)
Ink, Sketch, Watercolor, Outline, Simple, Canvas Brush, Marker, Pastel, … (S4).
8 brushes added in 14.0.0: **Impasto, Ink Bleed Pen, Sketch Pencil, Canvas Brush, Textured Marker (Square), Textured Marker (Rectangle), Matte Pastel, Expressive Pastel**.

### 2.3 Custom Brush parameter tabs (L118) — all [FREE]

| Tab | Parameters |
|---|---|
| **Basic** | Thickness, Opacity, Start/End thickness & opacity, Force Fade Out |
| **Fade** | Blurring Shape / Degree / Start / Middle / End, Jitter Blurring; **Custom Force Fade** per brush (14.1.0) |
| **Shape** | Brush Pattern, Spacing, Pattern Opacity, Opacity Saturation, Decrease Opacity, Initial Angle, Following Rotation, Aspects, Antialias, Separate Each Stroke, Dots, Add Opacity, Constant Opacity, Spacing <3 px, MSAA, Elliptical-ruler center bind, Array-ruler billboard / Fixed Thickness / Array in Perspective, Max Spacing 30 px |
| **Jitter** | Position / Thickness / Opacity / Spacing / Angle jitter; Scatter; Particle Size / Density / Deviation; Absolute Particle Size; Angle Based on Center |
| **Type** | Mono / Water / Double / Color; Color Mix, Wetness, Dragging; Shadow Color / Size / Angle / Distance; Apply Texture Shadow |
| **Dynamic** | Speed & Pressure → Thickness / Opacity / Blurring; **per-brush pressure curve graphs with editable knobs (14.0.0)** |
| **Settings** | Min/Max Thickness, brush Blending Mode, Rename, Reset; **Custom Stabilizer Settings** per brush (14.1.0) |
| **Texture** | Pattern, Opacity, Lower Limit, Absolute Size, Scale, Angle, Moving, Antialiasing, Invert |

- **Brush Lock** (14.0.0): protect a brush from accidental edits. (S4)
- Brushes have their **own blend mode** independent of the layer blend mode. (L118)

### 2.4 Stabilizer (L50; redesigned in 14.1.0) [FREE]
- **Method: Real Time** (corrects while drawing) or **After** (smooths the whole stroke on pen lift).
- Real Time combines two independent corrections: **Constant** (uniform strength) + **Fast Strokes** (stronger when moving fast). Each: OFF → max slider; higher = stronger.
- **Use Legacy Stabilization** toggle restores pre-14.0.11 Real Time behavior.
- After: single **Stabilizer** strength slider.
- Numeric range: official docs describe only "OFF → stronger"; the in-app slider scale is 0–10 (community-reported; not officially documented).
- **Per-brush overrides**: "Set for Current Brush" in the Stabilizer window, or Custom Stabilizer Settings / Custom Force Fade in the Brush Window (14.1.0).
- **Force Fade**: Start Length, End Length, Fade Shape = **Smooth** (rounded taper) / **Linear** (sharp point).
- **Brush Stroke Prediction** ("Improved Brush Stroke Drawing", 14.1.0): predictive stroke rendering to cut perceived latency. (S4)

### 2.5 Quick controls [FREE]
Toolbar quick sliders for **brush size** and **opacity**; Ctrl+Alt+drag (desktop) resizes brush; B/E switch brush/eraser. (L151, L167)

---

## 3. Layers

### 3.1 Layer count limit
**No maximum layer count [FREE]** — the limit was **removed in Ver.5.5.0**; practical ceiling is device RAM + canvas size. (S4 archive; community threads confirm 100+ layers on modern devices.) Undo has **no documented cap** (history-based; see §7.2).

### 3.2 Layer types

| Type | Tier | Notes |
|---|---|---|
| Raster (normal) | [FREE] | Standard painting layer |
| Folder | [FREE] | Added 7.0.0; enhanced 12.2.0; move/transform whole folder (L135, L153) |
| Vector Layer | [FREE] creation; tool time-limited (§1.9) | 12.0.0 (L191) |
| Selection Layer | [FREE] | Pink paint-to-select (L24) |
| **Adjustment Layer** | **[PREMIUM]** ("Premium Adjustment Layer", L26/L183) | 10.1.0; non-destructive filter layer, readjust parameters, opacity = strength, hide toggle (L173) |
| 3D Layer | [FREE] place / [PREMIUM] pose | 14.1.0 (§1.12) |
| Background row | [FREE] | Color / transparent light / transparent dark / Paper Canvas; custom canvas-screen color [PREMIUM] |

### 3.3 Layer operations (L156 unless noted)

| Operation | Tier |
|---|---|
| Add / Add from Canvas (L96) / duplicate / delete | [FREE] |
| Merge down / merge folder | [FREE] |
| Opacity slider | [FREE] |
| Clipping (to layer below) | [FREE] (L85, L30) |
| Alpha Lock (not on folders/vector) | [FREE] (L31) |
| **Lock** (14.0.0) | [FREE] |
| **Solo mode** (14.1.0) | [FREE] |
| Visibility toggle, reorder/drag, rename (L34) | [FREE] |
| Rasterize (L95) | [FREE] |
| Select Opacity / Contents Layer Selection (L195) | [FREE] |
| Save Layer as Transparent PNG (L32) | [FREE] |
| White → Transparent (Grayscale / Color) | [FREE] |
| Invert layer H/V, clear, invert color | [FREE] |
| Set as Reference Layer (for Bucket) | [FREE] |
| Screen Tone mode (L29) | [FREE] |
| Floating Layer window (tablet/PC only, 12.2.0) | [FREE] |

### 3.4 Blend modes — **28** (L83) [FREE]

| Group | Modes |
|---|---|
| Normal | Normal |
| Darken | Darken, Multiply, Color Burn, Linear Burn, Darker Color |
| Lighten | Lighten, Screen, Color Dodge, Linear Dodge, Add, Lighter Color |
| Contrast | Overlay, Soft Light, Hard Light, Vivid Light, Linear Light, Pin Light, Hard Mix |
| Inversion | Invert, Difference, Exclusion, Subtract, Divide |
| Component | Hue, Saturation, Color, Luminosity |

- **28 documented** in the official Blend Mode lecture; App Store / Google Play marketing says **27** (see §11).
- Plus the special layer mode "**Screen Tone**" (not a blend mode).
- Brushes carry their own blend modes (§2.3).
- Hue / Saturation / Color / Hard Mix / Vivid Light were **remade in 14.0.0**; Luminosity remade in 12.2.0 (Photoshop-accurate behavior). (S4)

---

## 4. Filters & adjustments

### 4.1 Counts
- **77 filters enumerated**: 76 named in official lectures + **Oil Paint** (14.1.0).
- Store marketing claims **86 filters**; about.jsp says **80+**. Gap likely from counting sub-variants (Chromatic Aberration modes, Stroke inner/outer/both, etc.). See §11.
- **Auto Paint** (AI line-art coloring, since 5.0.0) is an additional AI filter without a dedicated lecture.

### 4.2 Full filter inventory by category
Tier default [FREE] unless marked. **[P] = [PREMIUM]**, **[SMART] = Smart Feature (credits, §8.5)**.

**Adjust Color (16)** — L53–L61, L99, L100, L159, L160, L179, L147, L142, L57, L58
| Filter | Tier |
|---|---|
| Brightness & Contrast | [FREE] |
| **Tone Curve** | **[P]** |
| Hue Saturation Lightness | [FREE] |
| Color Balance | [FREE] |
| Extract Line Drawing | [FREE] |
| Find Edges (Handwriting) | [FREE] |
| Find Edges | [FREE] |
| Change Drawing Color | [FREE] |
| Mono Color | [FREE] |
| Grayscale | [FREE] |
| Black & White | [FREE] |
| Posterize | [FREE] |
| Invert Color | [FREE] |
| **Gradation Map** | **[P]** |
| **Levels Adjustment** | **[P]** |
| **Replace Color** | **[P]** |

**Blur (8)** — L62–L65, L111, L112, L120, L176: Gaussian Blur, Zooming Blur, Moving Blur, Spin Blur, Lens Blur, Mosaic, Unsharp Mask, Frosted Glass — all [FREE].

**Style (16)** — L66–L71, L101, L113, L134, L136, L143, L144, L150, L161, L164, L213
| Filter | Tier |
|---|---|
| Stroke (Both), Stroke (Outer) | [FREE] |
| Stained Glass | [FREE] |
| Wet Edge | [FREE] |
| Glow (Inner), Glow (Outer) | [FREE] |
| Bevel (Inner), Bevel (Outer) | [FREE] |
| Emboss | [FREE] |
| Relief | [FREE] |
| **Relief HQ** (ray-traced, 14.1.0) | **[SMART] 1.00 pt/use** |
| Waterdrop (Rounded) | [FREE] |
| Satin | [FREE] |
| Drop Shadow | [FREE] |
| Extrude | [FREE] |
| God Rays | [FREE] |

**Draw (7)** — L72–L74, L97, L98, L102, L145: Parallel Gradation, Concentric Gradation, Radial Line Gradation, Radial Line, Speed Line, **Clouds [P]**, QR Code — rest [FREE].

**Smart (2)** — L194, L177
| Filter | Tier |
|---|---|
| **Watercolor** (AI, 12.2.0) | **[SMART] 1.50 pt/use** |
| Background Removal (AI, 11.0.0; interactive blue/red knob masking, Show Mask) | [FREE] |

**Artistic (11)** — L86–L88, L114–L116, L146, L148, L149, L181 + S4
| Filter | Tier |
|---|---|
| Anime Background (4.3.0) | [FREE] |
| Manga Background (4.3.0) | [FREE] |
| Chromatic Aberration (Color Shift / RGB Shift; Moving & Zooming variants) | [FREE] |
| Glitch | [FREE] |
| Noise | [FREE] |
| Retro Game (11.0.0) | [FREE] |
| Chrome | [FREE] |
| Bloom | [FREE] |
| Cross Filter | [FREE] |
| Sheer | [FREE] |
| **Oil Paint** (14.1.0; Strength, Posterize, Contrast, Smoothness, Edge Smoothness, Sharpness, Detail) | **[P]** (confirmed "Premium Feature / Pro Feature" in official release notes, S4) |

**Pixelate (7)** — L121–L127: Crystalize, Hexagonal Pixelate, Square Pixelate, Triangular Pixelate, Pointillize, Dots (Hexagonal), Dots (Square) — all [FREE].

**Transform (7)** — L94, L128–L131, L75, L117: Expansion, Fisheye Lens, Sphere Lens, Wave, Ripple, Twirl (Swirl), Polar Coordinates — all [FREE].

**Frame (2)** — L92, L76: Table, Blur Frame — [FREE].

**Movie (1)** — L165: Rain (animated filter for animation works) — [FREE].

**AI extra:** Auto Paint (5.0.0) — AI automatically colors loaded line drawings [FREE]. (S4 archive)

### 4.3 Premium filter summary
5 premium filters: **Tone Curve, Gradation Map, Levels Adjustment, Replace Color, Clouds** + **Oil Paint** (14.1.0). Smart (credit) filters: **Watercolor, Relief HQ**. (L26, L183, S4)

### 4.4 Adjustment Layers [PREMIUM] (L173; 10.1.0)
- Add Special Layer → Add Adjustment Layer → pick filter → non-destructive; **Readjust** parameters anytime; layer opacity = effect strength; hide toggle; affects all layers below.
- **14.0.0 added 15 filters as adjustment layers**: Chromatic Aberration (Moving), Chromatic Aberration (Zooming), Glitch, Hexagonal Pixelate, Square Pixelate, Triangular Pixelate, Dots (Hexagonal), Dots (Square), Expansion, Fisheye Lens, Sphere Lens, Wave, Ripple, Swirl, Polar Coordinates. (S4)
- Filter undo/redo added 13.1.0. (S4)

---

## 5. Canvas

| Feature | Tier | Detail |
|---|---|---|
| Max canvas size | [FREE] | **16,384 × 16,384 px** (device-dependent; since 10.0.0). **No premium canvas-size gate for still images** — the size paywall applies to *animation* only (§6) |
| dpi specification | [FREE] | Up to **600 dpi** (10.0.0). Presets e.g. A4 350 dpi = 2894×4093; A4 600 dpi = 4961×7016 (L41) |
| Size presets | [FREE] | 1:1, 3:4, 9:16, A4, B4, B5, postcard, Twitter header, etc. |
| Resize | [FREE] | Interpolation: Nearest Neighbor / Color Average / Bilinear (L77) |
| Change Canvas Size | [FREE] | Anchor origin selection (L39) |
| Trim | [FREE] | 14.1.0: **expansion beyond canvas, rotated trim, numeric input** (L40, S4) |
| Color Mode | [FREE] | **RGB / Grayscale (8-bit) / Black & White (1-bit)** (14.0.0; L178) |
| Rotate / flip view | [FREE] | Two-finger rotate; Invert Canvas Horizontally/Vertically (mirror check, L10) |
| Grid | [FREE] | 2 grids, intervals, colors, position (L171) |
| Reference Window | [FREE] | Reference + Canvas modes; eyedropper sampling (L166) |
| Zoom rendering | [FREE] | Smooth / Pixelated (L168) |
| Canvas-screen background color | **[PREMIUM]** | Custom color behind the canvas (L180) |
| Canvas Papers | [FREE] basic / **[PREMIUM]** premium papers | Texture applied to canvas (L163) |
| Background transparency | [FREE] | Transparent PNG export; Eraser Bucket (L13, L33) |

---

## 6. Animation (added 11.0.0, Sep 14, 2023)

| Feature | Tier | Detail |
|---|---|---|
| Frame-by-frame animation | [FREE] | Animation bar; add / duplicate / delete / reorder frames; per-frame **Duration** (L182) |
| Frame rate | [FREE] | Default **12 fps**; adjustable |
| Onion skin | [FREE] | Frame count, First/Last Opacity, tint color, past/future/both |
| Playback modes | [FREE] | **Loop / Ping-pong / One-shot** |
| Canvas size | **[FREE limited]** | Free: **2 small preset sizes only** (community-verified max **640×480**, e.g. 3:4 LD). **[PREMIUM]: any size incl. 1920×1080 Full HD** (official press release S6; Reddit S7) |
| Export | [FREE] | **MP4** (MOV/MP4 in Video Mode). **No native GIF export** |
| Watermark on video | [FREE] with watermark / **[PREMIUM]** to hide | Toggle in export settings |
| Frame count limit | [FREE] | No documented cap (device-dependent; unverified) |
| **Video Mode** (14.1.0) | [FREE] core | Timeline with **Drawing + Audio tracks**, clips, snapping, volume/mute; converts animation **irreversibly** to fixed **60 fps**; no ping-pong in Video Mode; **IPVZ** export for editable transfer (L210) |
| **Audio tracks** (14.1.0) | **[PREMIUM]** | Import from audio/video files; BGM/voice/SFX; audio is cut when posted to Online Gallery (L211, S4) |
| Rain filter | [FREE] | Movie-category animated filter |

---

## 7. Recording / timelapse, export, import

### 7.1 Timelapse recording [FREE]
- **Every artwork is automatically recorded** (full stroke history).
- Playback speeds: **×1 / ×2 / ×4 / ×8 / ×16 / ∞** (skip idle).
- Movie Types: **With Window / Without Window / View fixation**.
- Export **MOV / MP4**; ibis watermark on video — hiding it = **[PREMIUM]**.
- No in-app music for timelapse (users add music externally, e.g. YouTube).

### 7.2 History retrieval [FREE] (L188; "Extract History" 12.0.0)
- During timelapse playback: **"Save Artwork at This Point"** → exports an **editable IPV** of *any past state* of the artwork. Effectively unlimited, granular undo/version history tied to the recording.

### 7.3 Export formats

| Format | Tier | Notes |
|---|---|---|
| PNG (transparent) | [FREE] | L33, L206 |
| JPEG | [FREE] | L206 |
| **PSD — Preserved Layers** | [FREE] | From My Gallery; layer structure kept (L119) |
| PSD — Flattened | [FREE] | From canvas screen |
| **CMYK** (profile, rendering intent, black point compensation) | **[PREMIUM]** | 14.0.0 (L207) |
| Grayscale 8-bit / Monochrome 1-bit | [FREE] | 14.0.0 color modes (L178) |
| **AI Super-resolution ×2** | **[PREMIUM]** | 10.1.0 (L174) |
| **AI Disturbance** (anti-AI-training noise, anti-LoRA/DreamBooth) | **[PREMIUM]** | 12.1.0 (L192) |
| **Wacom Yuify micromark** (provenance) | [FREE] | 14.0.8 (S4) |
| IPV / IPVZ (proprietary project, full history) | [FREE] | IPVZ = animation/video project |
| Brush / palette QR codes | [FREE] | 14.0.0 |
| Animation MP4 / MOV | [FREE] small sizes / [PREMIUM] any size | §6 |
| Timelapse MOV / MP4 | [FREE] (watermark hide [PREMIUM]) | §7.1 |
| Transparent PNG for X/Twitter | [FREE] | L84 workaround guide |

### 7.4 Import formats

| Source | Tier | Notes |
|---|---|---|
| Photo library / camera | [FREE] | Standard |
| **PSD import** | [FREE] | Caveats below (L119) |
| IPV / IPVZ | [FREE] | Full editability incl. history |
| Share-to-app PNG/JPEG → new IPV | [FREE] | 13.1.13 |
| Drag & drop (Windows/Mac) | [FREE] | |
| Clipboard WEBP/BMP (iOS) | [FREE] | |
| **SVG / PDF** | **not supported** | No vector-document import |

**PSD import caveats (official, L119):** "Add" blend → Linear Dodge; "Invert" layer → Invert Color adjustment layer; Invert folders → Normal; Selection layers excluded; vector layers & screen tones rasterized; folder clipping lost when re-opened in Photoshop.

---

## 8. Monetization — exactly what is paid

### 8.1 Ads model [ADS] (L26, S5)
- Banner ads top/bottom of screens in ibis Paint X.
- **Video-ad brushes:** watch an ad → **4 hours** of use per view.
- **Original Brush Patterns:** ad-gated loads in X beyond the free allowance.
- **Ad Removal Upgrade ($15.99)** removes both permanently; **Online Gallery (website) may still show ads**.
- Paid ibisPaint app = same features, no ads. Premium membership also removes ads.

### 8.2 Premium feature list — official, verbatim-ish (L26, "as of August 2026")
1. 20GB of Cloud Storage capacity (free: 64MB)
2. No advertisements
3. Hiding Watermarks on the Video
4. Unlimited number of times to load Original Brush Patterns (free: up to 5)
5. Unlimited use of Vector tool (free: up to 1 hour per day)
6. Advanced Vector Features
7. Advanced Shape Tools
8. Some of the Special Pen tools
9. Tone Curve filter (Premium filter)
10. Gradation Map filter (Premium filter)
11. Levels Adjustment filter (Premium filter)
12. Replace Color filter (Premium filter)
13. Clouds filter (Premium filter)
14. Watercolor filter (Smart Features)
15. Premium Adjustment Layer
16. Smart Features (monthly Smart Credits)
17. Reordering artworks in My Gallery
18. Artworks Folder function
19. Temporary Storage for Deleted Artworks (30-day trash, 14.1.0)
20. Daily Ranking Selection function
21. Customizing background color of Canvas screen
22. Saving images with AI Super-resolution
23. AI Disturbance
24. Creating Animation works of any size
25. Adding Audio to Animation Artworks
26. 3D Materials (posing)
27. Premium materials / Premium fonts / Premium Canvas papers
28. Surrounding Fill / Surrounding Eraser
29. Creating multiple Color Palettes
30. CMYK export
31. Customizing Keyboard Shortcuts
(+ Oil Paint filter added as Premium/Pro in 14.1.0, S4)

### 8.3 Mobile tier comparison (L26)

| Capability | Free X | Ad Removal ($15.99) | Premium ($4.49/mo, $27.99/yr) |
|---|---|---|---|
| Usage time | Unlimited | Unlimited | Unlimited |
| Ads | Yes | No | No |
| Cloud storage | 64 MB | 64 MB | **20 GB** |
| Video watermark hide | No | No | Yes |
| Brush-pattern imports | 5 | 5 | Unlimited |
| Vector tool | 1 h/day | 1 h/day | Unlimited |
| All §8.2 premium features | No | No | Yes |
| Smart Features | Buy credits | Buy credits | Monthly credit refill + buy |

### 8.4 Windows / Mac tiers (L183)

| Capability | Demo Mode (free) | Pro Upgrade ($62.99 one-off) | Premium ($4.49/mo Win, $4.99/mo Mac) |
|---|---|---|---|
| Usage time | **1 h/day** | Unlimited | Unlimited |
| Cloud | 64 MB | 64 MB | 20 GB |
| Brush patterns | 5 | Unlimited | Unlimited |
| Watermark hide, Advanced Vector, Advanced Shape, some Special Pens, 5 Pro filters, Pro Adjustment Layer, gallery reorder/folders/trash/daily ranking, canvas bg color, AI Super-resolution, any-size animation, Surrounding Fill/Eraser, multiple palettes, CMYK, shortcut customization | No | **Yes** | Yes |
| Smart Features monthly credits, AI Disturbance, animation audio, 3D pose materials, premium materials/fonts/papers | No | No | **Yes** |

### 8.5 Smart Features / Smart Credits (L209)
- **Watercolor filter: 1.50 pt/use; Relief HQ filter: 1.00 pt/use.**
- **Premium Credits:** auto-recharged to a grant limit on the **1st of every month** for members (amount varies by country/store).
- **Paid Credits:** purchased packs, **never expire**. Premium credits consumed first.
- Non-members can use Smart Features by buying credits.

### 8.6 Cloud sync (9.2.0; L158)
ibisAccount-based sync of artworks across devices; **64 MB free / 20 GB Premium**; cross-platform Windows/Mac ↔ mobile.

### 8.7 What is NOT paid (parity baseline — all free)
All core drawing tools, 8 rulers, basic shapes, transform (3 modes), selection system, **unlimited layers**, 28 blend modes, ~70 filters, custom brush editor (77+ params), stabilizer, **16,384 px canvases**, 600 dpi, PSD import/export, PNG/JPEG export, timelapse + history retrieval, basic animation (small sizes), MP4 export, gestures, pressure curves, 19 languages. **Undo has no documented cap and no paywall.**

### 8.8 Purchase mechanics (L26, L183)
Restore Purchased Rights via store account; subscription shareable across devices on the same Apple/Google/Huawei/Microsoft account; **Premium rights NOT shared between X and paid app**; Huawei has no yearly plan; auto-renewal unless cancelled ≥24 h (Apple) / ≥48 h (Windows) before renewal.

---

## 9. UI / workflow, gestures, platforms

### 9.1 Phone vs tablet vs desktop
- **Phone:** compact toolbar; Tool Select position Left/Right/Popup (1–3 columns); fullscreen mode; no floating windows.
- **Tablet / PC:** **floating Layer window** (12.2.0) and **floating Color window** (14.0.0); keyboard shortcuts; right-click eyedropper. (L156, S4)
- **Desktop (Win/Mac):** same engine; Demo Mode 1 h/day free; drag & drop import. (L167, L183)

### 9.2 Gestures (L151) [FREE]

| Gesture | Action |
|---|---|
| Two-finger pan / pinch / rotate | Canvas navigation |
| **Two-finger tap** | Undo (toggleable) |
| **Three-finger tap** | Redo (toggleable) |
| Long-press canvas | Quick Eyedropper (delay configurable, L198) |
| Second finger touches during stroke | Cancels current stroke |
| Stylus hover | Crosshair option (L197); Apple Pencil hover support |

### 9.3 Keyboard shortcuts (L151, L167)
Defaults: **B** brush, **E** eraser, **Z+drag** zoom, **R+drag** rotate, **Ctrl+Alt+drag** brush size, **Shift+/** shortcut list, standard Ctrl+Z/Y etc. **Customizing shortcuts = [PREMIUM]** (14.0.0). New shortcuts added 14.1.0.

### 9.4 Stylus & input settings (L81, L199) [FREE]
Global pressure curve graph with editable knobs; touch offset; **palm rejection** setup; **Apple Pencil Pro barrel roll & squeeze** (13.0.0); cursor display options (improved 14.1.0); window theme; **ipcfg** settings backup/restore.

### 9.5 Gallery & community
My Gallery artwork management; **reordering [PREMIUM]**, **Artworks Folder [PREMIUM]**, **30-day Recently Deleted [PREMIUM]** (14.1.0), **Daily Ranking Selection [PREMIUM]**; Online Gallery posting (multi-page comics L157), brush/material/font downloads, QR sharing; ibisAccount (L200, L201, L172).

---

## 10. Recent additions (2025–2026) & version timeline

### 10.1 Recent releases in detail (S4 = official New Feature archive; dates from S8)

**Ver.13.0.0 — Mar 5, 2025**
Original Brush Patterns (custom pattern imports); Surrounding Fill / Surrounding Eraser [PREMIUM]; Apple Pencil hover / barrel roll / squeeze support.

**Ver.13.1.0 — May 26, 2025**
Vector Eraser; editable Bezier handles; Rounded Rectangle shape; filter undo/redo. (13.1.13: share-to-app PNG/JPEG → IPV.)

**Ver.14.0.0 — Mar 31, 2026** (major)
Multiple Color Palettes + palette/brush QR codes; brush category reorganization (Ink/Sketch/Watercolor/…); 8 new brushes (Impasto, Ink Bleed Pen, Sketch Pencil, Canvas Brush, Textured Marker Sq/Rect, Matte/Expressive Pastel); **CMYK / Grayscale 8-bit / Monochrome 1-bit** export; Speech Bubble + Thin Arrow shapes; Parallel/Concentric Gradation Pens; floating Color window; **per-brush pressure graphs**; Brush Lock; Layer Lock; **15 filters as adjustment layers**; keyboard-shortcut customization [PREMIUM]; blend-mode remakes (Hue/Saturation/Color/Hard Mix/Vivid Light); **"Prime" → "Premium" rename**.

**Ver.14.0.8 — Jul 28, 2026**
**Wacom Yuify** micromark provenance export.

**Ver.14.1.0 — Sep 7, 2026** (major)
New Stabilizer (Constant + Fast Strokes, legacy toggle); Improved Brush Stroke Drawing (**stroke prediction**); per-brush Stabilizer & Fade; **Audio tracks / Video Mode** (audio [PREMIUM]); **3D Materials** (pose [PREMIUM]); **Smart Shape** [PREMIUM]; **Relief HQ** [SMART]; new keyboard shortcuts; **Solo Mode** for layers; **Recently Deleted Artworks (30 days)** [PREMIUM]; **Oil Paint filter** [PREMIUM/Pro]; Trim expansion/rotation/numeric input; Transform undo/redo; improved cursor/button feedback; independent Shape tool; customizable ruler colors.

**Ver.14.1.5 — Nov 4, 2026** — current Google Play version (maintenance).

### 10.2 AI feature summary (no generative image AI)

| AI feature | Version | Tier |
|---|---|---|
| Auto Paint (AI coloring of line art) | 5.0.0 | [FREE] |
| AI Super-resolution ×2 | 10.1.0 | [PREMIUM] |
| Background Removal (interactive) | 11.0.0 | [FREE] |
| AI Disturbance (anti-AI-training noise) | 12.1.0 | [PREMIUM] |
| Watercolor (Smart) | 12.2.0 | [SMART] |
| Relief HQ (ray tracing, Smart) | 14.1.0 | [SMART] |
| Brush stroke prediction | 14.1.0 | [FREE] |
| Wacom Yuify provenance | 14.0.8 | [FREE] |

### 10.3 Historical timeline (S4 archive, S8 dates)

| Version | Key additions |
|---|---|
| 3.4.0 | Rulers, stabilizer, clipping |
| 3.6.0 | Screen tones |
| 3.7.0 | First 15 filters |
| 4.0.0 | Text tool, Material tool, MOV export |
| 4.1.0 | Symmetry rulers, alpha lock, dpi |
| 4.2.0 | Frame Divider, Perspective/Mesh Form |
| 4.3.0 | Anime/Manga Background filters |
| 5.0.0 | **Auto Paint (AI)** |
| 5.1.0 | Fonts, Real Time stabilizer |
| 5.5.0 | **Layer limit removed**; 2/3-finger undo/redo |
| 6.0.0 | **Custom Brush (77 parameters)** |
| 7.0.0 | Layer folders, Relief filter |
| 8.0.0 | Special Pens |
| 9.2.0 | Cloud storage |
| 9.4.0 | Reference Window |
| 10.0.0 | 600 dpi, **16,384 px max canvas** |
| 10.1.0 | AI Super-resolution, Adjustment Layers |
| 11.0.0 (Sep 14, 2023) | **Animation**, Background Removal, Spin Blur, Retro Game |
| 12.0.0 (Mar 13, 2024) | **Vector Layer**, Extract History |
| 12.1.0 (May 7, 2024) | AI Disturbance |
| 12.2.0 (Sep 5, 2024) | Folder upgrades, floating Layer window, Watercolor filter, Contents Layer Selection |
| 13.0.0 (Mar 5, 2025) | Original Brush Patterns, Surrounding Fill/Eraser, Pencil Pro support |
| 13.1.0 (May 26, 2025) | Vector Eraser, Bezier handles, Rounded Rectangle, filter undo |
| 14.0.0 (Mar 31, 2026) | See §10.1 |
| 14.0.8 (Jul 28, 2026) | Wacom Yuify |
| 14.1.0 (Sep 7, 2026) | See §10.1 |

---

## 11. Verification notes & source conflicts

| Item | Conflict | Resolution used |
|---|---|---|
| Blend modes | Official lecture L83 lists **28**; stores market **27** | Use 28 (enumerated, authoritative) |
| Filter count | Lectures enumerate **76 (+Oil Paint = 77)**; stores claim **86**; about.jsp **80+** | Use 77 enumerated; marketing likely counts sub-variants |
| Brush count | Stores (Nov 2026): **130,000+**; about.jsp: **47,000+** | 130k+ includes community brushes; built-in count unpublished |
| Free animation size | Official press release confirms Premium Full HD; free cap **640×480 / 2 presets** from community (Reddit S7, guides) | Marked community-verified |
| "Some Special Pen tools" premium | Official list never names which | Unverified split; implement all for parity |
| Stabilizer numeric range | Official docs: OFF→max only; 0–10 scale community-reported | Noted as such |
| Undo cap | No documented limit anywhere | Treated as effectively unlimited (history-based) |
| Oil Paint tier | Confirmed **[PREMIUM]/Pro** via official 14.1.0 release notes ("Premium Feature / Pro Feature") | Resolved |
| Adjustment Layer tier | Lecture L173 doesn't mention paywall, but official premium lists name "Premium Adjustment Layer" (mobile & desktop) | Treated [PREMIUM] |
| English Wikipedia | No en article (404); ms.wikipedia exists | Official sources used instead |

---

## Appendix A — Official lecture sources (L<n>)
URL pattern: `https://ibispaint.com/lecture/index.jsp?no=<n>&lang=en`

| L# | Title |
|---|---|
| L04 | Toolbar and Tool Selection |
| L10 | Check by Reflecting Horizontally |
| L13 | Make background transparent with Eraser Bucket |
| L24 | Layer: Selection Layer |
| L26 | **Premium Membership / Ad Removal Upgrade (iPhone/iPad, Android)** — premium list + tier table |
| L29 | Layer: Screen Tone |
| L30 / L31 | Clipping / Alpha Lock |
| L32 / L33 / L34 | Save Layer as Transparent PNG / Save canvas Transparent PNG / Naming layers |
| L37 / L38 / L39 / L40 / L41 | Text / Frame Divider / Canvas Size / Trim / dpi |
| L42 | Material tool |
| L43–L48, L89, L90 | Rulers: Straight, Circular, Elliptical, Radial, Mirror, Kaleidoscope, Array, Perspective Array |
| L50 | **Stabilizer** |
| L52 | Cut, Copy, Paste |
| L53–L61, L99, L100, L142, L147, L159, L160, L179 | Adjust Color filters |
| L62–L65, L111, L112, L120, L176 | Blur filters |
| L66–L71, L101, L113, L134, L136, L143, L144, L150, L161, L164, L213 | Style filters (incl. Relief HQ) |
| L72–L74, L97, L98, L102, L145 | Draw filters |
| L75, L94, L117, L128–L131 | Transform filters |
| L76, L92 | Frame filters |
| L77 | Resize |
| L81 | Settings window details |
| L82 | Bucket tool details |
| L83 | **Blend mode details (28 modes)** |
| L84 | Upload transparent PNG to X |
| L85 | Clipping |
| L86–L88, L114–L116, L146, L148, L149, L181 | Artistic filters |
| L95 / L96 | Rasterize / Add Layer from Canvas |
| L103 / L193 | Rearrange artworks / Artworks Folder |
| L104 / L137 / L152 / L155 / L175 / L200 / L201 | Custom brush / brush export-import / install-export / release / search / Original Brush Patterns / edit brush shape |
| L118 | **Details of Brush Parameters** |
| L119 | **Importing and exporting Photoshop files (PSD)** |
| L121–L127 | Pixelate filters |
| L135 / L153 | Layer Folders / Move-Transform Folder |
| L138–L141 | Special: Liquify / Lasso Fill / Lasso Eraser / Copy Pen |
| L151 / L167 | Gestures & shortcuts (iOS/Android / Windows) |
| L154 | Transform tool details |
| L156 | **Layer Window Details** |
| L157 | Multi-page comic posting |
| L158 | Cloud sync |
| L162 / L169 | Color Range / Expand-Contract selection |
| L163 | Canvas Papers |
| L165 | Rain (Movie filter) |
| L166 | Reference Window |
| L168 | View Menu details |
| L170 | Manga manuscript for printing |
| L171 | Grid |
| L173 | **Adjustment Layer** |
| L174 / L192 | AI Super-resolution / AI Disturbance |
| L177 / L194 | Background Removal / Watercolor |
| L178 | Canvas Color Mode |
| L180 | Canvas background color |
| L182 / L210 / L211 | Create animation / Video Mode / Audio Tracks |
| L183 | **Premium Membership / Pro Upgrade (Windows, Mac)** |
| L188 | Save past state as IPV (history retrieval) |
| L191 | Vector Layer |
| L195 | Contents Layer Selection |
| L196 | Surrounding Fill / Surrounding Eraser |
| L197 / L198 / L199 | Stylus crosshair / Quick Eyedropper delay / Palm Rejection |
| L200 | ibisAccount |
| L206 / L207 | Export Artwork / Export CMYK |
| L209 | **Smart Features and Smart Credits** |
| L214 | Shape Tool |

## Appendix B — Other sources (S<n>)

| S# | Source | URL |
|---|---|---|
| S1 | Official feature overview (counts, 120 fps, tools) | https://ibispaint.com/about.jsp |
| S2 | App Store — ibis Paint X (130,000+ brushes, 86 filters, 27 blend modes, 14.1.x release notes) | https://apps.apple.com/us/app/ibis-paint-x/id450722833 |
| S3 | Google Play — ibis Paint X (14.1.5, Nov 4, 2026) | https://play.google.com/store/apps/details?id=jp.ne.ibis.ibispaintx.app |
| S4 | Official New Feature archive (Ver.3.2.0 → 14.1.0, per-feature tier labels) | https://ibispaint.com/newFeature.jsp?lang=en |
| S5 | Official FAQ (entries q/27, q/36, q/40, q/47, q/55, q/61, q/62, q/146, q/153) | https://ssl.ibis.ne.jp/faq/11/ibisPaintforiPad/?lang=en (e.g. https://ssl.ibis.ne.jp/faq/11/ibisPaintforiPad/q/27/?lang=en) |
| S6 | Official animation press release (Premium Full HD) | https://ibis.ne.jp/20230929-animation/ |
| S7 | Reddit — free animation limited to 640×480 | https://www.reddit.com/r/Ibispaintx/comments/16i73uy/new_animation_feature_only_allows_640x480_for/ |
| S8 | Official version history & rights (release dates) | https://ibispaint.com/historyAndRights.jsp |
| S9 | Reddit — desktop 1 h/day limit | https://www.reddit.com/r/Ibispaintx/comments/1hd6uuy/ibis_paint_on_pc_limits_you_to_one_hour_per_day/ |
| S10 | Reddit — X vs paid app differences | https://www.reddit.com/r/Ibispaintx/comments/w153jg/whats_the_difference_between_ibispaint_ibispaint/ |

---

## 12. Parity implications for PixStudio (brief)

Hardest / most distinctive items to replicate, all of which must be **free** in PixStudio:
1. **Stroke-history architecture** (IPV equivalent): automatic timelapse + "save any past state as editable project" — requires recording every stroke, not just pixels.
2. **Brush engine depth**: 8 parameter tabs / 77+ parameters, per-brush pressure graphs, dual Real-Time stabilizer + stroke prediction, texture/jitter/type (watercolor mixing) systems.
3. **Full PSD round-trip** (preserved layers export + import with documented blend-mode mappings).
4. **28 blend modes + Screen Tone layer mode**, unlimited layers, adjustment layers (15+ filters non-destructive).
5. **77 filters** incl. AI-style Watercolor/Relief HQ (can be local algorithms instead of credits), Background Removal, Auto Paint.
6. **Animation with any-size export** (incl. 1080p MP4), onion skin, Video Mode timeline with audio — no GIF needed to match ibis, but GIF would exceed it.
7. **8 rulers incl. Perspective Array**, mesh/perspective transform with 6 interpolations, Smart Shape.
8. **3D material posing**, vector layers with bezier editing, CMYK export, AI Super-resolution — premium differentiators that PixStudio gives away free.
9. UX parity: 2/3-finger undo/redo, quick eyedropper, floating windows on tablet, palm rejection, barrel-roll support, 19 languages.