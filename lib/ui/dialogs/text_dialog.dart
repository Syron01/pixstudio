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

  final _text = TextEditingController();
  double _size = 48;
  int _font = 0;
  bool _bold = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _place() {
    widget.c.commitText(
      _text.text,
      _size,
      _families[_font],
      widget.at,
      bold: _bold,
    );
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final t = Px.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(tr(context, 'Text'),
            style: Px.display(context, 18, weight: FontWeight.w500)),
        const SizedBox(height: 14),
        TextField(
          controller: _text,
          autofocus: true,
          minLines: 3,
          maxLines: 3,
          style: Px.body(context, 14),
          cursorColor: t.accent,
          decoration: InputDecoration(
            hintText: tr(context, 'Type here'),
            hintStyle: Px.body(context, 14, color: t.muted),
            filled: true,
            fillColor: t.panel,
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(Px.radiusCard),
              borderSide: BorderSide(color: t.panelBorder),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(Px.radiusCard),
              borderSide: BorderSide(color: t.panelBorder),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(Px.radiusCard),
              borderSide: BorderSide(color: t.accent),
            ),
          ),
        ),
        const SizedBox(height: 14),
        PxSlider(
          label: tr(context, 'Font size'),
          value: _size,
          min: 8,
          max: 256,
          onChanged: (v) => setState(() => _size = v),
        ),
        const SizedBox(height: 10),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: PxSegmented(
            labels: [for (final f in _families) tr(context, f)],
            index: _font,
            onChanged: (i) => setState(() => _font = i),
          ),
        ),
        const SizedBox(height: 6),
        Tooltip(
          message: tr(context, 'Bold'),
          child: Row(
            children: [
              Expanded(
                child: Text(tr(context, 'Bold'), style: Px.body(context, 13)),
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
        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            Tooltip(
              message: tr(context, 'Cancel'),
              child: PxPill(
                label: tr(context, 'Cancel'),
                small: true,
                filled: false,
                onTap: () => Navigator.of(context).pop(),
              ),
            ),
            const SizedBox(width: 8),
            Tooltip(
              message: tr(context, 'Place text'),
              child: PxPill(
                label: tr(context, 'Place text'),
                icon: Icons.check,
                small: true,
                onTap: _place,
              ),
            ),
          ],
        ),
      ],
    );
  }
}