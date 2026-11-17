import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pixstudio/core/raster.dart';
import 'package:pixstudio/engine/document.dart';
import 'package:pixstudio/state/editor_controller.dart';
import 'package:pixstudio/state/persistence.dart';
import 'package:pixstudio/state/settings_controller.dart';
import 'package:pixstudio/ui/dialogs/crop_resize_dialog.dart';
import 'package:pixstudio/ui/dialogs/export_sheet.dart';
import 'package:pixstudio/ui/editor/canvas_view.dart';
import 'package:pixstudio/ui/editor/editor_screen.dart';
import 'package:pixstudio/ui/editor/ibis_chrome.dart';
import 'package:pixstudio/ui/gallery/gallery_screen.dart';
import 'package:pixstudio/ui/gallery/new_project_dialog.dart';
import 'package:pixstudio/ui/glass.dart';
import 'package:pixstudio/ui/l10n.dart';
import 'package:pixstudio/ui/panels/animation_bar.dart';
import 'package:pixstudio/ui/panels/brush_panel.dart';
import 'package:pixstudio/ui/panels/color_panel.dart';
import 'package:pixstudio/ui/panels/ibis_brush_panel.dart';
import 'package:pixstudio/ui/panels/ibis_window.dart';
import 'package:pixstudio/ui/panels/layers_panel.dart';
import 'package:pixstudio/ui/settings/settings_screen.dart';
import 'package:pixstudio/ui/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'feature_support.dart';
import 'shot_util.dart';

const Size kSmallPhone = Size(320, 568);
const Size kPhone = Size(360, 640);
const Size kTablet = Size(768, 1024);
const Size kDesktop = Size(1280, 800);
const Size kWideDesktop = Size(1920, 1080);

Future<void> settle(WidgetTester tester, [int ms = 300]) async {
  final steps = (ms / 50).ceil().clamp(1, 60);
  for (var i = 0; i < steps; i++) {
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 10)));
    await tester.pump(const Duration(milliseconds: 50));
  }
}

/// Captures any FlutterError (including RenderFlex overflows and layout/paint
/// exceptions) raised during a test body and asserts none occurred.
Future<void> runGuarded(
  WidgetTester tester,
  Future<void> Function() body,
) async {
  final captured = <FlutterErrorDetails>[];
  final oldOnError = FlutterError.onError;
  FlutterError.onError = (details) {
    captured.add(details);
  };
  try {
    await body();
    final exc = tester.takeException();
    expect(exc, isNull, reason: 'Uncaught tester exception: $exc');
  } finally {
    FlutterError.onError = oldOnError;
  }
  expect(
    captured.map((d) => '${d.exceptionAsString()} (${d.context})').toList(),
    isEmpty,
    reason: 'Expected zero FlutterErrors / RenderFlex overflows',
  );
}

Widget wrapHost({
  required String locale,
  required Widget child,
  PxAppearance appearance = const PxAppearance(),
}) {
  return LocaleScope(
    model: LocaleModel(locale),
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: Px.theme(appearance),
      home: child,
    ),
  );
}

/// Paints an opaque colored rectangle onto [r] at [left..right), [top..bottom).
void paintRect(
  Raster r,
  int left,
  int top,
  int right,
  int bottom, {
  int red = 220,
  int green = 40,
  int blue = 60,
  int alpha = 255,
}) {
  for (var y = top; y < bottom; y++) {
    for (var x = left; x < right; x++) {
      final i = r.idx(x, y);
      r.bytes[i] = red;
      r.bytes[i + 1] = green;
      r.bytes[i + 2] = blue;
      r.bytes[i + 3] = alpha;
    }
  }
}

/// Returns the bounding box (minX, minY, maxX, maxY) of opaque pixels in [r].
({int minX, int minY, int maxX, int maxY, int count}) opaqueBounds(Raster r) {
  var minX = r.width;
  var minY = r.height;
  var maxX = -1;
  var maxY = -1;
  var count = 0;
  for (var y = 0; y < r.height; y++) {
    for (var x = 0; x < r.width; x++) {
      final a = r.bytes[r.idx(x, y) + 3];
      if (a > 0) {
        count++;
        if (x < minX) minX = x;
        if (y < minY) minY = y;
        if (x > maxX) maxX = x;
        if (y > maxY) maxY = y;
      }
    }
  }
  return (minX: minX, minY: minY, maxX: maxX, maxY: maxY, count: count);
}

Future<void> smoothDrag(
  WidgetTester tester,
  Offset from,
  Offset to, {
  int steps = 10,
}) async {
  final gesture = await tester.startGesture(from);
  for (var i = 1; i <= steps; i++) {
    await gesture.moveTo(Offset.lerp(from, to, i / steps)!);
    await tester.pump(const Duration(milliseconds: 16));
  }
  await gesture.up();
  await settle(tester, 200);
}

void main() {
  setUpAll(loadFonts);

  // -------------------------------------------------------------------------
  // 1. SettingsScreen across Phone (360x640), Tablet (768x1024), Desktop (1280x800) + Turkish
  // -------------------------------------------------------------------------
  group('1. SettingsScreen multi-device + Turkish', () {
    for (final entry in <String, Size>{
      'phone_360x640': kPhone,
      'tablet_768x1024': kTablet,
      'desktop_1280x800': kDesktop,
    }.entries) {
      testWidgets('SettingsScreen ${entry.key} tr Back & Done pop route cleanly',
          (tester) async {
        await runGuarded(tester, () async {
          SharedPreferences.setMockInitialValues({'locale': 'tr'});
          setSize(tester, entry.value);
          addTearDown(tester.view.reset);

          final settings = SettingsController();
          await settings.loaded;
          final localeModel = LocaleModel('tr');

          await tester.pumpWidget(
            LocaleScope(
              model: localeModel,
              child: MaterialApp(
                debugShowCheckedModeBanner: false,
                theme: Px.theme(settings.appearance),
                home: Builder(
                  builder: (ctx) => Scaffold(
                    body: Center(
                      child: ElevatedButton(
                        onPressed: () {
                          Navigator.of(ctx).push(
                            MaterialPageRoute<void>(
                              builder: (_) => LocaleScope(
                                model: localeModel,
                                child: Scaffold(
                                  body: SettingsScreen(settings: settings),
                                ),
                              ),
                            ),
                          );
                        },
                        child: const Text('OPEN_SETTINGS'),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          await settle(tester, 200);

          // Push SettingsScreen and verify Back ('Geri') on left pops route.
          await tester.tap(find.text('OPEN_SETTINGS'));
          await tester.pumpAndSettle();

          final backFinder = find.text('Geri');
          final doneFinder = find.text('Bitti');
          expect(backFinder, findsOneWidget);
          expect(doneFinder, findsOneWidget);
          expect(
            tester.getCenter(backFinder).dx,
            lessThan(tester.getCenter(doneFinder).dx),
          );

          await tester.tap(backFinder);
          await tester.pumpAndSettle();
          expect(find.byType(SettingsScreen), findsNothing);
          expect(find.text('OPEN_SETTINGS'), findsOneWidget);

          // Push again, scroll to bottom to audit all sections, and tap Done ('Bitti').
          await tester.tap(find.text('OPEN_SETTINGS'));
          await tester.pumpAndSettle();
          await tester.drag(
            find.byType(SingleChildScrollView).first,
            const Offset(0, -1500),
          );
          await tester.pumpAndSettle();

          await tester.tap(find.text('Bitti'));
          await tester.pumpAndSettle();
          expect(find.byType(SettingsScreen), findsNothing);
          expect(find.text('OPEN_SETTINGS'), findsOneWidget);
        });
      });
    }
  });

  // -------------------------------------------------------------------------
  // 2. ExportSheet across 320x568, 360x640, 1280x800 (en & tr)
  // -------------------------------------------------------------------------
  group('2. ExportSheet multi-device', () {
    for (final viewport in <String, Size>{
      'small_phone_320x568': kSmallPhone,
      'phone_360x640': kPhone,
      'desktop_1280x800': kDesktop,
    }.entries) {
      for (final locale in ['en', 'tr']) {
        testWidgets('ExportSheet ${viewport.key} [$locale] Close dismisses cleanly',
            (tester) async {
          await runGuarded(tester, () async {
            SharedPreferences.setMockInitialValues({});
            setSize(tester, viewport.value);
            addTearDown(tester.view.reset);

            final root = tempRoot('export_${viewport.key}_$locale');
            addTearDown(() {
              try {
                if (root.existsSync()) root.deleteSync(recursive: true);
              } catch (_) {}
            });
            final c = makeEditor(w: 128, h: 128, root: root);

            try {
              late BuildContext hostCtx;
              await tester.pumpWidget(
                wrapHost(
                  locale: locale,
                  child: Scaffold(
                    body: Builder(builder: (ctx) {
                      hostCtx = ctx;
                      return const SizedBox.expand();
                    }),
                  ),
                ),
              );
              await settle(tester, 150);

              final sheetFuture = showExportSheet(hostCtx, c);
              await settle(tester, 400);

              final closeTip = locale == 'tr' ? 'Kapat' : 'Close';
              final closeBtn = find.byTooltip(closeTip);
              expect(closeBtn, findsOneWidget);
              expect(
                find.descendant(
                  of: find.byType(IconButton),
                  matching: find.byIcon(Icons.close_rounded),
                ),
                findsOneWidget,
              );

              await tester.tap(closeBtn);
              await settle(tester, 400);
              await sheetFuture;
              expect(find.byIcon(Icons.close_rounded), findsNothing);
            } finally {
              await tester.pumpWidget(const SizedBox.shrink());
              c.dispose();
            }
          });
        });
      }
    }
  });

  // -------------------------------------------------------------------------
  // 3. CropResizeDialog interaction flow
  // -------------------------------------------------------------------------
  group('3. CropResizeDialog interaction flow', () {
    for (final locale in ['en', 'tr']) {
      testWidgets('CropResizeDialog presets, resample/anchor, custom 320x240 [$locale]',
          (tester) async {
        await runGuarded(tester, () async {
          SharedPreferences.setMockInitialValues({});
          setSize(tester, kPhone);
          addTearDown(tester.view.reset);

          final root = tempRoot('crop_$locale');
          addTearDown(() {
            try {
              if (root.existsSync()) root.deleteSync(recursive: true);
            } catch (_) {}
          });
          final c = makeEditor(w: 64, h: 64, root: root);
          paintRect(c.doc.activeLayer.raster, 8, 8, 24, 24);

          try {
            late BuildContext hostCtx;
            await tester.pumpWidget(
              wrapHost(
                locale: locale,
                child: Scaffold(
                  body: Builder(builder: (ctx) {
                    hostCtx = ctx;
                    return const SizedBox.expand();
                  }),
                ),
              ),
            );
            await settle(tester, 150);

            final resultFuture = showCropResizeDialog(hostCtx, c);
            await settle(tester, 350);

            if (locale == 'tr') {
              expect(find.text('Kırp ve Yeniden Boyutlandır'), findsOneWidget);
            } else {
              expect(find.text('Crop & Resize'), findsOneWidget);
            }

            // Verify quick presets exist and tapping 1920×1080 updates fields.
            expect(find.text('1024×1024'), findsOneWidget);
            expect(find.text('1920×1080'), findsOneWidget);
            await tester.tap(find.text('1920×1080'));
            await settle(tester, 150);

            final fields = find.byType(TextField);
            expect(fields, findsNWidgets(2));
            expect(
              tester.widget<TextField>(fields.at(0)).controller!.text,
              '1920',
            );
            expect(
              tester.widget<TextField>(fields.at(1)).controller!.text,
              '1080',
            );

            // Toggle Resample ON -> anchor grid disables; toggle OFF -> re-enables.
            final resampleLabel =
                locale == 'tr' ? 'Yeniden Örnekle' : 'Resample';
            final disabledLabel = locale == 'tr'
                ? 'Yeniden örneklemede devre dışı'
                : 'Disabled while resampling';
            final centerLabel = locale == 'tr' ? 'Ortala' : 'Center';
            final resampleSwitch = find.descendant(
              of: find.widgetWithText(IbisToggleRow, resampleLabel),
              matching: find.byType(Switch),
            );
            expect(resampleSwitch, findsOneWidget);
            await tester.ensureVisible(resampleSwitch);
            await tester.tap(resampleSwitch);
            await settle(tester, 200);
            expect(find.text(disabledLabel), findsOneWidget);

            await tester.tap(resampleSwitch);
            await settle(tester, 200);
            expect(find.text(disabledLabel), findsNothing);
            expect(find.text(centerLabel), findsOneWidget);

            // Unlock aspect ratio so custom 320 x 240 can be entered independently.
            final lockTip =
                locale == 'tr' ? 'En-boy oranını kilitle' : 'Lock aspect ratio';
            await tester.tap(find.byTooltip(lockTip));
            await settle(tester, 150);

            await tester.enterText(fields.at(0), '320');
            await tester.enterText(fields.at(1), '240');
            await settle(tester, 150);

            final applyLabel = locale == 'tr' ? 'Uygula' : 'Apply';
            await tester.ensureVisible(find.text(applyLabel));
            await tester.tap(find.text(applyLabel));
            await settle(tester, 350);

            final res = await resultFuture;
            expect(res, isNotNull);
            expect(res!.width, 320);
            expect(res.height, 240);
            expect(res.resample, isFalse);

            c.resizeCanvas(
              res.width,
              res.height,
              resample: res.resample,
              align: res.align,
            );
            expect(c.doc.width, 320);
            expect(c.doc.height, 240);
            expect(c.doc.activeLayer.raster.width, 320);
            expect(c.doc.activeLayer.raster.height, 240);
          } finally {
            await tester.pumpWidget(const SizedBox.shrink());
            c.dispose();
          }
        });
      });
    }
  });

  // -------------------------------------------------------------------------
  // 4. LayersPanel across 280px, 340px, 420px in Turkish & English
  // -------------------------------------------------------------------------
  group('4. LayersPanel multi-width in en & tr', () {
    for (final width in [280.0, 340.0, 420.0]) {
      for (final locale in ['en', 'tr']) {
        testWidgets('LayersPanel width=$width [$locale] zero overflow',
            (tester) async {
          await runGuarded(tester, () async {
            SharedPreferences.setMockInitialValues({});
            setSize(tester, Size(width + 40, 640));
            addTearDown(tester.view.reset);

            final root = tempRoot('layers_${width.toInt()}_$locale');
            addTearDown(() {
              try {
                if (root.existsSync()) root.deleteSync(recursive: true);
              } catch (_) {}
            });
            final c = makeEditor(w: 64, h: 64, root: root);
            c.addLayer();

            try {
              await tester.pumpWidget(
                wrapHost(
                  locale: locale,
                  child: Scaffold(
                    body: Center(
                      child: SizedBox(
                        width: width,
                        height: 560,
                        child: LayersPanel(
                          c: c,
                          onClose: () {},
                          onImport: () {},
                        ),
                      ),
                    ),
                  ),
                ),
              );
              await settle(tester, 350);

              if (locale == 'tr') {
                expect(find.text('İçe aktar'), findsOneWidget);
                expect(find.text('Katman ekle'), findsOneWidget);
                expect(find.text('Çoğalt'), findsOneWidget);
                expect(find.text('Temizle'), findsOneWidget);
                expect(find.text('Sil'), findsOneWidget);
                expect(find.text('Opaklık'), findsOneWidget);
                expect(find.text('Normal'), findsOneWidget);
              } else {
                expect(find.text('Import'), findsOneWidget);
                expect(find.text('Add layer'), findsOneWidget);
                expect(find.text('Duplicate'), findsOneWidget);
                expect(find.text('Clear'), findsOneWidget);
                expect(find.text('Delete'), findsOneWidget);
                expect(find.text('Opacity'), findsOneWidget);
                expect(find.text('Normal'), findsOneWidget);
              }
            } finally {
              await tester.pumpWidget(const SizedBox.shrink());
              c.dispose();
            }
          });
        });
      }
    }
  });

  // -------------------------------------------------------------------------
  // 5. EditorScreen Studio (procreateMode: true) & Classic (procreateMode: false)
  //    at 360x640 & 1280x800 in Turkish
  // -------------------------------------------------------------------------
  group('5. EditorScreen Studio & Classic full workflow in Turkish', () {
    for (final studio in [true, false]) {
      for (final viewport in <String, Size>{
        '360x640': kPhone,
        '1280x800': kDesktop,
      }.entries) {
        final modeName = studio ? 'Studio' : 'Classic';
        testWidgets('$modeName at ${viewport.key} [tr] end-to-end',
            (tester) async {
          await runGuarded(tester, () async {
            SharedPreferences.setMockInitialValues({
              'locale': 'tr',
              'procreateMode': studio,
            });
            setSize(tester, viewport.value);
            addTearDown(tester.view.reset);

            final settings = SettingsController();
            await settings.loaded;
            settings.procreateMode = studio;
            settings.locale = 'tr';

            final root = tempRoot('editor_${modeName}_${viewport.key}');
            addTearDown(() {
              try {
                if (root.existsSync()) root.deleteSync(recursive: true);
              } catch (_) {}
            });

            final doc = PaintDocument(
              width: 160,
              height: 160,
              frames: [
                Frame(layers: [
                  PaintLayer(
                    id: 'base',
                    name: 'Katman 1',
                    raster: Raster(160, 160),
                  ),
                ]),
              ],
            );
            // Paint off-center block in top-left quadrant (12..52, 14..54).
            paintRect(doc.activeLayer.raster, 12, 14, 52, 54);
            final beforeBytes =
                Uint8List.fromList(doc.activeLayer.raster.bytes);
            final beforeBounds = opaqueBounds(doc.activeLayer.raster);

            final c = EditorController(
              doc: doc,
              projectId: 'audit_editor',
              store: ProjectStore(root: root),
            );
            c.procreateMode = studio;
            c.timelapseEnabled = false;
            c.pressureEnabled = false;

            await tester.pumpWidget(
              LocaleScope(
                model: LocaleModel('tr'),
                child: MaterialApp(
                  debugShowCheckedModeBanner: false,
                  theme: Px.theme(settings.appearance),
                  home: EditorScreen(c: c, settings: settings),
                ),
              ),
            );
            await settle(tester, 400);

            // (a) Live Transform overlay workflow
            if (studio) {
              await tester.tap(find.byTooltip('Dönüştür'));
              await settle(tester, 250);
            } else {
              final toolPickerBtn = find
                  .descendant(
                    of: find.byType(IbisBottomBar),
                    matching: find.byType(Tooltip),
                  )
                  .first;
              await tester.tap(toolPickerBtn);
              await settle(tester, 250);
              await tester.tap(find.text('Dönüştür').last);
              await settle(tester, 250);
              // Close the ToolOptionsPanel window so the Transform overlay is unobstructed.
              final closeOpt = find.byTooltip('Kapat');
              if (closeOpt.evaluate().isNotEmpty) {
                await tester.tap(closeOpt.first);
                await settle(tester, 200);
              }
            }
            expect(c.transforming, isTrue);

            final canvasBox =
                tester.renderObject<RenderBox>(find.byType(CanvasView));
            Offset globalOfCanvas(Offset canvasPt) =>
                canvasBox.localToGlobal(c.canvasToScreen(canvasPt));

            // Drag center body of Transform overlay.
            final bounds = c.transformBounds;
            final centerGlobal =
                globalOfCanvas(c.transform.applyPoint(bounds.center.dx, bounds.center.dy));
            await smoothDrag(
              tester,
              centerGlobal,
              centerGlobal + const Offset(28, 18),
            );
            expect(c.transform.tx, isNot(closeTo(0, 0.5)));

            // Toggle Freeform ('Orantılı' -> 'Serbest').
            expect(c.transformUniform, isTrue);
            await tester.tap(find.text('Orantılı'));
            await settle(tester, 200);
            expect(c.transformUniform, isFalse);
            expect(find.text('Serbest'), findsOneWidget);

            // Drag bottom-right corner handle.
            final brGlobal = globalOfCanvas(
              c.transform.applyPoint(bounds.right, bounds.bottom),
            );
            await smoothDrag(
              tester,
              brGlobal,
              brGlobal + const Offset(24, 12),
            );

            // Drag right edge handle.
            final rightEdgeGlobal = globalOfCanvas(
              c.transform.applyPoint(bounds.right, bounds.center.dy),
            );
            await smoothDrag(
              tester,
              rightEdgeGlobal,
              rightEdgeGlobal + const Offset(16, 0),
            );

            // Keyboard arrowRight nudge.
            final txBeforeNudge = c.transform.tx;
            await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
            await settle(tester, 150);
            expect(c.transform.tx, closeTo(txBeforeNudge + 1.0, 0.01));

            // Tap Done ('Bitti') and verify pixels moved/transformed on c.doc.
            final doneBtn = find.text('Bitti').last;
            await tester.ensureVisible(doneBtn);
            await settle(tester, 100);
            await tester.tap(doneBtn);
            await settle(tester, 300);
            expect(c.transforming, isFalse);

            final afterRaster = c.doc.activeLayer.raster;
            final afterBounds = opaqueBounds(afterRaster);
            expect(afterBounds.count, greaterThan(0));
            expect(afterRaster.bytes, isNot(equals(beforeBytes)));
            expect(
              afterBounds.minX != beforeBounds.minX ||
                  afterBounds.maxX != beforeBounds.maxX ||
                  afterBounds.maxY != beforeBounds.maxY,
              isTrue,
              reason: 'Transformed pixels must reflect new position/size',
            );

            // Switch back to Brush tool for clean state.
            c.setTool(ToolType.brush);
            await settle(tester, 150);

            // (b) Stabilizer popover ('Gecikmeli İp' + 'Basınç hassasiyeti')
            if (studio) {
              await tester.tap(find.byTooltip('Eylemler'));
              await settle(tester, 250);
              final stabTile = find.text('Dengeleyici').last;
              await tester.ensureVisible(stabTile);
              await settle(tester, 150);
              await tester.tap(stabTile);
              await settle(tester, 250);
            } else {
              await tester.tap(find.byTooltip('Dengeleyici'));
              await settle(tester, 250);
            }

            final lazyRope = find.text('Gecikmeli İp');
            expect(lazyRope, findsOneWidget);
            await tester.ensureVisible(lazyRope);
            await tester.tap(lazyRope);
            await settle(tester, 150);
            expect(c.stabilizerMode, StabilizerMode.rope);

            final gammaBefore = c.pressureGamma;
            final pressureSlider = find.ancestor(
              of: find.text('Basınç hassasiyeti'),
              matching: find.byType(PxSlider),
            );
            expect(pressureSlider, findsOneWidget);
            final plusBtn = find.descendant(
              of: pressureSlider,
              matching: find.byIcon(Icons.add),
            );
            await tester.ensureVisible(plusBtn);
            await tester.tap(plusBtn);
            await settle(tester, 150);
            expect(c.pressureGamma, isNot(equals(gammaBefore)));

            // Close Stabilizer popover.
            await tester.tap(find.byIcon(Icons.close).first);
            await settle(tester, 200);

            // In Classic mode, also verify IbisBrushPanel details view ('Gecikmeli İp' + 'Basınç hassasiyeti').
            if (!studio) {
              c.stabilizerMode = StabilizerMode.realtime;
              final gammaBeforeIbis = c.pressureGamma;
              await tester.tap(find.byTooltip('Fırçalar'));
              await settle(tester, 500);
              await tester.tap(find.descendant(
                of: find.byType(IbisBrushPanel),
                matching: find.byIcon(Icons.more_vert),
              ));
              await settle(tester, 250);
              await tester.tap(find.text('Gecikmeli İp'));
              await settle(tester, 150);
              expect(c.stabilizerMode, StabilizerMode.rope);

              final ibisPressureSlider = find.ancestor(
                of: find.text('Basınç hassasiyeti'),
                matching: find.byType(PxSlider),
              );
              final ibisPlus = find.descendant(
                of: ibisPressureSlider,
                matching: find.byIcon(Icons.add),
              );
              await tester.ensureVisible(ibisPlus);
              await tester.tap(ibisPlus);
              await settle(tester, 150);
              expect(c.pressureGamma, isNot(equals(gammaBeforeIbis)));

              await tester.tap(find.byTooltip('Kapat').first);
              await settle(tester, 250);
            }

            // (c) ColorPanel -> Eyedropper switches c.tool == ToolType.picker
            await tester.tap(find.byTooltip('Renk'));
            await settle(tester, 300);
            expect(find.byType(ColorPanel), findsOneWidget);
            await tester.tap(find.byTooltip('Damlalık').last);
            await settle(tester, 250);
            expect(c.tool, ToolType.picker);
            // Close ColorPanel if it remained open so it never obscures the canvas.
            if (find.byType(ColorPanel).evaluate().isNotEmpty) {
              await tester.tap(find.byTooltip('Renk'));
              await settle(tester, 200);
            }
            expect(find.byType(ColorPanel), findsNothing);

            // (d) AnimationBar collapse toggle works cleanly
            c.addFrame();
            await settle(tester, 250);
            expect(find.byType(AnimationBar), findsOneWidget);
            final collapseBtn = find.descendant(
              of: find.byType(AnimationBar),
              matching: find.byIcon(Icons.keyboard_arrow_down_rounded),
            );
            expect(collapseBtn, findsOneWidget);
            await tester.tap(collapseBtn);
            await settle(tester, 200);
            expect(
              find.descendant(
                of: find.byType(AnimationBar),
                matching: find.byIcon(Icons.keyboard_arrow_up_rounded),
              ),
              findsOneWidget,
            );
            expect(find.byTooltip('Kare ekle'), findsNothing);

            // Expand back so bar toggles cleanly both ways.
            await tester.tap(find.descendant(
              of: find.byType(AnimationBar),
              matching: find.byIcon(Icons.keyboard_arrow_up_rounded),
            ));
            await settle(tester, 200);
            expect(find.byTooltip('Kare ekle'), findsOneWidget);

            // (e) TextDialog: 'Metni yerleştir' disabled on empty, enabled when typed, X dismisses
            c.setTool(ToolType.text);
            await settle(tester, 150);
            await tester.tapAt(
              tester.getCenter(find.byType(CanvasView)) - const Offset(0, 50),
            );
            await settle(tester, 300);
            expect(find.text('Metni yerleştir'), findsOneWidget);

            // Tapping 'Metni yerleştir' while empty does NOT dismiss or commit.
            await tester.tap(find.text('Metni yerleştir'));
            await settle(tester, 150);
            expect(find.text('Metni yerleştir'), findsOneWidget);

            // Type text -> Place text becomes enabled (InkWell.onTap != null).
            await tester.enterText(find.byType(TextField).last, 'Merhaba');
            await settle(tester, 150);
            final placeInkWell = tester.widget<InkWell>(
              find.ancestor(
                of: find.text('Metni yerleştir'),
                matching: find.byType(InkWell),
              ),
            );
            expect(placeInkWell.onTap, isNotNull);

            // Tap X close button -> dismisses cleanly without crashing.
            await tester.tap(find.byTooltip('Kapat').last);
            await settle(tester, 250);
            expect(find.text('Metni yerleştir'), findsNothing);

            // Unmount EditorScreen cleanly so EditorController cancels all timers.
            await tester.pumpWidget(const SizedBox.shrink());
            await settle(tester, 100);
          });
        });
      }
    }

    testWidgets('BrushPanel & standalone AnimationBar close/stabilizer [tr]',
        (tester) async {
      await runGuarded(tester, () async {
        SharedPreferences.setMockInitialValues({});
        setSize(tester, kPhone);
        addTearDown(tester.view.reset);

        final root = tempRoot('brush_anim_tr');
        addTearDown(() {
          try {
            if (root.existsSync()) root.deleteSync(recursive: true);
          } catch (_) {}
        });
        final c = makeEditor(w: 64, h: 64, root: root);
        c.addFrame();

        try {
          var animClosed = false;
          await tester.pumpWidget(
            wrapHost(
              locale: 'tr',
              child: Scaffold(
                body: Column(
                  children: [
                    Expanded(child: BrushPanel(c: c)),
                    AnimationBar(c: c, onClose: () => animClosed = true),
                  ],
                ),
              ),
            ),
          );
          await settle(tester, 400);

          // BrushPanel: select 'Gecikmeli İp' and adjust 'Basınç hassasiyeti'.
          final ropeBtn = find.text('Gecikmeli İp');
          await tester.ensureVisible(ropeBtn);
          await tester.tap(ropeBtn);
          await settle(tester, 150);
          expect(c.stabilizerMode, StabilizerMode.rope);

          final gammaBefore = c.pressureGamma;
          final slider = find.ancestor(
            of: find.text('Basınç hassasiyeti'),
            matching: find.byType(PxSlider),
          );
          final plusBtn =
              find.descendant(of: slider, matching: find.byIcon(Icons.add));
          await tester.ensureVisible(plusBtn);
          await tester.tap(plusBtn);
          await settle(tester, 150);
          expect(c.pressureGamma, isNot(equals(gammaBefore)));

          // Standalone AnimationBar: close button invokes onClose.
          final animClose = find.descendant(
            of: find.byType(AnimationBar),
            matching: find.byTooltip('Kapat'),
          );
          expect(animClose, findsOneWidget);
          await tester.tap(animClose);
          await settle(tester, 150);
          expect(animClosed, isTrue);
        } finally {
          await tester.pumpWidget(const SizedBox.shrink());
          c.dispose();
        }
      });
    });

    testWidgets('IbisBrushPanel at 360x640 [tr] zero overflow', (tester) async {
      await runGuarded(tester, () async {
        SharedPreferences.setMockInitialValues({});
        setSize(tester, kPhone);
        addTearDown(tester.view.reset);

        final root = tempRoot('ibis_brush_tr');
        addTearDown(() {
          try {
            if (root.existsSync()) root.deleteSync(recursive: true);
          } catch (_) {}
        });
        final c = makeEditor(w: 64, h: 64, root: root);

        try {
          await tester.pumpWidget(
            wrapHost(
              locale: 'tr',
              child: Scaffold(
                body: Center(
                  child: SizedBox(
                    width: 336,
                    height: 500,
                    child: IbisBrushPanel(c: c, onClose: () {}),
                  ),
                ),
              ),
            ),
          );
          await settle(tester, 400);
          await tester.tap(find.descendant(
            of: find.byType(IbisBrushPanel),
            matching: find.byIcon(Icons.more_vert),
          ));
          await settle(tester, 250);
          await tester.tap(find.text('Gecikmeli İp'));
          await settle(tester, 150);
          expect(c.stabilizerMode, StabilizerMode.rope);
        } finally {
          await tester.pumpWidget(const SizedBox.shrink());
          c.dispose();
        }
      });
    });
  });

  // -------------------------------------------------------------------------
  // 6. GalleryScreen at 1920x1080 and 360x640 + NewProjectDialog at 360x640
  // -------------------------------------------------------------------------
  group('6. GalleryScreen & NewProjectDialog multi-device', () {
    testWidgets('GalleryScreen at 1920x1080 wide desktop (empty & populated)',
        (tester) async {
      await runGuarded(tester, () async {
        SharedPreferences.setMockInitialValues({});
        setSize(tester, kWideDesktop);
        addTearDown(tester.view.reset);

        final root = tempRoot('gallery_1920');
        addTearDown(() {
          try {
            if (root.existsSync()) root.deleteSync(recursive: true);
          } catch (_) {}
        });
        final store = ProjectStore(root: root);
        final settings = SettingsController();
        await settings.loaded;

        // Pre-save a project so the 6-column wide desktop grid is also audited.
        final sampleDoc = PaintDocument(
          width: 256,
          height: 256,
          name: 'Wide Artwork',
          frames: [
            Frame(layers: [
              PaintLayer(id: 'base', name: 'Layer 1', raster: Raster(256, 256)),
            ]),
          ],
        );
        await tester.runAsync(() => store.save(sampleDoc, 'sample_1'));

        await tester.pumpWidget(
          wrapHost(
            locale: 'en',
            child: GalleryScreen(
              store: store,
              settings: settings,
              onOpen: (_) {},
              onSettings: () {},
              onCreated: (_, _) {},
            ),
          ),
        );
        await settle(tester, 400);

        expect(find.text('Wide Artwork'), findsOneWidget);
        expect(find.byTooltip('New canvas'), findsOneWidget);
      });
    });

    testWidgets(
        'GalleryScreen at 360x640 + NewProjectDialog (invalid 8 disabled, 4096x2048 creates)',
        (tester) async {
      await runGuarded(tester, () async {
        SharedPreferences.setMockInitialValues({});
        setSize(tester, kPhone);
        addTearDown(tester.view.reset);

        final root = tempRoot('gallery_360');
        addTearDown(() {
          try {
            if (root.existsSync()) root.deleteSync(recursive: true);
          } catch (_) {}
        });
        final store = ProjectStore(root: root);
        final settings = SettingsController();
        await settings.loaded;

        PaintDocument? createdDoc;
        String? createdId;

        await tester.pumpWidget(
          wrapHost(
            locale: 'en',
            child: GalleryScreen(
              store: store,
              settings: settings,
              onOpen: (_) {},
              onSettings: () {},
              onCreated: (doc, id) {
                createdDoc = doc;
                createdId = id;
              },
            ),
          ),
        );
        await settle(tester, 400);

        // Open NewProjectDialog from empty GalleryScreen at 360x640.
        await tester.tap(find.text('New canvas').first);
        await settle(tester, 350);
        expect(find.byType(NewProjectDialog), findsOneWidget);

        // TextField[0] = name, TextField[1] = width, TextField[2] = height.
        final fields = find.byType(TextField);
        expect(fields, findsNWidgets(3));

        // Enter invalid dimension '8' (< 16) -> Create must be disabled.
        await tester.enterText(fields.at(1), '8');
        await settle(tester, 150);
        final createPill = find.ancestor(
          of: find.text('Create'),
          matching: find.byType(PxPill),
        );
        expect(tester.widget<PxPill>(createPill).onTap, isNull);
        await tester.tap(find.text('Create'));
        await settle(tester, 150);
        expect(find.byType(NewProjectDialog), findsOneWidget);
        expect(createdDoc, isNull);

        // Enter valid 4096 x 2048 -> Create is enabled and creates 4096x2048 doc.
        await tester.enterText(fields.at(1), '4096');
        await tester.enterText(fields.at(2), '2048');
        await settle(tester, 150);
        expect(tester.widget<PxPill>(createPill).onTap, isNotNull);

        await tester.tap(find.text('Create'));
        for (var i = 0; i < 30 && createdDoc == null; i++) {
          await settle(tester, 200);
        }

        expect(find.byType(NewProjectDialog), findsNothing);
        expect(createdDoc, isNotNull);
        expect(createdId, isNotNull);
        expect(createdDoc!.width, 4096);
        expect(createdDoc!.height, 2048);
      });
    });
  });
}
