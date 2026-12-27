import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../logic/day.dart';
import '../logic/muhasebe.dart';
import '../logic/prayer.dart';
import 'colors.dart';
import 'svg_icon.dart';
import 'text.dart';
import 'widgets.dart';

/// Muhasebe's sign: the night's crescent with a check beside it.
final VIcon muhasebeIcon = VIcon.stroked(24, 1.8, [
  'M20 14.3A8.4 8.4 0 1 1 9.9 4.100a6.700 6.700 0 0 0 10.100 10.200Z',
  'M14.300 6.300l2.100 2.100 4.100-4.300',
]);

/// The sky of each prayer, from the app's own palettes (the night a little brighter, so it reads on dark glass).
List<Color> _skyOf(Fard f) => switch (f) {
  Fard.sabah => skyPalettes[SkyPhase.dawn]!.colors,
  Fard.dreke => skyPalettes[SkyPhase.noon]!.colors,
  Fard.ikindi => skyPalettes[SkyPhase.afternoon]!.colors,
  Fard.aksham => skyPalettes[SkyPhase.dusk]!.colors,
  Fard.jaci => const [Color(0xFF1A2050), Color(0xFF39408A), Color(0xFF7468C0)],
};

/// One colour for a prayer where the whole sky doesn't fit (the month's bars).
Color fardColor(Fard f) => switch (f) {
  Fard.sabah => const Color(0xFFF0A48E),
  Fard.dreke => const Color(0xFF6DB3EA),
  Fard.ikindi => const Color(0xFFEDB458),
  Fard.aksham => const Color(0xFFE2687A),
  Fard.jaci => const Color(0xFF9A8CEB),
};

/// How much of the window is lit: all of it on time, half when late, none when missed.
double lightOf(Mark? m) => switch (m) {
  Mark.onTime => 1,
  Mark.late => .5,
  _ => 0,
};

/// A pointed window onto the sky of its prayer. The light rises in it as the prayer is marked.
class SkyWindow extends StatelessWidget {
  const SkyWindow({super.key, required this.fard, required this.mark, this.selected = false, this.width = 54});

  final Fard fard;
  final Mark? mark;
  final bool selected;
  final double width;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(end: lightOf(mark)),
    duration: motion(context) == Duration.zero ? Duration.zero : const Duration(milliseconds: 420),
    curve: Curves.easeOutCubic,
    builder: (context, light, _) => CustomPaint(
      size: Size(width, width * 1.5),
      painter: _WindowPainter(fard: fard, light: light, missed: mark == Mark.missed, selected: selected),
    ),
  );
}

class _WindowPainter extends CustomPainter {
  const _WindowPainter({required this.fard, required this.light, required this.missed, required this.selected});

  final Fard fard;
  final double light;
  final bool missed;
  final bool selected;

  static Path _arch(Size s) {
    final w = s.width, h = s.height, c = w / 2, shoulder = h * .42;
    return Path()
      ..moveTo(0, h)
      ..lineTo(0, shoulder)
      ..cubicTo(0, shoulder - h * .19, c * .54, h * .13, c, 0)
      ..cubicTo(w - c * .54, h * .13, w, shoulder - h * .19, w, shoulder)
      ..lineTo(w, h)
      ..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final small = size.width < 24;
    final arch = _arch(size);
    if (!missed) canvas.drawPath(arch, Paint()..color = const Color(0x1AFFFFFF));
    if (light > 0) {
      canvas
        ..save()
        ..clipPath(arch)
        ..clipRect(Rect.fromLTWH(0, size.height * (1 - light), size.width, size.height));
      final sky = _skyOf(fard);
      final rect = Offset.zero & size;
      canvas.drawRect(
        rect,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: sky,
          ).createShader(rect),
      );
      _light(canvas, size, small);
      canvas.restore();
    }
    final edge = selected ? const Color(0xFFFFFFFF) : (missed ? const Color(0x80FFFFFF) : const Color(0x3DFFFFFF));
    canvas.drawPath(
      arch,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = selected ? 2 : (small ? .9 : 1.2)
        ..strokeJoin = StrokeJoin.round
        ..color = edge,
    );
  }

  /// The sun where it stands at that prayer, or the crescent for Jacia.
  void _light(Canvas canvas, Size size, bool small) {
    final w = size.width, h = size.height;
    if (fard == Fard.jaci) {
      final r = w * .2, at = Offset(w * .5, h * .5);
      final moon = Path.combine(
        PathOperation.difference,
        Path()..addOval(Rect.fromCircle(center: at, radius: r)),
        Path()..addOval(Rect.fromCircle(center: at + Offset(r * .5, -r * .28), radius: r * .84)),
      );
      canvas.drawPath(moon, Paint()..color = const Color(0xFFF6F1FF));
      if (!small) {
        for (final (x, y, s) in const [(.24, .46, .9), (.74, .34, 1.1), (.68, .7, .8), (.3, .76, .7)]) {
          canvas.drawCircle(Offset(w * x, h * y), s, Paint()..color = const Color(0xCCFFFFFF));
        }
      }
      return;
    }
    final (at, r) = switch (fard) {
      Fard.sabah => (Offset(w * .5, h), w * .24),
      Fard.dreke => (Offset(w * .5, h * .4), w * .16),
      Fard.ikindi => (Offset(w * .62, h * .64), w * .18),
      _ => (Offset(w * .5, h * .9), w * .22),
    };
    final sun = switch (fard) {
      Fard.sabah => const Color(0xFFFFE0C2),
      Fard.dreke => const Color(0xFFFFFBE6),
      Fard.ikindi => const Color(0xFFFFE6B0),
      _ => const Color(0xFFFFCB94),
    };
    if (!small) {
      canvas.drawCircle(
        at,
        r * 2.4,
        Paint()
          ..shader = RadialGradient(colors: [sun.withValues(alpha: .5), sun.withValues(alpha: 0)])
              .createShader(Rect.fromCircle(center: at, radius: r * 2.4)),
      );
    }
    canvas.drawCircle(at, r, Paint()..color = sun);
  }

  @override
  bool shouldRepaint(_WindowPainter old) =>
      old.light != light || old.missed != missed || old.selected != selected || old.fard != fard;
}

/// The five windows of a day, to tap one after the other.
class WindowsRow extends StatelessWidget {
  const WindowsRow({super.key, required this.day, required this.log, required this.selected, required this.onTap});

  final Day day;
  final DayLog log;
  final Fard? selected;
  final ValueChanged<Fard> onTap;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (final f in Fard.values)
        Expanded(
          child: Tap(
            onTap: () => onTap(f),
            label: '${f.title(day)}: ${log.marks[f]?.label ?? 'pa u shënuar'}',
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: Column(
                children: [
                  LayoutBuilder(
                    builder: (context, box) => SkyWindow(
                      fard: f,
                      mark: log.marks[f],
                      selected: selected == f,
                      width: math.min(box.maxWidth, 58),
                    ),
                  ),
                  const SizedBox(height: 7),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(f.title(day), maxLines: 1, style: vt(13.5, 800, color: Colors.white, height: 1.25)),
                  ),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      log.marks[f]?.label ?? ' ',
                      maxLines: 1,
                      style: vt(12, 600, color: const Color(0xB3FFFFFF), height: 1.3),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
    ],
  );
}

/// A day of the month: five little bars, as tall as the light in each window.
class DayBars extends StatelessWidget {
  const DayBars({super.key, required this.log});

  final DayLog log;

  @override
  Widget build(BuildContext context) => CustomPaint(size: const Size(28, 18), painter: _BarsPainter(log.marks));
}

class _BarsPainter extends CustomPainter {
  _BarsPainter(Map<Fard, Mark> marks) : marks = {...marks};

  final Map<Fard, Mark> marks;

  @override
  void paint(Canvas canvas, Size size) {
    final step = size.width / 5, w = step * .74;
    for (final f in Fard.values) {
      final m = marks[f];
      if (m == null) continue;
      final x = f.index * step + (step - w) / 2;
      if (m == Mark.missed) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromLTWH(x + .5, .5, w - 1, size.height - 1), const Radius.circular(1.6)),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1
            ..color = const Color(0x8CFFFFFF),
        );
        continue;
      }
      final h = size.height * (m == Mark.onTime ? 1 : .46);
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(x, size.height - h, w, h), const Radius.circular(1.6)),
        Paint()..color = fardColor(f),
      );
    }
  }

  @override
  bool shouldRepaint(_BarsPainter old) =>
      old.marks.length != marks.length || Fard.values.any((f) => old.marks[f] != marks[f]);
}
