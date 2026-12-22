import 'package:flutter/material.dart';

/// A small rack and console, drawn at the current display density.
class HostIllustration extends StatelessWidget {
  const HostIllustration({super.key});

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: CustomPaint(
        size: const Size(260, 154),
        painter: _RackPainter(Theme.of(context).colorScheme),
      ),
    ),
  );
}

class _RackPainter extends CustomPainter {
  const _RackPainter(this.colors);
  final ColorScheme colors;

  @override
  void paint(Canvas canvas, Size size) {
    final blue = colors.primary;
    final ink = colors.surface;
    final paint = Paint()..strokeCap = StrokeCap.round;
    Color tint(double amount) => Color.lerp(ink, blue, amount)!;
    void line(Offset a, Offset b, Color color, [double width = 1.5]) {
      canvas.drawLine(
        a,
        b,
        paint
          ..color = color
          ..strokeWidth = width,
      );
    }

    void box(Rect rect, double radius, Color fill, Color edge) {
      final shape = RRect.fromRectAndRadius(rect, Radius.circular(radius));
      canvas.drawRRect(shape, paint..color = fill);
      canvas.drawRRect(
        shape,
        paint
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..color = edge,
      );
      paint.style = PaintingStyle.fill;
    }

    final glow = Rect.fromCenter(
      center: size.center(Offset.zero),
      width: 256,
      height: 154,
    );
    canvas.drawOval(
      glow,
      Paint()
        ..shader = RadialGradient(
          colors: [blue.withValues(alpha: .2), blue.withValues(alpha: 0)],
          radius: .5,
        ).createShader(glow),
    );
    for (int i = 0; i < 19; i++) {
      for (int j = 0; j < 10; j++) {
        final point = Offset(13 + i * 13.0, 18 + j * 13.0);
        canvas.drawCircle(point, 1, paint..color = blue.withValues(alpha: .23));
      }
    }
    for (final p in const [Offset(42, 57), Offset(213, 29), Offset(225, 107)]) {
      line(p.translate(-4, 0), p.translate(4, 0), blue);
      line(p.translate(0, -4), p.translate(0, 4), blue);
    }
    for (int i = 0; i < 3; i++) {
      final y = 20 + i * 31.0;
      box(Rect.fromLTWH(75, y, 110, 27), 7, tint(.18), tint(.75));
      line(Offset(85, y + 13.5), Offset(111, y + 13.5), blue, 3);
      for (final x in [159.0, 173.0]) {
        canvas.drawCircle(
          Offset(x, y + 13.5),
          3,
          paint..color = x == 159 ? blue : const Color(0xFF36CDA1),
        );
      }
    }
    box(const Rect.fromLTWH(121, 73, 82, 59), 9, ink, blue);
    line(const Offset(122, 87), const Offset(202, 87), tint(.45));
    for (final x in [131.0, 138.0, 145.0]) {
      canvas.drawCircle(Offset(x, 80), 1.7, paint..color = blue);
    }
    line(const Offset(139, 99), const Offset(149, 109), blue, 4);
    line(const Offset(149, 109), const Offset(139, 119), blue, 4);
    line(const Offset(158, 119), const Offset(174, 119), colors.onSurface, 4);
  }

  @override
  bool shouldRepaint(_RackPainter oldDelegate) => oldDelegate.colors != colors;
}
