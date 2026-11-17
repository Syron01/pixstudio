import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pixstudio/app.dart';
import 'package:pixstudio/state/persistence.dart';
import 'package:pixstudio/ui/editor/editor_screen.dart';
import 'package:pixstudio/ui/editor/ibis_chrome.dart';
import 'package:pixstudio/ui/panels/ibis_window.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'shot_util.dart';

/// Drives the real app through every tool / panel and reports every error
/// it hits (does not stop at the first one). Screenshots go to test/shots.
final errors = <String>[];
var cur = 'start';

Future<void> settle(WidgetTester tester, [int ms = 400]) async {
  for (var i = 0; i < ms ~/ 50; i++) {
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 10)));
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Future<void> step(WidgetTester tester, String name, Future<void> Function() f) async {
  cur = name;
  try {
    await f();
  } catch (e) {
    errors.add('[$name] ${e.toString().split('\n').first}');
  }
  final ex = tester.takeException();
  if (ex != null) errors.add('[$name] EXC ${ex.toString().split('\n').first}');
}

Future<void> tapTip(WidgetTester tester, String tip) async {
  final f = find.byTooltip(tip);
  if (f.evaluate().isEmpty) throw 'no button with tooltip "$tip"';
  await tester.tap(f.first, warnIfMissed: false);
  await settle(tester);
}

/// Opens the tool picker from the bottom bar's first button. Its tooltip is
/// the current tool's label, which can collide with a top chip (Selection /
/// Shapes), so target it structurally instead of by tooltip.
Future<void> openToolPicker(WidgetTester tester) async {
  final btn = find
      .descendant(of: find.byType(IbisBottomBar), matching: find.byType(Tooltip))
      .first;
  await tester.tap(btn, warnIfMissed: false);
  await settle(tester);
}

Future<void> tapText(WidgetTester tester, String label) async {
  final f = find.text(label);
  if (f.evaluate().isEmpty) throw 'no text "$label"';
  await tester.tap(f.last, warnIfMissed: false);
  await settle(tester);
}

/// Closes the topmost floating window / dock via its X button, if present.
Future<void> closeWin(WidgetTester tester) async {
  final c = find.byTooltip('Close');
  if (c.evaluate().isNotEmpty) {
    await tester.tap(c.first, warnIfMissed: false);
    await settle(tester);
  }
}

Future<void> dismiss(WidgetTester tester, String label) async {
  final f = find.text(label);
  if (f.evaluate().isNotEmpty) {
    await tester.tap(f.last, warnIfMissed: false);
    await settle(tester);
  }
}

Future<void> drag(WidgetTester tester, Offset a, Offset b) async {
  final g = await tester.startGesture(a, kind: PointerDeviceKind.stylus);
  for (var i = 1; i <= 12; i++) {
    await g.moveTo(Offset.lerp(a, b, i / 12)!);
    await tester.pump(const Duration(milliseconds: 16));
  }
  await g.up();
  await settle(tester);
}

void main() {
  setUpAll(loadFonts);

  testWidgets('deep flow desktop', (tester) async {
    final oldOnError = FlutterError.onError;
    FlutterError.onError = (d) => errors.add(
        '[$cur] ${d.exceptionAsString().split('\n').first} @ ${d.context}');
    SharedPreferences.setMockInitialValues({'procreateMode': false});
    setSize(tester, const Size(1280, 800));
    addTearDown(tester.view.reset);
    final store = ProjectStore(root: Directory.systemTemp.createTempSync('pix'));
    await tester.pumpWidget(shotRoot(PixStudioApp(store: store)));
    await settle(tester);

    await step(tester, 'new canvas', () async {
      await tester.tap(find.text('New canvas').first);
      await settle(tester);
      final fields = find.byType(TextField);
      await tester.enterText(fields.at(1), '400');
      await tester.enterText(fields.at(2), '400');
      await tester.tap(find.text('Create').last);
      await settle(tester, 1500);
    });
    const c = Offset(640, 400);
    await step(tester, 'brush stroke', () => drag(tester, c - const Offset(100, 50), c + const Offset(100, 60)));
    await shot(tester, 'deep_01_stroke');

    // Tools live in the picker window opened from the bottom bar's first
    // button. Picking a non-drawing tool opens its options window, which we
    // close before drawing so each step starts from a clean canvas.
    for (final tool in [
      'Eraser', 'Fill', 'Eyedropper', 'Selection', 'Transform', //
      'Move', 'Shapes', 'Text', 'Hand', 'Brush'
    ]) {
      await step(tester, 'tool $tool', () async {
        await openToolPicker(tester);
        await tapText(tester, tool);
        await closeWin(tester);
        await dismiss(tester, 'Cancel');
        await drag(tester, c + const Offset(-60, -60), c + const Offset(40, 50));
        await shot(tester, 'deep_tool_$tool');
        await dismiss(tester, 'Cancel');
      });
    }

    await step(tester, 'tool picker', () async {
      await openToolPicker(tester);
      await shot(tester, 'deep_tool_picker');
      await closeWin(tester);
    });

    for (final win in ['Layers', 'Color', 'Brushes']) {
      await step(tester, 'window $win', () async {
        await tapTip(tester, win);
        await settle(tester, win == 'Brushes' ? 1400 : 700);
        await shot(tester, 'deep_win_$win');
        await closeWin(tester);
      });
    }

    // FX dock: category tabs + live preview thumbnails + param panel.
    await step(tester, 'fx open', () async {
      await tapTip(tester, 'Filters');
      await settle(tester, 2500);
      await shot(tester, 'deep_fx_adjust');
    });
    await step(tester, 'fx category', () async {
      await tapText(tester, 'Artistic');
      await settle(tester, 2500);
      await shot(tester, 'deep_fx_artistic');
    });
    await step(tester, 'fx apply', () async {
      await tapText(tester, 'Oil paint');
      await settle(tester, 600);
      await shot(tester, 'deep_fx_params');
      await tapText(tester, 'Apply');
      await settle(tester, 1500);
      await shot(tester, 'deep_fx_applied');
    });
    await step(tester, 'fx instant', () async {
      await tapText(tester, 'Color');
      await settle(tester, 2500);
      await tapText(tester, 'Invert');
      await settle(tester, 1200);
      await shot(tester, 'deep_fx_invert');
    });
    await step(tester, 'fx close', () => closeWin(tester));

    await step(tester, 'stabilizer', () async {
      await tapTip(tester, 'Stabilizer');
      await shot(tester, 'deep_stabilizer');
      await tapTip(tester, 'Stabilizer');
    });
    await step(tester, 'ruler', () async {
      await tapTip(tester, 'Ruler');
      await shot(tester, 'deep_ruler');
      await tapText(tester, 'Circle');
      await settle(tester);
      await shot(tester, 'deep_ruler_circle');
      await tapTip(tester, 'Ruler');
    });

    await step(tester, 'hide controls', () async {
      await tapTip(tester, 'Hide controls');
      await shot(tester, 'deep_hidden');
      await tapTip(tester, 'Show controls');
    });

    await step(tester, 'undo', () => tapTip(tester, 'Undo (Ctrl+Z)'));
    await step(tester, 'redo', () => tapTip(tester, 'Redo (Ctrl+Y)'));

    await step(tester, 'more menu', () async {
      await tapTip(tester, 'More');
      await shot(tester, 'deep_more_menu');
      await tapText(tester, 'Grid');
    });
    for (final op in ['Rotate view', 'Mirror view', 'Fit']) {
      await step(tester, op, () async {
        await tapTip(tester, 'More');
        await tapText(tester, op);
      });
    }

    await settle(tester, 600);
    await shot(tester, 'deep_final');

    FlutterError.onError = oldOnError;
    // ignore: avoid_print
    print('=== DEEP FLOW ERRORS (${errors.length}) ===\n${errors.join('\n')}');
    expect(errors, isEmpty);
  });

  testWidgets('studio mode flow', (tester) async {
    final studioErrors = <String>[];
    final oldOnError = FlutterError.onError;
    FlutterError.onError = (d) => studioErrors.add(
        '${d.exceptionAsString().split('\n').first} @ ${d.context}');
    try {
      SharedPreferences.setMockInitialValues({'procreateMode': true});
      setSize(tester, const Size(390, 844));
      addTearDown(tester.view.reset);
      final store =
          ProjectStore(root: Directory.systemTemp.createTempSync('pix_studio'));
      await tester.pumpWidget(shotRoot(PixStudioApp(store: store)));
      await settle(tester);

      await step(tester, 'studio new canvas', () async {
        await tester.tap(find.text('New canvas').first);
        await settle(tester);
        await tester.tap(find.text('Create').last);
        await settle(tester, 1200);
      });

      // Draw stroke in studio mode
      await step(tester, 'studio stroke',
          () => drag(tester, const Offset(150, 350), const Offset(280, 460)));
      // Open Actions popover and open Tools
      await step(tester, 'studio actions', () async {
        await tapTip(tester, 'Actions');
        await tapText(tester, 'Tools');
        await closeWin(tester);
      });
      // Open Layers, Color, Brushes, Adjustments
      for (final tip in ['Layers', 'Color', 'Brush']) {
        await step(tester, 'studio $tip', () async {
          await tapTip(tester, tip);
          await closeWin(tester);
        });
      }
      await step(tester, 'studio Adjustments', () async {
        await tapTip(tester, 'Adjustments');
        await settle(tester, 1200);
        await closeWin(tester);
      });
      // Selection -> tap again opens options
      await step(tester, 'studio Selection', () async {
        await tapTip(tester, 'Selection');
        await tapTip(tester, 'Selection');
        await closeWin(tester);
      });
    } finally {
      FlutterError.onError = oldOnError;
    }
    // ignore: avoid_print
    print('=== STUDIO FLOW ERRORS (${studioErrors.length}) ===\n${studioErrors.join('\n')}');
    expect(studioErrors, isEmpty);
  });

  testWidgets('mobile multi-device phone symmetry & overflow sweep', (tester) async {
    const sizes = <Size>[
      Size(320, 568),
      Size(360, 640),
      Size(390, 844),
      Size(768, 1024),
    ];
    final sweepErrors = <String>[];
    var phase = 'init';
    final oldOnError = FlutterError.onError;
    FlutterError.onError = (d) => sweepErrors.add(
        '[$phase] ${d.exceptionAsString().split('\n').first} @ ${d.context}');
    addTearDown(() {
      FlutterError.onError = oldOnError;
      tester.view.reset();
    });

    Future<void> runStep(String label, Future<void> Function() body) async {
      phase = label;
      try {
        await body();
      } catch (e) {
        sweepErrors.add('[$label] ${e.toString().split('\n').first}');
      }
      final ex = tester.takeException();
      if (ex != null) {
        sweepErrors.add('[$label] EXC ${ex.toString().split('\n').first}');
      }
    }

    void assertSymmetricWindow(String label, Size screen) {
      if (screen.width >= 600) return;
      final win = find.byType(IbisWindow);
      if (win.evaluate().isEmpty) {
        sweepErrors.add('[$label] missing IbisWindow');
        return;
      }
      final rect = tester.getRect(win.first);
      final rightMargin = screen.width - rect.right;
      if ((rect.left - rightMargin).abs() >= 2.0) {
        sweepErrors.add(
            '[$label] asymmetric IbisWindow left=${rect.left.toStringAsFixed(2)} rightMargin=${rightMargin.toStringAsFixed(2)} on ${screen.width}x${screen.height}');
      }
    }

    try {
      for (final size in sizes) {
        for (final procreateMode in [true, false]) {
          final tag =
              '${size.width.toInt()}x${size.height.toInt()}_${procreateMode ? "studio" : "classic"}';
          SharedPreferences.setMockInitialValues({'procreateMode': procreateMode});
          setSize(tester, size);
          final dir = Directory.systemTemp.createTempSync('pix_sweep_$tag');
          final store = ProjectStore(root: dir);

          await runStep('$tag boot', () async {
            await tester.pumpWidget(PixStudioApp(key: ValueKey(tag), store: store));
            await settle(tester, 500);
            final newBtn = find.text('New canvas').first;
            await tester.ensureVisible(newBtn);
            await tester.tap(newBtn);
            await settle(tester, 500);
            final fields = find.byType(TextField);
            if (fields.evaluate().length >= 3) {
              await tester.enterText(fields.at(1), '256');
              await tester.enterText(fields.at(2), '256');
            }
            final createBtn = find.text('Create').last;
            await tester.ensureVisible(createBtn);
            await tester.tap(createBtn);
            for (var i = 0; i < 30; i++) {
              await settle(tester, 100);
              if (find.byType(EditorScreen).evaluate().isNotEmpty) break;
            }
            await settle(tester, 300);
            if (find.byType(EditorScreen).evaluate().isEmpty) {
              sweepErrors.add('[$tag boot] EditorScreen did not open');
            }
          });

          if (procreateMode) {
            await runStep('$tag Actions+Tools', () async {
              await tapTip(tester, 'Actions');
              await tapText(tester, 'Tools');
              assertSymmetricWindow('$tag Tools', size);
              await closeWin(tester);
            });

            await runStep('$tag Brush', () async {
              await tapTip(tester, 'Brush');
              if (find.byType(IbisWindow).evaluate().isEmpty) {
                await tapTip(tester, 'Brush');
              }
              await settle(tester, 600);
              assertSymmetricWindow('$tag Brush', size);
              await closeWin(tester);
            });

            await runStep('$tag Selection', () async {
              await tapTip(tester, 'Selection');
              if (find.byType(IbisWindow).evaluate().isEmpty) {
                await tapTip(tester, 'Selection');
              }
              assertSymmetricWindow('$tag Selection', size);
              await closeWin(tester);
            });

            for (final tip in ['Layers', 'Color']) {
              await runStep('$tag $tip', () async {
                await tapTip(tester, tip);
                assertSymmetricWindow('$tag $tip', size);
                await closeWin(tester);
              });
            }

            await runStep('$tag Filters', () async {
              await tapTip(tester, 'Adjustments');
              await settle(tester, 900);
              await closeWin(tester);
            });

            await runStep('$tag Transform', () async {
              await tapTip(tester, 'Transform');
              if (find.text('Cancel').evaluate().isEmpty) {
                sweepErrors.add('[$tag Transform] transform bar did not open');
              }
              await dismiss(tester, 'Cancel');
            });
          } else {
            await runStep('$tag Tools+Selection', () async {
              await openToolPicker(tester);
              assertSymmetricWindow('$tag ToolPicker', size);
              await tapText(tester, 'Selection');
              assertSymmetricWindow('$tag ToolOptions', size);
              await closeWin(tester);
            });

            await runStep('$tag Brush', () async {
              await tapTip(tester, 'Brushes');
              await settle(tester, 600);
              assertSymmetricWindow('$tag Brush', size);
              await closeWin(tester);
            });

            for (final tip in ['Layers', 'Color']) {
              await runStep('$tag $tip', () async {
                await tapTip(tester, tip);
                assertSymmetricWindow('$tag $tip', size);
                await closeWin(tester);
              });
            }

            await runStep('$tag Filters', () async {
              await tapTip(tester, 'Filters');
              await settle(tester, 900);
              await closeWin(tester);
            });

            await runStep('$tag Transform', () async {
              await openToolPicker(tester);
              await tapText(tester, 'Transform');
              assertSymmetricWindow('$tag TransformOptions', size);
              await closeWin(tester);
              if (find.text('Cancel').evaluate().isEmpty) {
                sweepErrors.add('[$tag Transform] transform bar did not open');
              }
              await dismiss(tester, 'Cancel');
            });
          }
        }
      }
    } finally {
      FlutterError.onError = oldOnError;
    }

    // ignore: avoid_print
    print('=== MULTI-DEVICE SWEEP ERRORS (${sweepErrors.length}) ===\n${sweepErrors.join('\n')}');
    expect(sweepErrors, isEmpty);
  });
}
