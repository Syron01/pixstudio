import 'package:flutter/material.dart';

import '../../state/editor_controller.dart';
import '../glass.dart';
import '../l10n.dart';
import '../theme.dart';

Future<void> showTextDialog(
    BuildContext context, EditorController c, Offset at) {
  return showPxDialog<void>(context, _TextDialog(c: c, at: at));
}

class _TextDialog extends StatefulWidget {
  const _TextDialog({required this.c, required this.at});

  final EditorController c;
  final Offset at;

  @override
  State<_TextDialog> createState() => _TextDialogState();
}

class _TextDialogState extends State<_TextDialog> {
  static const _families = ['Manrope', 'Space Grotesk', 'serif', 'monospace'];
  static const List<(String, Color?)> _stickyOptions = [
    ('None', null),
    ('Butter', Color(0xFFFEF3C7)),
    ('Rose', Color(0xFFFCE7F3)),
    ('Mint', Color(0xFFD1FAE5)),
    ('Sky', Color(0xFFDBEAFE)),
    ('Lavender', Color(0xFFEDE9FE)),
  ];

  final _text = TextEditingController();
  double _size = 48;
  int _font = 0;
  bool _bold = false;
  bool _italic = false;
  Color? _stickyColor;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _place() {
    if (_text.text.trim().isEmpty) return;
    widget.c.commitText(
      _text.text,
      _size,
      _families[_font],
      widget.at,
      bold: _bold,
      italic: _italic,
      stickyColor: _stickyColor,
    );
    Navigator.of(context).pop();
  }

  Widget _actionPill(
    BuildContext context,
    PxTokens t, {
    required String label,
    IconData? icon,
    bool filled = true,
    VoidCallback? onTap,
  }) {
    final enabled = onTap != null;
    final Color fill = filled
        ? (enabled ? t.pill : t.pill.withValues(alpha: 0.35))
        : t.well;
    final Color fg = filled
        ? (enabled ? t.pillText : t.pillText.withValues(alpha: 0.55))
        : t.text;
    return Material(
      color: fill,
      borderRadius: BorderRadius.circular(999),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 16, color: fg),
                  const SizedBox(width: 8),
                ],
                Text(
                  label,
                  style: Px.body(context, 13,
                      weight: FontWeight.w600, color: fg),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Px.of(context);
    final previewSize = 12 + ((_size - 8) / (256 - 8)) * 22;
    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  tr(context, 'Text'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Px.display(context, 18, weight: FontWeight.w500),
                ),
              ),
              SizedBox(
                width: 44,
                height: 44,
                child: IconButton(
                  padding: EdgeInsets.zero,
                  tooltip: tr(context, 'Close'),
                  icon: Icon(Icons.close, size: 20, color: t.text),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _text,
            autofocus: true,
            minLines: 2,
            maxLines: 3,
            style: Px.body(context, 14),
            cursorColor: t.accent,
            decoration: InputDecoration(
              hintText: tr(context, 'Type here'),
              hintStyle: Px.body(context, 14, color: t.muted),
              filled: true,
              fillColor: t.well,
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(Px.radiusCard),
                borderSide: BorderSide.none,
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(Px.radiusCard),
                borderSide: BorderSide.none,
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(Px.radiusCard),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          const SizedBox(height: 10),
          AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            curve: Curves.easeOut,
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: _stickyColor ?? t.well,
              borderRadius: BorderRadius.circular(Px.radiusCard),
              border: _stickyColor != null
                  ? Border.all(color: const Color(0x1F000000), width: 1.5)
                  : null,
              boxShadow: _stickyColor != null
                  ? const [
                      BoxShadow(
                        color: Color(0x18000000),
                        blurRadius: 8,
                        offset: Offset(0, 3),
                      ),
                    ]
                  : null,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  tr(context, 'Preview'),
                  style: Px.body(
                    context,
                    10,
                    color: _stickyColor != null
                        ? const Color(0x991C1B18)
                        : t.muted,
                  ),
                ),
                const SizedBox(height: 4),
                ValueListenableBuilder<TextEditingValue>(
                  valueListenable: _text,
                  builder: (context, value, _) {
                    final sample = value.text.trim().isEmpty
                        ? tr(context, 'Type here')
                        : value.text;
                    return Text(
                      sample,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: _families[_font],
                        fontSize: previewSize,
                        fontWeight: _bold ? FontWeight.w700 : FontWeight.w400,
                        fontStyle:
                            _italic ? FontStyle.italic : FontStyle.normal,
                        color: widget.c.color,
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          PxSlider(
            label: tr(context, 'Font size'),
            value: _size,
            min: 8,
            max: 256,
            onChanged: (v) => setState(() => _size = v),
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: PxSegmented(
              labels: [for (final f in _families) tr(context, f)],
              index: _font,
              onChanged: (i) => setState(() => _font = i),
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: Tooltip(
                  message: tr(context, 'Bold'),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          tr(context, 'Bold'),
                          overflow: TextOverflow.ellipsis,
                          style: Px.body(context, 13),
                        ),
                      ),
                      Switch(
                        value: _bold,
                        onChanged: (v) => setState(() => _bold = v),
                        activeThumbColor: t.pill,
                        activeTrackColor: t.accent,
                        inactiveThumbColor: t.muted,
                        inactiveTrackColor: t.panel,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Tooltip(
                  message: tr(context, 'Italic'),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          tr(context, 'Italic'),
                          overflow: TextOverflow.ellipsis,
                          style: Px.body(context, 13),
                        ),
                      ),
                      Switch(
                        value: _italic,
                        onChanged: (v) => setState(() => _italic = v),
                        activeThumbColor: t.pill,
                        activeTrackColor: t.accent,
                        inactiveThumbColor: t.muted,
                        inactiveTrackColor: t.panel,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Flexible(
                child: Text(
                  tr(context, 'Sticky note'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Px.body(context, 13),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: Align(
                  alignment: Alignment.centerRight,
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (var i = 0; i < _stickyOptions.length; i++) ...[
                          if (i > 0) const SizedBox(width: 2),
                          _StickyTintPill(
                            label: tr(context, _stickyOptions[i].$1),
                            color: _stickyOptions[i].$2,
                            selected: _stickyColor == _stickyOptions[i].$2,
                            onTap: () => setState(
                                () => _stickyColor = _stickyOptions[i].$2),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ValueListenableBuilder<TextEditingValue>(
            valueListenable: _text,
            builder: (context, value, _) {
              final canPlace = value.text.trim().isNotEmpty;
              return Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Tooltip(
                    message: tr(context, 'Cancel'),
                    child: _actionPill(
                      context,
                      t,
                      label: tr(context, 'Cancel'),
                      filled: false,
                      onTap: () => Navigator.of(context).pop(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Tooltip(
                    message: tr(context, 'Place text'),
                    child: _actionPill(
                      context,
                      t,
                      label: tr(context, 'Place text'),
                      icon: Icons.check,
                      onTap: canPlace ? _place : null,
                    ),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _StickyTintPill extends StatelessWidget {
  const _StickyTintPill({
    required this.label,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final Color? color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = Px.of(context);
    final isNone = color == null;
    return Tooltip(
      message: label,
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(999),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(999),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
            child: Center(
              widthFactor: 1,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 140),
                curve: Curves.easeOut,
                height: 28,
                width: isNone ? null : 28,
                padding:
                    isNone ? const EdgeInsets.symmetric(horizontal: 10) : null,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: color ?? t.well,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: selected
                        ? t.accent
                        : isNone
                            ? Colors.transparent
                            : const Color(0x24000000),
                    width: selected ? 2 : 1,
                  ),
                ),
                child: isNone
                    ? Text(
                        label,
                        style: Px.body(
                          context,
                          11,
                          weight: FontWeight.w600,
                          color: selected ? t.text : t.muted,
                        ),
                      )
                    : selected
                        ? const Icon(Icons.check,
                            size: 14, color: Color(0xFF1C1B18))
                        : null,
              ),
            ),
          ),
        ),
      ),
    );
  }
}