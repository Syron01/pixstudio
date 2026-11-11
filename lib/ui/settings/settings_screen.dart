import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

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
  String _version = '1.0.0';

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
      if (mounted) {
        setState(() => _version = '${info.version}+${info.buildNumber}');
      }
    } catch (_) {}
  }

  Future<void> _openGitHub() async {
    final message = tr(context, 'Could not open the link');
    try {
      final ok = await launchUrl(
        Uri.parse('https://github.com/Syron01/pixstudio'),
        mode: LaunchMode.externalApplication,
      );
      if (!ok && mounted) _toast(message);
    } catch (_) {
      if (mounted) _toast(message);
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

  void _setLocale(int i) {
    final locale = i == 0 ? 'en' : 'tr';
    widget.settings.set('locale', locale);
    LocaleScope.of(context).set(locale);
  }

  Widget _switch(bool value, ValueChanged<bool> onChanged) {
    final t = Px.of(context);
    return Switch(
      value: value,
      activeThumbColor: t.accent,
      activeTrackColor: t.accent.withValues(alpha: 0.35),
      onChanged: onChanged,
    );
  }

  Widget _row({
    required IconData icon,
    required String title,
    String? subtitle,
    required Widget trailing,
    VoidCallback? onTap,
  }) {
    final t = Px.of(context);
    final content = Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          Icon(icon, size: 18, color: t.muted),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: Px.body(context, 14, weight: FontWeight.w600),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(subtitle, style: Px.body(context, 11, color: t.muted)),
                ],
              ],
            ),
          ),
          const SizedBox(width: 12),
          trailing,
        ],
      ),
    );
    if (onTap == null) return content;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: content,
    );
  }

  Widget _section(String label, List<Widget> rows) {
    final t = Px.of(context);
    final children = <Widget>[];
    for (var i = 0; i < rows.length; i++) {
      if (i > 0) {
        children.add(Divider(height: 1, thickness: 1, color: t.panelBorder));
      }
      children.add(rows[i]);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 6, bottom: 8),
          child: Text(
            label,
            style: Px.body(
              context,
              11,
              weight: FontWeight.w700,
              color: t.muted,
            ).copyWith(letterSpacing: 1.2),
          ),
        ),
        GlassPanel(
          radius: Px.radiusCard,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
          child: Column(children: children),
        ),
        const SizedBox(height: 24),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Px.of(context);
    final s = widget.settings;
    return Scaffold(
      backgroundColor: t.bg,
      body: Stack(
        children: [
          Positioned.fill(child: CustomPaint(painter: _SettingsBgPainter(t))),
          SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                  child: Row(
                    children: [
                      GlassCircle(
                        icon: Icons.arrow_back,
                        tooltip: tr(context, 'Back'),
                        onTap: () => Navigator.pop(context),
                      ),
                      const SizedBox(width: 14),
                      Text(
                        tr(context, 'Settings'),
                        style: Px.display(context, 30),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 620),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _Reveal(
                              index: 0,
                              child: _section(tr(context, 'Theme'), [
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 14,
                                  ),
                                  child: ThemePickerGrid(
                                    selectedId: s.themeId,
                                    onSelected: (id) => s.set('themeId', id),
                                  ),
                                ),
                              ]),
                            ),
                            _Reveal(
                              index: 1,
                              child: _section(tr(context, 'Customize'), [
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 14,
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        tr(context, 'Accent color'),
                                        style: Px.body(
                                          context,
                                          14,
                                          weight: FontWeight.w600,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        tr(
                                          context,
                                          'Overrides the theme accent',
                                        ),
                                        style: Px.body(
                                          context,
                                          11,
                                          color: t.muted,
                                        ),
                                      ),
                                      const SizedBox(height: 12),
                                      AccentPicker(
                                        value: s.accent,
                                        themeAccent: PxThemes.byId(s.themeId)
                                            .accent,
                                        onChanged: (c) => s.setAccent(c),
                                      ),
                                    ],
                                  ),
                                ),
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 14,
                                  ),
                                  child: PxSlider(
                                    value: s.cornerRadius,
                                    min: 4,
                                    max: 32,
                                    label: tr(context, 'Corner radius'),
                                    format: (v) => '${v.round()} px',
                                    onChanged: (v) => s.set(
                                      'cornerRadius',
                                      v.roundToDouble(),
                                    ),
                                  ),
                                ),
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 14,
                                  ),
                                  child: PxSlider(
                                    value: s.uiScale,
                                    min: 0.8,
                                    max: 1.4,
                                    label: tr(context, 'UI scale'),
                                    format: (v) => '${(v * 100).round()}%',
                                    onChanged: (v) =>
                                        s.set('uiScale', (v * 20).round() / 20),
                                  ),
                                ),
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 14,
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        tr(context, 'Density'),
                                        style: Px.body(
                                          context,
                                          11,
                                          color: t.muted,
                                        ),
                                      ),
                                      const SizedBox(height: 8),
                                      PxSegmented(
                                        labels: [
                                          tr(context, 'Compact'),
                                          tr(context, 'Comfortable'),
                                          tr(context, 'Spacious'),
                                        ],
                                        index: s.density.index,
                                        onChanged: (i) => s.set(
                                          'density',
                                          PxDensity.values[i],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                _row(
                                  icon: Icons.blur_on,
                                  title: tr(context, 'Glass blur'),
                                  subtitle: tr(
                                    context,
                                    'Frosted panels. Off gives solid panels',
                                  ),
                                  trailing: _switch(
                                    s.glassBlur,
                                    (v) => s.set('glassBlur', v),
                                  ),
                                ),
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 10,
                                  ),
                                  child: Center(
                                    child: PxPill(
                                      label: tr(context, 'Reset appearance'),
                                      icon: Icons.restart_alt,
                                      filled: false,
                                      small: true,
                                      onTap: () => s.resetAppearance(),
                                    ),
                                  ),
                                ),
                              ]),
                            ),
                            _Reveal(
                              index: 2,
                              child: _section(tr(context, 'Language'), [
                                _row(
                                  icon: Icons.translate,
                                  title: tr(context, 'Language'),
                                  trailing: PxSegmented(
                                    labels: const ['EN', 'TR'],
                                    index: s.locale == 'tr' ? 1 : 0,
                                    onChanged: _setLocale,
                                  ),
                                ),
                              ]),
                            ),
                            _Reveal(
                              index: 3,
                              child: _section(tr(context, 'Drawing'), [
                                _row(
                                  icon: Icons.grid_on,
                                  title: tr(context, 'Grid'),
                                  subtitle: tr(
                                    context,
                                    'Default for new projects',
                                  ),
                                  trailing: _switch(
                                    s.gridDefault,
                                    (v) => s.set('grid', v),
                                  ),
                                ),
                                _row(
                                  icon: Icons.gesture,
                                  title: tr(context, 'Pressure'),
                                  subtitle: tr(
                                    context,
                                    'Default for new projects',
                                  ),
                                  trailing: _switch(
                                    s.pressureDefault,
                                    (v) => s.set('pressure', v),
                                  ),
                                ),
                                _row(
                                  icon: Icons.timelapse,
                                  title: tr(context, 'Timelapse'),
                                  subtitle: tr(
                                    context,
                                    'Default for new projects',
                                  ),
                                  trailing: _switch(
                                    s.timelapseDefault,
                                    (v) => s.set('timelapse', v),
                                  ),
                                ),
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 14,
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      PxSlider(
                                        value: s.undoBudgetMB.toDouble(),
                                        min: 128,
                                        max: 2048,
                                        label: tr(context, 'Undo memory'),
                                        format: (v) => '${v.round()} MB',
                                        onChanged: (v) =>
                                            s.set('undoBudget', v.round()),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        tr(
                                          context,
                                          'Memory cap for undo history',
                                        ),
                                        style: Px.body(
                                          context,
                                          11,
                                          color: t.muted,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ]),
                            ),
                            _Reveal(
                              index: 4,
                              child: _section(tr(context, 'About'), [
                                _row(
                                  icon: Icons.brush_outlined,
                                  title: 'PixStudio',
                                  trailing: Text(
                                    _version,
                                    style: Px.body(
                                      context,
                                      12,
                                      weight: FontWeight.w600,
                                      color: t.muted,
                                    ),
                                  ),
                                ),
                                _row(
                                  icon: Icons.code,
                                  title: tr(context, 'GitHub'),
                                  subtitle: 'Syron01/pixstudio',
                                  trailing: Icon(
                                    Icons.open_in_new,
                                    size: 14,
                                    color: t.muted,
                                  ),
                                  onTap: _openGitHub,
                                ),
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 12,
                                  ),
                                  child: Text(
                                    tr(
                                      context,
                                      'Every pro feature free. No ads. No paywalls.',
                                    ),
                                    textAlign: TextAlign.center,
                                    style: Px.body(context, 12, color: t.muted),
                                  ),
                                ),
                              ]),
                            ),
                            Center(
                              child: PxPill(
                                label: tr(context, 'Free forever'),
                                icon: Icons.favorite_border,
                                filled: false,
                                small: true,
                              ),
                            ),
                          ],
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
    );
  }
}

class _Reveal extends StatelessWidget {
  const _Reveal({required this.index, required this.child});

  final int index;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 380 + index * 90),
      curve: Curves.easeOutCubic,
      builder: (context, v, child) => Opacity(
        opacity: v,
        child: Transform.translate(
          offset: Offset(0, (1 - v) * 18),
          child: child,
        ),
      ),
      child: child,
    );
  }
}

class _SettingsBgPainter extends CustomPainter {
  _SettingsBgPainter(this.t);

  final PxTokens t;

  void _glow(Canvas canvas, Offset center, double radius, Color color) {
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..shader = RadialGradient(colors: [color, color.withValues(alpha: 0)])
            .createShader(Rect.fromCircle(center: center, radius: radius)),
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = t.bg);
    final base = size.shortestSide;
    _glow(
      canvas,
      Offset(size.width * 0.85, size.height * 0.05),
      base * 0.9,
      t.bgGlow,
    );
    _glow(
      canvas,
      Offset(size.width * 0.1, size.height * 0.95),
      base * 0.8,
      Color.lerp(t.glow, const Color(0xFFE8A87C), 0.6)!.withValues(alpha: 0.08),
    );
  }

  @override
  bool shouldRepaint(covariant _SettingsBgPainter old) => old.t != t;
}
