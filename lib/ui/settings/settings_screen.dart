import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../services/auth_service.dart';
import '../../services/cloud_sync.dart';
import '../../state/settings_controller.dart';
import '../glass.dart';
import '../l10n.dart';
import '../theme.dart';
import 'theme_picker.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, required this.settings});

  final SettingsController settings;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  String _version = '1.0';

  @override
  void initState() {
    super.initState();
    widget.settings.addListener(_onSettings);
    _loadVersion();
  }

  @override
  void didUpdateWidget(covariant SettingsScreen old) {
    super.didUpdateWidget(old);
    if (old.settings != widget.settings) {
      old.settings.removeListener(_onSettings);
      widget.settings.addListener(_onSettings);
    }
  }

  @override
  void dispose() {
    widget.settings.removeListener(_onSettings);
    super.dispose();
  }

  void _onSettings() {
    if (mounted) setState(() {});
  }

  Future<void> _loadVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      if (mounted) setState(() => _version = info.version);
    } catch (_) {}
  }

  void _setLocale(int i) {
    final locale = i == 0 ? 'en' : 'tr';
    widget.settings.set('locale', locale);
    LocaleScope.of(context).set(locale);
  }

  // ---- building blocks -------------------------------------------------

  Widget _headerPill({
    required String label,
    required IconData icon,
    required VoidCallback onTap,
    required bool filled,
    String? tooltip,
  }) {
    final t = Px.of(context);
    final bg = filled ? t.pill : t.well;
    final fg = filled ? t.pillText : t.text;
    return Tooltip(
      message: tooltip ?? label,
      child: Semantics(
        button: true,
        label: label,
        child: Material(
          color: bg,
          borderRadius: BorderRadius.circular(999),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44, minWidth: 44),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(icon, size: 16, color: fg),
                    const SizedBox(width: 6),
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Px.body(context, 14, weight: FontWeight.w600, color: fg),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _header({bool compact = false}) {
    final t = Px.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        compact ? 12 : 20,
        12,
        compact ? 12 : 20,
        10,
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44),
        child: Row(
          children: [
            _headerPill(
              label: tr(context, 'Back'),
              icon: Icons.arrow_back_ios_new_rounded,
              onTap: () => Navigator.maybePop(context),
              filled: false,
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Text(
                  tr(context, 'Settings'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: Px.body(
                    context,
                    compact ? 18 : 21,
                    weight: FontWeight.w700,
                    color: t.text,
                  ),
                ),
              ),
            ),
            _headerPill(
              label: tr(context, 'Done'),
              icon: Icons.check_rounded,
              onTap: () => Navigator.maybePop(context),
              filled: true,
            ),
          ],
        ),
      ),
    );
  }

  Widget _section(String title, List<Widget> children) {
    final t = Px.of(context);
    final items = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      if (i > 0) items.add(const SizedBox(height: 16));
      items.add(children[i]);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(6, 18, 6, 8),
          child: Text(
            title,
            style: Px.body(context, 17, weight: FontWeight.w600, color: t.text),
          ),
        ),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: t.well,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: items),
        ),
      ],
    );
  }

  /// A label on the left (multi-line allowed) and a control on the right.
  Widget _row(String label, Widget trailing, {String? subtitle}) {
    final t = Px.of(context);
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 44),
      child: Row(
        children: [
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: Px.body(context, 17, color: t.text)),
                if (subtitle != null)
                  Text(subtitle, style: Px.body(context, 13, color: t.muted)),
              ],
            ),
          ),
          const SizedBox(width: 12),
          trailing,
        ],
      ),
    );
  }

  Widget _switchRow(String label, bool value, ValueChanged<bool> onChanged,
      {String? subtitle}) {
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(10),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => onChanged(!value),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: _row(
            label,
            Switch(
              value: value,
              onChanged: onChanged,
              materialTapTargetSize: MaterialTapTargetSize.padded,
            ),
            subtitle: subtitle,
          ),
        ),
      ),
    );
  }

  Widget _pillButton(String label, VoidCallback onTap) {
    final t = Px.of(context);
    return Material(
      color: t.pill,
      borderRadius: BorderRadius.circular(999),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 46),
          child: SizedBox(
            width: double.infinity,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Center(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Px.body(context, 16, weight: FontWeight.w500, color: t.pillText),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _showShortcuts() {
    return showDialog<void>(
      context: context,
      builder: (ctx) {
        final rows = <(String, String)>[
          ('B', tr(ctx, 'Brush')),
          ('E', tr(ctx, 'Eraser')),
          ('G', tr(ctx, 'Fill')),
          ('I', tr(ctx, 'Eyedropper')),
          ('M', tr(ctx, 'Selection')),
          ('V', tr(ctx, 'Move')),
          ('T', tr(ctx, 'Text')),
          ('Ctrl+T', tr(ctx, 'Transform')),
          ('R', tr(ctx, 'Shapes')),
          ('H', tr(ctx, 'Hand')),
          ('Space', tr(ctx, 'Hold to pan')),
          ('[ ]', tr(ctx, 'Brush size')),
          ('Ctrl+Z', tr(ctx, 'Undo')),
          ('Ctrl+Y / Ctrl+Shift+Z', tr(ctx, 'Redo')),
          ('Ctrl+S', tr(ctx, 'Save')),
          ('Ctrl+E', tr(ctx, 'Export')),
          ('+ / -', tr(ctx, 'Zoom in / out')),
          ('0', tr(ctx, 'Fit to screen')),
        ];
        final t = Px.of(ctx);
        return Dialog(
          backgroundColor: t.panel,
          insetPadding: const EdgeInsets.all(16),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400, maxHeight: 580),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 18, 20, 10),
                  child: Text(
                    tr(ctx, 'Keyboard Shortcuts'),
                    style: Px.body(ctx, 20, weight: FontWeight.w700, color: t.text),
                  ),
                ),
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                    child: Column(
                      children: [
                        for (final r in rows)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 5),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                Flexible(
                                  flex: 4,
                                  fit: FlexFit.tight,
                                  child: Align(
                                    alignment: Alignment.centerLeft,
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: t.well,
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        r.$1,
                                        style: Px.body(ctx, 13, weight: FontWeight.w600, color: t.text),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Flexible(
                                  flex: 5,
                                  fit: FlexFit.tight,
                                  child: Text(
                                    r.$2,
                                    style: Px.body(ctx, 15, color: t.text),
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      style: TextButton.styleFrom(
                        minimumSize: const Size(64, 44),
                      ),
                      child: Text(
                        tr(ctx, 'Close'),
                        style: Px.body(ctx, 15, weight: FontWeight.w600, color: t.link),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  // ---- build -----------------------------------------------------------

  // ---- sections --------------------------------------------------------

  Widget _themeSection(BuildContext context, SettingsController s) {
    return _section(tr(context, 'Theme'), [
      ThemePickerGrid(
        selectedId: s.themeId,
        onSelected: (id) => s.set('themeId', id),
      ),
    ]);
  }

  Widget _appearanceSection(BuildContext context, SettingsController s) {
    final densityLabels = [
      tr(context, 'Compact'),
      tr(context, 'Comfortable'),
      tr(context, 'Spacious'),
    ];
    return _section(tr(context, 'Appearance'), [
      ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44),
        child: PxSlider(
          value: s.cornerRadius,
          min: 4,
          max: 32,
          label: tr(context, 'Corner radius'),
          format: (v) => '${v.round()} px',
          onChanged: (v) => s.set('cornerRadius', v.roundToDouble()),
        ),
      ),
      ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44),
        child: PxSlider(
          value: s.uiScale,
          min: 0.8,
          max: 1.4,
          label: tr(context, 'UI scale'),
          format: (v) => '${(v * 100).round()}%',
          onChanged: (v) => s.set('uiScale', (v * 20).round() / 20),
        ),
      ),
      _row(
        tr(context, 'Density'),
        _Dropdown(
          labels: densityLabels,
          index: s.density.index,
          onChanged: (i) => s.set('density', PxDensity.values[i]),
        ),
      ),
      _row(
        tr(context, 'Editor layout'),
        _Dropdown(
          labels: [
            tr(context, 'Studio'),
            tr(context, 'Classic'),
          ],
          index: s.procreateMode ? 0 : 1,
          onChanged: (i) => s.set('procreateMode', i == 0),
        ),
      ),
      _switchRow(
        tr(context, 'Right-hand interface'),
        s.rightHandedDefault,
        (v) => s.set('rightHanded', v),
        subtitle: tr(context, 'Default for new projects'),
      ),
      _switchRow(
        tr(context, 'Glass blur'),
        s.glassBlur,
        (v) => s.set('glassBlur', v),
        subtitle: tr(
          context,
          'Frosted panels. Off gives solid panels',
        ),
      ),
    ]);
  }

  Widget _languageSection(BuildContext context, SettingsController s) {
    return _section(tr(context, 'Language'), [
      _row(
        tr(context, 'Language'),
        _Dropdown(
          labels: const ['English', 'Türkçe'],
          index: s.locale == 'tr' ? 1 : 0,
          onChanged: _setLocale,
        ),
      ),
    ]);
  }

  Widget _canvasSection(BuildContext context, SettingsController s) {
    return _section(tr(context, 'Canvas'), [
      _switchRow(
        tr(context, 'Grid'),
        s.gridDefault,
        (v) => s.set('grid', v),
        subtitle: tr(context, 'Default for new projects'),
      ),
      _switchRow(
        tr(context, 'Timelapse'),
        s.timelapseDefault,
        (v) => s.set('timelapse', v),
        subtitle: tr(context, 'Default for new projects'),
      ),
      _switchRow(
        tr(context, 'QuickShape (Hold to snap)'),
        s.quickShapeDefault,
        (v) => s.set('quickShape', v),
        subtitle: tr(context, 'Default for new projects'),
      ),
      _switchRow(
        tr(context, 'Snap to guides'),
        s.snapDefault,
        (v) => s.set('snap', v),
        subtitle: tr(context, 'Default for new projects'),
      ),
      _switchRow(
        tr(context, 'Palm rejection (Stylus only)'),
        s.palmRejectionDefault,
        (v) => s.set('palmRejection', v),
        subtitle: tr(context, 'Default for new projects'),
      ),
    ]);
  }

  Widget _brushSection(BuildContext context, SettingsController s) {
    return _section(tr(context, 'Brush'), [
      _switchRow(
        tr(context, 'Pressure'),
        s.pressureDefault,
        (v) => s.set('pressure', v),
        subtitle: tr(context, 'Default for new projects'),
      ),
      _switchRow(
        tr(context, 'Brush cursor ring'),
        s.brushCursorDefault,
        (v) => s.set('brushCursor', v),
        subtitle: tr(context, 'Default for new projects'),
      ),
    ]);
  }

  Widget _undoSection(BuildContext context, SettingsController s) {
    final t = Px.of(context);
    return _section(tr(context, 'Undo'), [
      ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 44),
        child: PxSlider(
          value: s.undoBudgetMB.toDouble(),
          min: 128,
          max: 2048,
          label: tr(context, 'Undo memory'),
          format: (v) => '${v.round()} MB',
          onChanged: (v) => s.set('undoBudget', v.round()),
        ),
      ),
      Text(
        tr(context, 'Memory cap for undo history'),
        style: Px.body(context, 13, color: t.muted),
      ),
    ]);
  }

  Widget _resetSection(BuildContext context, SettingsController s) {
    return _section(tr(context, 'Reset'), [
      _pillButton(
        tr(context, 'Reset appearance'),
        () => s.resetAppearance(),
      ),
    ]);
  }

  Widget _aboutSection(BuildContext context) {
    final t = Px.of(context);
    return _section(tr(context, 'About'), [
      Text(
        'PixStudio',
        style: Px.body(context, 20, weight: FontWeight.w700, color: t.text),
      ),
      Text(
        'Ver. $_version',
        style: Px.body(context, 14, color: t.muted),
      ),
      Text(
        tr(context, 'Every feature is free. No ads.'),
        style: Px.body(context, 14, color: t.muted),
      ),
      _pillButton(
        tr(context, 'Show Keyboard Shortcuts'),
        _showShortcuts,
      ),
    ]);
  }

  Widget _accountSection(BuildContext context) {
    final auth = AuthService.instance;
    final cloud = CloudSyncService.instance;
    return AnimatedBuilder(
      animation: Listenable.merge([auth, cloud]),
      builder: (context, _) {
        final t = Px.of(context);
        final user = auth.user;
        if (user == null) {
          return _section(tr(context, 'Account'), [
            Text(
              tr(context,
                  'Sign in to back up drawings and restore them on another device.'),
              style: Px.body(context, 14, color: t.muted),
            ),
            const SizedBox(height: 10),
            _pillButton(tr(context, 'Sign in with Google'), () {
              auth.signInWithGoogle();
            }),
          ]);
        }
        return _section(tr(context, 'Account'), [
          Text(
            user.displayName ?? tr(context, 'Account'),
            style: Px.body(context, 16,
                weight: FontWeight.w600, color: t.text),
          ),
          if (user.email != null)
            Text(user.email!, style: Px.body(context, 13, color: t.muted)),
          _switchRow(
            tr(context, 'Auto backup'),
            cloud.autoBackup,
            (v) => cloud.setAutoBackup(v),
            subtitle: tr(context, 'Back up automatically after changes'),
          ),
          Text(
            '${tr(context, 'Used')}: '
            '${(cloud.usedBytes / (1024 * 1024)).toStringAsFixed(1)} MB · '
            '${tr(context, 'Free plan: 1 GB shared storage')}',
            style: Px.body(context, 12, color: t.muted),
          ),
          _pillButton(tr(context, 'Sign out'), () {
            auth.signOut();
          }),
          _pillButton(tr(context, 'Delete account'), _confirmDeleteAccount),
        ]);
      },
    );
  }

  Future<void> _confirmDeleteAccount() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr(ctx, 'Delete account')),
        content:
            Text(tr(ctx, 'Delete account? This removes cloud backups too.')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(tr(ctx, 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(tr(ctx, 'Delete')),
          ),
        ],
      ),
    );
    if (ok == true) await AuthService.instance.deleteAccount();
  }

  // ---- build -----------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final t = Px.of(context);
    final s = widget.settings;

    return DecoratedBox(
      decoration: BoxDecoration(color: t.bg),
      child: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final w = constraints.maxWidth;
            final isDesktop = w >= 960;
            final isTablet = w >= 640 && w < 960;
            final isCompactPhone = w < 420;
            final maxWidth = isDesktop
                ? 1040.0
                : isTablet
                    ? 720.0
                    : 560.0;
            final outerPadding = isDesktop
                ? const EdgeInsets.all(24)
                : isTablet
                    ? const EdgeInsets.all(20)
                    : isCompactPhone
                        ? const EdgeInsets.all(8)
                        : const EdgeInsets.all(14);
            final bodyPadding = isDesktop
                ? const EdgeInsets.fromLTRB(24, 4, 24, 24)
                : isTablet
                    ? const EdgeInsets.fromLTRB(20, 4, 20, 22)
                    : const EdgeInsets.fromLTRB(14, 0, 14, 20);

            final leftSections = <Widget>[
              _themeSection(context, s),
              _appearanceSection(context, s),
              _languageSection(context, s),
            ];
            final rightSections = <Widget>[
              _accountSection(context),
              _canvasSection(context, s),
              _brushSection(context, s),
              _undoSection(context, s),
              _resetSection(context, s),
              _aboutSection(context),
            ];

            return Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: maxWidth),
                child: Padding(
                  padding: outerPadding,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: t.panel,
                      borderRadius: BorderRadius.circular(26),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(
                            alpha: t.panel.computeLuminance() > 0.5 ? 0.10 : 0.35,
                          ),
                          blurRadius: 24,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(26),
                      child: Column(
                        children: [
                          _header(compact: isCompactPhone),
                          Expanded(
                            child: SingleChildScrollView(
                              padding: bodyPadding,
                              child: isDesktop
                                  ? Row(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: leftSections,
                                          ),
                                        ),
                                        const SizedBox(width: 20),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: rightSections,
                                          ),
                                        ),
                                      ],
                                    )
                                  : Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        ...leftSections,
                                        ...rightSections,
                                      ],
                                    ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Tonal rounded box with a chevron. Tapping it opens a popup menu to
/// choose one of [labels].
class _Dropdown extends StatelessWidget {
  const _Dropdown({
    required this.labels,
    required this.index,
    required this.onChanged,
  });

  final List<String> labels;
  final int index;
  final ValueChanged<int> onChanged;

  double _dropdownWidth(BuildContext context) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    return screenWidth < 380 ? 124 : 170;
  }

  Future<void> _open(BuildContext context) async {
    final t = Px.of(context);
    final width = _dropdownWidth(context);
    final box = context.findRenderObject()! as RenderBox;
    final overlay =
        Overlay.of(context, rootOverlay: true).context.findRenderObject()!
            as RenderBox;
    final topLeft = box.localToGlobal(Offset.zero, ancestor: overlay);
    final picked = await showMenu<int>(
      context: context,
      position: RelativeRect.fromRect(
        topLeft & box.size,
        Offset.zero & overlay.size,
      ),
      color: t.panel,
      constraints: BoxConstraints(minWidth: width, maxWidth: width),
      items: [
        for (var i = 0; i < labels.length; i++)
          PopupMenuItem<int>(
            value: i,
            height: 48,
            child: Text(
              labels[i],
              style: TextStyle(
                fontFamily: 'Manrope',
                fontSize: 16,
                color: t.text,
                fontWeight: i == index ? FontWeight.w700 : FontWeight.w400,
              ),
            ),
          ),
      ],
    );
    if (picked != null) onChanged(picked);
  }

  @override
  Widget build(BuildContext context) {
    final t = Px.of(context);
    return SizedBox(
      width: _dropdownWidth(context),
      child: Material(
        color: t.panel,
        borderRadius: BorderRadius.circular(10),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _open(context),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      labels[index],
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Manrope',
                        fontSize: 16,
                        color: t.text,
                      ),
                    ),
                  ),
                  Icon(Icons.expand_less, size: 20, color: t.muted),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
