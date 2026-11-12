import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:pixstudio/state/settings_controller.dart';

import 'feature_support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('no saved palette loads as null (built-in palette applies)', () async {
    final s = SettingsController();
    await s.loaded;
    expect(s.userPalette, isNull);
  });

  test('setPalette persists ARGB values and a new controller reloads them',
      () async {
    final first = SettingsController();
    await first.loaded;
    final colors = [
      const Color(0xFFE4573D),
      const Color(0xFF123456),
      const Color(0x80ABCDEF), // alpha survives the round trip
    ];
    await first.setPalette(colors);
    expect(first.userPalette, colors);

    final second = SettingsController();
    await second.loaded;
    expect(second.userPalette, colors);
  });

  test('an emptied palette is remembered as empty, not as unset', () async {
    final first = SettingsController();
    await first.loaded;
    await first.setPalette([const Color(0xFF000000)]);
    await first.setPalette([]);

    final second = SettingsController();
    await second.loaded;
    expect(second.userPalette, isNotNull);
    expect(second.userPalette, isEmpty);
  });

  test('corrupt entries are skipped on load', () async {
    SharedPreferences.setMockInitialValues({
      'palette': ['4294901760', 'not-a-number', '4278190080'],
    });
    final s = SettingsController();
    await s.loaded;
    expect(s.userPalette, const [Color(0xFFFF0000), Color(0xFF000000)]);
  });

  test('editor palette edits flow through to storage', () async {
    final settings = SettingsController();
    await settings.loaded;
    final c = makeEditor(w: 32, h: 32);
    Future<void>? saving;
    c.onPaletteChanged = (p) => saving = settings.setPalette(p);

    c.setPalette([const Color(0xFF445566)]);
    await saving;

    final reloaded = SettingsController();
    await reloaded.loaded;
    expect(reloaded.userPalette, [const Color(0xFF445566)]);
    c.dispose();
  });
}
