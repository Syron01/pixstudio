import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../core/raster.dart';
import '../../engine/document.dart';
import '../../state/persistence.dart';
import '../../state/settings_controller.dart';
import '../glass.dart';
import '../l10n.dart';
import '../theme.dart';
import 'new_project_dialog.dart';

const double _contentMaxWidth = 1180;

class GalleryScreen extends StatefulWidget {
  const GalleryScreen({
    super.key,
    required this.store,
    required this.settings,
    required this.onOpen,
    required this.onSettings,
    required this.onCreated,
  });

  final ProjectStore store;
  final SettingsController settings;
  final void Function(String id) onOpen;
  final VoidCallback onSettings;
  final void Function(PaintDocument doc, String id) onCreated;

  @override
  State<GalleryScreen> createState() => _GalleryScreenState();
}

class _GalleryScreenState extends State<GalleryScreen>
    with WidgetsBindingObserver {
  List<ProjectMeta>? _projects;
  bool _busy = false;
  ModalRoute<dynamic>? _route;
  bool _covered = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route != _route) {
      _route?.secondaryAnimation?.removeStatusListener(_onCoverStatus);
      _route = route;
      _route?.secondaryAnimation?.addStatusListener(_onCoverStatus);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _route?.secondaryAnimation?.removeStatusListener(_onCoverStatus);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  // A route pushed above us drives this route's secondary animation; when it
  // falls back to dismissed we are visible again. This gives "refresh on
  // return" without requiring a shared RouteObserver in MaterialApp.
  void _onCoverStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed) {
      _covered = true;
    } else if (status == AnimationStatus.dismissed && _covered) {
      _covered = false;
      _refresh();
    }
  }

  Future<void> _refresh() async {
    try {
      final list = await widget.store.list();
      if (mounted) setState(() => _projects = list);
    } catch (_) {
      if (mounted) {
        setState(() => _projects ??= <ProjectMeta>[]);
      }
    }
  }

  Future<void> _runBusy(Future<void> Function() op) async {
    if (_busy) return;
    final errorMessage = tr(context, 'Something went wrong');
    setState(() => _busy = true);
    try {
      await op();
    } catch (e, st) {
      debugPrint('PixStudio error: $e');
      debugPrintStack(stackTrace: st);
      if (mounted) _toast(errorMessage);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _toast(String message) {
    final t = Px.of(context);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message, style: Px.body(context, 13, color: t.pillText)),
        backgroundColor: t.pill,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<void> _newProject({String? presetLabel}) async {
    if (_busy) return;
    final result = await showNewProjectDialog(
      context,
      presetLabel: presetLabel,
    );
    if (!mounted || result == null) return;
    final (doc, id) = result;
    await _runBusy(() async {
      final thumb = await compute(_makeThumbnail, doc);
      await widget.store.save(doc, id, thumbnail: thumb);
      await _refresh();
      widget.onCreated(doc, id);
    });
  }

  Future<void> _showActions(ProjectMeta meta) async {
    final action = await showPxSheet<String>(
      context,
      _ProjectActionsSheet(meta: meta),
    );
    if (!mounted || action == null) return;
    switch (action) {
      case 'open':
        widget.onOpen(meta.id);
      case 'rename':
        await _rename(meta);
      case 'duplicate':
        await _duplicate(meta);
      case 'delete':
        await _delete(meta);
    }
  }

  Future<void> _rename(ProjectMeta meta) async {
    final controller = TextEditingController(text: meta.name);
    final name = await showPxDialog<String>(
      context,
      _RenameDialog(controller: controller),
    );
    controller.dispose();
    final trimmed = name?.trim() ?? '';
    if (!mounted || trimmed.isEmpty || trimmed == meta.name) return;
    await _runBusy(() async {
      final doc = await widget.store.load(meta.id);
      if (doc == null) return;
      doc.name = trimmed;
      await widget.store.save(doc, meta.id);
      await _refresh();
    });
  }

  Future<void> _duplicate(ProjectMeta meta) async {
    final suffix = tr(context, 'copy');
    await _runBusy(() async {
      await widget.store.duplicate(meta.id, '${meta.name} $suffix');
      await _refresh();
    });
  }

  Future<void> _delete(ProjectMeta meta) async {
    final confirmed = await showPxDialog<bool>(
      context,
      _DeleteDialog(meta: meta),
    );
    if (!mounted || confirmed != true) return;
    await _runBusy(() async {
      await widget.store.delete(meta.id);
      await _refresh();
    });
  }

  Widget _header(BuildContext context, double width) {
    final t = Px.of(context);
    final title = Text(
      'PixStudio',
      style: Px.display(context, width < 600 ? 36 : 44),
    );
    final tagline = Text(
      tr(context, 'Every pro feature free. No ads. No paywalls.'),
      style: Px.body(context, 13, color: t.muted),
    );
    final settingsButton = GlassCircle(
      icon: Icons.settings_outlined,
      tooltip: tr(context, 'Settings'),
      onTap: widget.onSettings,
    );
    final newButton = PxPill(
      label: tr(context, 'New canvas'),
      icon: Icons.add,
      selected: true,
      onTap: () => _newProject(),
    );
    if (width < 600) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: title),
              settingsButton,
            ],
          ),
          const SizedBox(height: 6),
          tagline,
          const SizedBox(height: 16),
          newButton,
        ],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [title, const SizedBox(height: 8), tagline],
          ),
        ),
        settingsButton,
        const SizedBox(width: 12),
        newButton,
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Px.of(context);
    return Scaffold(
      backgroundColor: t.bg,
      body: Stack(
        children: [
          SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final width = math.min(constraints.maxWidth, _contentMaxWidth);
                final pad = constraints.maxWidth < 600 ? 16.0 : 32.0;
                final inner = width - pad * 2;
                final cols = inner < 420
                    ? 2
                    : inner < 640
                    ? 3
                    : inner < 860
                    ? 4
                    : 5;
                final projects = _projects;
                return Center(
                  child: SizedBox(
                    width: width,
                    child: CustomScrollView(
                      slivers: [
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: EdgeInsets.fromLTRB(pad, 28, pad, 24),
                            child: _header(context, constraints.maxWidth),
                          ),
                        ),
                        if (projects == null)
                          const SliverFillRemaining(
                            hasScrollBody: false,
                            child: Center(
                              child: SizedBox(
                                width: 24,
                                height: 24,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              ),
                            ),
                          )
                        else if (projects.isEmpty)
                          SliverFillRemaining(
                            hasScrollBody: false,
                            child: _EmptyState(
                              pad: pad,
                              onNew: (preset) =>
                                  _newProject(presetLabel: preset),
                            ),
                          )
                        else ...[
                          SliverToBoxAdapter(
                            child: Padding(
                              padding: EdgeInsets.fromLTRB(pad, 0, pad, 14),
                              child: Row(
                                children: [
                                  Text(
                                    tr(context, 'Canvases'),
                                    style: Px.body(
                                      context,
                                      13,
                                      weight: FontWeight.w700,
                                      color: t.muted,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    '${projects.length}',
                                    style: Px.body(
                                      context,
                                      13,
                                      color: t.muted.withValues(alpha: 0.7),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          SliverPadding(
                            padding: EdgeInsets.fromLTRB(pad, 0, pad, 40),
                            sliver: SliverGrid(
                              gridDelegate:
                                  SliverGridDelegateWithFixedCrossAxisCount(
                                    crossAxisCount: cols,
                                    mainAxisSpacing: 16,
                                    crossAxisSpacing: 16,
                                    mainAxisExtent: 224,
                                  ),
                              delegate: SliverChildBuilderDelegate((
                                context,
                                i,
                              ) {
                                final meta = projects[i];
                                return _ProjectCard(
                                  key: ValueKey(meta.id),
                                  meta: meta,
                                  store: widget.store,
                                  onOpen: () => widget.onOpen(meta.id),
                                  onActions: () => _showActions(meta),
                                );
                              }, childCount: projects.length),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          Positioned.fill(
            child: IgnorePointer(
              ignoring: !_busy,
              child: AnimatedOpacity(
                opacity: _busy ? 1 : 0,
                duration: const Duration(milliseconds: 200),
                child: Container(
                  color: Colors.black.withValues(alpha: 0.35),
                  child: Center(
                    child: GlassPanel(
                      padding: const EdgeInsets.all(22),
                      child: SizedBox(
                        width: 28,
                        height: 28,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: t.accent,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// Runs in an isolate: compositing an 8192x8192 canvas on the UI thread would
// jank the entrance animation.
Raster _makeThumbnail(PaintDocument doc) {
  final out = Raster(doc.width, doc.height);
  for (var i = 0; i < out.bytes.length; i += 4) {
    out.bytes[i] = 255;
    out.bytes[i + 1] = 255;
    out.bytes[i + 2] = 255;
    out.bytes[i + 3] = 255;
  }
  for (final l in doc.layers) {
    if (l.visible) out.composite(l.raster, opacity: l.opacity, mode: l.blend);
  }
  final scale = 256 / math.max(doc.width, doc.height);
  return out.resized(
    (doc.width * scale).round().clamp(1, 256),
    (doc.height * scale).round().clamp(1, 256),
  );
}

String _fmtDate(DateTime d) {
  final now = DateTime.now();
  if (d.year == now.year && d.month == now.month && d.day == now.day) {
    return '${d.hour.toString().padLeft(2, '0')}:'
        '${d.minute.toString().padLeft(2, '0')}';
  }
  return '${d.day.toString().padLeft(2, '0')}.'
      '${d.month.toString().padLeft(2, '0')}.${d.year}';
}

class _ProjectCard extends StatefulWidget {
  const _ProjectCard({
    super.key,
    required this.meta,
    required this.store,
    required this.onOpen,
    required this.onActions,
  });

  final ProjectMeta meta;
  final ProjectStore store;
  final VoidCallback onOpen;
  final VoidCallback onActions;

  @override
  State<_ProjectCard> createState() => _ProjectCardState();
}

class _ProjectCardState extends State<_ProjectCard> {
  late Future<File?> _thumb;
  bool _hovered = false;

  @override
  void initState() {
    super.initState();
    _thumb = _loadThumb();
  }

  Future<File?> _loadThumb() async {
    final file = await widget.store.thumbFile(widget.meta.id);
    return await file.exists() ? file : null;
  }

  @override
  void didUpdateWidget(covariant _ProjectCard old) {
    super.didUpdateWidget(old);
    if (old.meta.modified != widget.meta.modified) {
      // thumb.png is overwritten in place; FileImage caches by path, so evict
      // or the card would keep showing the previous drawing.
      _thumb.then((f) {
        if (f != null) FileImage(f).evict();
      });
      _thumb = _loadThumb();
    }
  }

  Widget _placeholder(PxTokens t) => Center(
    child: Icon(
      Icons.brush_outlined,
      size: 24,
      color: t.muted.withValues(alpha: 0.5),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final t = Px.of(context);
    final meta = widget.meta;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onOpen,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: t.panel,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: _hovered ? t.accent.withValues(alpha: 0.6) : t.panelBorder,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: ColoredBox(
                    color: t.canvasBg,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        FutureBuilder<File?>(
                          future: _thumb,
                          builder: (context, snap) {
                            final file = snap.data;
                            if (file == null) return _placeholder(t);
                            return Image.file(
                              file,
                              fit: BoxFit.contain,
                              gaplessPlayback: true,
                              errorBuilder: (context, _, _) => _placeholder(t),
                            );
                          },
                        ),
                        if (meta.frameCount > 1)
                          Positioned(
                            top: 6,
                            right: 6,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: t.pill,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.movie_outlined,
                                    size: 10,
                                    color: t.pillText,
                                  ),
                                  const SizedBox(width: 3),
                                  Text(
                                    '${meta.frameCount}',
                                    style: Px.body(
                                      context,
                                      10,
                                      weight: FontWeight.w700,
                                      color: t.pillText,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 8, 0, 2),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            meta.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Px.body(
                              context,
                              13,
                              weight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${meta.width}×${meta.height} · '
                            '${_fmtDate(meta.modified)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Px.body(context, 11, color: t.muted),
                          ),
                        ],
                      ),
                    ),
                    Tooltip(
                      message: tr(context, 'More'),
                      child: Material(
                        color: Colors.transparent,
                        shape: const CircleBorder(),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap: widget.onActions,
                          child: Padding(
                            padding: const EdgeInsets.all(6),
                            child: Icon(
                              Icons.more_horiz,
                              size: 18,
                              color: t.muted,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProjectActionsSheet extends StatelessWidget {
  const _ProjectActionsSheet({required this.meta});

  final ProjectMeta meta;

  Widget _action(
    BuildContext context,
    IconData icon,
    String label,
    String value,
    Color color,
  ) {
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => Navigator.pop(context, value),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
          child: Row(
            children: [
              Icon(icon, size: 18, color: color),
              const SizedBox(width: 12),
              Text(
                label,
                style: Px.body(
                  context,
                  14,
                  weight: FontWeight.w600,
                  color: color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Px.of(context);
    return Material(
      color: Colors.transparent,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 2, 6, 10),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    meta.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Px.body(context, 15, weight: FontWeight.w700),
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  '${meta.width}×${meta.height}',
                  style: Px.body(context, 11, color: t.muted),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: t.panelBorder),
          const SizedBox(height: 6),
          _action(
            context,
            Icons.folder_open_outlined,
            tr(context, 'Open'),
            'open',
            t.text,
          ),
          _action(
            context,
            Icons.edit_outlined,
            tr(context, 'Rename'),
            'rename',
            t.text,
          ),
          _action(
            context,
            Icons.content_copy,
            tr(context, 'Duplicate'),
            'duplicate',
            t.text,
          ),
          _action(
            context,
            Icons.delete_outline,
            tr(context, 'Delete'),
            'delete',
            t.danger,
          ),
        ],
      ),
    );
  }
}

// showPxDialog does not provide a Material ancestor; PxField needs one.
class _RenameDialog extends StatelessWidget {
  const _RenameDialog({required this.controller});

  final TextEditingController controller;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(tr(context, 'Rename'), style: Px.display(context, 22)),
            const SizedBox(height: 16),
            PxField(
              controller: controller,
              hint: tr(context, 'Name'),
              autofocus: true,
              onSubmitted: (v) => Navigator.pop(context, v),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                PxPill(
                  label: tr(context, 'Cancel'),
                  filled: false,
                  onTap: () => Navigator.pop(context),
                ),
                const Spacer(),
                PxPill(
                  label: tr(context, 'Save'),
                  selected: true,
                  onTap: () => Navigator.pop(context, controller.text),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _DeleteDialog extends StatelessWidget {
  const _DeleteDialog({required this.meta});

  final ProjectMeta meta;

  @override
  Widget build(BuildContext context) {
    final t = Px.of(context);
    return Material(
      color: Colors.transparent,
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.warning_amber_rounded, color: t.danger, size: 22),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    tr(context, 'Delete'),
                    style: Px.display(context, 22),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              '${meta.name} · ${tr(context, 'This cannot be undone.')}',
              style: Px.body(context, 13, color: t.muted),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                PxPill(
                  label: tr(context, 'Cancel'),
                  filled: false,
                  onTap: () => Navigator.pop(context),
                ),
                const Spacer(),
                _DangerPill(
                  label: tr(context, 'Delete'),
                  onTap: () => Navigator.pop(context, true),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _DangerPill extends StatelessWidget {
  const _DangerPill({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = Px.of(context);
    return Material(
      color: t.danger,
      borderRadius: BorderRadius.circular(999),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.delete_outline, size: 16, color: t.pill),
              const SizedBox(width: 8),
              Text(
                label,
                style: Px.body(
                  context,
                  14,
                  weight: FontWeight.w700,
                  color: t.pill,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.pad, required this.onNew});

  final double pad;
  final void Function(String? presetLabel) onNew;

  @override
  Widget build(BuildContext context) {
    final t = Px.of(context);
    return Center(
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: pad, vertical: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 200,
                height: 132,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: t.panelBorder),
                ),
                child: Center(
                  child: Icon(
                    Icons.brush_outlined,
                    size: 36,
                    color: t.muted.withValues(alpha: 0.6),
                  ),
                ),
              ),
              const SizedBox(height: 28),
              Text(
                tr(context, 'Start your first canvas'),
                textAlign: TextAlign.center,
                style: Px.display(context, 28),
              ),
              const SizedBox(height: 10),
              Text(
                tr(
                  context,
                  'Pick a size for what you are making, from a square post to a phone wallpaper.',
                ),
                textAlign: TextAlign.center,
                style: Px.body(context, 14, color: t.muted),
              ),
              const SizedBox(height: 24),
              PxPill(
                label: tr(context, 'New canvas'),
                icon: Icons.add,
                selected: true,
                onTap: () => onNew(null),
              ),
              const SizedBox(height: 20),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final label in const ['Square', 'HD', 'Phone wallpaper'])
                    PxPill(
                      label: tr(context, label),
                      small: true,
                      filled: false,
                      onTap: () => onNew(label),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
