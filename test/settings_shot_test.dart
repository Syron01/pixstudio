import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pixstudio/state/settings_controller.dart';
import 'package:pixstudio/ui/l10n.dart';
import 'package:pixstudio/ui/settings/settings_screen.dart';
import 'package:pixstudio/ui/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'shot_util.dart';

void main() {
  setUpAll(loadFonts);

  testWidgets('settings screen phone shots', (tester) async {
    SharedPreferences.setMockInitialValues({});
    setSize(tester, const Size(412, 915));
    addTearDown(tester.view.reset);

    final settings = SettingsController();
    await settings.loaded;

    await tester.pumpWidget(
      shotRoot(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: Px.theme(const PxAppearance()),
          home: LocaleScope(
            model: LocaleModel('en'),
            child: Scaffold(body: SettingsScreen(settings: settings)),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    await shot(tester, 'settings_phone');

    // Scroll down to the lower sections (Undo, Reset, About).
    await tester.drag(
      find.byType(SingleChildScrollView).first,
      const Offset(0, -1800),
    );
    await tester.pump(const Duration(milliseconds: 300));
    await shot(tester, 'settings_phone_scrolled');

    expect(tester.takeException(), isNull);
  });
}
