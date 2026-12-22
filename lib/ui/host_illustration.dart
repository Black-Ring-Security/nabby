import 'package:flutter/material.dart';

/// The two strokes from the launcher icon. Keep the prompt LTR in every locale.
class NabbyMark extends StatelessWidget {
  const NabbyMark({super.key});

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(
      size: const Size(32, 26),
      painter: _MarkPainter(Theme.of(context).colorScheme),
    ),
  );
}

class _MarkPainter extends CustomPainter {
  const _MarkPainter(this.colors);
  final ColorScheme colors;

  @override
  void paint(Canvas canvas, Size size) {
    final pen = Paint()
      ..color = colors.primary
      ..strokeWidth = 5
      ..style = PaintingStyle.stroke;
    canvas.drawPath(
      Path()
        ..moveTo(2, 3)
        ..lineTo(12, 13)
        ..lineTo(2, 23),
      pen,
    );
    canvas.drawLine(
      const Offset(16, 22),
      const Offset(32, 22),
      pen..color = colors.onSurface,
    );
  }

  @override
  bool shouldRepaint(_MarkPainter oldDelegate) => oldDelegate.colors != colors;
}

class HostIllustration extends StatelessWidget {
  const HostIllustration({super.key});

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: CustomPaint(
        size: const Size(304, 174),
        painter: _RackPainter(Theme.of(context).colorScheme),
      ),
    ),
  );
}

/// A small server stack and terminal. All geometry is drawn at device density
/// and follows the chosen accent, including in the high-contrast light theme.
class _RackPainter extends CustomPainter {
  const _RackPainter(this.colors);
  final ColorScheme colors;

  @override
  void paint(Canvas canvas, Size size) {
    final dark = colors.brightness == Brightness.dark;
    final blue = colors.primary;
    final ink = colors.surface;
    final green = dark ? const Color(0xFF5DE9BE) : const Color(0xFF078665);
    final paint = Paint()
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    Color tint(double amount) => Color.lerp(ink, blue, amount)!;

    void line(
      double x,
      double y,
      double x2,
      double y2,
      Color color, [
      double width = 1.5,
    ]) {
      canvas.drawLine(
        Offset(x, y),
        Offset(x2, y2),
        paint
          ..color = color
          ..strokeWidth = width,
      );
    }

    void face(
      List<Offset> points,
      Color fill,
      Color edge, [
      double weight = 1.4,
    ]) {
      final path = Path()..addPolygon(points, true);
      canvas.drawPath(path, paint..color = fill);
      canvas.drawPath(
        path,
        paint
          ..style = PaintingStyle.stroke
          ..strokeWidth = weight
          ..color = edge,
      );
      paint.style = PaintingStyle.fill;
    }

    void node(double x, double y, double r, Color color) {
      canvas.drawCircle(Offset(x, y), r, paint..color = color);
    }

    // Isometric grid with an edge fade.
    for (var y = 0; y < 15; y++) {
      for (var x = 0; x < 15; x++) {
        final dx = 10.0 + x * 20 + (y.isOdd ? 10 : 0);
        final dy = 18.0 + y * 10;
        final fade =
            (1 - ((dx - 152) / 164).abs() * .6 - ((dy - 88) / 96).abs() * .6)
                .clamp(0.0, 1.0);
        node(dx, dy, .95, blue.withValues(alpha: .40 * fade));
      }
    }

    final wire = tint(.70);
    line(84, 122, 46, 141, wire);
    line(46, 141, 21, 128, wire);
    node(21, 128, 4, wire);
    node(21, 128, 2, ink);
    line(155, 67, 214, 37.5, wire);
    line(214, 37.5, 266, 63.5, wire);
    node(266, 63.5, 4, wire);
    node(266, 63.5, 2, ink);

    for (final point in const [
      Offset(39, 54),
      Offset(271, 127),
      Offset(183, 22),
    ]) {
      line(point.dx - 3, point.dy, point.dx + 3, point.dy, wire);
      line(point.dx, point.dy - 3, point.dx, point.dy + 3, wire);
    }

    for (var i = 2; i >= 0; i--) {
      canvas.save();
      canvas.translate(60, 41 + i * 27);
      final edge = tint(dark ? .90 : .68);
      face(
        const [Offset(0, 0), Offset(54, 25), Offset(54, 46), Offset(0, 21)],
        tint(.16),
        edge,
      );
      face(
        const [Offset(54, 25), Offset(108, 0), Offset(108, 21), Offset(54, 46)],
        tint(.07),
        edge,
      );
      face(
        const [Offset(0, 0), Offset(54, -25), Offset(108, 0), Offset(54, 25)],
        tint(.34),
        edge,
      );
      line(9, 15, 26, 23, tint(.86), 3);
      node(38, 28, 2.2, green);
      node(45, 31.4, 2.2, tint(.8));
      for (var j = 0; j < 5; j++) {
        final x = 67 + j * 6.0;
        line(x, 27 - j * 2.8, x, 34 - j * 2.8, tint(.64), 2);
      }
      canvas.restore();
    }

    // A console in front of the stack, with the Nabby prompt and output.
    final window = RRect.fromRectAndRadius(
      const Rect.fromLTWH(136, 72, 112, 82),
      const Radius.circular(10),
    );
    canvas.drawRRect(
      window.shift(const Offset(-5, 5)),
      paint..color = tint(.38),
    );
    canvas.drawRRect(window, paint..color = ink);
    canvas.drawRRect(
      window,
      paint
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..color = blue,
    );
    paint.style = PaintingStyle.fill;
    line(137, 91, 247, 91, tint(.48));
    for (final i in [0, 1, 2]) {
      node(147 + i * 8, 82, 2.1, i == 2 ? green : tint(.76));
    }
    line(153, 106, 161, 114, blue, 3.5);
    line(161, 114, 153, 122, blue, 3.5);
    line(169, 122, 182, 122, colors.onSurface, 3.5);
    line(153, 137, 175, 137, green, 3);
    line(182, 137, 203, 137, tint(.58), 3);
    line(210, 137, 220, 137, tint(.34), 3);
  }

  @override
  bool shouldRepaint(_RackPainter oldDelegate) => oldDelegate.colors != colors;
}
