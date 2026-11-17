import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../l10n.dart';
import '../theme.dart';

/// The dark rounded floating window ibis uses for Brush, Layer, Color, ...
/// A bold title row on top (drag it to move the window), the body fills the
/// rest. [onClose] adds the X button; [onDrag] receives header drag deltas.
class IbisWindow extends StatelessWidget {
  const IbisWindow({
    super.key,
    required this.title,
    required this.child,
    this.trailing,
    this.onClose,
    this.onDrag,
    this.padding = const EdgeInsets.fromLTRB(12, 6, 12, 12),
  });

  final String title;
  final Widget child;
  final Widget? trailing;
  final VoidCallback? onClose;
  final ValueChanged<Offset>? onDrag;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final t = Px.of(context);
    return Material(
      type: MaterialType.transparency,
      child: Container(
        decoration: BoxDecoration(
          color: t.panel,
          borderRadius: BorderRadius.circular(22),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.12),
              blurRadius: 20,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        padding: padding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onPanUpdate: onDrag == null ? null : (d) => onDrag!(d.delta),
              child: SizedBox(
                height: 46,
                child: Row(
                  children: [
                    const SizedBox(width: 6),
                    if (onDrag != null) ...[
                      Icon(CupertinoIcons.bars, size: 16, color: t.muted),
                      const SizedBox(width: 6),
                    ],
                    Expanded(
                      child: Text(title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Px.body(context, 19,
                              weight: FontWeight.w700, color: t.text)),
                    ),
                    ?trailing,
                    if (onClose != null)
                      IconButton(
                        tooltip: tr(context, 'Close'),
                        icon: Icon(CupertinoIcons.xmark, color: t.text, size: 18),
                        onPressed: onClose,
                      ),
                  ],
                ),
              ),
            ),
            Expanded(child: child),
          ],
        ),
      ),
    );
  }
}

/// Transparency checkerboard (white / light gray), like ibis previews.
class CheckerPainter extends CustomPainter {
  const CheckerPainter({this.cell = 8, this.dark = const Color(0xFFDDDDDD)});
  final double cell;
  final Color dark;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = Colors.white);
    final p = Paint()..color = dark;
    for (var y = 0; y * cell < size.height; y++) {
      for (var x = 0; x * cell < size.width; x++) {
        if ((x + y).isOdd) {
          canvas.drawRect(Rect.fromLTWH(x * cell, y * cell, cell, cell), p);
        }
      }
    }
  }

  @override
  bool shouldRepaint(CheckerPainter old) => old.cell != cell || old.dark != dark;
}

/// Label on the left, ibis switch on the right.
class IbisToggleRow extends StatelessWidget {
  const IbisToggleRow({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
  });
  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final t = Px.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Expanded(
            child: Text(label, style: Px.body(context, 16, color: t.text)),
          ),
          Switch(value: value, onChanged: onChanged),
        ],
      ),
    );
  }
}

/// Section title followed by a darker rounded card, like ibis settings and
/// the Stabilizer popover.
class IbisSection extends StatelessWidget {
  const IbisSection({super.key, required this.title, required this.children});
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final t = Px.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 12, 4, 8),
          child: Text(title, style: Px.body(context, 18, color: t.text)),
        ),
        Container(
          padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
          decoration: BoxDecoration(
            color: t.well,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: children,
          ),
        ),
      ],
    );
  }
}

/// Popover bubble with a small pointer triangle on top (pointing at the
/// button that opened it) or at the bottom.
class IbisBubble extends StatelessWidget {
  const IbisBubble({
    super.key,
    required this.child,
    this.arrowX,
    this.arrowDown = false,
    this.padding = const EdgeInsets.all(12),
    this.opacity = 0.97,
  });

  final Widget child;

  /// Horizontal position of the pointer inside the bubble; null hides it.
  final double? arrowX;
  final bool arrowDown;
  final EdgeInsets padding;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    final t = Px.of(context);
    final color = t.panel.withValues(alpha: opacity);
    final body = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(20),
        boxShadow: const [
          BoxShadow(color: Color(0x44000000), blurRadius: 12, offset: Offset(0, 3)),
        ],
      ),
      child: child,
    );
    if (arrowX == null) return Material(type: MaterialType.transparency, child: body);
    final arrow = Padding(
      padding: EdgeInsets.only(left: (arrowX! - 14).clamp(10, 10000).toDouble()),
      child: CustomPaint(
        size: const Size(28, 14),
        painter: _ArrowPainter(color, down: arrowDown),
      ),
    );
    return Material(
      type: MaterialType.transparency,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: arrowDown
            ? [Flexible(child: body), arrow]
            : [arrow, Flexible(child: body)],
      ),
    );
  }
}

class _ArrowPainter extends CustomPainter {
  _ArrowPainter(this.color, {required this.down});
  final Color color;
  final bool down;

  @override
  void paint(Canvas canvas, Size s) {
    final p = Path();
    if (down) {
      p.moveTo(0, 0);
      p.lineTo(s.width / 2, s.height);
      p.lineTo(s.width, 0);
    } else {
      p.moveTo(0, s.height);
      p.lineTo(s.width / 2, 0);
      p.lineTo(s.width, s.height);
    }
    p.close();
    canvas.drawPath(p, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_ArrowPainter old) => old.color != color || old.down != down;
}
