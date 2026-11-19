import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/raster.dart';
import '../../engine/document.dart';
import '../../platform/export.dart';
import '../../services/cloud_sync.dart';
import '../../state/persistence.dart';
import '../../state/settings_controller.dart';
import '../dialogs/cloud_sync_sheet.dart';
import '../glass.dart';
import '../l10n.dart';
import '../theme.dart';
import 'new_project_dialog.dart';

const double _contentMaxWidth = 1360;
const double _topBarHeight = 56;
const double _bottomBarHeight = 60;
const double _tileGap = 12;
const double _titleHeight = 46;
const Color _ibisRed = Color(0xFFE5242A);
const Color _disabledIcon = Color(0xFF7A7A7A);

enum _GallerySort { newest, name }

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
  bool _selectMode = false;
  bool _searchOpen = false;
  _GallerySort _sort = _GallerySort.newest;
  String _query = '';
  final TextEditingController _searchCtrl = TextEditingController();
  final Set<String> _selected = <String>{};
  final GlobalKey _moreKey = GlobalKey();
  ModalRoute<dynamic>? _route;
  bool _covered = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _searchCtrl.addListener(_onSearchChanged);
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
    _searchCtrl.removeListener(_onSearchChanged);
    _searchCtrl.dispose();
    super.dispose();
  }

  void _onSearchChanged() {
    final next = _searchCtrl.text;
    if (next != _query) setState(() => _query = next);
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

  List<ProjectMeta> get _list => _projects ?? const <ProjectMeta>[];

  List<ProjectMeta> get _visibleList {
    final q = _query.trim().toLowerCase();
    final filtered = q.isEmpty
        ? List<ProjectMeta>.of(_list)
        : _list.where((m) => m.name.toLowerCase().contains(q)).toList();
    if (_sort == _GallerySort.name) {
      filtered.sort((a, b) {
        final cmp = a.name.toLowerCase().compareTo(b.name.toLowerCase());
        return cmp != 0 ? cmp : b.modified.compareTo(a.modified);
      });
    }
    return filtered;
  }

  Future<void> _refresh() async {
    try {
      final list = await widget.store.list();
      if (!mounted) return;
      setState(() {
        _projects = list;
        _selected.removeWhere((id) => !list.any((m) => m.id == id));
      });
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

  Future<void> _openCloud() async {
    await showCloudSyncSheet(context, widget.store, onChanged: _refresh);
    if (mounted) _refresh();
  }

  Future<void> _backupProject(ProjectMeta meta) async {
    final svc = CloudSyncService.instance;
    final ok = await svc.backup(widget.store, meta.id, meta.name,
        width: meta.width, height: meta.height);
    if (!mounted) return;
    if (ok) {
      _toast(tr(context, 'Backed up to cloud'));
    } else if (svc.error == 'sign-in-required') {
      await _openCloud();
    } else {
      _toast(svc.error == 'too-large'
          ? tr(context, 'Project is too large (max 8 MB)')
          : tr(context, 'Cloud backup failed'));
    }
  }

  Future<void> _shareProject(ProjectMeta meta) async {
    final svc = CloudSyncService.instance;
    final code = await svc.share(widget.store, meta.id, meta.name);
    if (!mounted) return;
    if (code == null) {
      if (svc.error == 'sign-in-required') {
        await _openCloud();
      } else {
        _toast(tr(context, 'Cloud backup failed'));
      }
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr(ctx, 'Share code')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SelectableText(
              code,
              style: Px.body(ctx, 26,
                  weight: FontWeight.w700, color: Px.of(ctx).text),
            ),
            const SizedBox(height: 8),
            Text(
              tr(ctx, 'Codes are created from a project menu and expire after 30 days.'),
              style: Px.body(ctx, 12, color: Px.of(ctx).muted),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: code));
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: Text(tr(ctx, 'Copy')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(tr(ctx, 'Close')),
          ),
        ],
      ),
    );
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

  // ---- selection ---------------------------------------------------------

  void _toggleSelectMode() {
    setState(() {
      _selectMode = !_selectMode;
      _selected.clear();
    });
  }

  void _toggleSelected(String id) {
    setState(() {
      if (!_selected.remove(id)) _selected.add(id);
    });
  }

  void _selectAllVisible(List<ProjectMeta> visible) {
    setState(() {
      final allSelected =
          visible.isNotEmpty && visible.every((m) => _selected.contains(m.id));
      if (allSelected) {
        _selected.removeAll(visible.map((m) => m.id));
      } else {
        _selected.addAll(visible.map((m) => m.id));
      }
    });
  }

  void _toggleSort() {
    setState(() {
      _sort = _sort == _GallerySort.newest
          ? _GallerySort.name
          : _GallerySort.newest;
    });
  }

  void _openSearch() {
    setState(() => _searchOpen = true);
  }

  void _closeSearch() {
    _searchCtrl.clear();
    setState(() {
      _searchOpen = false;
      _query = '';
    });
  }

  /// What the bottom bar and the "Please select" popup act on: the selection
  /// in select mode, otherwise the first visible artwork.
  List<ProjectMeta> _targets() {
    if (_selectMode) {
      return _list.where((m) => _selected.contains(m.id)).toList();
    }
    final visible = _visibleList;
    if (visible.isNotEmpty) return [visible.first];
    return _list.isEmpty ? const <ProjectMeta>[] : [_list.first];
  }

  void _openFirstTarget() {
    final targets = _targets();
    if (targets.isNotEmpty) widget.onOpen(targets.first.id);
  }

  // ---- creating, renaming, duplicating, deleting -------------------------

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

  Future<void> _importPhotoAsProject() async {
    if (_busy) return;
    final picked = await Exporter.pickImage();
    if (!mounted || picked == null) return;
    await _runBusy(() async {
      var raster = picked;
      final maxSide = math.max(raster.width, raster.height);
      if (maxSide > 8192) {
        final scale = 8192 / maxSide;
        raster = raster.resized(
          (raster.width * scale).round().clamp(16, 8192),
          (raster.height * scale).round().clamp(16, 8192),
        );
      } else if (raster.width < 16 || raster.height < 16) {
        raster = raster.resized(
          raster.width.clamp(16, 8192),
          raster.height.clamp(16, 8192),
        );
      }
      final doc = PaintDocument(
        width: raster.width,
        height: raster.height,
        name: '${tr(context, 'Photo')} ${_list.length + 1}',
        frames: [
          Frame(
            layers: [PaintLayer(id: 'base', name: 'Layer 1', raster: raster)],
          ),
        ],
      );
      final id = DateTime.now().microsecondsSinceEpoch.toString();
      final thumb = await compute(_makeThumbnail, doc);
      await widget.store.save(doc, id, thumbnail: thumb);
      await _refresh();
      widget.onCreated(doc, id);
    });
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
      await widget.store.rename(meta.id, trimmed);
      await _refresh();
    });
  }

  Future<void> _duplicate(List<ProjectMeta> targets) async {
    final suffix = tr(context, 'copy');
    await _runBusy(() async {
      for (final m in targets) {
        await widget.store.duplicate(m.id, '${m.name} $suffix');
      }
      await _refresh();
    });
  }

  Future<void> _delete(List<ProjectMeta> targets) async {
    final subject = targets.length == 1
        ? targets.first.name
        : '${targets.length} ${tr(context, 'artworks')}';
    final confirmed = await showPxDialog<bool>(
      context,
      _DeleteDialog(subject: subject),
    );
    if (!mounted || confirmed != true) return;
    await _runBusy(() async {
      for (final m in targets) {
        await widget.store.delete(m.id);
      }
      setState(() {
        _selected.clear();
        _selectMode = false;
      });
      await _refresh();
    });
  }

  Future<void> _exportPng(ProjectMeta meta) async {
    final exported = tr(context, 'Exported');
    await _runBusy(() async {
      final doc = await widget.store.load(meta.id);
      if (doc == null) return;
      final bytes = await compute(_encodePng, doc);
      final ok = await Exporter.saveBytes(bytes, '${doc.name}.png');
      if (mounted && ok) _toast(exported);
    });
  }

  // ---- popups and sheets -------------------------------------------------

  double _moreAnchorX() {
    final box = _moreKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) {
      return MediaQuery.sizeOf(context).width / 2;
    }
    return box.localToGlobal(box.size.center(Offset.zero)).dx;
  }

  Future<void> _showCardActions(ProjectMeta meta) async {
    final choice = await showPxSheet<String>(
      context,
      _ProjectActionsSheet(meta: meta),
    );
    if (!mounted || choice == null) return;
    switch (choice) {
      case 'open':
        widget.onOpen(meta.id);
      case 'rename':
        await _rename(meta);
      case 'duplicate':
        await _duplicate([meta]);
      case 'png':
        await _exportPng(meta);
      case 'cloud':
        await _backupProject(meta);
      case 'share':
        await _shareProject(meta);
      case 'import':
        await _importPhotoAsProject();
      case 'delete':
        await _delete([meta]);
    }
  }

  Future<void> _showCardContextMenu(
    ProjectMeta meta,
    Offset globalPosition,
  ) async {
    final t = Px.of(context);
    final overlay =
        Overlay.of(context).context.findRenderObject() as RenderBox?;
    final size = overlay?.size ?? MediaQuery.sizeOf(context);
    final position = RelativeRect.fromLTRB(
      globalPosition.dx,
      globalPosition.dy,
      size.width - globalPosition.dx,
      size.height - globalPosition.dy,
    );

    PopupMenuItem<String> item({
      required String value,
      required IconData icon,
      required String label,
      Color? color,
    }) {
      final fg = color ?? t.text;
      return PopupMenuItem<String>(
        value: value,
        height: 44,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 18, color: fg),
            const SizedBox(width: 12),
            Text(
              label,
              style: Px.body(
                context,
                14,
                weight: FontWeight.w500,
                color: fg,
              ),
            ),
          ],
        ),
      );
    }

    final choice = await showMenu<String>(
      context: context,
      position: position,
      color: t.panel,
      elevation: 6,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: t.panelBorder),
      ),
      items: [
        item(
          value: 'open',
          icon: Icons.open_in_new_rounded,
          label: tr(context, 'Open'),
        ),
        item(
          value: 'rename',
          icon: Icons.edit_outlined,
          label: tr(context, 'Rename'),
        ),
        item(
          value: 'export',
          icon: Icons.ios_share_rounded,
          label: tr(context, 'Export'),
        ),
        item(
          value: 'duplicate',
          icon: Icons.copy_rounded,
          label: tr(context, 'Duplicate'),
        ),
        const PopupMenuDivider(height: 1),
        item(
          value: 'delete',
          icon: Icons.delete_outline,
          label: tr(context, 'Delete'),
          color: t.danger,
        ),
      ],
    );
    if (!mounted || choice == null) return;
    switch (choice) {
      case 'open':
        widget.onOpen(meta.id);
      case 'rename':
        await _rename(meta);
      case 'export':
        await _exportPng(meta);
      case 'duplicate':
        await _duplicate([meta]);
      case 'delete':
        await _delete([meta]);
    }
  }

  Future<void> _showPleaseSelect(List<ProjectMeta> targets) async {
    if (targets.isEmpty) return;
    final anchor = _moreAnchorX();
    final bottom = _bottomBarHeight + MediaQuery.paddingOf(context).bottom;
    final choice = await showGeneralDialog<String>(
      context: context,
      barrierDismissible: true,
      barrierLabel: tr(context, 'Cancel'),
      barrierColor: Colors.transparent,
      transitionDuration: const Duration(milliseconds: 120),
      pageBuilder: (ctx, _, _) => _PleaseSelectPopup(
        anchorX: anchor,
        bottomOffset: bottom,
        single: targets.length == 1,
      ),
    );
    if (!mounted || choice == null) return;
    switch (choice) {
      case 'delete':
        await _delete(targets);
      case 'duplicate':
        await _duplicate(targets);
      case 'rename':
        await _rename(targets.first);
      case 'png':
        await _exportPng(targets.first);
    }
  }

  Future<int> _totalSize() async {
    final dir = await widget.store.root();
    if (!await dir.exists()) return 0;
    var total = 0;
    await for (final e in dir.list(recursive: true)) {
      if (e is File) total += await e.length();
    }
    return total;
  }

  Future<void> _showFolderInfo() async {
    await showPxSheet<void>(
      context,
      _FolderInfoSheet(count: _list.length, size: _totalSize()),
    );
  }

  // ---- build -------------------------------------------------------------

  Widget _topBar(PxTokens t) {
    final count = _list.length;
    final title = _selectMode
        ? '${_selected.length} ${tr(context, 'selected')}'
        : '${tr(context, 'My Gallery')} ($count)';
    final selectEnabled = _selectMode || count > 0;
    return ColoredBox(
      color: t.bar,
      child: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: _contentMaxWidth),
            child: SizedBox(
              height: _topBarHeight,
              child: Row(
                children: [
                  const SizedBox(width: 4),
                  IconButton(
                    tooltip: tr(context, 'Settings'),
                    constraints: const BoxConstraints(
                      minWidth: 44,
                      minHeight: 44,
                    ),
                    icon: Icon(Icons.settings_outlined, color: t.link),
                    onPressed: widget.onSettings,
                  ),
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: Px.body(
                        context,
                        17,
                        weight: FontWeight.w700,
                        color: t.onBar,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: tr(context, 'Cloud'),
                    constraints: const BoxConstraints(
                      minWidth: 44,
                      minHeight: 44,
                    ),
                    icon: Icon(Icons.cloud_outlined, color: t.link),
                    onPressed: _openCloud,
                  ),
                  TextButton(
                    onPressed: selectEnabled ? _toggleSelectMode : null,
                    style: TextButton.styleFrom(
                      foregroundColor: t.link,
                      disabledForegroundColor: _disabledIcon,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      minimumSize: const Size(56, 44),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: Text(
                      _selectMode ? tr(context, 'Done') : tr(context, 'Select'),
                      style: Px.body(
                        context,
                        16,
                        weight: FontWeight.w600,
                        color: selectEnabled ? t.link : _disabledIcon,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _toolbar(
    PxTokens t,
    double width,
    List<ProjectMeta> visible,
  ) {
    final compact = width < 380;
    if (_selectMode) {
      final allSelected =
          visible.isNotEmpty && visible.every((m) => _selected.contains(m.id));
      final targets = _targets();
      return Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 2),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              _ToolChip(
                icon: allSelected
                    ? Icons.deselect_rounded
                    : Icons.select_all_rounded,
                label: allSelected
                    ? tr(context, 'Clear')
                    : tr(context, 'Select all'),
                tooltip: allSelected
                    ? tr(context, 'Clear')
                    : tr(context, 'Select all'),
                onTap: visible.isEmpty ? null : () => _selectAllVisible(visible),
              ),
              const SizedBox(width: 8),
              _ToolChip(
                icon: Icons.copy_rounded,
                label: tr(context, 'Duplicate'),
                tooltip: tr(context, 'Duplicate'),
                onTap: targets.isEmpty ? null : () => _duplicate(targets),
              ),
              const SizedBox(width: 8),
              _ToolChip(
                icon: Icons.delete_outline,
                label: tr(context, 'Delete'),
                tooltip: tr(context, 'Delete'),
                danger: true,
                onTap: targets.isEmpty ? null : () => _delete(targets),
              ),
            ],
          ),
        ),
      );
    }

    if (_searchOpen) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 2),
        child: Row(
          children: [
            Expanded(
              child: PxField(
                controller: _searchCtrl,
                hint: tr(context, 'Search artworks'),
                autofocus: true,
              ),
            ),
            const SizedBox(width: 6),
            IconButton(
              tooltip: tr(context, 'Close'),
              constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
              icon: Icon(Icons.close_rounded, color: t.onPaper),
              onPressed: _closeSearch,
            ),
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 2),
      child: Row(
        children: [
          Expanded(
            child: _ToolChip(
              icon: Icons.search_rounded,
              label: tr(context, 'Search'),
              tooltip: tr(context, 'Search artworks'),
              alignLeft: true,
              onTap: _openSearch,
            ),
          ),
          const SizedBox(width: 8),
          _ToolChip(
            icon: _sort == _GallerySort.newest
                ? Icons.schedule_rounded
                : Icons.sort_by_alpha_rounded,
            label: _sort == _GallerySort.newest
                ? tr(context, 'Newest')
                : tr(context, 'Name'),
            tooltip:
                '${tr(context, 'Sort by')}: ${_sort == _GallerySort.newest ? tr(context, 'Newest') : tr(context, 'Name')}',
            onTap: _toggleSort,
          ),
          const SizedBox(width: 8),
          _ToolChip(
            icon: Icons.add_photo_alternate_outlined,
            label: compact ? null : tr(context, 'Import'),
            tooltip: tr(context, 'Import photo'),
            onTap: _importPhotoAsProject,
          ),
        ],
      ),
    );
  }

  Widget _bottomBar(PxTokens t, bool canAct) {
    Widget icon(IconData data, String tip, VoidCallback? onTap, {Key? key}) {
      return IconButton(
        key: key,
        tooltip: tip,
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
        icon: Icon(
          data,
          size: 25,
          color: onTap == null ? _disabledIcon : t.link,
        ),
        onPressed: onTap,
      );
    }

    return ColoredBox(
      color: t.bar,
      child: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: _contentMaxWidth),
            child: SizedBox(
              height: _bottomBarHeight,
              child: Row(
                children: [
                  const SizedBox(width: 4),
                  icon(Icons.add, tr(context, 'New canvas'), () => _newProject()),
                  icon(
                    Icons.info_outline,
                    tr(context, 'Folder information'),
                    _showFolderInfo,
                  ),
                  icon(
                    Icons.play_arrow_rounded,
                    tr(context, 'Open'),
                    canAct ? _openFirstTarget : null,
                  ),
                  icon(
                    Icons.ios_share,
                    tr(context, 'Export'),
                    canAct
                        ? () {
                            final targets = _targets();
                            if (targets.isNotEmpty) _exportPng(targets.first);
                          }
                        : null,
                  ),
                  icon(
                    Icons.more_vert,
                    tr(context, 'More'),
                    canAct ? () => _showPleaseSelect(_targets()) : null,
                    key: _moreKey,
                  ),
                  const Spacer(),
                  Flexible(
                    child: TextButton(
                      onPressed: canAct ? _openFirstTarget : null,
                      style: TextButton.styleFrom(
                        foregroundColor: t.link,
                        disabledForegroundColor: _disabledIcon,
                        minimumSize: const Size(48, 44),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                      ),
                      child: Text(
                        tr(context, 'Edit'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Px.body(
                          context,
                          16,
                          weight: FontWeight.w600,
                          color: canAct ? t.link : _disabledIcon,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _body(PxTokens t) {
    final projects = _projects;
    if (projects == null) {
      return const Center(
        child: SizedBox(
          width: 24,
          height: 24,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }
    if (projects.isEmpty) {
      return _EmptyState(
        onNew: () => _newProject(),
        onImport: _importPhotoAsProject,
      );
    }
    final visible = _visibleList;
    return LayoutBuilder(
      builder: (context, c) {
        final width = math.min(c.maxWidth, _contentMaxWidth);
        final cols = width >= 1160
            ? 6
            : width >= 900
            ? 5
            : width >= 680
            ? 4
            : width >= 460
            ? 3
            : 2;
        const pad = 12.0;
        final cellW = (width - pad * 2 - _tileGap * (cols - 1)) / cols;
        return Center(
          child: SizedBox(
            width: width,
            child: Column(
              children: [
                _toolbar(t, width, visible),
                Expanded(
                  child: visible.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  tr(context, 'No matching artworks'),
                                  textAlign: TextAlign.center,
                                  style: Px.body(
                                    context,
                                    16,
                                    color: t.muted,
                                  ),
                                ),
                                const SizedBox(height: 14),
                                ConstrainedBox(
                                  constraints: const BoxConstraints(minHeight: 44),
                                  child: PxPill(
                                    label: tr(context, 'Clear search'),
                                    filled: false,
                                    onTap: _closeSearch,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        )
                      : GridView.builder(
                          padding: const EdgeInsets.fromLTRB(pad, 10, pad, 20),
                          gridDelegate:
                              SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: cols,
                            crossAxisSpacing: _tileGap,
                            mainAxisSpacing: _tileGap,
                            mainAxisExtent: cellW + _titleHeight,
                          ),
                          itemCount: visible.length,
                          itemBuilder: (context, i) {
                            final meta = visible[i];
                            final selected = _selected.contains(meta.id);
                            return _ArtTile(
                              key: ValueKey(meta.id),
                              meta: meta,
                              store: widget.store,
                              selectMode: _selectMode,
                              selected: selected,
                              onTap: () {
                                if (_selectMode) {
                                  _toggleSelected(meta.id);
                                } else {
                                  widget.onOpen(meta.id);
                                }
                              },
                              onMore: _selectMode
                                  ? null
                                  : () => _showCardActions(meta),
                              onContextMenu: _selectMode
                                  ? null
                                  : (pos) => _showCardContextMenu(meta, pos),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Px.of(context);
    final canAct = _targets().isNotEmpty;
    return Scaffold(
      backgroundColor: t.paper,
      body: Stack(
        children: [
          Column(
            children: [
              _topBar(t),
              Expanded(child: _body(t)),
              _bottomBar(t, canAct),
            ],
          ),
          Positioned.fill(
            child: IgnorePointer(
              ignoring: !_busy,
              child: AnimatedOpacity(
                opacity: _busy ? 1 : 0,
                duration: const Duration(milliseconds: 200),
                child: ColoredBox(
                  color: Colors.black.withValues(alpha: 0.35),
                  child: Center(
                    child: GlassPanel(
                      padding: const EdgeInsets.all(22),
                      child: const SizedBox(
                        width: 28,
                        height: 28,
                        child: CircularProgressIndicator(strokeWidth: 2),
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
  for (var i = 0; i < doc.layers.length; i++) {
    final l = doc.layers[i];
    if (l.clipped && i > 0) {
      if (!l.visible) continue;
      var baseIdx = i - 1;
      while (baseIdx > 0 && doc.layers[baseIdx].clipped) {
        baseIdx--;
      }
      if (!doc.layers[baseIdx].visible) continue;
      out.composite(l.raster,
          opacity: l.opacity, mode: l.blend, mask: doc.layers[baseIdx].raster);
    } else {
      if (!l.visible) continue;
      out.composite(l.raster, opacity: l.opacity, mode: l.blend);
    }
  }
  final scale = 256 / math.max(doc.width, doc.height);
  return out.resized(
    (doc.width * scale).round().clamp(1, 256),
    (doc.height * scale).round().clamp(1, 256),
  );
}

// Full-size PNG on a white page, same compositing as the editor's export.
Uint8List _encodePng(PaintDocument doc) {
  final out = Raster(doc.width, doc.height);
  for (var i = 0; i < out.bytes.length; i += 4) {
    out.bytes[i] = 255;
    out.bytes[i + 1] = 255;
    out.bytes[i + 2] = 255;
    out.bytes[i + 3] = 255;
  }
  for (var i = 0; i < doc.layers.length; i++) {
    final l = doc.layers[i];
    if (l.clipped && i > 0) {
      if (!l.visible) continue;
      var baseIdx = i - 1;
      while (baseIdx > 0 && doc.layers[baseIdx].clipped) {
        baseIdx--;
      }
      if (!doc.layers[baseIdx].visible) continue;
      out.composite(l.raster,
          opacity: l.opacity, mode: l.blend, mask: doc.layers[baseIdx].raster);
    } else {
      if (!l.visible) continue;
      out.composite(l.raster, opacity: l.opacity, mode: l.blend);
    }
  }
  return out.encodePng();
}

String _fmtBytes(int b) {
  if (b < 1024) return '$b B';
  if (b < 1024 * 1024) return '${(b / 1024).toStringAsFixed(1)} KB';
  return '${(b / 1024 / 1024).toStringAsFixed(1)} MB';
}

class _ToolChip extends StatelessWidget {
  const _ToolChip({
    required this.icon,
    this.label,
    this.tooltip,
    this.onTap,
    this.alignLeft = false,
    this.danger = false,
  });

  final IconData icon;
  final String? label;
  final String? tooltip;
  final VoidCallback? onTap;
  final bool alignLeft;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final t = Px.of(context);
    final fg = onTap == null
        ? _disabledIcon
        : danger
        ? t.danger
        : t.onPaper;
    final chip = Material(
      color: t.bar,
      borderRadius: BorderRadius.circular(999),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
          padding: EdgeInsets.symmetric(
            horizontal: label == null ? 10 : 14,
            vertical: 10,
          ),
          alignment: alignLeft ? Alignment.centerLeft : Alignment.center,
          child: Row(
            mainAxisSize: alignLeft ? MainAxisSize.max : MainAxisSize.min,
            children: [
              Icon(icon, size: 18, color: fg),
              if (label != null) ...[
                const SizedBox(width: 7),
                Flexible(
                  child: Text(
                    label!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Px.body(
                      context,
                      13,
                      weight: FontWeight.w600,
                      color: fg,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
    final interactive = MouseRegion(
      cursor: onTap != null
          ? SystemMouseCursors.click
          : SystemMouseCursors.basic,
      child: chip,
    );
    final tip = tooltip ?? label;
    return tip != null
        ? Tooltip(message: tip, child: interactive)
        : interactive;
  }
}

/// One artwork in the grid: a square thumbnail with a hairline border and a
/// soft shadow, title + dimensions + quick menu button below it.
class _ArtTile extends StatefulWidget {
  const _ArtTile({
    super.key,
    required this.meta,
    required this.store,
    required this.selectMode,
    required this.selected,
    required this.onTap,
    required this.onMore,
    this.onContextMenu,
  });

  final ProjectMeta meta;
  final ProjectStore store;
  final bool selectMode;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback? onMore;
  final ValueChanged<Offset>? onContextMenu;

  @override
  State<_ArtTile> createState() => _ArtTileState();
}

class _ArtTileState extends State<_ArtTile> {
  Future<Uint8List?> _thumb = Future.value();

  @override
  void initState() {
    super.initState();
    _thumb = _loadThumb();
  }

  // Read fresh bytes instead of building a FileImage: thumb.png is rewritten
  // in place on save, and the path-keyed image cache kept serving the old one.
  Future<Uint8List?> _loadThumb() async {
    final file = await widget.store.thumbFile(widget.meta.id);
    if (!await file.exists()) return null;
    try {
      return await file.readAsBytes();
    } catch (_) {
      return null;
    }
  }

  @override
  void didUpdateWidget(covariant _ArtTile old) {
    super.didUpdateWidget(old);
    if (old.meta.modified != widget.meta.modified || old.meta.id != widget.meta.id) {
      setState(() {
        _thumb = _loadThumb();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Px.of(context);
    final meta = widget.meta;
    return Tooltip(
      message: '${meta.name} · ${meta.width} × ${meta.height} px',
      waitDuration: const Duration(milliseconds: 500),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          onLongPress: widget.onMore,
          onSecondaryTapUp: widget.onContextMenu == null
              ? null
              : (details) => widget.onContextMenu!(details.globalPosition),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
            child: Column(
              children: [
          Expanded(
            child: Container(
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: const Color(0xFFFFFFFF),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: widget.selected ? t.link : t.panelBorder,
                  width: widget.selected ? 2 : 1,
                ),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x28000000),
                    blurRadius: 6,
                    offset: Offset(0, 2),
                  ),
                ],
              ),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  FutureBuilder<Uint8List?>(
                    future: _thumb,
                    builder: (context, snap) {
                      final bytes = snap.data;
                      if (bytes == null) return _placeholder();
                      return Image.memory(
                        bytes,
                        fit: BoxFit.contain,
                        gaplessPlayback: true,
                        errorBuilder: (context, _, _) => _placeholder(),
                      );
                    },
                  ),
                  if (widget.selectMode)
                    Positioned(
                      top: 6,
                      right: 6,
                      child: _SelectDot(selected: widget.selected, color: t.link),
                    ),
                ],
              ),
            ),
          ),
          SizedBox(
            height: _titleHeight,
            width: double.infinity,
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        meta.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Px.body(
                          context,
                          14,
                          weight: FontWeight.w600,
                          color: t.onPaper,
                        ),
                      ),
                      Text(
                        '${meta.width} × ${meta.height}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Px.body(
                          context,
                          11,
                          color: t.onPaper.withValues(alpha: 0.55),
                        ),
                      ),
                    ],
                  ),
                ),
                if (!widget.selectMode && widget.onMore != null)
                  SizedBox(
                    width: 44,
                    height: 44,
                    child: Material(
                      color: Colors.transparent,
                      shape: const CircleBorder(),
                      clipBehavior: Clip.antiAlias,
                      child: IconButton(
                        tooltip: tr(context, 'More'),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(
                          minWidth: 44,
                          minHeight: 44,
                        ),
                        icon: Icon(
                          Icons.more_horiz_rounded,
                          size: 20,
                          color: t.onPaper.withValues(alpha: 0.72),
                        ),
                        onPressed: widget.onMore,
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
      ),
    );
  }

  Widget _placeholder() => const Center(
    child: Icon(Icons.brush_outlined, size: 26, color: Color(0xFFBDBDBD)),
  );
}

class _SelectDot extends StatelessWidget {
  const _SelectDot({required this.selected, required this.color});

  final bool selected;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final t = Px.of(context);
    final isDark = t.bg.computeLuminance() < 0.5;
    final checkColor =
        color.computeLuminance() > 0.5 ? const Color(0xFF111111) : Colors.white;
    final unselectedBg =
        isDark ? const Color(0x66000000) : const Color(0xCCFFFFFF);
    final borderColor = selected ? color : Colors.white;

    return Container(
      width: 24,
      height: 24,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: selected ? color : unselectedBg,
        border: Border.all(color: borderColor, width: 1.5),
        boxShadow: const [
          BoxShadow(
            color: Color(0x33000000),
            blurRadius: 4,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: selected
          ? Icon(Icons.check, size: 15, color: checkColor)
          : null,
    );
  }
}

class _ProjectActionsSheet extends StatelessWidget {
  const _ProjectActionsSheet({required this.meta});

  final ProjectMeta meta;

  Widget _actionRow(
    BuildContext context, {
    required IconData icon,
    required String label,
    required String value,
    Color? color,
  }) {
    final t = Px.of(context);
    final fg = color ?? t.text;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => Navigator.pop(context, value),
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Icon(icon, size: 20, color: fg),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Px.body(
                    context,
                    15,
                    weight: FontWeight.w500,
                    color: fg,
                  ),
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
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
          Row(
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
                        17,
                        weight: FontWeight.w700,
                        color: t.text,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${meta.width} × ${meta.height} px',
                      style: Px.body(context, 12, color: t.muted),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: tr(context, 'Close'),
                constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                icon: Icon(Icons.close, color: t.muted),
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),
          const SizedBox(height: 10),
          DecoratedBox(
            decoration: BoxDecoration(
              color: t.well,
              borderRadius: BorderRadius.circular(14),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _actionRow(
                    context,
                    icon: Icons.open_in_new_rounded,
                    label: tr(context, 'Open'),
                    value: 'open',
                  ),
                  _actionRow(
                    context,
                    icon: Icons.edit_outlined,
                    label: tr(context, 'Rename'),
                    value: 'rename',
                  ),
                  _actionRow(
                    context,
                    icon: Icons.copy_rounded,
                    label: tr(context, 'Duplicate'),
                    value: 'duplicate',
                  ),
                  _actionRow(
                    context,
                    icon: Icons.ios_share_rounded,
                    label: tr(context, 'Save Image (PNG)'),
                    value: 'png',
                  ),
                  _actionRow(
                    context,
                    icon: Icons.cloud_upload_outlined,
                    label: tr(context, 'Back up to cloud'),
                    value: 'cloud',
                  ),
                  _actionRow(
                    context,
                    icon: Icons.link_rounded,
                    label: tr(context, 'Create share code'),
                    value: 'share',
                  ),
                  _actionRow(
                    context,
                    icon: Icons.add_photo_alternate_outlined,
                    label: tr(context, 'Import photo as new project'),
                    value: 'import',
                  ),
                  _actionRow(
                    context,
                    icon: Icons.delete_outline,
                    label: tr(context, 'Delete Permanently'),
                    value: 'delete',
                    color: t.danger,
                  ),
                ],
              ),
            ),
          ),
        ],
        ),
      ),
    );
  }
}

/// ibis "Please select" popup: a dark rounded panel above the bottom bar with
/// a small pointer aimed at the More (⋮) button, and a light list of actions.
class _PleaseSelectPopup extends StatelessWidget {
  const _PleaseSelectPopup({
    required this.anchorX,
    required this.bottomOffset,
    required this.single,
  });

  final double anchorX;
  final double bottomOffset;
  final bool single;

  static const double _arrowW = 22;
  static const double _arrowH = 10;

  Widget _row(
    BuildContext context,
    String label,
    String? value,
    Color color, {
    FontWeight weight = FontWeight.w400,
    bool center = false,
  }) {
    return InkWell(
      onTap: () => Navigator.pop(context, value),
      child: Container(
        constraints: const BoxConstraints(minHeight: 48),
        height: 52,
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 18),
        alignment: center ? Alignment.center : Alignment.centerLeft,
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Px.body(context, 16, weight: weight, color: color),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Px.of(context);
    final screen = MediaQuery.sizeOf(context).width;
    final width = math.min(screen - 24, 340.0);
    final left = (anchorX - width / 2).clamp(12.0, screen - width - 12);
    final items = <(String, String, Color)>[
      (tr(context, 'Delete Permanently'), 'delete', _ibisRed),
      (tr(context, 'Duplicate'), 'duplicate', t.text),
      if (single)
        (tr(context, 'Rename'), 'rename', t.text),
      if (single)
        (
          tr(context, 'Save Image (PNG)'),
          'png',
          t.text,
        ),
    ];
    return Stack(
      children: [
        Positioned(
          left: left,
          width: width,
          bottom: bottomOffset,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Material(
                color: t.panel,
                borderRadius: BorderRadius.circular(20),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(6, 6, 6, 4),
                      child: Row(
                        children: [
                          const SizedBox(width: 44, height: 44),
                          Expanded(
                            child: Text(
                              tr(context, 'Please select'),
                              textAlign: TextAlign.center,
                              style: Px.body(
                                context,
                                16,
                                weight: FontWeight.w600,
                                color: t.text,
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: tr(context, 'Close'),
                            constraints: const BoxConstraints(
                              minWidth: 44,
                              minHeight: 44,
                            ),
                            icon: Icon(Icons.close, color: t.muted, size: 20),
                            onPressed: () => Navigator.pop(context),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      margin: const EdgeInsets.fromLTRB(10, 0, 10, 8),
                      decoration: BoxDecoration(
                        color: t.well,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (var i = 0; i < items.length; i++) ...[
                            if (i > 0)
                              Divider(
                                height: 1,
                                thickness: 1,
                                color: t.panelBorder.withValues(alpha: 0.5),
                              ),
                            _row(context, items[i].$1, items[i].$2, items[i].$3),
                          ],
                        ],
                      ),
                    ),
                    Container(
                      margin: const EdgeInsets.fromLTRB(10, 0, 10, 10),
                      decoration: BoxDecoration(
                        color: t.well,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: _row(
                        context,
                        tr(context, 'Cancel'),
                        null,
                        t.text,
                        weight: FontWeight.w600,
                        center: true,
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(
                width: width,
                height: _arrowH,
                child: Stack(
                  children: [
                    Positioned(
                      left: (anchorX - left - _arrowW / 2).clamp(
                        12.0,
                        width - _arrowW - 12,
                      ),
                      top: 0,
                      child: CustomPaint(
                        size: const Size(_arrowW, _arrowH),
                        painter: _ArrowPainter(t.panel),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ArrowPainter extends CustomPainter {
  _ArrowPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width / 2, size.height)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_ArrowPainter old) => old.color != color;
}

/// ibis "Folder Information" sheet.
class _FolderInfoSheet extends StatelessWidget {
  const _FolderInfoSheet({required this.count, required this.size});

  final int count;
  final Future<int> size;

  Widget _line(BuildContext context, String label, Widget value) {
    final t = Px.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Flexible(
            child: Text(label, style: Px.body(context, 15, color: t.text)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Align(alignment: Alignment.centerRight, child: value),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Px.of(context);
    final valueStyle = Px.body(context, 15, color: t.text);
    return Material(
      color: Colors.transparent,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  tr(context, 'Folder Information'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Px.body(
                    context,
                    18,
                    weight: FontWeight.w700,
                    color: t.text,
                  ),
                ),
              ),
              IconButton(
                tooltip: tr(context, 'Done'),
                constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                icon: Icon(Icons.check, color: t.text),
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),
          const SizedBox(height: 6),
          DecoratedBox(
            decoration: BoxDecoration(
              color: t.well,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _line(
                    context,
                    tr(context, 'Folder Name'),
                    Text(
                      tr(context, 'My Gallery'),
                      textAlign: TextAlign.right,
                      style: valueStyle,
                    ),
                  ),
                  _line(
                    context,
                    tr(context, 'Total Size'),
                    FutureBuilder<int>(
                      future: size,
                      builder: (context, snap) => Text(
                        snap.hasData
                            ? _fmtBytes(snap.data!)
                            : tr(context, 'Calculating...'),
                        textAlign: TextAlign.right,
                        style: valueStyle,
                      ),
                    ),
                  ),
                  _line(
                    context,
                    tr(context, 'Content'),
                    Text(
                      '$count ${tr(context, 'artworks')}',
                      textAlign: TextAlign.right,
                      style: valueStyle,
                    ),
                  ),
                ],
              ),
            ),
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
                ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 44),
                  child: PxPill(
                    label: tr(context, 'Cancel'),
                    filled: false,
                    onTap: () => Navigator.pop(context),
                  ),
                ),
                const Spacer(),
                ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 44),
                  child: PxPill(
                    label: tr(context, 'Save'),
                    selected: true,
                    onTap: () => Navigator.pop(context, controller.text),
                  ),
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
  const _DeleteDialog({required this.subject});

  final String subject;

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
                    tr(context, 'Delete Permanently'),
                    style: Px.display(context, 22),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              '$subject · ${tr(context, 'This cannot be undone.')}',
              style: Px.body(context, 13, color: t.muted),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 44),
                  child: PxPill(
                    label: tr(context, 'Cancel'),
                    filled: false,
                    onTap: () => Navigator.pop(context),
                  ),
                ),
                const Spacer(),
                ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 44),
                  child: _DangerPill(
                    label: tr(context, 'Delete'),
                    onTap: () => Navigator.pop(context, true),
                  ),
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
    const fg = Color(0xFFFFFFFF);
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
              const Icon(Icons.delete_outline, size: 16, color: fg),
              const SizedBox(width: 8),
              Text(
                label,
                style: Px.body(
                  context,
                  14,
                  weight: FontWeight.w700,
                  color: fg,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Empty gallery: cream page, gray hint and the black "New canvas" button.
class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.onNew, required this.onImport});

  final VoidCallback onNew;
  final VoidCallback onImport;

  @override
  Widget build(BuildContext context) {
    final t = Px.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              tr(context, 'No artworks yet'),
              textAlign: TextAlign.center,
              style: Px.body(context, 18, color: t.muted),
            ),
            const SizedBox(height: 20),
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: PxBlackButton(label: tr(context, 'New canvas'), onTap: onNew),
            ),
            const SizedBox(height: 12),
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: PxPill(
                label: tr(context, 'Import photo'),
                icon: Icons.add_photo_alternate_outlined,
                filled: false,
                onTap: onImport,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
