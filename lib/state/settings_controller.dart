import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class SettingsController extends ChangeNotifier {
  SettingsController() {
    _load();
  }

  bool dark = true;
  String locale = 'en';
  bool gridDefault = false;
  bool timelapseDefault = true;
  bool pressureDefault = true;
  int undoBudgetMB = 768;

  Future<void> _load() async {
    final p = await SharedPreferences.getInstance();
    dark = p.getBool('dark') ?? true;
    locale = p.getString('locale') ?? 'en';
    gridDefault = p.getBool('grid') ?? false;
    timelapseDefault = p.getBool('timelapse') ?? true;
    pressureDefault = p.getBool('pressure') ?? true;
    undoBudgetMB = p.getInt('undoBudget') ?? 768;
    notifyListeners();
  }

  Future<void> set(String key, Object value) async {
    final p = await SharedPreferences.getInstance();
    switch (key) {
      case 'dark':
        dark = value as bool;
        await p.setBool(key, dark);
      case 'locale':
        locale = value as String;
        await p.setString(key, locale);
      case 'grid':
        gridDefault = value as bool;
        await p.setBool(key, gridDefault);
      case 'timelapse':
        timelapseDefault = value as bool;
        await p.setBool(key, timelapseDefault);
      case 'pressure':
        pressureDefault = value as bool;
        await p.setBool(key, pressureDefault);
      case 'undoBudget':
        undoBudgetMB = value as int;
        await p.setInt(key, undoBudgetMB);
    }
    notifyListeners();
  }
}