import 'dart:async';

import 'package:flutter/material.dart';

import 'engine/document.dart';
import 'platform/app_log.dart';
import 'services/auth_service.dart';
import 'services/cloud_sync.dart';
import 'state/editor_controller.dart';
import 'state/persistence.dart';
import 'state/settings_controller.dart';
import 'ui/editor/editor_screen.dart';
import 'ui/gallery/gallery_screen.dart';
import 'ui/l10n.dart';
import 'ui/settings/settings_screen.dart';
import 'ui/theme.dart';

class PixStudioApp extends StatefulWidget {
  const PixStudioApp({super.key, this.store});

  /// Injectable for tests; defaults to the app-support directory store.
  final ProjectStore? store;

  @override
  State<PixStudioApp> createState() => _PixStudioAppState();
}

class _PixStudioAppState extends State<PixStudioApp> {
  final SettingsController settings = SettingsController();
  late final ProjectStore store = widget.store ?? ProjectStore();
  late final LocaleModel locale = LocaleModel(settings.locale);
  final GlobalKey<NavigatorState> _nav = GlobalKey<NavigatorState>();

  void _onSettingsChanged() {
    locale.set(settings.locale);
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    settings.addListener(_onSettingsChanged);
    unawaited(AuthService.instance.init());
    unawaited(CloudSyncService.instance.loadPrefs());
  }

  @override
  void dispose() {
    settings.removeListener(_onSettingsChanged);
    settings.dispose();
    super.dispose();
  }

  Future<void> _open(String id) async {
    PaintDocument? doc;
    try {
      doc = await store.load(id);
    } catch (err, st) {
      AppLog.log('Project open failed: $id', err, st);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(tr(ctx, 'Project could not be opened')),
          content: Text(tr(ctx,
              'The file may be damaged. A backup is used automatically when available.')),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(tr(ctx, 'Close')),
            ),
          ],
        ),
      );
      return;
    }
    if (doc == null || !mounted) return;
    await _pushEditor(doc, id);
  }

  Future<void> _pushEditor(PaintDocument doc, String id) async {
    final c = EditorController(
      doc: doc,
      projectId: id,
      store: store,
      undoBudgetMB: settings.undoBudgetMB,
    );
    final maxLayers = doc.frames.fold<int>(
        1, (m, f) => f.layers.length > m ? f.layers.length : m);
    final recommended =
        UndoStack.recommendedBudgetBytes(doc.width, doc.height, maxLayers);
    final userBudget = settings.undoBudgetMB * 1024 * 1024;
    c.undo.budgetBytes = userBudget < recommended ? userBudget : recommended;
    c.grid = settings.gridDefault;
    c.timelapseEnabled = settings.timelapseDefault;
    c.pressureEnabled = settings.pressureDefault;
    c.procreateMode = settings.procreateMode;
    c.palmRejection = settings.palmRejectionDefault;
    c.showBrushCursor = settings.brushCursorDefault;
    c.rightHanded = settings.rightHandedDefault;
    c.quickShapeEnabled = settings.quickShapeDefault;
    c.snapEnabled = settings.snapDefault;
    if (settings.userPalette != null) c.palette = settings.userPalette!;
    c.onPaletteChanged = settings.setPalette;
    c.onSaved = () {
      unawaited(CloudSyncService.instance.maybeAutoBackup(
        store,
        id,
        c.doc.name,
        width: c.doc.width,
        height: c.doc.height,
      ));
    };

    void onSettings() {
      final newBudget = settings.undoBudgetMB * 1024 * 1024;
      final rec = UndoStack.recommendedBudgetBytes(
          c.doc.width, c.doc.height, c.doc.frame.layers.length);
      final capped = newBudget < rec ? newBudget : rec;
      if (c.undo.budgetBytes != capped) {
        c.undo.budgetBytes = capped;
      }
    }

    settings.addListener(onSettings);
    try {
      await _nav.currentState!.push(
        MaterialPageRoute(
          builder: (_) => LocaleScope(
            model: locale,
            child: EditorScreen(c: c, settings: settings),
          ),
        ),
      );
    } finally {
      settings.removeListener(onSettings);
      c.undo.clear();
    }
  }

  @override
  Widget build(BuildContext context) {
    return LocaleScope(
      model: locale,
      child: MaterialApp(
        navigatorKey: _nav,
        title: 'PixStudio',
        debugShowCheckedModeBanner: false,
        theme: Px.theme(settings.appearance),
        builder: (context, child) {
          final mq = MediaQuery.of(context);
          return MediaQuery(
            data: mq.copyWith(
              textScaler: TextScaler.linear(
                mq.textScaler.scale(1) * Px.uiScale,
              ),
            ),
            child: child!,
          );
        },
        home: GalleryScreen(
          store: store,
          settings: settings,
          onOpen: _open,
          onSettings: () => _nav.currentState!.push(
            MaterialPageRoute(
              builder: (_) => LocaleScope(
                model: locale,
                child: _SettingsRoute(settings: settings),
              ),
            ),
          ),
          onCreated: (doc, id) => _pushEditor(doc, id),
        ),
      ),
    );
  }
}

class _SettingsRoute extends StatelessWidget {
  const _SettingsRoute({required this.settings});
  final SettingsController settings;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Px.of(context).bg,
      body: SettingsScreen(settings: settings),
    );
  }
}
