import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pixstudio/app.dart';
import 'package:pixstudio/state/persistence.dart';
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
    SharedPreferences.setMockInitialValues({});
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

    for (final tool in ['Eraser', 'Fill', 'Eyedropper', 'Selection', 'Transform', 'Move', 'Shapes', 'Text', 'Hand', 'Brush']) {
      await step(tester, 'tool $tool', () async {
        await tapTip(tester, tool);
        await drag(tester, c + const Offset(-60, -60), c + const Offset(40, 50));
        await shot(tester, 'deep_tool_$tool');
        // dismiss any dialog
        final cancel = find.text('Cancel');
        if (cancel.evaluate().isNotEmpty) {
          await tester.tap(cancel.last, warnIfMissed: false);
          await settle(tester);
        }
      });
    }

    for (final tab in ['Layers', 'Color', 'Brushes', 'Tools', 'Filters']) {
      await step(tester, 'tab $tab', () async {
        await tapTip(tester, tab);
        await shot(tester, 'deep_tab_$tab');
      });
    }

    await step(tester, 'apply filters', () async {
      await tapTip(tester, 'Filters');
      for (final f in ['Blur', 'Invert', 'Gaussian blur', 'Oil paint', 'Line art']) {
        final w = find.byTooltip(f);
        if (w.evaluate().isEmpty) { errors.add('[filter] missing $f'); continue; }
        await tester.ensureVisible(w.first);
        await tester.tap(w.first, warnIfMissed: false);
        await settle(tester, 800);
        final apply = find.text('Apply');
        if (apply.evaluate().isNotEmpty) {
          await tester.tap(apply.last, warnIfMissed: false);
          await settle(tester, 1500);
        }
      }
      await shot(tester, 'deep_filters_applied');
    });

    await step(tester, 'undo', () async { await tapTip(tester, 'Undo (Ctrl+Z)'); });
    await step(tester, 'redo', () async { await tapTip(tester, 'Redo (Ctrl+Y)'); });
    for (final tip in ['Rotate view', 'Mirror view', 'Grid', 'Fit']) {
      await step(tester, tip, () => tapTip(tester, tip));
    }
    await step(tester, 'more menu', () async {
      final more = find.byIcon(Icons.more_horiz_rounded);
      if (more.evaluate().isEmpty) throw 'no more button';
      await tester.tap(more.first);
      await settle(tester);
      await shot(tester, 'deep_more_menu');
    });

    FlutterError.onError = oldOnError;
    // ignore: avoid_print
    print('=== DEEP FLOW ERRORS (${errors.length}) ===\n${errors.join('\n')}');
  });
}
