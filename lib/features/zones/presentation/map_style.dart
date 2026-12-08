import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';

/// HUD corner brackets drawn over the map frame.
class MapHudFrame extends StatelessWidget {
  const MapHudFrame({this.color = cyan, super.key});

  final Color color;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: CustomPaint(size: Size.infinite, painter: _HudPainter(color)),
  );
}

class _HudPainter extends CustomPainter {
  _HudPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const arm = 18.0, inset = 8.0;
    final paint = Paint()
      ..color = color.withValues(alpha: .75)
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;
    final corners = [
      (const Offset(inset, inset), 1.0, 1.0),
      (Offset(size.width - inset, inset), -1.0, 1.0),
      (Offset(inset, size.height - inset), 1.0, -1.0),
      (Offset(size.width - inset, size.height - inset), -1.0, -1.0),
    ];
    for (final (point, dx, dy) in corners) {
      canvas
        ..drawLine(point, point.translate(arm * dx, 0), paint)
        ..drawLine(point, point.translate(0, arm * dy), paint);
    }
    // Faint scanlines keep the street layer in the app's visual language.
    final scan = Paint()..color = Colors.black.withValues(alpha: .12);
    for (var y = 0.0; y < size.height; y += 4) {
      canvas.drawRect(Rect.fromLTWH(0, y, size.width, 1), scan);
    }
    // Vignette.
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = RadialGradient(
          colors: [Colors.transparent, ink.withValues(alpha: .55)],
          stops: const [.62, 1],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_HudPainter oldDelegate) => oldDelegate.color != color;
}
