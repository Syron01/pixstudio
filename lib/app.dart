import 'package:flutter/material.dart';

import 'engine/document.dart';
import 'state/editor_controller.dart';
import 'state/persistence.dart';
import 'state/settings_controller.dart';
import 'ui/editor/editor_screen.dart';
import 'ui/gallery/gallery_screen.dart';
import 'ui/l10n.dart';
import 'ui/settings/settings_screen.dart';
import 'ui/theme.dart';

class PixStudioApp extends StatefulWidget {
  const PixStudioApp({super.key});

  @override
  State<PixStudioApp> createState() => _PixStudioAppState();
}

class _PixStudioAppState extends State<PixStudioApp> {
  final SettingsController settings = SettingsController();
  final ProjectStore store = ProjectStore();
  late final LocaleModel locale = LocaleModel(settings.locale);

  @override
  void initState() {
    super.initState();
    settings.addListener(() {
      locale.set(settings.locale);
      setState(() {});
    });
  }

  Future<void> _open(String id) async {
    final doc = await store.load(id);
    if (doc == null || !mounted) return;
    _pushEditor(doc, id);
  }

  void _pushEditor(PaintDocument doc, String id) {
    final c = EditorController(doc: doc, projectId: id, store: store);
    c.grid = settings.gridDefault;
    c.timelapseEnabled = settings.timelapseDefault;
    c.pressureEnabled = settings.pressureDefault;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => LocaleScope(
          model: locale,
          child: EditorScreen(c: c, settings: settings),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return LocaleScope(
      model: locale,
      child: MaterialApp(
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
          onSettings: () => Navigator.push(
            context,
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
