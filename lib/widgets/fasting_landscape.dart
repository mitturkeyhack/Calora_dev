import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';

/// A decorative landscape for each elapsed-time range, independent of wall time.
class FastingLandscape extends CustomPainter {
  FastingLandscape(this.phase, this.motion) : super(repaint: motion);

  final int phase;
  final Animation<double> motion;

  // Sky, horizon, sun, distant ridge, near ridge, water, foreground.
  static const _palettes = [
    [
      0xff675b9c,
      0xffffbc8d,
      0xffffefb0,
      0xffc77b80,
      0xff814c6a,
      0xffde8e82,
      0xff321e43
    ],
    [
      0xff18859f,
      0xffbaf6d5,
      0xfffff7c7,
      0xff57b4af,
      0xff207f83,
      0xff2ea5a5,
      0xff06373e
    ],
    [
      0xffac4952,
      0xffffbd59,
      0xfffff5bc,
      0xffdf7138,
      0xff9c4131,
      0xfff28a3d,
      0xff411e30
    ],
    [
      0xff100f39,
      0xff8179df,
      0xffeeecff,
      0xff584cab,
      0xff32316e,
      0xff504da0,
      0xff0e1234
    ],
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final c = _palettes[phase].map(Color.new).toList();
    final t = motion.value * 2 * math.pi;
    final night = phase == 3;
    final box = Offset.zero & size;
    final w = size.width, h = size.height;
    final unit = math.min(w / 360, h / 158);
    final light =
        Offset(w * .765, h * [.415, .28, .45, .30][phase] + 3 * math.sin(t));
    final radius = (night ? 17 : 22) * unit;
    final paint = Paint();
    void gradient(Rect r, Color top, Color bottom) {
      canvas.drawRect(
          r,
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [top, bottom],
            ).createShader(r));
    }

    final horizon = h * .68;
    gradient(Rect.fromLTWH(0, 0, w, horizon + 1), c[0], c[1]);
    final glow = radius * (3.4 + .24 * math.sin(2 * t));
    canvas.drawCircle(
        light,
        glow,
        Paint()
          ..shader = RadialGradient(colors: [
            c[2].withValues(alpha: night ? .36 : .68),
            c[2].withValues(alpha: 0)
          ]).createShader(Rect.fromCircle(center: light, radius: glow)));

    if (night) {
      for (var i = 0; i < 36; i++) {
        final star = Offset(
            w * ((i * 47) % 101) / 101, h * (.04 + .44 * ((i * 29) % 43) / 43));
        if ((star - light).distance < radius * 1.5) continue;
        paint.color = c[2].withValues(alpha: .56 + .38 * math.sin(2 * t + i));
        canvas.drawCircle(star, i % 5 == 0 ? 1.4 : .8, paint);
        if (i % 5 == 0) {
          canvas.drawLine(
              star - const Offset(0, 3), star + const Offset(0, 3), paint);
          canvas.drawLine(
              star - const Offset(3, 0), star + const Offset(3, 0), paint);
        }
      }
      final moon = Path.combine(
          PathOperation.difference,
          Path()..addOval(Rect.fromCircle(center: light, radius: radius)),
          Path()
            ..addOval(Rect.fromCircle(
                center: light + Offset(radius * .52, -radius * .28),
                radius: radius * .91)));
      canvas.drawPath(moon, paint..color = c[2]);
    } else {
      canvas.drawCircle(light, radius, paint..color = c[2]);
      for (var i = 0; i < 4; i++) {
        final x = w * [.46, .86, .67, .93][i] + math.sin(t + i) * 13;
        final y = h * [.18, .16, .38, .32][i];
        final span = (i.isEven ? 46.0 : 33.0) * unit;
        final cloud = Path()
          ..moveTo(x - span, y)
          ..quadraticBezierTo(x - span * .32, y - 2, x, y - 4)
          ..quadraticBezierTo(x + span * .23, y - 11, x + span * .56, y - 3)
          ..lineTo(x + span, y)
          ..close();
        canvas.drawPath(cloud, paint..color = c[2].withValues(alpha: .28));
      }
      for (var i = 0; i < 3; i++) {
        final x = w * .56 + i * 13 + 10 * math.sin(t);
        final y = h * .26 + [3, -5, 1][i] + 4 * math.cos(t + i);
        final wing = 2.5 + 1.8 * math.sin(5 * t + i);
        final bird = Path()
          ..moveTo(x - 5, y - wing)
          ..quadraticBezierTo(x - 2, y - wing, x, y)
          ..quadraticBezierTo(x + 2, y - wing, x + 5, y - wing);
        canvas.drawPath(
            bird,
            Paint()
              ..style = PaintingStyle.stroke
              ..color = c[6].withValues(alpha: .8)
              ..strokeWidth = 1.2
              ..strokeCap = StrokeCap.round);
      }
    }

    // Two layers of mountain silhouettes around the lake.
    void ridge(List<(double, double)> points, Color color) {
      final path = Path()..moveTo(0, horizon);
      for (final p in points) {
        path.lineTo(w * p.$1, h * p.$2);
      }
      canvas.drawPath(
          path
            ..lineTo(w, horizon)
            ..close(),
          paint..color = color);
    }

    ridge(const [
      (0, .3),
      (.4, .42),
      (.49, .31),
      (.56, .43),
      (.59, .41),
      (.68, .55),
      (.74, .59),
      (.83, .50),
      (.88, .37),
      (.91, .38),
      (.97, .29),
      (1, .35)
    ], c[3]);
    ridge(const [
      (0, .5),
      (.32, .34),
      (.45, .53),
      (.48, .49),
      (.58, .59),
      (.69, .64),
      (.73, .68),
      (.81, .68),
      (.9, .57),
      (1, .45)
    ], c[4]);
    gradient(
        Rect.fromLTRB(0, horizon, w, h), Color.lerp(c[1], c[2], .23)!, c[5]);
    final ripple = Paint()..strokeCap = StrokeCap.round;
    for (var i = 0; i < 32; i++) {
      final f = i / 32;
      final x = light.dx + math.sin(i * 18 + 2 * t) * (7 + f * 26);
      final y = horizon + (h - horizon) * f;
      final span = 3 + 9 * (1 + math.cos(i * 7 + t)) * (1 - f);
      canvas.drawLine(
          Offset(x - span, y),
          Offset(x + span, y),
          ripple
            ..color = c[2].withValues(alpha: .42 + .32 * math.sin(i + 2 * t))
            ..strokeWidth = 1.4);
    }
    paint.color = c[6];
    final shore = Path()
      ..moveTo(0, h * .45)
      ..lineTo(w * .44, h * .62)
      ..quadraticBezierTo(w * .53, h * .76, w * .71, h * .81)
      ..lineTo(w * .48, h * .85)
      ..lineTo(w * .69, h)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(shore, paint);
    canvas.drawPath(
        Path()
          ..moveTo(w, h * .55)
          ..lineTo(.91 * w, .69 * h)
          ..lineTo(.83 * w, .74 * h)
          ..lineTo(.96 * w, .79 * h)
          ..lineTo(.79 * w, h)
          ..lineTo(w, h)
          ..close(),
        paint);
    for (var i = 0; i < 27; i++) {
      final right = i < 10;
      final f = right ? i / 10 : (i - 10) / 17;
      final x = w * (right ? 1 - .14 * f : .38 + .28 * f);
      final y = h * (right ? .61 + .114 * f : .59 + .21 * f);
      final treeH = (12 + 31 * (1 - f)) * (.8 + .32 * math.cos(i * 7)) * unit;
      final tree = Path();
      for (var j = 0; j < 3; j++) {
        final base = y - j * treeH * .23;
        final half = treeH * (.23 - .045 * j);
        tree
          ..moveTo(x - half, base)
          ..lineTo(x, base - .54 * treeH)
          ..lineTo(x + half, base)
          ..close();
      }
      canvas.drawPath(tree, paint);
    }
    canvas.drawRect(
        box,
        Paint()
          ..shader = LinearGradient(colors: [
            c[6],
            c[6].withValues(alpha: .85),
            c[6].withValues(alpha: 0)
          ], stops: const [
            0,
            .32,
            .70
          ]).createShader(box));
  }

  @override
  bool shouldRepaint(FastingLandscape old) =>
      old.phase != phase || old.motion != motion;
}
