# PixStudio — Dependency & Toolchain Research

**Date:** 2026-11-12 · **Targets:** Android + Windows desktop · **Status:** research only, no code changes
**Environment verified locally:** Flutter 3.47.4 stable / Dart 3.13.3 (`C:\flutter`), Android SDK (`C:\Users\theay\AppData\Local\Android\sdk`), Visual Studio 2022 **BuildTools** 17.14.41 with C++ tools.
All package versions below were verified on pub.dev on 2026-11-12. Toolchain values were cross-checked against the local Flutter SDK source (`packages/flutter_tools/gradle/src/main/kotlin/FlutterExtension.kt`), the generated project template (`android/settings.gradle.kts`, gradle wrapper), and the official Flutter 3.47 announcement.

---

## 1. READY-TO-PASTE pubspec.yaml block

```yaml
environment:
  sdk: ^3.13.3

dependencies:
  flutter:
    sdk: flutter
  cupertino_icons: ^1.0.8          # already in scaffold; harmless

  # --- Files, storage, settings ---
  path_provider: ^2.1.6            # flutter.dev; Android + Windows
  shared_preferences: ^2.5.6       # flutter.dev; prefer SharedPreferencesAsync API
  file_picker: ^13.3.3             # WARNING: v13 static API, see §4.2

  # --- Pure-Dart image/archive (isolate-safe, no platform channels) ---
  image: ^4.12.0                   # decode/encode PNG/JPEG/GIF; GifEncoder animates
  archive: ^4.6.0                  # zip project bundles; v4 renames, see §4.4

  # --- Windows desktop only (NO Android impl — guard with Platform.isWindows) ---
  window_manager: ^0.6.0           # requires Flutter 3.47+; new API, see §4.3
  screen_retriever: ^0.3.1         # monitor sizes/positions for window placement

  # --- Utilities ---
  uuid: ^4.6.0                     # pure Dart; layer/document IDs
  vector_math: ^2.4.4              # pure Dart; brush/geometry math
  url_launcher: ^6.3.3             # Android minSdk 24+, Windows 10+
  share_plus: ^13.3.1              # SharePlus.instance.share(ShareParams(...))
  package_info_plus: ^10.2.2       # needs Flutter >=3.38.1 (OK)
  device_info_plus: ^13.3.0        # needs Flutter >=3.38.1 / Dart >=3.10 (OK)

  # --- Optional: intentionally NOT included (see §5) ---
  # flutter_svg: ^2.3.4            # only if you render SVG assets; now flutter.dev-maintained
  # permission_handler: ^13.0.2    # NOT needed: SAF picker/save requires no runtime permissions
  # google_fonts: ^9.0.0           # skip: fetches over HTTP at runtime; bundle TTFs instead (§6)
  # psdkit: ^0.6.3                 # PSD read/write candidate but days old; evaluate later (§5.4)

dev_dependencies:
  flutter_test:
    sdk: flutter
  flutter_lints: ^6.0.0            # current latest (verified 2026-11-12)
```

Font asset section (after downloading TTFs per §6):

```yaml
flutter:
  uses-material-design: true
  fonts:
    - family: Manrope
      fonts:
        - asset: assets/fonts/Manrope[wght].ttf
    - family: Sora
      fonts:
        - asset: assets/fonts/Sora[wght].ttf
    - family: SpaceGrotesk
      fonts:
        - asset: assets/fonts/SpaceGrotesk[wght].ttf
```

One variable TTF per family is enough: since Flutter 3.41, `TextStyle.fontWeight` drives the `wght` axis directly (no `FontVariation` needed). Do not add per-weight asset entries for variable fonts.

---

## 2. Verified package matrix (pub.dev, 2026-11-12)

| Package | Latest stable | Published | Publisher / maintainer | Android | Windows | Notes |
|---|---|---|---|---|---|---|
| path_provider | **2.1.6** | ~4 months ago | flutter.dev | yes | yes | `getApplicationDocumentsDirectory()` / `getApplicationSupportDirectory()` work on both; `getExternalStorageDirectory()` is Android-only |
| shared_preferences | **2.5.6** | 36 days ago | flutter.dev | yes | yes | Use `SharedPreferencesAsync`/`SharedPreferencesWithCache` (legacy `SharedPreferences.getInstance` still works) |
| file_picker | **13.3.3** | ~2 days ago | miguelpruivo (federated) | yes | yes | **Major API overhaul v11–v13** — §4.2 |
| image | **4.12.0** | 31 days ago | brendan-duncan | pure Dart | pure Dart | v4 API; `GifEncoder` supports animation (delay/repeat); WebP encode added in 4.x |
| archive | **4.6.0** | 10 days ago | brendan-duncan | pure Dart | pure Dart | v4 renames — §4.4 (GitHub master shows unreleased 4.7.0; pub.dev stable is 4.6.0) |
| window_manager | **0.6.0** | 10 days ago | leanflutter.dev | **no** | yes | Rebuilt on nativeapi C++ core; requires Flutter 3.47/Dart 3.13; legacy API via `legacy.dart` — §4.3 |
| uuid | **4.6.0** | ~3 months ago | Dart team | pure Dart | pure Dart | v4 API (`Uuid().v4()`) stable |
| vector_math | **2.4.4** | 15 days ago | flutter.dev | pure Dart | pure Dart | Vector2/3/4, Matrix4 — fine for brush geometry |
| url_launcher | **6.3.3** | 40 days ago | flutter.dev | yes (SDK 24+) | yes (Win 10+) | matches Flutter minSdk 24 |
| share_plus | **13.3.1** | 41 days ago | fluttercommunity.dev | yes | yes | `SharePlus.instance.share(ShareParams(files:[XFile(path)]))` |
| package_info_plus | **10.2.2** | 41 days ago | fluttercommunity.dev | yes | yes | Flutter >=3.38.1 |
| device_info_plus | **13.3.0** | 41 days ago | fluttercommunity.dev | yes | yes | Flutter >=3.38.1, Dart >=3.10 |
| flutter_svg | **2.3.4** | hours ago | **flutter.dev** (transferred) | yes | yes | Optional; uses vector_graphics; actively maintained |
| google_fonts | **9.0.0** | 44 days ago | material-foundation | yes | yes | Needs Flutter 3.47/Dart 3.13; adds `GoogleFontsLite`; still HTTP-fetches at runtime → **skip for offline app** |
| permission_handler | **13.0.2** | ~2 months ago | baseflow | yes | nominal | **Not needed** for SAF-based pick/save; Windows impl is limited/no-op-ish |
| screen_retriever | **0.3.1** | 10 days ago | leanflutter.dev | **no** | yes | Desktop-only; guard calls |
| flutter_lints | **6.0.0** | ~17 months ago | flutter.dev | dev | dev | Current latest; already in scaffold |
| psd_sdk | 0.2.3 | **15 months ago** | nexo-tech | pure Dart | pure Dart | Reads PSD; "limited export"; 11 likes / 150 pts / 127 downloads → **skip** |
| psdkit | 0.6.3 | **4 days ago** | focale-editor.app | pure Dart | pure Dart | PSD/PSB/layered-TIFF read **and write**, MIT; 160 pts / 1.4k downloads / 1 like → too new to pin for v1 |
| dart_psd | — | — | — | — | — | **Does not exist on pub.dev** (no such package found) |

---

## 3. Flutter 3.47 toolchain requirements (verified)

### Android
Values confirmed in local SDK `C:\flutter\packages\flutter_tools\gradle\src\main\kotlin\FlutterExtension.kt` and the generated template:

| Item | Value | Source |
|---|---|---|
| compileSdk | **36** (`flutter.compileSdkVersion`) | FlutterExtension.kt:23 |
| targetSdk | **36** (`flutter.targetSdkVersion`) | FlutterExtension.kt:34 |
| minSdk | **24** (`flutter.minSdkVersion`) | FlutterExtension.kt:26 |
| NDK default | **28.2.13676358** (`flutter.ndkVersion`) | FlutterExtension.kt:42 |
| AGP | **9.1.0** | template `android/settings.gradle.kts` + 3.47 blog |
| Kotlin Gradle Plugin | **2.4.0** | template + blog |
| Gradle | **9.3.1** | `gradle-wrapper.properties` + blog |
| JDK | **17 minimum** (template sets `JavaVersion.VERSION_17` / `JvmTarget.JVM_17`) | blog + template |

- Gradle 9.3.1 executes on **JVM 17–25** (official compatibility matrix). The local Android Studio bundled JBR is **OpenJDK 25.0.3** → compatible; Flutter uses it by default. No need to install a separate JDK 17; if a plugin misbehaves on 25, point `flutter config --jdk-dir` at a JDK 17/21.
- **Known bug:** Flutter 3.47.2 + AGP 9.1.0 crashed with `ClassCastException` (`ApplicationExtensionImpl` → `AbstractAppExtension`), flutter/flutter#192111 — **fixed in 3.47.3**. We are on **3.47.4**, so the template's AGP 9.1.0 / Gradle 9.3.1 combination is safe. Do **not** preemptively downgrade to AGP 8.x.
- Keep `compileSdk = flutter.compileSdkVersion` etc. in `app/build.gradle.kts` (already the case). If a plugin demands a newer NDK, Flutter prints the required version; override `ndkVersion` only then.

### Windows
- Requirement: **Visual Studio 2022** with the **"Desktop development with C++"** workload (`Microsoft.VisualStudio.Workload.NativeDesktop`); VS BuildTools with the **VCTools** workload is accepted for command-line builds.
- **This machine:** VS2022 **BuildTools 17.14.41** at `C:\Program Files (x86)\Microsoft Visual Studio\2022\BuildTools` — verified via vswhere: `Microsoft.VisualStudio.Workload.VCTools`, `Microsoft.VisualStudio.Component.VC.Tools.x86.x64`, `Microsoft.VisualStudio.Component.VC.CMake.Project` all present. MSVC **14.44.35207**, bundled **CMake 3.31.6-msvc6**, **Ninja 1.12.1**, MSBuild present. `flutter doctor` should pass the VS check.
- Flutter's Windows template requires **CMake ≥ 3.14** (`windows/CMakeLists.txt`: `cmake_minimum_required(VERSION 3.14)`, policy range `3.14...3.25`) — bundled 3.31.6 satisfies it. No separate CMake install needed.
- Target OS: Windows 10+ (url_launcher and Flutter desktop baseline).

---

## 4. Breaking changes & current APIs

### 4.1 image v4 (vs v3) — pin ^4.12.0
- v4.0.0 was a **major API modernization**; HDR and animation were merged into the single `Image` class (frames live on `Image`, `frameDuration`/`frameIndex`/`loopCount` params).
- **`Image.memory` does NOT exist in package:image** (that name belongs to Flutter's `dart:ui` widget). Constructors: `Image`, `Image.empty`, `Image.from`, `Image.fromBytes`, `Image.fromResized`.
- `Image.fromBytes` is now **all-named** and takes a **`ByteBuffer`** (not `Uint8List`):
  ```dart
  final img = Image.fromBytes(width: w, height: h, bytes: rgba.buffer, numChannels: 4);
  ```
- Decode encoded bytes: `img.decodeImage(bytes)` / `decodePng` / `decodeGif` (animated GIF decodes to multi-frame `Image`).
- `encodePng` verified signature: `Uint8List encodePng(Image image, {bool singleFrame = false, int level = 6, PngFilter filter = PngFilter.paeth, PngCicpData? cicpData})`.
- **`GifEncoder` animation confirmed**: constructor takes `delay`, `repeat`, `samplingFactor`; `addFrame(image)` per frame (per-frame timing via `Image.frameDuration`); `finish()` → `Uint8List`. `repeat: 0` = infinite loop.
- 4.x since 4.0: WebP encoding, linear blending, dithering, EXIF fixes, decode security limits for untrusted images; min Dart lowered to 3.0 (4.5.2). Pure Dart → safe inside `Isolate.run`/`compute`.

### 4.2 file_picker v13 (vs v8) — pin ^13.3.3 — BIGGEST migration risk
Verified against dartdoc + repo README (`packages/file_picker/README.md`):
- **`FilePicker.platform` is GONE.** v11 replaced the instance accessor with **static methods**; v12 made the package federated.
- `pickFiles` current signature (verified):
  ```dart
  static Future<List<PlatformFile>> pickFiles({
    String? dialogTitle, String? initialDirectory,
    FileType type = FileType.any, List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading, int compressionQuality = 0,
    AndroidOptions androidOptions, DarwinOptions darwinOptions,
    WindowsOptions windowsOptions, LinuxOptions linuxOptions, WebOptions webOptions,
  })
  ```
  - Returns a **plain `List<PlatformFile>`** (no more `FilePickerResult`); **empty list on cancel** (platform interface contract).
  - **No top-level `allowMultiple`** anymore — multi-select/platform behavior moved into the per-platform options objects (`androidOptions`, `windowsOptions`, …); check their dartdoc when implementing.
  - `withData`/`withReadStream` deprecated/removed (v12).
- **`PlatformFile` no longer has `.bytes` or `.size` fields.** It exposes `name`, `path`, `extension`, `uri`, `xFile` (cross_file `XFile`), `length()` → `Future<int?>` (v13 change). Read content with **`await file.readAsBytes()`** (or `file.xFile.readAsUint8List()`).
- `saveFile` current signature (verified):
  ```dart
  static Future<Uri?> saveFile({
    required String fileName, required Uint8List bytes,
    String mimeType = 'application/octet-stream',
    String? dialogTitle, String? initialDirectory,
    @Deprecated(...) FileType type, @Deprecated(...) List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileSaving,
    WindowsOptions windowsOptions, LinuxOptions linuxOptions, WebOptions webOptions,
  })
  ```
  - **`fileName` AND `bytes` are required** — you must encode the PNG/GIF first, then hand bytes to the dialog. Returns **`Uri?`** (null on cancel), not a `String?` path. `type`/`allowedExtensions` are deprecated no-ops.
- Android: SAF/photo-picker based → **no runtime storage permissions needed** for open or export. Windows: native IFileSaveDialog, writes the supplied bytes.
- v10 note: `compressionQuality` defaults to 0 (no recompression) — good for lossless import.

### 4.3 window_manager 0.6.0 — pin ^0.6.0
- Rebuilt on the **nativeapi C++ core**; **requires Flutter 3.47 / Dart 3.13** (matches our SDK exactly).
- New API: window object instead of singleton:
  ```dart
  final window = WindowManager.instance.getCurrent()!;
  window.title = 'PixStudio';
  window.setSize(const Size(1280, 800));
  window.center(); window.show(); window.focus();
  ```
- **Legacy 0.5.x singleton API** (`windowManager.ensureInitialized()`, `waitUntilReadyToShow`, `setTitle`, …) still available via **`import 'package:window_manager/legacy.dart';`** — deprecated but functional; useful as a fallback while migrating.
- Platforms: **Windows, macOS, Linux only — no Android**. Guard every call (`if (Platform.isWindows) { … }`) or isolate desktop bootstrap behind a conditional import.
- `screen_retriever` 0.3.1 (same maintainer) is likewise desktop-only; use it for monitor bounds when restoring window placement.

### 4.4 archive v4 (vs v3) — pin ^4.6.0
Verified 4.0.0 changelog: `decodeBuffer` → **`decodeStream`** on decoder classes; `InputStream` → **`InputMemoryStream`**; `OutputStream` → **`OutputMemoryStream`**. `ZipDecoder().decodeBytes(...)` / `ZipEncoder().encode(...)` / `ArchiveFile` flow remains the standard path for zipping project bundles. Pure Dart, isolate-safe.

### 4.5 google_fonts 9.0.0 / variable fonts
- 9.0.0 requires Flutter 3.47/Dart 3.13 and adds `GoogleFontsLite` (tree-shaking); 7.x added WOFF2. **Runtime HTTP fetching remains the default** → unsuitable for an offline-first app unless fully pre-bundled.
- **Recommendation: skip google_fonts entirely.** Bundle TTFs (§6). Since **Flutter 3.41** (breaking change "FontWeight also controls the weight attribute of variable fonts"), `TextStyle.fontWeight` maps to the `wght` axis automatically; `FontWeight` accepts 1–1000; `FontWeight.index` is deprecated (use `.value`).

---

## 5. Architecture decisions & heavy-dependency advice

### 5.1 Write our own drawing core — YES, avoid heavy deps
- **HSV color wheel, brush engine, flood fill**: implement with `CustomPainter` + `dart:ui` (`Canvas`, `Path`, `Image`/`Picture`) and `vector_math`. No color-picker/painting packages needed — they add UI opinions, platform channels, and maintenance risk without saving meaningful work.
- **Isolates**: run flood fill (scanline over a `Uint32List` pixel buffer), brush stroke rasterization, and PNG/GIF encoding via `Isolate.run` / `compute`. `image` and `archive` are **pure Dart with no platform channels** → ideal isolate citizens. Transfer big buffers as `Uint8List` (consider `TransferableTypedData` for zero-copy on large canvases).
- Keep the native plugin surface minimal: every plugin adds Android (Gradle/AGP/NDK) and Windows (CMake/MSVC) build risk. The 13 pinned packages above are all mainstream, actively published, and verified on both targets (except the two desktop-only window plugins, which are guarded).

### 5.2 permission_handler — NOT needed for Android export
- `file_picker.saveFile` uses the **Storage Access Framework**; `pickFiles` uses SAF / the Android 13+ photo picker. **Neither requires runtime permissions** (confirmed in permission_handler's own docs: SAF/photo picker need no permission; `READ_MEDIA_*` only for direct media-store access).
- Add `permission_handler` later **only** if we build a custom gallery browser or need `MANAGE_EXTERNAL_STORAGE` (Play Store policy risk). Windows implementation is nominal — desktop file dialogs never need it.

### 5.3 flutter_svg — optional, not required
- Not needed for the drawing core. Include **only** if UI assets ship as SVG. It is healthy (2.3.4, published within hours of this research, now maintained by **flutter.dev**, all platforms incl. Windows). Material Icons + `CustomPainter` cover the rest.

### 5.4 PSD support — skip for v1
- **psd_sdk 0.2.3** (github.com/nexo-tech/psd_sdk): last publish **15 months ago**, read-focused with "limited export functionality", tiny adoption (11 likes / 127 downloads) → effectively stagnant, **skip**.
- **dart_psd**: no such package on pub.dev.
- **psdkit 0.6.3** (focale-editor.app, MIT): pure-Dart **PSD + PSB + layered TIFF read/write**, published **4 days ago**, 160 pub points / 1.4k downloads. Genuinely promising and the only maintained full read/write option found — but too new (1 like, no track record) to pin in v1. If PSD is a roadmap item, prototype against it behind an interface and re-evaluate in a few months.

---

## 6. Offline font bundling (google/fonts GitHub)

**Raw URL pattern (verified via GitHub contents API on 2026-11-12):**
`https://raw.githubusercontent.com/google/fonts/main/ofl/<family-dir>/<FontName>%5Bwght%5D.ttf`
(`%5B` / `%5D` are URL-encoded `[` / `]`; branch is `main`.)

All three requested families are **variable weight fonts** in the repo (no static folders):

| Family | Verified download URL |
|---|---|
| Manrope | `https://raw.githubusercontent.com/google/fonts/main/ofl/manrope/Manrope%5Bwght%5D.ttf` |
| Sora | `https://raw.githubusercontent.com/google/fonts/main/ofl/sora/Sora%5Bwght%5D.ttf` |
| Space Grotesk | `https://raw.githubusercontent.com/google/fonts/main/ofl/spacegrotesk/SpaceGrotesk%5Bwght%5D.ttf` |

- License: **SIL Open Font License** — each directory contains `OFL.txt`; bundle it with the app (e.g. `assets/fonts/OFL-<family>.txt`) and keep copyright notices.
- Save as `assets/fonts/Manrope[wght].ttf` etc., register per §1 (single asset per family; `fontWeight` selects the axis on Flutter 3.41+).
- Alternative if static instances are ever wanted: the fonts.google.com "Download family" zip, but the repo variable TTFs are sufficient and canonical.

---

## 7. Compatibility warnings (read before coding)

1. **file_picker v13 ≠ v8 tutorials.** `FilePicker.platform` removed → static `FilePicker.pickFiles()/saveFile()`. `pickFiles` → `List<PlatformFile>` (empty = cancel). `PlatformFile.bytes` gone → `await readAsBytes()`; `length()` is async. `saveFile` **requires `fileName` + `bytes`** and returns `Uri?`. No top-level `allowMultiple`. Most blog/StackOverflow snippets (v5–v8) will not compile.
2. **window_manager 0.6.0 is a rewrite** (nativeapi core, needs Flutter 3.47 — we match). Old singleton code must import `package:window_manager/legacy.dart` or migrate to `WindowManager.instance.getCurrent()`. **No Android implementation** — guard calls; same for `screen_retriever`.
3. **image v4**: no `Image.memory` constructor; `Image.fromBytes` takes named params + `ByteBuffer`; use `decodeImage`/`encodePng`; `GifEncoder` animation works (`delay`, `repeat`, `addFrame`, `finish()` → `Uint8List`).
4. **archive v4** renames: `InputMemoryStream`/`OutputMemoryStream`/`decodeStream` (v3 names won't compile).
5. **AGP 9.1.0 + Flutter 3.47.2** had a fatal `ClassCastException` (flutter/flutter#192111) — fixed in 3.47.3; **3.47.4 (installed) is safe**. Keep template AGP 9.1.0 / Gradle 9.3.1 / KGP 2.4.0.
6. **JDK**: 17 minimum; Gradle 9.3.1 supports JVM 17–25; local Android Studio JBR is 25.0.3 → fine. Java/Kotlin compile targets stay at 17.
7. **NDK default 28.2.13676358**; a plugin requiring higher will fail the build with an explicit message — bump `ndkVersion` then, not preemptively.
8. **google_fonts** fetches at runtime → excluded; bundle variable TTFs. On Flutter 3.41+ `fontWeight` drives `wght` (visual change vs older Flutter; `FontWeight.index` deprecated).
9. **permission_handler** excluded — SAF export/pick needs no permissions; adding it later triggers Play Store permission-declaration obligations.
10. **PSD**: psd_sdk stagnant (skip), dart_psd nonexistent, psdkit too new to pin — defer PSD or prototype behind an interface.
11. `flutter_svg` 2.3.4 and `file_picker` 13.3.3 were published within hours/days of this research — versions are current but re-run `flutter pub outdated` before locking; `^` ranges will absorb patch fixes.

---

## 8. Sources

**pub.dev package pages (versions/platforms/publishers, fetched 2026-11-12):**
- https://pub.dev/packages/path_provider · https://pub.dev/packages/shared_preferences · https://pub.dev/packages/file_picker · https://pub.dev/packages/image · https://pub.dev/packages/archive · https://pub.dev/packages/window_manager · https://pub.dev/packages/uuid · https://pub.dev/packages/vector_math · https://pub.dev/packages/url_launcher · https://pub.dev/packages/share_plus · https://pub.dev/packages/package_info_plus · https://pub.dev/packages/device_info_plus · https://pub.dev/packages/flutter_svg · https://pub.dev/packages/google_fonts · https://pub.dev/packages/permission_handler · https://pub.dev/packages/screen_retriever · https://pub.dev/packages/flutter_lints · https://pub.dev/packages/psd_sdk · https://pub.dev/packages/psdkit

**Changelogs / API docs:**
- https://pub.dev/packages/image/changelog · https://raw.githubusercontent.com/brendan-duncan/image/main/CHANGELOG.md · https://pub.dev/documentation/image/latest/image/Image-class.html · https://pub.dev/documentation/image/latest/image/Image/Image.fromBytes.html · https://pub.dev/documentation/image/latest/image/encodePng.html · https://pub.dev/documentation/image/latest/image/GifEncoder-class.html
- https://pub.dev/packages/file_picker/changelog · https://pub.dev/documentation/file_picker/latest/file_picker/FilePicker-class.html · https://pub.dev/documentation/file_picker/latest/file_picker/FilePicker/pickFiles.html · https://pub.dev/documentation/file_picker/latest/file_picker/FilePicker/saveFile.html · https://pub.dev/documentation/file_picker/latest/file_picker/PlatformFile-class.html · https://pub.dev/documentation/file_picker_platform_interface/latest/file_picker_platform_interface/FilePickerPlatform/pickFiles.html · https://github.com/miguelpruivo/flutter_file_picker (README: `packages/file_picker/README.md`)
- https://pub.dev/packages/window_manager/changelog · https://raw.githubusercontent.com/leanflutter/window_manager/main/README.md
- https://raw.githubusercontent.com/brendan-duncan/archive/master/CHANGELOG.md · https://pub.dev/packages/archive/changelog · https://pub.dev/packages/google_fonts/changelog

**Flutter toolchain:**
- https://flutter.dev/blog/whats-new-in-flutter-3-47 (verified versions: Java 17, KGP 2.4.0, AGP 9.1.0, Gradle 9.3.1, compileSdk/targetSdk 36, minSdk 24)
- https://github.com/flutter/flutter/issues/192111 (AGP 9.1.0 ClassCastException on 3.47.2, fixed 3.47.3)
- https://docs.gradle.org/9.3.1/userguide/compatibility.html (JVM 17–25; Java 25 supported since Gradle 9.1.0)
- https://docs.flutter.dev/platform-integration/windows/setup ("Desktop development with C++" workload)
- https://docs.flutter.dev/release/breaking-changes/font-weight-variation (FontWeight → wght axis, stable 3.41)
- Local: `C:\flutter\packages\flutter_tools\gradle\src\main\kotlin\FlutterExtension.kt` (compileSdk 36 / minSdk 24 / targetSdk 36 / NDK 28.2.13676358); project `android/settings.gradle.kts`, `android/gradle/wrapper/gradle-wrapper.properties`, `windows/CMakeLists.txt`; vswhere + bundled CMake/Ninja/MSVC checks.

**Fonts:**
- https://api.github.com/repos/google/fonts/contents/ofl/manrope · https://api.github.com/repos/google/fonts/contents/ofl/sora · https://api.github.com/repos/google/fonts/contents/ofl/spacegrotesk (file listings + download_url verification)