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
    } catch (_) {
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

  Future<void> _newProject() async {
    if (_busy) return;
    final result = await showPxDialog<(PaintDocument, String)>(
      context,
      const NewProjectDialog(),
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
      style: Px.display(context, width < 620 ? 40 : 52),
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
      label: tr(context, 'New project'),
      icon: Icons.add,
      onTap: _newProject,
    );
    if (width < 620) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: title),
              const SizedBox(width: 12),
              settingsButton,
            ],
          ),
          const SizedBox(height: 8),
          tagline,
          const SizedBox(height: 18),
          newButton,
        ],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [title, const SizedBox(height: 8), tagline],
        ),
        const Spacer(),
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
          Positioned.fill(child: CustomPaint(painter: _GlowBgPainter(t))),
          SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final width = constraints.maxWidth;
                final pad = width < 600 ? 16.0 : 28.0;
                final cols = width < 640
                    ? 2
                    : width < 1000
                        ? 3
                        : width < 1360
                            ? 4
                            : width < 1720
                                ? 5
                                : 6;
                final projects = _projects;
                return CustomScrollView(
                  slivers: [
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(pad, 28, pad, 22),
                        child: _header(context, width),
                      ),
                    ),
                    if (projects == null)
                      SliverFillRemaining(
                        hasScrollBody: false,
                        child: Center(
                          child: SizedBox(
                            width: 26,
                            height: 26,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: t.accent,
                            ),
                          ),
                        ),
                      )
                    else if (projects.isEmpty)
                      SliverFillRemaining(
                        hasScrollBody: false,
                        child: _EmptyState(onNew: _newProject),
                      )
                    else ...[
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: EdgeInsets.fromLTRB(pad, 4, pad, 12),
                          child: Row(
                            children: [
                              Text(
                                tr(context, 'Projects'),
                                style: Px.body(context, 13,
                                    weight: FontWeight.w700, color: t.muted),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                '${projects.length}',
                                style: Px.body(context, 13,
                                    color: t.muted.withValues(alpha: 0.7)),
                              ),
                            ],
                          ),
                        ),
                      ),
                      SliverPadding(
                        padding: EdgeInsets.fromLTRB(pad, 0, pad, 36),
                        sliver: SliverGrid(
                          gridDelegate:
                              SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: cols,
                            mainAxisSpacing: 16,
                            crossAxisSpacing: 16,
                            childAspectRatio: 0.8,
                          ),
                          delegate: SliverChildBuilderDelegate(
                            (context, i) {
                              final meta = projects[i];
                              return _ProjectCard(
                                key: ValueKey(meta.id),
                                meta: meta,
                                store: widget.store,
                                index: i,
                                onOpen: () => widget.onOpen(meta.id),
                                onActions: () => _showActions(meta),
                              );
                            },
                            childCount: projects.length,
                          ),
                        ),
                      ),
                    ],
                  ],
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
    required this.index,
    required this.onOpen,
    required this.onActions,
  });

  final ProjectMeta meta;
  final ProjectStore store;
  final int index;
  final VoidCallback onOpen;
  final VoidCallback onActions;

  @override
  State<_ProjectCard> createState() => _ProjectCardState();
}

class _ProjectCardState extends State<_ProjectCard> {
  late Future<File?> _thumb;
  bool _entered = false;
  bool _hovered = false;

  @override
  void initState() {
    super.initState();
    _thumb = _loadThumb();
    Future.delayed(Duration(milliseconds: 40 * math.min(widget.index, 11)), () {
      if (mounted) setState(() => _entered = true);
    });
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

  Widget _placeholder(PxTokens t) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [t.canvasBg, Color.lerp(t.canvasBg, t.glow, 0.16)!],
        ),
      ),
      child: Center(
        child: Icon(
          Icons.brush_outlined,
          size: 26,
          color: t.muted.withValues(alpha: 0.55),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Px.of(context);
    final meta = widget.meta;
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onOpen,
        child: AnimatedScale(
          scale: _hovered ? 1.025 : 1.0,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          child: AnimatedOpacity(
            opacity: _entered ? 1 : 0,
            duration: const Duration(milliseconds: 420),
            child: AnimatedSlide(
              offset: _entered ? Offset.zero : const Offset(0, 0.06),
              duration: const Duration(milliseconds: 420),
              curve: Curves.easeOutCubic,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(Px.radiusCard),
                  boxShadow: _hovered
                      ? [
                          BoxShadow(
                            color: t.glow.withValues(alpha: 0.22),
                            blurRadius: 30,
                            offset: const Offset(0, 8),
                          ),
                        ]
                      : [],
                ),
                child: GlassPanel(
                  radius: Px.radiusCard,
                  padding: const EdgeInsets.all(10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(14),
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
                                    fit: BoxFit.cover,
                                    gaplessPlayback: true,
                                    errorBuilder: (context, _, _) =>
                                        _placeholder(t),
                                  );
                                },
                              ),
                              if (meta.frameCount > 1)
                                Positioned(
                                  top: 8,
                                  right: 8,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 7, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: t.pill,
                                      borderRadius: BorderRadius.circular(999),
                                      border: Border.all(color: t.panelBorder),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(Icons.movie_outlined,
                                            size: 10, color: t.pillText),
                                        const SizedBox(width: 3),
                                        Text(
                                          '${meta.frameCount}',
                                          style: Px.body(context, 10,
                                              weight: FontWeight.w700,
                                              color: t.pillText),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              meta.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style:
                                  Px.body(context, 14, weight: FontWeight.w600),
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
                                  padding: const EdgeInsets.all(5),
                                  child: Icon(Icons.more_horiz,
                                      size: 17, color: t.muted),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${meta.width}×${meta.height} · ${_fmtDate(meta.modified)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Px.body(context, 11, color: t.muted),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ProjectActionsSheet extends StatelessWidget {
  const _ProjectActionsSheet({required this.meta});

  final ProjectMeta meta;

  Widget _action(BuildContext context, IconData icon, String label,
      String value, Color color) {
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
                style:
                    Px.body(context, 14, weight: FontWeight.w600, color: color),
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
          _action(context, Icons.folder_open_outlined, tr(context, 'Open'),
              'open', t.text),
          _action(context, Icons.edit_outlined, tr(context, 'Rename'), 'rename',
              t.text),
          _action(context, Icons.content_copy, tr(context, 'Duplicate'),
              'duplicate', t.text),
          _action(context, Icons.delete_outline, tr(context, 'Delete'),
              'delete', t.danger),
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
                  child: Text(tr(context, 'Delete'),
                      style: Px.display(context, 22)),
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
                style: Px.body(context, 14,
                    weight: FontWeight.w700, color: t.pill),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyState extends StatefulWidget {
  const _EmptyState({required this.onNew});

  final VoidCallback onNew;

  @override
  State<_EmptyState> createState() => _EmptyStateState();
}

class _EmptyStateState extends State<_EmptyState>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2600),
  )..repeat(reverse: true);
  late final CurvedAnimation _breath =
      CurvedAnimation(parent: _pulse, curve: Curves.easeInOut);

  @override
  void dispose() {
    _breath.dispose();
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Px.of(context);
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 190,
            height: 190,
            child: AnimatedBuilder(
              animation: _breath,
              builder: (context, _) => CustomPaint(
                painter: _SpherePainter(t, _breath.value),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            tr(context, 'Start your first drawing'),
            style: Px.display(context, 26),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(
            tr(context, 'No projects yet'),
            style: Px.body(context, 13, color: t.muted),
          ),
          const SizedBox(height: 24),
          PxPill(
            label: tr(context, 'New project'),
            icon: Icons.add,
            onTap: widget.onNew,
          ),
        ],
      ),
    );
  }
}

class _SpherePainter extends CustomPainter {
  _SpherePainter(this.t, this.pulse);

  final PxTokens t;
  final double pulse;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide * 0.31;
    final haloRect = Rect.fromCircle(center: c, radius: r * 2.1);
    canvas.drawCircle(
      c,
      r * 2.1,
      Paint()
        ..shader = RadialGradient(
          colors: [
            t.glow.withValues(alpha: 0.26 + 0.12 * pulse),
            t.glow.withValues(alpha: 0),
          ],
        ).createShader(haloRect),
    );
    final sphereRect = Rect.fromCircle(center: c, radius: r);
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(-0.35, -0.4),
          radius: 1.15,
          colors: [
            Color(0xFFFFE3EB),
            Color(0xFFFF9EBB),
            Color(0xFFC46A8C),
            Color(0xFF8E4A66),
          ],
          stops: [0, 0.45, 0.8, 1],
        ).createShader(sphereRect),
    );
    canvas.drawCircle(
      c + Offset(-r * 0.34, -r * 0.44),
      r * 0.16,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.75)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );
  }

  @override
  bool shouldRepaint(covariant _SpherePainter old) =>
      old.pulse != pulse || old.t != t;
}

class _GlowBgPainter extends CustomPainter {
  _GlowBgPainter(this.t);

  final PxTokens t;

  void _glow(Canvas canvas, Offset center, double radius, Color color) {
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..shader = RadialGradient(
          colors: [color, color.withValues(alpha: 0)],
        ).createShader(Rect.fromCircle(center: center, radius: radius)),
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = t.bg);
    final base = size.shortestSide;
    _glow(canvas, Offset(size.width * 0.16, size.height * 0.06), base * 0.95,
        t.bgGlow);
    _glow(
        canvas,
        Offset(size.width * 0.88, size.height * 0.94),
        base * 0.85,
        Color.lerp(t.glow, const Color(0xFFE8A87C), 0.6)!
            .withValues(alpha: 0.09));
    _glow(canvas, Offset(size.width * 0.6, size.height * 0.42), base * 0.6,
        t.glow.withValues(alpha: 0.05));
  }

  @override
  bool shouldRepaint(covariant _GlowBgPainter old) => old.t != t;
}