import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pixstudio/core/raster.dart';
import 'package:pixstudio/engine/document.dart';
import 'package:pixstudio/state/editor_controller.dart';
import 'package:pixstudio/state/persistence.dart';
import 'package:pixstudio/state/settings_controller.dart';
import 'package:pixstudio/ui/editor/editor_screen.dart';
import 'package:pixstudio/ui/l10n.dart';
import 'package:pixstudio/ui/panels/tool_options_panel.dart';
import 'package:pixstudio/ui/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'feature_support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> settle(WidgetTester tester, [int ms = 300]) async {
    final steps = (ms / 50).ceil().clamp(1, 60);
    for (var i = 0; i < steps; i++) {
      await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 10)));
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  testWidgets('liquify options panel: + button raises the size', (tester) async {
    SharedPreferences.setMockInitialValues({'locale': 'tr', 'procreateMode': true});
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);

    final settings = SettingsController();
    await settings.loaded;
    settings.locale = 'tr';

    final root = tempRoot('liquify_ui');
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
          PaintLayer(id: 'base', name: 'Layer 1', raster: Raster(160, 160)),
        ]),
      ],
    );
    final c = EditorController(
      doc: doc,
      projectId: 'liquify_ui',
      store: ProjectStore(root: root),
    );
    c.procreateMode = true;
    c.timelapseEnabled = false;

    await tester.pumpWidget(
      LocaleScope(
        model: LocaleModel('tr'),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: Px.theme(const PxAppearance()),
          home: EditorScreen(c: c, settings: settings),
        ),
      ),
    );
    await settle(tester, 400);

    await tester.tap(find.byTooltip('Eylemler'));
    await settle(tester, 350);
    await tester.tap(find.text('Araçlar'));
    await settle(tester, 350);
    await tester.tap(find.text('Sıvılaştırma kalemi'));
    await settle(tester, 400);

    expect(c.tool, ToolType.liquify);
    expect(find.text('Boyut'), findsOneWidget);

    final plus = find.descendant(
      of: find.byType(ToolOptionsPanel),
      matching: find.byIcon(Icons.add),
    );
    expect(plus, findsNWidgets(2), reason: 'Boyut and Güç both have a +');

    final before = c.brushSize;
    await tester.tap(plus.first);
    await settle(tester, 200);
    expect(c.brushSize, before + 1, reason: '+ must nudge the size by one');

    await tester.tap(plus.first);
    await settle(tester, 200);
    expect(c.brushSize, before + 2);

    await tester.pumpWidget(const SizedBox.shrink());
  });
}
