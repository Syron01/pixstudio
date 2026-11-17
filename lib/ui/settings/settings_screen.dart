import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';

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

  Widget _header() {
    final t = Px.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 8, 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              tr(context, 'Settings'),
              style: Px.body(context, 22, weight: FontWeight.w700, color: t.text),
            ),
          ),
          IconButton(
            tooltip: tr(context, 'Close'),
            onPressed: () => Navigator.maybePop(context),
            icon: Icon(Icons.check, color: t.text, size: 26),
          ),
        ],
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
    return Row(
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
    );
  }

  Widget _switchRow(String label, bool value, ValueChanged<bool> onChanged,
      {String? subtitle}) {
    return _row(
      label,
      Switch(value: value, onChanged: onChanged),
      subtitle: subtitle,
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
        child: SizedBox(
          height: 46,
          width: double.infinity,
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

  @override
  Widget build(BuildContext context) {
    final t = Px.of(context);
    final s = widget.settings;
    final densityLabels = [
      tr(context, 'Compact'),
      tr(context, 'Comfortable'),
      tr(context, 'Spacious'),
    ];

    return DecoratedBox(
      decoration: BoxDecoration(color: t.bg),
      child: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: t.panel,
                  borderRadius: BorderRadius.circular(26),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(
                          alpha: t.panel.computeLuminance() > 0.5 ? 0.10 : 0.35),
                      blurRadius: 24,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(26),
                  child: Column(
                    children: [
                      _header(),
                      Expanded(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.fromLTRB(14, 0, 14, 20),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _section(tr(context, 'Theme'), [
                                ThemePickerGrid(
                                  selectedId: s.themeId,
                                  onSelected: (id) => s.set('themeId', id),
                                ),
                              ]),
                              _section(tr(context, 'Appearance'), [
                                PxSlider(
                                  value: s.cornerRadius,
                                  min: 4,
                                  max: 32,
                                  label: tr(context, 'Corner radius'),
                                  format: (v) => '${v.round()} px',
                                  onChanged: (v) =>
                                      s.set('cornerRadius', v.roundToDouble()),
                                ),
                                PxSlider(
                                  value: s.uiScale,
                                  min: 0.8,
                                  max: 1.4,
                                  label: tr(context, 'UI scale'),
                                  format: (v) => '${(v * 100).round()}%',
                                  onChanged: (v) =>
                                      s.set('uiScale', (v * 20).round() / 20),
                                ),
                                _row(
                                  tr(context, 'Density'),
                                  _Dropdown(
                                    labels: densityLabels,
                                    index: s.density.index,
                                    onChanged: (i) =>
                                        s.set('density', PxDensity.values[i]),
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
                                    onChanged: (i) =>
                                        s.set('procreateMode', i == 0),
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
                              ]),
                              _section(tr(context, 'Language'), [
                                _row(
                                  tr(context, 'Language'),
                                  _Dropdown(
                                    labels: const ['English', 'Türkçe'],
                                    index: s.locale == 'tr' ? 1 : 0,
                                    onChanged: _setLocale,
                                  ),
                                ),
                              ]),
                              _section(tr(context, 'Canvas'), [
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
                              ]),
                              _section(tr(context, 'Brush'), [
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
                              ]),
                              _section(tr(context, 'Undo'), [
                                PxSlider(
                                  value: s.undoBudgetMB.toDouble(),
                                  min: 128,
                                  max: 2048,
                                  label: tr(context, 'Undo memory'),
                                  format: (v) => '${v.round()} MB',
                                  onChanged: (v) => s.set('undoBudget', v.round()),
                                ),
                                Text(
                                  tr(context, 'Memory cap for undo history'),
                                  style: Px.body(context, 13, color: t.muted),
                                ),
                              ]),
                              _section(tr(context, 'Reset'), [
                                _pillButton(
                                  tr(context, 'Reset appearance'),
                                  () => s.resetAppearance(),
                                ),
                              ]),
                              _section(tr(context, 'About'), [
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
                              ]),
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
        color: t.well,
        borderRadius: BorderRadius.circular(8),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _open(context),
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
    );
  }
}
