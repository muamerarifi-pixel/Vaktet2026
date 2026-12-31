import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../logic/prayer.dart';
import 'colors.dart';
import 'tree.dart';
import 'tree_interaction.dart';

/// The land under the full-screen sky, as it looks from a valley: a far mountain range, low and pale with
/// distance, wooded ridges one in front of the other with mist lying between them, a lake that mirrors them, and
/// the dark shore with a few pines.
///
/// Like a photograph, the land is silhouettes, each nearer one a little darker, and all of its light comes from
/// the sky of the moment: almost black at night under a faint glow over the horizon, the mist and the far range
/// lit a little by a bright moon, blue with distance by day with the season only on the near woods, and the haze
/// warmed on the side of the low sun at sunrise and sunset. No snow and no ice: the calendar cannot know the
/// weather.
///
/// Nothing in it moves but the water and the tree, which are drawn by programs of their own (pond.dart): the rest is
/// painted into still pictures (StillSky, in sky.dart), again only when the light changes (about once a minute).
///
/// Laid out in a box at the bottom of the screen: x from 0 to 400 across, v from 0 (the top of the box) to 100
/// (the bottom of the screen); the far range rises a little above the box.
class Landscape {
  Landscape({required this.size, required this.pal, required this.scene, required this.dim, this.mosque = false});

  /// Fridays: a mosque stands across the lake.
  final bool mosque;

  final Size size;
  final SkyPalette pal;
  final SkyScene scene;

  /// The dark theme's dimming of a colour.
  final Color Function(Color) dim;

  double get w => size.width;
  double get h => size.height;

  /// Height of the box.
  static double heightFor(Size size) => math.min(.23 * size.height, 196.0);

  late final double boxH = heightFor(size);
  double get top => h - boxH;

  /// One unit of the box, the same across and up.
  double get u => boxH / 100;
  double x(double X) => X / 400 * w;
  double y(double v) => top + v * boxH / 100;

  /// Where the sun and the moon go down: behind the far range, a little below its summits.
  static double horizonFor(Size size) => size.height - heightFor(size) * 1.08;

  // ---------- Light and colour ----------

  /// 1 in full daylight, about .1 in the depth of the night.
  late final double daylight = (1 - pal.stars * .9).clamp(0.0, 1.0);

  /// 1 by day, 0 at night.
  late final double _day = (1 - pal.stars).clamp(0.0, 1.0);

  /// How strongly the low sun colours the haze (around sunrise and sunset).
  late final double warm = () {
    final sp = scene.sunProgress;
    final edge = math.min(sp.abs(), (sp - 1).abs());
    return _smooth(1 - edge / .2);
  }();

  /// Where the sun is across the screen (0–1).
  late final double sunX = .5 - .42 * math.cos(math.pi * scene.sunProgress.clamp(0.0, 1.0));

  /// How much the moon lights the land: only when the sun is down and the moon is up, by how much of it is lit
  /// and how high it stands.
  late final double moonlight = () {
    final m = scene.moon;
    if (!m.up) return 0.0;
    return m.illumination * _smooth(3 * math.sin(math.pi * m.progress.clamp(0.0, 1.0))) * pal.stars;
  }();

  /// The air between here and the far range: the sky low over the horizon, with the hour's tint.
  late final Color _air = () {
    var c = Color.lerp(pal.colors.last, pal.horizonHaze, .3 + .3 * moonlight)!;
    if (scene.tintStrength > 0) c = Color.lerp(c, Color(scene.tint), scene.tintStrength * .35)!;
    return c;
  }();

  /// The darkest the land gets, close by: near black at night, a little lifted by a bright moon, the season's
  /// colour (deep and quiet) on the woods by day.
  late final Color _ink = () {
    final night = Color.lerp(pal.colors.first, const Color(0xFF010207), .6)!;
    final day = Color.lerp(Color(scene.season), const Color(0xFF151C1E), .6)!;
    return Color.lerp(Color.lerp(night, day, _day)!, const Color(0xFF3A4458), .25 * moonlight)!;
  }();

  /// Snow close by: white by day, grey-blue at night, a little brighter under the moon.
  late final Color _snow = Color.lerp(
    _ink,
    const Color(0xFFF2F5FA),
    (.3 + .62 * _day + .3 * moonlight).clamp(0.0, .95),
  )!;

  /// Bare rock far away: blue-grey by day, as dark as the rest at night.
  late final Color _rock = Color.lerp(_ink, const Color(0xFF4A5566), .55 * _day)!;

  /// The mist in the valleys: grey-blue at night (brighter under the moon), white by day.
  late final Color _mist = Color.lerp(
    _air,
    Color.lerp(const Color(0xFF7D92C2), const Color(0xFFF1F3F6), _day)!,
    .55 + .25 * moonlight,
  )!;

  /// How thick the mist lies: always a little in the valleys, more at night and most on misty mornings.
  late final double _mistDepth = (.55 + .2 * moonlight - .25 * _day + .35 * scene.mist).clamp(0.0, .85);

  /// A layer [near] (0 the air – 1 the darkest ground) of [base].
  Color _layer(Color base, double near) =>
      Color.lerp(_air, Color.lerp(base, _shadowAir, .34 * (1 - near * .55))!, near)!;

  /// The colour that lies in the shadows of the land: the deep part of the sky, so the hills belong to their hour.
  late final Color _shadowAir = Color.lerp(pal.colors[1], pal.colors.first, .35)!;

  // ---------- Shapes ----------

  /// A ridge line, the same on every start: v at every 2 units across (x = 0, 2 … 400). Summits (x, rise,
  /// half-width, shape: 1 pointed … 3 broad) stand on the [base] line, and midpoint displacement breaks the line up
  /// like real rock or woods, [rough] units at most, more of it on the high parts.
  static List<double> _ridgeLine(
    double base,
    List<(double, double, double, double)> summits, {
    required int seed,
    required double rough,
  }) {
    const n = 256;
    final rnd = math.Random(seed);
    final f = List<double>.filled(n + 1, 0);
    f[0] = rnd.nextDouble();
    f[n] = rnd.nextDouble();
    var scale = 1.0;
    for (var step = n; step > 1; step ~/= 2) {
      final half = step ~/ 2;
      for (var i = half; i < n; i += step) {
        f[i] = (f[i - half] + f[i + half]) / 2 + (rnd.nextDouble() - .5) * scale;
      }
      scale *= .68;
    }
    final lo = f.reduce(math.min), hi = f.reduce(math.max);
    final highest = summits.fold(0.0, (m, s) => math.max(m, s.$2));
    return List.generate(201, (i) {
      final X = i * 2.0;
      var rise = 0.0;
      for (final (sx, sr, hw, shape) in summits) {
        rise = math.max(rise, sr * math.exp(-math.pow((X - sx).abs() / hw, shape)));
      }
      final k = (i / 200 * n).floor();
      final noise = (f[k] - lo) / (hi - lo) - .5;
      return base - rise - rough * noise * (.35 + .65 * rise / highest);
    });
  }

  /// The far range: a long massif on the left, the main summit right of the middle with a shoulder, and a pair
  /// of sharper peaks on the right.
  static final List<double> _far = _ridgeLine(
    -5,
    const [
      (0, 8, 34, 2),
      (42, 11, 26, 2),
      (98, 15, 46, 3),
      (86, 18, 12, 1.5),
      (150, 11, 24, 2),
      (206, 8, 30, 2.4),
      (236, 17, 20, 1.6),
      (264, 29, 30, 1.3),
      (304, 14, 18, 1.8),
      (348, 17, 16, 1.7),
      (373, 20, 18, 1.6),
      (400, 15, 22, 1.8),
    ],
    seed: 11,
    rough: 8,
  );

  /// The wooded ridges in front, nearly level: (the ridge line, the seed of its treetops). Just two, with the mist
  /// between them: more layers looked drawn rather than seen.
  static final List<(List<double>, int)> _woods = [
    (
      _ridgeLine(
        12,
        const [(20, 4, 50, 1.8), (110, 7, 45, 1.6), (200, 2.5, 40, 2), (290, 6, 55, 1.7), (380, 8, 45, 1.6)],
        seed: 23,
        rough: 2.5,
      ),
      31,
    ),
    // the nearest hills rise on both sides and dip to the lake in the middle
    (
      _ridgeLine(
        41,
        const [(0, 14, 80, 1.6), (150, 3, 40, 2), (260, 2, 40, 2), (400, 16, 90, 1.6)],
        seed: 51,
        rough: 2.4,
      ),
      59,
    ),
  ];

  /// Where the water begins.
  static const double _waterV = 46;

  /// The top of the water on the screen.
  static double waterFor(Size size) => size.height - heightFor(size) * (1 - _waterV / 100);

  /// How far up from the bottom of the screen the land reaches (the summits, with room to spare).
  static double landFor(Size size) => heightFor(size) * 1.5;

  /// The outline of a ridge, reaching down under the water's edge (the nearer ones cover the rest); with
  /// [trees], a soft fuzz of treetops along its top.
  Path _outline(List<double> line, {int? trees}) {
    const bottom = _waterV + 2;
    final path = Path()..moveTo(x(-4), y(bottom));
    if (trees == null) {
      for (var i = 0; i < line.length; i++) {
        path.lineTo(x(i * 2.0), y(line[i]));
      }
    } else {
      final rnd = math.Random(trees);
      for (var X = -4.0; X <= 404; X += 1.1) {
        final t = (X / 2).clamp(0.0, 199.999);
        final i = t.floor();
        final v = line[i] + (line[i + 1] - line[i]) * (t - i);
        // the woods: treetops in loose clumps
        final clump = .55 + .45 * math.sin(X * .19 + trees);
        path.lineTo(x(X), y(v - 1.3 * clump * math.pow(rnd.nextDouble(), 1.6)));
      }
    }
    path
      ..lineTo(x(404), y(bottom))
      ..close();
    return path;
  }

  /// The highest point of a ridge (the smallest v).
  static double _peak(List<double> line) => line.reduce(math.min);

  /// The average height of a ridge.
  static double _mean(List<double> line) => line.reduce((a, b) => a + b) / line.length;

  // ---------- Painting ----------

  /// What stands behind the water: the far range, the wooded ridges and the mist between them. The water mirrors it.
  void paintLand(Canvas canvas) {
    _farRange(canvas);
    for (var i = 0; i < _woods.length; i++) {
      _wood(canvas, i);
    }
    _villages(canvas);
    if (mosque) _mosque(canvas);
  }

  /// Fridays: a small mosque on a spit of land across the lake, as the old towns of Kosovo have them: a hall under one
  /// dome, a porch with three small ones, and a slender minaret. By day it is pale stone in the haze; as it gets dark
  /// its windows and the minaret's balcony are lit, and the lake mirrors them.
  void _mosque(Canvas canvas) {
    final cx = w - 27 * u, foot = y(_waterV - .6);
    Offset p(double dx, double up) => Offset(cx + dx * u, foot - up * u);
    Rect box(double left, double right, double from, double to) => Rect.fromPoints(p(left, to), p(right, from));

    final dusk = 1 - _day;
    final stone = _layer(Color.lerp(_ink, const Color(0xFFE2D9C8), .72 * _day + .13 * dusk + .05 * moonlight)!, .9);
    final lead = _layer(Color.lerp(_ink, const Color(0xFF66788A), .74 * _day + .12 * dusk + .08 * moonlight)!, .9);
    final ground = _layer(_ink, .9);
    // the side towards the sun (or the moon) is lighter
    final fromLeft = (_day > .3 ? sunX : (scene.moon.up ? scene.moon.x : .2)) < .8;
    Paint shaded(Color c, Rect r) {
      final light = dim(Color.lerp(c, Colors.white, .05 + .12 * _day + .07 * moonlight)!);
      final shade = dim(Color.lerp(c, _shadowAir, .18 + .14 * _day)!);
      return Paint()
        ..shader = ui.Gradient.linear(
          r.centerLeft,
          r.centerRight,
          fromLeft ? [light, dim(c), shade] : [shade, dim(c), light],
          const [0, .45, 1],
        );
    }

    void block(double left, double right, double from, double to, [Color? c]) {
      final r = box(left, right, from, to);
      canvas.drawRect(r, shaded(c ?? stone, r));
    }

    void dome(double at, double half, double from, double rise) {
      final r = box(at - half, at + half, from, from + rise);
      final path = Path()
        ..moveTo(r.left, r.bottom)
        ..cubicTo(r.left, r.top + r.height * .42, r.left + r.width * .2, r.top + r.height * .04, r.center.dx, r.top)
        ..cubicTo(r.right - r.width * .2, r.top + r.height * .04, r.right, r.top + r.height * .42, r.right, r.bottom)
        ..close();
      canvas.drawPath(path, shaded(lead, r));
    }

    final brass = dim(Color.lerp(lead, const Color(0xFFE9C46A), .35 + .4 * _day)!);
    void finial(double at, double from, double tall) {
      canvas.drawLine(
        p(at, from),
        p(at, from + tall * .55),
        Paint()
          ..color = brass
          ..strokeWidth = .28 * u,
      );
      final c = p(at, from + tall * .78), r = tall * .24 * u;
      canvas.drawArc(
        Rect.fromCircle(center: c, radius: r),
        -math.pi * .28,
        math.pi * 1.56,
        false,
        Paint()
          ..color = brass
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = .26 * u,
      );
    }

    // its light on the evening air, under everything
    if (dusk > .1) {
      final c = p(-2, 7), r = 34 * u;
      canvas.drawCircle(
        c,
        r,
        Paint()
          ..shader = ui.Gradient.radial(c, r, [
            dim(const Color(0xFFFFB45E)).withValues(alpha: .17 * dusk),
            dim(const Color(0xFFFFB45E)).withValues(alpha: 0),
          ]),
      );
    }

    // the spit of land it stands on
    canvas.drawPath(
      Path()
        ..moveTo(p(-38, -1).dx, p(0, -1).dy)
        ..cubicTo(p(-30, 0).dx, p(0, .9).dy, p(-26, 0).dx, p(0, 1.3).dy, p(-16, 0).dx, p(0, 1.3).dy)
        ..lineTo(w + 4, p(0, 1.6).dy)
        ..lineTo(w + 4, p(0, -1).dy)
        ..close(),
      Paint()..color = dim(ground),
    );

    // the minaret, a little behind the hall
    const m = 14.6;
    block(m - 1.7, m + 1.7, .8, 11);
    block(m - 1.05, m + 1.05, 11, 31);
    block(m - .85, m + .85, 31, 36.5);
    block(m - 1.35, m + 1.35, 29.4, 30.1);
    block(m - 1.8, m + 1.8, 30.1, 31.5);
    final cone = box(m - 1.2, m + 1.2, 36.5, 44.5);
    canvas.drawPath(
      Path()
        ..moveTo(cone.left, cone.bottom)
        ..lineTo(cone.center.dx, cone.top)
        ..lineTo(cone.right, cone.bottom)
        ..close(),
      shaded(lead, cone),
    );
    finial(m, 44.2, 3);

    // the hall under its dome
    block(-11, 11, .8, 11.5);
    block(-11.5, 11.5, 11.2, 12);
    for (final at in const [-10.2, 10.2]) {
      block(at - .8, at + .8, 12, 13.4);
      dome(at, .95, 13.4, 1.3);
    }
    block(-8.4, 8.4, 12, 14.8);
    dome(0, 8.8, 14.8, 9.2);
    finial(0, 23.8, 3.4);

    // the porch and its three small domes
    block(-24, -11, .8, 6.6);
    block(-24.4, -11, 6.4, 7);
    for (final at in const [-21.8, -17.5, -13.2]) {
      dome(at, 2, 7, 2.3);
    }

    // windows: dark by day, lit when it gets dark
    final pane = dim(Color.lerp(Color.lerp(stone, _ink, .62)!, const Color(0xFFFFC777), _smooth(dusk * 1.5))!);
    void window(double at, double from, double half, double tall) {
      final r = box(at - half, at + half, from, from + tall);
      canvas.drawRRect(
        RRect.fromRectAndCorners(r, topLeft: Radius.circular(half * u), topRight: Radius.circular(half * u)),
        Paint()..color = pane,
      );
    }

    for (final at in const [-7.2, -2.4, 2.4, 7.2]) {
      window(at, 2.4, .85, 3.3);
    }
    for (final at in const [-4.8, 0.0, 4.8]) {
      window(at, 7.6, .7, 2.3);
    }
    for (final at in const [-6.0, -3.0, 0.0, 3.0, 6.0]) {
      window(at, 12.7, .4, 1.3);
    }
    for (final at in const [-21.8, -17.5, -13.2]) {
      window(at, .8, 1.35, 4.4);
    }

    // the balcony's lamps
    if (dusk > .1) {
      final lamp = dim(const Color(0xFFFFD391));
      final c = p(m, 31.8), r = 5.5 * u;
      canvas.drawCircle(
        c,
        r,
        Paint()..shader = ui.Gradient.radial(c, r, [lamp.withValues(alpha: .5 * dusk), lamp.withValues(alpha: 0)]),
      );
      for (final at in const [-1.5, -.5, .5, 1.5]) {
        canvas.drawCircle(p(m + at, 31.8), .3 * u, Paint()..color = lamp.withValues(alpha: dusk.clamp(0.0, 1.0)));
      }
    }
    _mistBand(canvas, _waterV, .22);
  }

  /// The windows of a few houses across the lake, high enough on the near hills to be mirrored in it. They go out
  /// one by one as the night goes on, and some are lit again for Sabah.
  void _villages(Canvas canvas) {
    final lights = scene.townLights;
    if (lights <= .02) return;
    final line = _woods.last.$1;
    for (final (X, down, warmth, order) in _houses) {
      if (order > lights) continue;
      final i = (X / 2).floor().clamp(0, 199);
      final c = Offset(x(X), y(math.min(line[i] + down, _waterV - 1.2)));
      final color = dim(Color.lerp(const Color(0xFFFFB45E), const Color(0xFFFFE3AE), warmth)!);
      canvas.drawCircle(
        c,
        5.5,
        Paint()..shader = ui.Gradient.radial(c, 5.5, [color.withValues(alpha: .34), color.withValues(alpha: 0)]),
      );
      canvas.drawCircle(c, .85, Paint()..color = color.withValues(alpha: .95));
    }
  }

  static final List<(double, double, double, double)> _houses = () {
    final rnd = math.Random(1912);
    return [
      for (final (at, n, wide) in const [(212.0, 5, 13.0), (300.0, 8, 20.0), (352.0, 5, 12.0), (150.0, 3, 9.0)])
        for (var k = 0; k < n; k++)
          (
            at + (rnd.nextDouble() - .5) * 2 * wide,
            2.2 + rnd.nextDouble() * 5.5,
            rnd.nextDouble(),
            rnd.nextDouble() * .97,
          ),
    ];
  }();

  /// The far range: one silhouette, pale with distance, its foot lost in the mist; the side towards the sun a
  /// little lighter by day; the haze around it warm when the sun is low.
  void _farRange(Canvas canvas) {
    // it fades into the mist where the first wooded ridge stands in front of it
    final next = _mean(_woods.first.$1);
    final outline = _outline(_far);
    final c = _layer(_rock, .62);
    canvas.drawPath(
      outline,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(0, y(_peak(_far))),
          Offset(0, y(next + 2)),
          [dim(c), dim(c), dim(Color.lerp(c, _mist, _mistDepth)!)],
          const [0, .45, 1],
        ),
    );
    // by day the side facing the sun is a little lighter and the other a little darker; at noon, neither
    final side = (sunX - .5) * 2 * _day;
    if (side.abs() > .05) {
      final lit = Colors.white.withValues(alpha: .045 * side.abs());
      final shade = Colors.black.withValues(alpha: .05 * side.abs());
      final (left, right) = side < 0 ? (lit, shade) : (shade, lit);
      canvas.drawPath(
        outline,
        Paint()
          ..shader = ui.Gradient.linear(
            Offset.zero,
            Offset(w, 0),
            [left, left.withValues(alpha: 0), right.withValues(alpha: 0), right],
            const [0, .45, .55, 1],
          ),
      );
    }
    // the low sun catches the edge of the ridge (only that: a glow over the range washed it out)
    final glow = warm * (.4 + .6 * daylight);
    if (glow > .02) {
      final sun = dim(Color.lerp(pal.sun, Colors.white, .15)!);
      canvas.drawPath(
        Path()..addPolygon([for (var i = 0; i < _far.length; i++) Offset(x(i * 2.0), y(_far[i]))], false),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = .8
          ..strokeJoin = StrokeJoin.round
          ..color = sun.withValues(alpha: .22 * glow),
      );
    }
    _mistBand(canvas, next + 1, 1);
  }

  /// A wooded ridge: dark along its treetops, fading down into the mist in front of it.
  void _wood(Canvas canvas, int i) {
    final (line, trees) = _woods[i];
    final last = i == _woods.length - 1;
    // each fades into the mist where the next one stands in front of it; the nearest hills reach the water
    final bottom = last ? _waterV : _mean(_woods[i + 1].$1) + 1;
    final c = _layer(_ink, .74 + .1 * i);
    final foot = last ? Color.lerp(c, _mist, _mistDepth * .3)! : Color.lerp(c, _mist, _mistDepth * (.95 - .15 * i))!;
    canvas.drawPath(
      _outline(line, trees: trees),
      Paint()
        ..shader = ui.Gradient.linear(Offset(0, y(_peak(line) - 1.5)), Offset(0, y(bottom)), [
          dim(c),
          dim(c),
          dim(foot),
        ], last ? const [0, .6, 1] : const [0, .2, 1]),
    );
    _mistBand(canvas, bottom, last ? .4 : .9 - .2 * i);
  }

  /// A soft band of mist lying at [v], thickest at the bottom.
  void _mistBand(Canvas canvas, double v, double strength) {
    final a = (_mistDepth * strength * .6).clamp(0.0, .7);
    if (a <= .01) return;
    final mist = dim(_mist);
    canvas.drawRect(
      // down to the water: what stands in front of it covers it
      Rect.fromLTRB(0, y(v - 9), w, y(_waterV)),
      Paint()
        ..shader = ui.Gradient.linear(Offset(0, y(v - 9)), Offset(0, y(v + 1)), [
          mist.withValues(alpha: 0),
          mist.withValues(alpha: a),
        ]),
    );
  }

  // ---------- The water ----------

  /// The colours of the water, for the program that draws it.
  late final Color waterDeep = dim(
    Color.lerp(
      Color.lerp(const Color(0xFF040A18), pal.colors.first, .45)!,
      Color.lerp(const Color(0xFF0F3A4E), pal.colors.first, .35)!,
      _day,
    )!,
  );
  late final Color waterMist = dim(_mist);
  double get waterHaze => (.35 + .55 * _mistDepth).clamp(0.0, 1.0);
  double get dayPart => _day;

  /// The path of light on the water: where it is, its colour and its strength; null when nothing shines on it.
  late final (double, Color, double)? lightPath = () {
    final sp = scene.sunProgress;
    if (sp > -.02 && sp < 1.02) {
      var c = Color.lerp(pal.sun, Colors.white, .2)!;
      if (warm > .2) c = Color.lerp(c, const Color(0xFFFF9E44), warm * .6)!;
      // high up, the sun's light is spread over the whole lake
      return (sunX * w, dim(c), (.34 + .52 * warm) * daylight);
    }
    final m = scene.moon;
    if (m.up && m.illumination > .05 && daylight < .5) {
      return (m.x * w, dim(const Color(0xFFE9EDF8)), .62 * m.illumination * (1 - daylight));
    }
    return null;
  }();

  /// The lake without its program: the land mirrored in still water.
  void paintStillWater(Canvas canvas) {
    final waterY = y(_waterV);
    final water = Rect.fromLTRB(0, waterY, w, h);
    canvas.save();
    canvas.clipRect(water);
    canvas.drawRect(
      water,
      Paint()
        ..shader = ui.Gradient.linear(Offset(0, waterY), Offset(0, h), [
          dim(Color.lerp(_air, _ink, .35)!),
          dim(Color.lerp(pal.colors[pal.colors.length ~/ 2], _ink, .6)!),
        ]),
    );
    canvas.save();
    canvas.translate(0, 2 * waterY);
    canvas.scale(1, -1);
    paintLand(canvas);
    canvas.restore();
    canvas.drawRect(
      water,
      Paint()
        ..shader = ui.Gradient.linear(Offset(0, waterY), Offset(0, h), [
          waterDeep.withValues(alpha: .25),
          waterDeep.withValues(alpha: .7),
        ]),
    );
    final light = lightPath;
    if (light != null) {
      final (lx, color, strength) = light;
      for (var i = 0; i < 26; i++) {
        final f = (i + .5) / 26;
        final wide = (5 + 26 * f) * (.6 + .4 * math.sin(i * 7.3));
        canvas.drawLine(
          Offset(lx - wide, waterY + f * (h - waterY) * .8),
          Offset(lx + wide, waterY + f * (h - waterY) * .8),
          Paint()
            ..strokeWidth = .8 + .6 * f
            ..strokeCap = StrokeCap.round
            ..color = color.withValues(alpha: strength * (.45 - .3 * f)),
        );
      }
    }
    canvas.restore();
  }

  // ---------- The near shore ----------

  Path _bank(double lift) => Path()
    ..moveTo(x(-10), y(84 + lift))
    ..cubicTo(x(60), y(80 + lift), x(120), y(87 + lift), x(200), y(86 + lift))
    ..cubicTo(x(280), y(85 + lift), x(340), y(79 + lift), x(410), y(83 + lift));

  /// The height of the bank at [X].
  static double _bankAt(double X) {
    double curve(double a, double b, double c, double d, double s) {
      final n = 1 - s;
      return a * n * n * n + 3 * b * n * n * s + 3 * c * n * s * s + d * s * s * s;
    }

    final left = X < 200;
    final x0 = left ? -10.0 : 200.0, x1 = left ? 60.0 : 280.0, x2 = left ? 120.0 : 340.0, x3 = left ? 200.0 : 410.0;
    var lo = 0.0, hi = 1.0;
    for (var i = 0; i < 22; i++) {
      final m = (lo + hi) / 2;
      curve(x0, x1, x2, x3, m) < X ? lo = m : hi = m;
    }
    return left ? curve(84, 80, 87, 86, lo) : curve(86, 85, 79, 83, lo);
  }

  static const _pines = [
    (4.0, 27.0, 11),
    (15.0, 36.0, 12),
    (27.0, 24.0, 13),
    (36.0, 15.0, 14),
    (362.0, 17.0, 15),
    (372.0, 27.0, 16),
    (385.0, 38.0, 17),
    (398.0, 29.0, 18),
  ];

  /// The shore in front: the dark bank with its grass, and a few pines on each side.
  void paintShore(Canvas canvas) {
    final color = dim(_layer(Color.lerp(_ink, Colors.black, .35)!, .96));
    final edge = dim(Color.lerp(_layer(Color.lerp(_ink, Colors.black, .10)!, .90), _mist, .05 + .05 * _day)!);
    final bank = _bank(0)
      ..lineTo(x(410), y(104))
      ..lineTo(x(-10), y(104))
      ..close();
    // the bank mirrored just under its edge, so it stands in the water and not on it
    canvas.drawPath(
      _bank(0)
        ..lineTo(x(410), y(76))
        ..lineTo(x(-10), y(76))
        ..close(),
      Paint()
        ..shader = ui.Gradient.linear(Offset(0, y(76)), Offset(0, y(86)), [
          color.withValues(alpha: 0),
          color.withValues(alpha: .55),
        ]),
    );
    final shade = Paint()..shader = ui.Gradient.linear(Offset(0, y(80)), Offset(0, y(93)), [edge, color]);
    canvas.drawPath(bank, shade);

    final snow = scene.treeSnow;
    for (final (X, ht, seed) in _pines) {
      final base = Offset(x(X), y(_bankAt(X) + 1.2));
      final height = ht * u * .62;
      final (body, caps) = _pine(base, height, height * .27, seed);
      canvas.drawPath(body, Paint()..color = color);
      if (snow > .02) canvas.drawPath(caps, Paint()..color = _snowOn(.34 * snow));
    }
    // in winter, snow lies along the bank, thin at its edge and lost in the dark below
    if (snow > .02) {
      final drift = Path()..addPath(_bank(.25), Offset.zero);
      drift
        ..lineTo(x(410), y(100))
        ..lineTo(x(-10), y(100))
        ..close();
      canvas.drawPath(
        drift,
        Paint()
          ..shader = ui.Gradient.linear(
            Offset(0, y(81)),
            Offset(0, y(95)),
            [_snowOn((.30 + .55 * _day) * snow), _snowOn((.12 + .40 * _day) * snow), _snowOn(0)],
            const [0, .42, 1],
          ),
      );
    }
    // grass along the edge, in tufts
    final rnd = math.Random(404);
    final grass = Path();
    for (var X = -2.0; X < 402; X += .62) {
      final tuft = .30 + .70 * math.pow(.5 + .5 * math.sin(X * .16 + 1.3) * math.cos(X * .057), 2);
      final tall = (1.0 + rnd.nextDouble() * 3.4) * tuft;
      final v = _bankAt(X) + .7;
      final lean = (rnd.nextDouble() - .42) * 1.5;
      final gx = x(X), gy = y(v);
      grass
        ..moveTo(gx - .45, gy)
        ..quadraticBezierTo(gx + lean * u * .3, gy - tall * u * .55, gx + lean * u * .62, gy - tall * u)
        ..quadraticBezierTo(gx + lean * u * .35 + .5, gy - tall * u * .5, gx + .55, gy)
        ..close();
    }
    canvas.drawPath(grass, Paint()..color = snow > .02 ? Color.lerp(color, edge, .35)! : edge);
  }

  Color _snowOn(double strength) => dim(_snow).withValues(alpha: strength.clamp(0.0, 1.0));

  // ---------- The big tree ----------

  /// Where the big tree's foot is, and how big one of its units is on the screen.
  static (Offset, double) treeFor(Size size) {
    final unit = heightFor(size) / 100;
    return (Offset(76 / 400 * size.width, size.height - heightFor(size) + 84.4 * unit), unit * .86);
  }

  /// The colours of the leaves now, for the ones that fall when the tree is touched.
  TreeLeafPalette get leafPalette {
    final k = look;
    return TreeLeafPalette(shade: k.shade, mid: k.mid, lit: k.light, crest: k.crest, snow: dim(_snow));
  }

  /// How the tree looks in this light and season: a dark shape against the sky at night, a little lit by a bright
  /// moon; in the leaves of the season by day, lit on the side of the sun, warm when the sun is low.
  late final TreeLook look = () {
    final shore = _layer(Color.lerp(_ink, Colors.black, .35)!, .96);
    const at = 76 / 400;
    final lightAt = _day > .3 ? sunX : (scene.moon.up ? scene.moon.x : at + .18);
    final side = ((lightAt - at) * 4).clamp(-1.0, 1.0);
    final glow = _day > .3
        ? Color.lerp(const Color(0xFFFFF4DE), const Color(0xFFFFAB5E), warm)!
        : const Color(0xFFAEC2E8);
    final leaf = Color(scene.treeLeaf);
    final sky = Color.lerp(_air, const Color(0xFF6F8CC4), .45)!;
    // by day the leaves' own colour; at night only what the sky lends them
    final base = Color.lerp(shore, leaf, (.12 + .84 * _day).clamp(0.0, 1.0))!;
    final shade = Color.lerp(
      Color.lerp(shore, Colors.black, .15)!,
      Color.lerp(base, const Color(0xFF14241F), .62)!,
      _day,
    )!;
    final mid = Color.lerp(Color.lerp(shore, sky, .13 + .10 * moonlight)!, Color.lerp(base, shade, .22)!, _day)!;
    final light = Color.lerp(
      Color.lerp(shore, sky, .27 + .22 * moonlight)!,
      Color.lerp(Color.lerp(base, leaf, .5)!, const Color(0xFFFFE27A), .16 + .10 * warm)!,
      _day,
    )!;
    final crest = Color.lerp(
      Color.lerp(shore, sky, .40 + .30 * moonlight)!,
      Color.lerp(Color.lerp(leaf, const Color(0xFFFFEE9A), .34)!, glow, .10 + .34 * warm)!,
      _day,
    )!;
    final bark = Color.lerp(
      Color.lerp(shore, sky, .05)!,
      Color.lerp(const Color(0xFF4A3B30), shore, .30)!,
      (_day * .95).clamp(0.0, 1.0),
    )!;
    final reed = Color.lerp(shore, Color.lerp(const Color(0xFF5B6E42), leaf, .35)!, .10 + .52 * _day)!;
    final seen = (.24 + .70 * _day + .22 * moonlight).clamp(0.0, 1.0);
    final snowSeen = (.60 + .36 * _day + .26 * moonlight).clamp(0.0, .97);
    final stone = Color.lerp(shore, const Color(0xFF59606A), .14 + .46 * _day)!;
    return TreeLook(
      leaves: scene.treeLeaves,
      blossom: scene.treeBlossom,
      fallen: scene.treeFallen,
      snow: scene.treeSnow,
      side: side,
      lit: (_day * (.72 + .24 * warm) + (.55 + .45 * moonlight) * (1 - _day)).clamp(0.0, 1.0),
      day: _day,
      bark: dim(bark),
      barkLit: dim(
        _day > .3 ? Color.lerp(const Color(0xFFCDAE88), const Color(0xFFFFB46A), warm * .8)! : const Color(0xFF8FA8D8),
      ),
      ground: dim(shore),
      shade: dim(shade),
      mid: dim(mid),
      light: dim(light),
      crest: dim(crest),
      snowColor: dim(Color.lerp(shore, Color.lerp(const Color(0xFFBFD0F0), const Color(0xFFF7FAFF), _day)!, snowSeen)!),
      reed: dim(Color.lerp(reed, shore, .4)!),
      reedLit: dim(Color.lerp(reed, glow, .16 * _day)!),
      plume: dim(Color.lerp(shore, const Color(0xFFCBB292), .16 + .58 * _day + .10 * moonlight)!),
      stone: dim(stone),
      stoneLit: dim(Color.lerp(stone, glow, .16 + .26 * _day)!),
      blossomWhite: dim(Color.lerp(shore, const Color(0xFFFFF8FB), seen)!),
      blossomPink: dim(Color.lerp(shore, const Color(0xFFF4B3CB), seen)!),
      fallenColors: [
        for (final c in [leaf, const Color(0xFFB5552C), const Color(0xFFD9A030)])
          dim(Color.lerp(shore, c, .14 + .60 * _day)!),
      ],
    );
  }();

  /// A pine: a slender trunk with branches in drooping, uneven tiers, and the snow that would lie on them.
  static (Path, Path) _pine(Offset base, double height, double width, int seed) {
    final rnd = math.Random(seed);
    final body = Path(), caps = Path();
    final tiers = 9 + (height / 14).round();
    body.addPolygon([
      base.translate(-height * .018, 2),
      base.translate(0, -height),
      base.translate(height * .018, 2),
    ], true);
    for (var i = 0; i < tiers; i++) {
      final f = i / tiers;
      final yy = base.dy - height * (.07 + .90 * f);
      final half = width * math.pow(1 - f, .86) * (.80 + rnd.nextDouble() * .34) + height * .006;
      final drop = half * (.30 + .16 * rnd.nextDouble()), thick = height / tiers * 1.05;
      for (final s in const [-1.0, 1.0]) {
        final reach = half * (.84 + rnd.nextDouble() * .3);
        final tip = Offset(base.dx + s * reach, yy + drop);
        body
          ..moveTo(base.dx, yy - thick)
          ..quadraticBezierTo(base.dx + s * reach * .42, yy - thick * .30, tip.dx, tip.dy);
        // the needles hang in small points along the lower edge
        const teeth = 5;
        for (var k = 1; k <= teeth; k++) {
          final g = 1 - k / teeth;
          final ex = base.dx + s * reach * g, ey = yy + drop * g * g;
          body
            ..lineTo(ex + s * reach * .09, ey + thick * .34)
            ..lineTo(ex, ey);
        }
        body.close();
        if (rnd.nextDouble() < .8) {
          caps
            ..moveTo(base.dx + s * reach * .10, yy - thick * .72)
            ..quadraticBezierTo(
              base.dx + s * reach * .46,
              yy - thick * .28,
              tip.dx - s * reach * .06,
              tip.dy - thick * .05,
            )
            ..quadraticBezierTo(
              base.dx + s * reach * .46,
              yy - thick * .02,
              base.dx + s * reach * .10,
              yy - thick * .40,
            )
            ..close();
        }
      }
    }
    return (body, caps);
  }
}

double _smooth(double x) {
  final t = x.clamp(0.0, 1.0);
  return t * t * (3 - 2 * t);
}
