import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pixstudio/app.dart';
import 'package:pixstudio/state/persistence.dart';
import 'package:pixstudio/state/settings_controller.dart';
import 'package:pixstudio/ui/l10n.dart';
import 'package:pixstudio/ui/settings/settings_screen.dart';
import 'package:pixstudio/ui/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'shot_util.dart';

Future<void> settle(WidgetTester tester, [int ms = 500]) async {
  for (var i = 0; i < ms ~/ 50; i++) {
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 15)));
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Future<void> tapTip(WidgetTester tester, String tip) async {
  final f = find.byTooltip(tip);
  if (f.evaluate().isNotEmpty) {
    await tester.tap(f.first, warnIfMissed: false);
    await settle(tester);
  }
}

Future<void> closeWin(WidgetTester tester) async {
  final c = find.byTooltip('Close');
  if (c.evaluate().isNotEmpty) {
    await tester.tap(c.first, warnIfMissed: false);
    await settle(tester);
  }
}

Future<void> stroke(WidgetTester tester) async {
  const a = Offset(140, 380);
  const b = Offset(280, 520);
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

  for (final id in ['ivory', 'cloud', 'oled', 'charcoal']) {
    testWidgets('theme $id editor+panels', (tester) async {
      SharedPreferences.setMockInitialValues({'themeId': id});
      setSize(tester, const Size(412, 915));
      addTearDown(tester.view.reset);
      final store =
          ProjectStore(root: Directory.systemTemp.createTempSync('pix'));
      await tester.pumpWidget(shotRoot(PixStudioApp(store: store)));
      await settle(tester);

      await tester.tap(find.text('New canvas').first);
      await settle(tester);
      final fields = find.byType(TextField);
      if (fields.evaluate().length >= 3) {
        await tester.enterText(fields.at(1), '512');
        await tester.enterText(fields.at(2), '512');
      }
      await tester.tap(find.text('Create').last);
      await settle(tester, 1500);
      await stroke(tester);
      await shot(tester, '${id}_1_editor');

      await tapTip(tester, 'Brushes');
      await settle(tester, 800);
      await shot(tester, '${id}_2_brush');
      await closeWin(tester);

      await tapTip(tester, 'Color');
      await settle(tester, 600);
      await shot(tester, '${id}_3_color');
      await closeWin(tester);

      expect(tester.takeException(), isNull);
    });

    testWidgets('theme $id settings', (tester) async {
      SharedPreferences.setMockInitialValues({'themeId': id, 'locale': 'tr'});
      setSize(tester, const Size(412, 915));
      addTearDown(tester.view.reset);
      final settings = SettingsController();
      await settings.loaded;
      await tester.pumpWidget(
        shotRoot(MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: Px.theme(settings.appearance),
          home: LocaleScope(
            model: LocaleModel('tr'),
            child: Scaffold(body: SettingsScreen(settings: settings)),
          ),
        )),
      );
      await tester.pump(const Duration(milliseconds: 300));
      await shot(tester, '${id}_4_settings');
      expect(tester.takeException(), isNull);
    });
  }
}