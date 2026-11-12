import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pixstudio/app.dart';
import 'package:pixstudio/state/persistence.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'shot_util.dart';

const sizes = {
  'phone': Size(412, 915),
  'tablet': Size(1024, 1366),
  'desktop': Size(1280, 800),
};

Future<void> settle(WidgetTester tester, [int ms = 600]) async {
  for (var i = 0; i < ms ~/ 50; i++) {
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 20)));
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  setUpAll(loadFonts);

  for (final e in sizes.entries) {
    testWidgets('flow ${e.key}', (tester) async {
      SharedPreferences.setMockInitialValues({});
      setSize(tester, e.value);
      addTearDown(tester.view.reset);
      final dir = Directory.systemTemp.createTempSync('pix');
      final store = ProjectStore(root: dir);

      await tester.pumpWidget(shotRoot(PixStudioApp(store: store)));
      await settle(tester);
      await shot(tester, '${e.key}_01_gallery_empty');

      // New canvas
      await tester.tap(find.text('New canvas').first);
      await settle(tester);
      await shot(tester, '${e.key}_02_new_dialog');

      // Small canvas for speed
      final fields = find.byType(TextField);
      if (fields.evaluate().length >= 3) {
        await tester.enterText(fields.at(1), '512');
        await tester.enterText(fields.at(2), '512');
      }
      await tester.tap(find.text('Create').last);
      await settle(tester, 1500);
      await shot(tester, '${e.key}_03_editor');
      await settle(tester, 2500);
      await shot(tester, '${e.key}_04_editor_settled');
      expect(tester.takeException(), isNull);
    });
  }
}
