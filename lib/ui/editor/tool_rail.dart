import 'package:flutter/material.dart';

import '../../state/editor_controller.dart';
import '../glass.dart';
import '../l10n.dart';
import '../theme.dart';

class ToolRail extends StatelessWidget {
  const ToolRail({
    super.key,
    required this.c,
    required this.onColor,
    required this.onBrush,
    this.compact = false,
  });

  final EditorController c;
  final VoidCallback onColor;
  final VoidCallback onBrush;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final t = Px.of(context);
    final size = compact ? 40.0 : 46.0;
    final tools = <(ToolType, IconData, String)>[
      (ToolType.brush, Icons.brush_rounded, tr(context, 'Brush')),
      (ToolType.eraser, Icons.auto_fix_normal_rounded, tr(context, 'Eraser')),
      (ToolType.fill, Icons.format_color_fill_rounded, tr(context, 'Fill')),
      (ToolType.picker, Icons.colorize_rounded, tr(context, 'Eyedropper')),
      (ToolType.select, Icons.select_all_rounded, tr(context, 'Selection')),
      (ToolType.transform, Icons.transform_rounded, tr(context, 'Transform')),
      (ToolType.move, Icons.open_with_rounded, tr(context, 'Move')),
      (ToolType.shape, Icons.category_rounded, tr(context, 'Shapes')),
      (ToolType.text, Icons.text_fields_rounded, tr(context, 'Text')),
      (ToolType.hand, Icons.pan_tool_rounded, tr(context, 'Hand')),
    ];
    return GlassPanel(
      radius: 999,
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 10),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (tool, icon, label) in tools) ...[
            GlassCircle(
              icon: icon,
              tooltip: label,
              size: size,
              iconSize: compact ? 17 : 20,
              selected: c.tool == tool,
              onTap: () => c.setTool(tool),
            ),
            SizedBox(height: compact ? 4 : 6),
          ],
          Container(
            width: size * 0.6,
            height: 1,
            color: t.panelBorder,
          ),
          SizedBox(height: compact ? 4 : 6),
          GestureDetector(
            onTap: onBrush,
            child: Tooltip(
              message: tr(context, 'Brushes'),
              child: Container(
                width: size,
                height: size,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: t.panel,
                  border: Border.all(color: t.panelBorder),
                ),
                child: Icon(Icons.gesture_rounded,
                    size: compact ? 17 : 20, color: t.text),
              ),
            ),
          ),
          SizedBox(height: compact ? 4 : 6),
          GestureDetector(
            onTap: onColor,
            child: Tooltip(
              message: tr(context, 'Color'),
              child: Container(
                width: size,
                height: size,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: c.color,
                  border: Border.all(color: t.panelBorder, width: 2),
                  boxShadow: [
                    BoxShadow(
                      color: c.color.withValues(alpha: 0.5),
                      blurRadius: 12,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}