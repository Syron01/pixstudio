import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pixstudio/state/editor_controller.dart';
import 'package:pixstudio/state/settings_controller.dart';
import 'package:pixstudio/ui/editor/editor_screen.dart';
import 'package:pixstudio/ui/editor/ibis_chrome.dart';
import 'package:pixstudio/ui/editor/procreate_chrome.dart';
import 'package:pixstudio/ui/l10n.dart';
import 'package:pixstudio/ui/panels/color_panel.dart';
import 'package:pixstudio/ui/panels/filters_panel.dart';
import 'package:pixstudio/ui/panels/ibis_brush_panel.dart';
import 'package:pixstudio/ui/panels/layers_panel.dart';
import 'package:pixstudio/ui/settings/settings_screen.dart';
import 'package:pixstudio/ui/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'feature_support.dart';

void main() {
  const phoneSize = Size(360, 640);
  const tabletSize = Size(768, 1024);
  const desktopSize = Size(1280, 800);

  void setViewport(WidgetTester tester, Size size) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }

  Future<void> settle(WidgetTester tester, [int ms = 300]) async {
    final steps = (ms / 50).ceil().clamp(1, 40);
    for (var i = 0; i < steps; i++) {
      await tester.runAsync(
        () => Future.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<SettingsController> makeSettings({required bool procreateMode}) async {
    SharedPreferences.setMockInitialValues({'procreateMode': procreateMode});
    final settings = SettingsController();
    await settings.loaded;
    return settings;
  }

  Future<List<FlutterErrorDetails>> captureLayoutErrors(
    WidgetTester tester,
    Future<void> Function() body,
  ) async {
    final caught = <FlutterErrorDetails>[];
    final previousOnError = FlutterError.onError;
    FlutterError.onError = (details) {
      caught.add(details);
    };
    try {
      await body();
    } finally {
      FlutterError.onError = previousOnError;
    }
    final pending = tester.takeException();
    if (pending != null) {
      caught.add(
        FlutterErrorDetails(
          exception: pending,
          library: 'widget test',
          context: ErrorDescription('pending tester.takeException()'),
        ),
      );
    }
    return caught;
  }

  Future<void> pumpSettings(
    WidgetTester tester, {
    required Size size,
    required SettingsController settings,
  }) async {
    setViewport(tester, size);
    await tester.pumpWidget(
      LocaleScope(
        model: LocaleModel('en'),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: Px.theme(settings.appearance),
          home: Scaffold(
            body: SettingsScreen(settings: settings),
          ),
        ),
      ),
    );
    await settle(tester, 200);
  }

  Future<EditorController> pumpEditor(
    WidgetTester tester, {
    required Size size,
    required bool procreateMode,
  }) async {
    setViewport(tester, size);
    final root = tempRoot('a11y_${procreateMode ? "studio" : "classic"}');
    addTearDown(() {
      if (root.existsSync()) {
        root.deleteSync(recursive: true);
      }
    });
    final settings = await makeSettings(procreateMode: procreateMode);
    final controller = makeEditor(w: 128, h: 128, root: root);
    controller.procreateMode = procreateMode;

    await tester.pumpWidget(
      LocaleScope(
        model: LocaleModel('en'),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: Px.theme(settings.appearance),
          home: EditorScreen(c: controller, settings: settings),
        ),
      ),
    );
    await settle(tester, 250);
    return controller;
  }

  Future<void> closeOpenPanels(WidgetTester tester) async {
    final closeTip = find.byTooltip('Close');
    if (closeTip.evaluate().isNotEmpty) {
      await tester.tap(closeTip.first, warnIfMissed: false);
      await settle(tester, 200);
      return;
    }
    // FxDock close button uses Icons.close when present.
    final closeIcon = find.byIcon(Icons.close);
    if (closeIcon.evaluate().isNotEmpty) {
      await tester.tap(closeIcon.last, warnIfMissed: false);
      await settle(tester, 200);
    }
  }

  group('1. SettingsScreen header touch targets', () {
    for (final size in [phoneSize, tabletSize, desktopSize]) {
      testWidgets(
        'header controls meet >=40x44 at ${size.width.toInt()}x${size.height.toInt()}',
        (tester) async {
          final settings = await makeSettings(procreateMode: true);
          final errors = await captureLayoutErrors(tester, () async {
            await pumpSettings(tester, size: size, settings: settings);
          });
          expect(errors, isEmpty, reason: 'Unexpected layout/Flutter errors');

          final settingsTitle = find.text('Settings');
          expect(settingsTitle, findsOneWidget);
          final headerRow = find
              .ancestor(of: settingsTitle, matching: find.byType(Row))
              .first;

          final clickableFinders = <String, Finder>{
            'Tooltip': find.descendant(
              of: headerRow,
              matching: find.byType(Tooltip),
            ),
            'IconButton': find.descendant(
              of: headerRow,
              matching: find.byType(IconButton),
            ),
            'InkWell': find.descendant(
              of: headerRow,
              matching: find.byType(InkWell),
            ),
          };

          var inspected = 0;
          for (final entry in clickableFinders.entries) {
            for (final element in entry.value.evaluate()) {
              final renderObject = element.renderObject;
              if (renderObject is! RenderBox || !renderObject.hasSize) continue;
              inspected++;
              final layoutSize = renderObject.size;
              final paintedRect = tester.getRect(find.byElementPredicate((e) => e == element));
              expect(
                layoutSize.width,
                greaterThanOrEqualTo(40.0),
                reason:
                    '${entry.key} layout width ${layoutSize.width} < 40 at $size',
              );
              expect(
                layoutSize.height,
                greaterThanOrEqualTo(44.0),
                reason:
                    '${entry.key} layout height ${layoutSize.height} < 44 at $size',
              );
              expect(
                paintedRect.width,
                greaterThanOrEqualTo(40.0),
                reason:
                    '${entry.key} rendered width ${paintedRect.width} < 40 at $size',
              );
              expect(
                paintedRect.height,
                greaterThanOrEqualTo(44.0),
                reason:
                    '${entry.key} rendered height ${paintedRect.height} < 44 at $size',
              );
            }
          }
          expect(inspected, greaterThanOrEqualTo(4));

          for (final label in ['Back', 'Done']) {
            final tip = find.byTooltip(label);
            expect(tip, findsOneWidget, reason: 'Missing header tooltip $label');
            final box = tester.renderObject<RenderBox>(tip);
            final rect = tester.getRect(tip);
            expect(box.size.width, greaterThanOrEqualTo(40.0),
                reason: '$label RenderBox.size.width=${box.size.width} < 40');
            expect(box.size.height, greaterThanOrEqualTo(44.0),
                reason: '$label RenderBox.size.height=${box.size.height} < 44');
            expect(rect.width, greaterThanOrEqualTo(40.0),
                reason: '$label painted width=${rect.width} < 40');
            expect(rect.height, greaterThanOrEqualTo(44.0),
                reason: '$label painted height=${rect.height} < 44');
          }
        },
      );
    }
  });

  group('2a. EditorScreen overflow & panel audit (Studio & Classic)', () {
    for (final size in [phoneSize, tabletSize, desktopSize]) {
      for (final procreateMode in [true, false]) {
        final modeLabel = procreateMode ? 'Studio' : 'Classic';
        testWidgets(
          '$modeLabel mode @ ${size.width.toInt()}x${size.height.toInt()} has no overflow across TopBar/ToolPicker/Filters/Layers/Color/Brush',
          (tester) async {
            final errors = await captureLayoutErrors(tester, () async {
              await pumpEditor(
                tester,
                size: size,
                procreateMode: procreateMode,
              );

              if (procreateMode) {
                expect(find.byType(ProcreateTopBar), findsOneWidget);

                // TopBar -> Actions -> Tools (ToolPicker)
                await tester.tap(find.byTooltip('Actions').first);
                await settle(tester, 250);
                expect(find.text('Tools'), findsOneWidget);
                await tester.tap(find.text('Tools').last);
                await settle(tester, 250);
                expect(find.byType(IbisToolPicker), findsOneWidget);
                await closeOpenPanels(tester);

                // Filters (Adjustments -> FxDock)
                await tester.tap(find.byTooltip('Adjustments').first);
                await settle(tester, 600);
                expect(find.byType(FxDock), findsOneWidget);
                await closeOpenPanels(tester);

                // Layers
                await tester.tap(find.byTooltip('Layers').first);
                await settle(tester, 250);
                expect(find.byType(LayersPanel), findsOneWidget);
                await closeOpenPanels(tester);

                // Color
                await tester.tap(find.byTooltip('Color').first);
                await settle(tester, 250);
                expect(find.byType(ColorPanel), findsOneWidget);
                await closeOpenPanels(tester);

                // Brush (initial tool is brush, so tapping Brush opens Brush panel)
                await tester.tap(find.byTooltip('Brush').first);
                await settle(tester, 300);
                if (find.byType(IbisBrushPanel).evaluate().isEmpty) {
                  await tester.tap(find.byTooltip('Brush').first);
                  await settle(tester, 300);
                }
                expect(find.byType(IbisBrushPanel), findsOneWidget);
                await closeOpenPanels(tester);
              } else {
                expect(find.byType(IbisTopChips), findsOneWidget);
                expect(find.byType(IbisBottomBar), findsOneWidget);

                // ToolPicker via IbisBottomBar's first Tooltip
                final toolPickerBtn = find
                    .descendant(
                      of: find.byType(IbisBottomBar),
                      matching: find.byType(Tooltip),
                    )
                    .first;
                await tester.tap(toolPickerBtn);
                await settle(tester, 250);
                expect(find.byType(IbisToolPicker), findsOneWidget);
                await closeOpenPanels(tester);

                // Filters (IbisTopChips is horizontally scrollable on 360px phone)
                final filtersBtn = find.byTooltip('Filters').first;
                await tester.ensureVisible(filtersBtn);
                await settle(tester, 100);
                await tester.tap(filtersBtn);
                await settle(tester, 600);
                expect(find.byType(FxDock), findsOneWidget);
                await closeOpenPanels(tester);

                // Layers
                await tester.tap(find.byTooltip('Layers').first);
                await settle(tester, 250);
                expect(find.byType(LayersPanel), findsOneWidget);
                await closeOpenPanels(tester);

                // Color
                await tester.tap(find.byTooltip('Color').first);
                await settle(tester, 250);
                expect(find.byType(ColorPanel), findsOneWidget);
                await closeOpenPanels(tester);

                // Brush (IbisBottomBar -> Brushes)
                await tester.tap(find.byTooltip('Brushes').first);
                await settle(tester, 300);
                expect(find.byType(IbisBrushPanel), findsOneWidget);
                await closeOpenPanels(tester);
              }
            });

            expect(
              errors,
              isEmpty,
              reason:
                  'Layout/overflow errors in $modeLabel @ ${size.width.toInt()}x${size.height.toInt()}: '
                  '${errors.map((e) => e.exceptionAsString()).join(" | ")}',
            );
          },
        );
      }
    }
  });

  group('2b. ProcreateTopBar phone touch targets', () {
    testWidgets(
      'primary Tooltip buttons render at >= 40x40 on 360x640 phone (not shrunk by FittedBox)',
      (tester) async {
        final errors = await captureLayoutErrors(tester, () async {
          await pumpEditor(tester, size: phoneSize, procreateMode: true);
        });
        expect(errors, isEmpty);

        final topBar = find.byType(ProcreateTopBar);
        expect(topBar, findsOneWidget);

        const primaryTooltips = [
          'Gallery',
          'Actions',
          'Adjustments',
          'Selection',
          'Transform',
          'QuickMenu',
          'Brush',
          'Smudge',
          'Eraser',
          'Layers',
          'Color',
        ];

        for (final tip in primaryTooltips) {
          final finder = find.descendant(
            of: topBar,
            matching: find.byTooltip(tip),
          );
          expect(finder, findsOneWidget, reason: 'Missing ProcreateTopBar tooltip "$tip"');
          final box = tester.renderObject<RenderBox>(finder);
          final paintedRect = tester.getRect(finder);

          expect(
            box.size.width,
            greaterThanOrEqualTo(40.0),
            reason: '$tip RenderBox.size.width=${box.size.width} < 40',
          );
          expect(
            box.size.height,
            greaterThanOrEqualTo(40.0),
            reason: '$tip RenderBox.size.height=${box.size.height} < 40',
          );
          expect(
            paintedRect.width,
            greaterThanOrEqualTo(40.0),
            reason: '$tip painted width=${paintedRect.width} < 40 (shrunk?)',
          );
          expect(
            paintedRect.height,
            greaterThanOrEqualTo(40.0),
            reason: '$tip painted height=${paintedRect.height} < 40 (shrunk?)',
          );
        }
      },
    );
  });

  group('2c. Desktop keyboard bindings on EditorScreen', () {
    testWidgets(
      'E -> eraser, B -> brush, beginTransform + ArrowRight nudges tx > 0, Escape cancels transform',
      (tester) async {
        late EditorController controller;
        final errors = await captureLayoutErrors(tester, () async {
          controller = await pumpEditor(
            tester,
            size: desktopSize,
            procreateMode: true,
          );

          // Initial tool is brush.
          expect(controller.tool, ToolType.brush);

          // Switch to Eraser via E key.
          await tester.sendKeyEvent(LogicalKeyboardKey.keyE);
          await tester.pump();
          expect(controller.tool, ToolType.eraser);

          // Switch back to Brush via B key.
          await tester.sendKeyEvent(LogicalKeyboardKey.keyB);
          await tester.pump();
          expect(controller.tool, ToolType.brush);

          // Enter transform mode, nudge right with ArrowRight, cancel with Escape.
          controller.beginTransform();
          await tester.pump();
          expect(controller.transforming, isTrue);
          expect(controller.transform, isNotNull);
          final initialTx = controller.transform.tx;

          await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
          await tester.pump();
          expect(controller.transforming, isTrue);
          expect(controller.transform.tx, greaterThan(initialTx));
          expect(controller.transform.tx, greaterThan(0.0));

          await tester.sendKeyEvent(LogicalKeyboardKey.escape);
          await tester.pump();
          expect(controller.transforming, isFalse);
        });

        expect(errors, isEmpty);
      },
    );
  });
}
