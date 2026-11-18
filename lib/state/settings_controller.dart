import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../engine/document.dart';
import '../ui/theme.dart';

class SettingsController extends ChangeNotifier {
  SettingsController() {
    UndoStack.defaultBudgetBytes = undoBudgetMB * 1024 * 1024;
    _loading = _load();
  }

  static const double defaultCornerRadius = 22;
  static const double defaultUiScale = 1.0;

  late final Future<void> _loading;

  /// Completes once the saved preferences have been read.
  Future<void> get loaded => _loading;

  /// The user's palette as ARGB values, or null if they never changed it (the
  /// editor then uses its built-in palette).
  List<Color>? userPalette;

  String themeId = 'ivory';
  double cornerRadius = defaultCornerRadius;
  double uiScale = defaultUiScale;
  PxDensity density = PxDensity.comfortable;
  bool glassBlur = true;

  String locale = 'en';
  bool gridDefault = false;
  bool timelapseDefault = true;
  bool pressureDefault = true;
  bool procreateMode = true;
  bool quickShapeDefault = true;
  bool snapDefault = true;
  bool palmRejectionDefault = false;
  bool rightHandedDefault = false;
  bool brushCursorDefault = true;
  int undoBudgetMB = 768;

  /// Active undo budget in bytes.
  int get undoBudgetBytes => undoBudgetMB * 1024 * 1024;

  /// Whether the active theme is a dark one (kept for existing callers).
  bool get dark => PxThemes.byId(themeId).isDark;

  PxAppearance get appearance => PxAppearance(
    themeId: themeId,
    cornerRadius: cornerRadius,
    glass: glassBlur,
    uiScale: uiScale,
    density: density,
  );

  Future<void> _load() async {
    final p = await SharedPreferences.getInstance();
    // Older builds stored only a dark/light flag or one of the retired theme
    // ids; map anything unknown to the default Ivory theme.
    themeId =
        p.getString('themeId') ??
        ((p.getBool('dark') ?? false) ? 'oled' : 'ivory');
    if (!PxThemes.all.any((t) => t.id == themeId)) themeId = 'ivory';
    cornerRadius = p.getDouble('cornerRadius') ?? defaultCornerRadius;
    uiScale = p.getDouble('uiScale') ?? defaultUiScale;
    final densityIndex = p.getInt('density') ?? PxDensity.comfortable.index;
    density =
        PxDensity.values[densityIndex.clamp(0, PxDensity.values.length - 1)];
    glassBlur = p.getBool('glassBlur') ?? true;

    locale = p.getString('locale') ?? 'en';
    gridDefault = p.getBool('grid') ?? false;
    timelapseDefault = p.getBool('timelapse') ?? true;
    pressureDefault = p.getBool('pressure') ?? true;
    procreateMode = p.getBool('procreateMode') ?? true;
    quickShapeDefault = p.getBool('quickShape') ?? true;
    snapDefault = p.getBool('snap') ?? true;
    palmRejectionDefault = p.getBool('palmRejection') ?? false;
    rightHandedDefault = p.getBool('rightHanded') ?? false;
    brushCursorDefault = p.getBool('brushCursor') ?? true;
    undoBudgetMB = p.getInt('undoBudget') ?? 768;
    UndoStack.defaultBudgetBytes = undoBudgetMB * 1024 * 1024;
    final storedPalette = p.getStringList(_paletteKey);
    userPalette = storedPalette == null
        ? null
        : [
            for (final s in storedPalette)
              if (int.tryParse(s) case final int argb) Color(argb),
          ];
    notifyListeners();
  }

  static const String _paletteKey = 'palette';

  /// Saves the user palette (ARGB ints, stored as decimal strings). Storage
  /// failures are ignored: the palette then lasts for this session only.
  Future<void> setPalette(List<Color> colors) async {
    userPalette = List<Color>.unmodifiable(colors);
    try {
      final p = await SharedPreferences.getInstance();
      await p.setStringList(_paletteKey, [
        for (final c in colors) '${c.toARGB32()}',
      ]);
    } catch (_) {
      // Keep the in-memory palette; it is simply not persisted.
    }
    notifyListeners();
  }

  Future<void> set(String key, Object value) async {
    final p = await SharedPreferences.getInstance();
    switch (key) {
      case 'dark':
        // Legacy toggle: switch between the default dark and light themes.
        themeId = (value as bool) ? 'oled' : 'ivory';
        await p.setString('themeId', themeId);
      case 'themeId':
        themeId = value as String;
        await p.setString(key, themeId);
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
        UndoStack.defaultBudgetBytes = undoBudgetMB * 1024 * 1024;
        await p.setInt(key, undoBudgetMB);
      case 'cornerRadius':
        cornerRadius = (value as num).toDouble();
        await p.setDouble(key, cornerRadius);
      case 'uiScale':
        uiScale = (value as num).toDouble();
        await p.setDouble(key, uiScale);
      case 'density':
        density = value as PxDensity;
        await p.setInt(key, density.index);
      case 'glassBlur':
        glassBlur = value as bool;
        await p.setBool(key, glassBlur);
      case 'procreateMode':
        procreateMode = value as bool;
        await p.setBool(key, procreateMode);
      case 'quickShape':
        quickShapeDefault = value as bool;
        await p.setBool(key, quickShapeDefault);
      case 'snap':
        snapDefault = value as bool;
        await p.setBool(key, snapDefault);
      case 'palmRejection':
        palmRejectionDefault = value as bool;
        await p.setBool(key, palmRejectionDefault);
      case 'rightHanded':
        rightHandedDefault = value as bool;
        await p.setBool(key, rightHandedDefault);
      case 'brushCursor':
        brushCursorDefault = value as bool;
        await p.setBool(key, brushCursorDefault);
    }
    notifyListeners();
  }

  /// Restores every appearance option to its default.
  Future<void> resetAppearance() async {
    final p = await SharedPreferences.getInstance();
    themeId = 'ivory';
    cornerRadius = defaultCornerRadius;
    uiScale = defaultUiScale;
    density = PxDensity.comfortable;
    glassBlur = true;
    await Future.wait([
      p.setString('themeId', themeId),
      p.remove('accent'),
      p.setDouble('cornerRadius', cornerRadius),
      p.setDouble('uiScale', uiScale),
      p.setInt('density', density.index),
      p.setBool('glassBlur', glassBlur),
    ]);
    notifyListeners();
  }
}
