import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../logic/prayer.dart';
import 'colors.dart';
import 'relief.dart';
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

  /// The height of the eye over the lake, in metres, and of the horizon on the picture. Everything that stands on the
  /// ground is sized from these two: a metre is as tall as the ground under it lies below the horizon, over the
  /// height of the eye. So a pine on the far shore, one on the point halfway across and the tree on this side are all
  /// as tall as such trees are.
  static const double _eye = 4.3, _horizon = 43.5;

  /// How many units a metre is, standing on the ground at [v].
  static double metre(double v) => (v - _horizon) / _eye;

  /// A ridge line, the same on every start: v at every unit across (0 … 400). Summits (x, rise, half-width on the
  /// left and on the right, shape: 1 a sharp peak … 2 a hill) stand on the [base] line, and midpoint displacement breaks
  /// the line up like real rock, [rough] units at most, more of it on the high parts.
  static List<double> _ridgeLine(
    double base,
    List<(double, double, double, double, double)> summits, {
    required int seed,
    required double rough,
    double fine = .58,
  }) {
    const n = 512;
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
      scale *= fine;
    }
    final lo = f.reduce(math.min), hi = f.reduce(math.max);
    final highest = summits.fold(0.0, (m, s) => math.max(m, s.$2));
    return List.generate(401, (i) {
      final X = i.toDouble();
      var rise = 0.0;
      for (final (sx, sr, left, right, shape) in summits) {
        final hw = X < sx ? left : right;
        // where two mountains meet the saddle is round, not a cut
        final one = sr * math.exp(-math.pow((X - sx).abs() / hw, shape));
        rise = math.pow(math.pow(rise, 5) + math.pow(one, 5), 1 / 5).toDouble();
      }
      final noise = (f[(i / 400 * n).round()] - lo) / (hi - lo) - .5;
      return base - rise - rough * noise * (.30 + .70 * rise / highest);
    });
  }

  /// The wooded ridges in front, nearly level: (the ridge line, the seed of its treetops). Just two, with the mist
  /// between them: more layers looked drawn rather than seen.
  static final List<(List<double>, int)> _woods = [
    (
      _ridgeLine(
        13,
        const [
          (14, 7, 60, 60, 1.7),
          (112, 8, 50, 50, 1.6),
          (200, 3, 44, 44, 1.9),
          (292, 7, 60, 56, 1.7),
          (384, 10, 54, 50, 1.6),
        ],
        seed: 23,
        rough: 2.6,
        fine: .5,
      ),
      31,
    ),
    // the nearest hills rise on both sides and dip to the lake in the middle
    (
      _ridgeLine(
        40,
        const [(-6, 17, 90, 90, 1.7), (138, 6, 46, 46, 1.8), (262, 4, 46, 46, 1.9), (408, 19, 96, 96, 1.6)],
        seed: 51,
        rough: 2.6,
        fine: .5,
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

  /// A row of the woods: treetops [tall] units high along [at], in loose clumps, firs with a few broad crowns among them.
  Path _treetops(double Function(double X) at, double tall, int seed) {
    final rnd = math.Random(seed);
    final path = Path()..moveTo(x(-6), y(_waterV + 2));
    // a crown is more than half as wide as it is tall; a unit across is not as wide as one up
    final wide = tall * .62 * u / (w / 400);
    var X = -6.0;
    while (X < 406) {
      final clump = .62 + .38 * math.sin(X * .11 + seed) * math.sin(X * .043 + seed * 2.1);
      final h = tall * clump * (.62 + .50 * rnd.nextDouble());
      final half = wide * (.36 + .22 * rnd.nextDouble()) * (.7 + .3 * clump);
      final foot = at(X + half);
      if (rnd.nextDouble() < .74) {
        path
          ..lineTo(x(X), y(foot - h * .22))
          ..lineTo(x(X + half * .62), y(foot - h * .60))
          ..lineTo(x(X + half), y(foot - h))
          ..lineTo(x(X + half * 1.38), y(foot - h * .60));
      } else {
        path
          ..lineTo(x(X), y(foot - h * .25))
          ..quadraticBezierTo(x(X + half * .1), y(foot - h * .74), x(X + half), y(foot - h * .74))
          ..quadraticBezierTo(x(X + half * 1.9), y(foot - h * .74), x(X + half * 2), y(foot - h * .25));
      }
      X += half * (1.25 + .5 * rnd.nextDouble());
    }
    return path
      ..lineTo(x(406), y(_waterV + 2))
      ..close();
  }

  static double _on(List<double> line, double X) {
    final f = X.clamp(0.0, line.length - 1.001);
    final i = f.floor();
    return line[i] + (line[i + 1] - line[i]) * (f - i);
  }

  /// The highest point of a ridge (the smallest v).
  static double _peak(List<double> line) => line.reduce(math.min);

  /// The average height of a ridge.
  static double _mean(List<double> line) => line.reduce((a, b) => a + b) / line.length;

  // ---------- Painting ----------

  /// What stands behind the water: the far range, the wooded ridges and the mist between them. The water mirrors it.
  void paintLand(Canvas canvas) {
    _mountains(canvas);
    for (var i = 0; i < _woods.length; i++) {
      _wood(canvas, i);
    }
    _villages(canvas);
  }

  /// What the water mirrors: the land behind it, and the two points of land that reach into it. A thing halfway across
  /// is mirrored under its own foot and not under the far shore, so the points stand higher here than they do on the
  /// screen by twice as much as their shore lies nearer ([flat]: how much the waves press the mirrored picture together).
  void paintMirrored(Canvas canvas, {double flat = 1}) {
    paintLand(canvas);
    canvas.save();
    canvas.translate(0, -(_pointV - _waterV) * (1 + flat) * u);
    _points(canvas);
    canvas.restore();
  }

  /// Fridays: a small mosque on the point of land across the lake, as the old towns of Kosovo have them: a hall under one
  /// dome, a porch with three small ones, and a slender minaret. By day it is pale stone in the haze; as it gets dark
  /// its windows and the minaret's balcony are lit, and the lake mirrors them.
  void _mosque(Canvas canvas) {
    final cx = w - 27 * u, foot = y(_pointV - .7);
    Offset p(double dx, double up) => Offset(cx + dx * u, foot - up * u);
    Rect box(double left, double right, double from, double to) => Rect.fromPoints(p(left, to), p(right, from));

    final dusk = 1 - _day;
    final stone = _layer(Color.lerp(_ink, const Color(0xFFE2D9C8), .72 * _day + .13 * dusk + .05 * moonlight)!, .9);
    final lead = _layer(Color.lerp(_ink, const Color(0xFF66788A), .74 * _day + .12 * dusk + .08 * moonlight)!, .9);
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
  }

  /// The windows of a few houses across the lake, high enough on the near hills to be mirrored in it. They go out
  /// one by one as the night goes on, and some are lit again for Sabah.
  void _villages(Canvas canvas) {
    final lights = scene.townLights;
    if (lights <= .02) return;
    final line = _woods.last.$1;
    for (final (X, down, warmth, order) in _houses) {
      if (order > lights) continue;
      final c = Offset(x(X), y(math.min(_on(line, X) + down, _waterV - 1.2)));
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

  /// Where the light on the land comes from, -1 the left … 1 the right; never quite from the front, which would flatten it.
  late final double _side = () {
    final at = _day > .3 ? sunX : (scene.moon.up ? scene.moon.x : .82);
    final s = (at - .5) * 2.6;
    return s.abs() < .5 ? (s < 0 ? -.5 : .5) : s.clamp(-1.0, 1.0);
  }();

  /// The mountains: rock and snow on real slopes (see [Relief]), paler the farther they are, the feet in the mist.
  void _mountains(Canvas canvas) {
    final next = _mean(_woods.first.$1);
    final shine = _day > .3
        ? Color.lerp(const Color(0xFFFFF3E0), const Color(0xFFFFA45C), warm)!
        : const Color(0xFFA9BCE6);
    final rock = _layer(_rock, .70);
    final light = (.26 + .12 * warm) * _day + (.10 + .20 * moonlight) * (1 - _day);
    final white = _day > .3
        ? Color.lerp(const Color(0xFFF7FAFF), const Color(0xFFFFC79E), warm * .8)!
        : const Color(0xFFC3D1F0);
    // at night the snow has only what light there is
    final snow = Color.lerp(rock, white, (.84 * _day + (.25 + .42 * moonlight) * (1 - _day)).clamp(0.0, .92))!;
    final mist = Color.lerp(rock, _mist, .35 + .60 * _mistDepth)!;
    final relief = Relief.shared;
    // its edge first, smooth against the sky; then its body
    final edge = dim(Color.lerp(Color.lerp(rock, snow, .55 * math.min(1, scene.peakSnow * 1.6))!, _air, .34)!);
    final line = [for (final (at, v) in relief.ridge) Offset(at * w, y(v))];
    canvas.drawPath(
      Path()..addPolygon([Offset(line.first.dx, y(_waterV)), ...line, Offset(line.last.dx, y(_waterV))], true),
      Paint()..color = edge,
    );
    relief.paint(
      canvas,
      w,
      y,
      ReliefLight(
        rock: dim(rock),
        lit: dim(Color.lerp(rock, shine, light)!),
        dark: dim(Color.lerp(rock, _shadowAir, .30 + .24 * _day)!),
        snowLit: dim(snow),
        snowDark: dim(Color.lerp(Color.lerp(rock, snow, .50)!, _shadowAir, .20 * _day)!),
        wood: dim(_layer(Color.lerp(_ink, turf, .55 * _day)!, .62)),
        air: dim(_air),
        haze: .70,
        mist: dim(mist),
        fog: .92,
        side: _side,
        snow: scene.peakSnow,
      ),
    );
    canvas.drawRect(Rect.fromLTRB(0, y(Relief.foot) - 1, w, y(_waterV)), Paint()..color = dim(mist));
    // the low sun catches the edge of the ridge (only that: a glow over the range washed it out)
    final glow = warm * (.4 + .6 * daylight);
    if (glow > .02) {
      final sun = dim(Color.lerp(pal.sun, Colors.white, .15)!);
      canvas.drawPath(
        Path()..addPolygon(line, false),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = .8
          ..strokeJoin = StrokeJoin.round
          ..color = sun.withValues(alpha: .20 * glow),
      );
    }
    _mistBand(canvas, next + 1, .6);
  }

  static final Meshes _forestMeshes = Meshes();

  /// Where each wooded ridge ends at the bottom, behind the next one or at the water.
  static double _woodBottom(int i) => i == _woods.length - 1 ? _waterV : _mean(_woods[i + 1].$1) + 5;

  /// A tree of ten metres on the far shore; up on the ridges they are farther, and smaller.
  static final double _farTree = 10 * metre(_waterV);
  static double _treeOn(int i, double t) =>
      i == _woods.length - 1 ? _farTree * (.36 + .52 * t) : _farTree * (.26 + .20 * t);

  static final List<Forest> _forests = [
    for (var i = 0; i < _woods.length; i++)
      Forest(
        (X) => _on(_woods[i].$1, X),
        _woodBottom(i),
        _woods[i].$2,
        i == _woods.length - 1 ? 2600 : 5200,
        _treeOn(i, 0),
        _treeOn(i, 1),
      ),
  ];

  /// A wooded ridge: trees one before the other down its slope, lit where a fold of it turns towards the light, the
  /// lowest a little lost in the mist.
  void _wood(Canvas canvas, int i) {
    final (line, seed) = _woods[i];
    final last = i == _woods.length - 1;
    final bottom = _woodBottom(i);
    final base = _layer(Color.lerp(_ink, turf, .30 * _day)!, .70 + .14 * i);
    final shine = _day > .3 ? Color.lerp(const Color(0xFFEFE9B4), const Color(0xFFFFAE66), warm)! : _mist;
    final lit = Color.lerp(base, shine, .24 * _day + (.09 + .14 * moonlight) * (1 - _day))!;
    final dark = Color.lerp(base, Color.lerp(_ink, _shadowAir, .4)!, .55)!;
    final foot = Color.lerp(base, _mist, _mistDepth * (last ? .30 : .62))!;
    canvas.drawPath(
      _treetops((X) => _on(line, X), _treeOn(i, 0) * 1.15, seed),
      Paint()
        ..shader = ui.Gradient.linear(Offset(0, y(_peak(line) - 2)), Offset(0, y(bottom)), [
          dim(Color.lerp(base, dark, .3)!),
          dim(foot),
        ]),
    );
    final (l, d, f) = (dim(lit), dim(dark), dim(foot));
    final side = _side > 0 ? 1.0 : -1.0;
    canvas.drawVertices(
      _forestMeshes.of((size, i, l, d, f, side), () => _forests[i].mesh(w, y, u, l, d, f, side, last ? .45 : .85)),
      BlendMode.dst,
      Paint(),
    );
    _mistBand(canvas, bottom, last ? .35 : .55);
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
    paintMirrored(canvas);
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

  /// The height of the bank at each unit across: it comes down to the water in the middle, and rises to a knoll where
  /// the big tree stands, so its foot is in the ground and not on the edge of it.
  static final List<double> _bankLine = () {
    double curve(double a, double b, double c, double d, double s) {
      final n = 1 - s;
      return a * n * n * n + 3 * b * n * n * s + 3 * c * n * s * s + d * s * s * s;
    }

    return List<double>.generate(421, (i) {
      final X = i - 10.0;
      final left = X < 200;
      final x0 = left ? -10.0 : 200.0, x1 = left ? 60.0 : 280.0, x2 = left ? 120.0 : 340.0, x3 = left ? 200.0 : 410.0;
      var lo = 0.0, hi = 1.0;
      for (var k = 0; k < 22; k++) {
        final m = (lo + hi) / 2;
        curve(x0, x1, x2, x3, m) < X ? lo = m : hi = m;
      }
      final v = left ? curve(82, 80, 87, 87, lo) : curve(87, 87, 80, 81, lo);
      final knoll = 4.2 * math.exp(-math.pow((X - 74) / 40, 2));
      return v - knoll + .5 * math.sin(X * .09) * math.sin(X * .031 + 1);
    });
  }();

  static double _bankAt(double X) => _on(_bankLine, X + 10);

  /// Where the two points of land that reach into the lake from the sides meet the water: halfway, as the eye sees it.
  static const double _pointV = 52;

  /// The pines on them: where, how far back from the water's edge, how many metres tall.
  static const _pines = [
    (-3.0, 1.6, 9.0, 11),
    (9.0, .9, 12.5, 12),
    (20.0, 1.5, 8.5, 13),
    (30.0, .8, 10.0, 14),
    (41.0, 1.0, 6.5, 19),
    (314.0, .9, 5.5, 20),
    (331.0, 1.0, 8.0, 15),
    (346.0, 1.6, 10.5, 16),
    (360.0, .8, 7.5, 21),
    (374.0, 1.3, 12.0, 17),
    (391.0, .8, 13.5, 18),
    (404.0, 1.5, 10.0, 22),
  ];

  /// The two points of land, with their pines, and on Fridays the mosque on the right one.
  void _points(Canvas canvas) {
    final soil = _layer(_ink, .88), top = Color.lerp(soil, turf, .45)!;
    final snow = scene.treeSnow;
    final cover = Color.lerp(top, _snow, (.10 + .62 * _day + .22 * moonlight) * snow)!;
    // seen from this low, a flat point is a long thin wedge
    for (final (from, tip) in const [(-12.0, 74.0), (412.0, 274.0)]) {
      double X(double f) => x(from + (tip - from) * f);
      canvas.drawPath(
        Path()
          ..moveTo(X(0), y(_pointV - 3.4))
          ..cubicTo(X(.34), y(_pointV - 3.0), X(.66), y(_pointV - 2.5), X(.86), y(_pointV - 1.5))
          ..quadraticBezierTo(X(.96), y(_pointV - .9), X(1), y(_pointV - .5))
          ..quadraticBezierTo(X(.92), y(_pointV + .1), X(.74), y(_pointV + .15))
          ..cubicTo(X(.5), y(_pointV + .5), X(.25), y(_pointV + .2), X(0), y(_pointV + .5))
          ..close(),
        Paint()
          ..shader = ui.Gradient.linear(
            Offset(0, y(_pointV - 3.2)),
            Offset(0, y(_pointV + .4)),
            [dim(Color.lerp(cover, _mist, .14)!), dim(cover), dim(Color.lerp(soil, Colors.black, .35)!)],
            const [0, .62, 1],
          ),
      );
    }
    final left = w - 27 * u - 27 * u, right = w - 27 * u + 18 * u;
    final tree = dim(_layer(Color.lerp(_ink, Colors.black, .12)!, .93));
    for (final (X, back, tall, seed) in _pines) {
      final at = x(X);
      // the mosque stands clear of them
      if (mosque && at > left && at < right) continue;
      final v = _pointV - back;
      final height = tall * metre(v) * u;
      final (body, caps) = _pine(Offset(at, y(v)), height, height * .25, seed);
      canvas.drawPath(body, Paint()..color = tree);
      if (snow > .02) canvas.drawPath(caps, Paint()..color = _snowOn((.20 + .34 * _day + .2 * moonlight) * snow));
    }
    if (mosque) _mosque(canvas);
  }

  /// Grass: its colour in the season by day, what the sky lends it at night.
  late final Color turf = () {
    final day = Color.lerp(Color(scene.season), const Color(0xFF1B2A20), .46)!;
    final night = Color.lerp(_layer(Color.lerp(_ink, Colors.black, .2)!, .93), _mist, .035 + .06 * moonlight)!;
    return Color.lerp(night, day, _day)!;
  }();
  late final Color turfLit = () {
    final glow = _day > .3
        ? Color.lerp(const Color(0xFFE6E59A), const Color(0xFFFFB765), warm)!
        : const Color(0xFF9DB1DC);
    return Color.lerp(turf, glow, .26 * _day + (.10 + .16 * moonlight) * (1 - _day))!;
  }();

  /// This side of the lake: the points of land, then the ground we stand on. Its grass is as tall as grass is at each
  /// distance, so it grows towards us; under snow only the tips show.
  void paintShore(Canvas canvas) {
    _points(canvas);
    final snow = scene.treeSnow;
    final white = _snowOn(1);
    Color covered(Color c, double much) => Color.lerp(dim(c), white, (much * snow).clamp(0.0, 1.0))!;
    final edge = covered(Color.lerp(turf, turfLit, .5)!, .34 + .52 * _day + .10 * moonlight);
    final middle = covered(turf, .26 + .46 * _day + .08 * moonlight);
    final near = covered(Color.lerp(turf, Colors.black, .52)!, .12 + .26 * _day);
    final bank = Path()..moveTo(x(-10), y(106));
    for (var i = 0; i < _bankLine.length; i += 2) {
      bank.lineTo(x(i - 10.0), y(_bankLine[i]));
    }
    bank
      ..lineTo(x(410), y(106))
      ..close();
    // the bank mirrored just before it, so it stands in the water and not on it
    canvas.save();
    canvas.translate(0, -1.4 * u);
    canvas.drawPath(bank, Paint()..color = dim(Color.lerp(turf, Colors.black, .7)!).withValues(alpha: .34));
    canvas.restore();
    canvas.drawPath(
      bank,
      Paint()
        ..shader = ui.Gradient.linear(Offset(0, y(78)), Offset(0, y(103)), [edge, middle, near], const [0, .42, 1]),
    );
    canvas.save();
    canvas.clipPath(bank);
    // the ground is not flat: hollows and rises, lying as the ground lies
    final rnd = math.Random(118);
    for (var k = 0; k < 22; k++) {
      final f = rnd.nextDouble();
      final v = 83 + 19 * f, X = rnd.nextDouble() * 420 - 10;
      final wide = (1.3 + 2.2 * rnd.nextDouble()) * metre(v) * u;
      final c = Offset(x(X), y(v));
      final lit = k.isEven;
      final color = lit ? covered(turfLit, .5 + .3 * _day) : dim(Colors.black);
      canvas.save();
      canvas.translate(c.dx, c.dy);
      canvas.scale(1, .16);
      canvas.drawCircle(
        Offset.zero,
        wide,
        Paint()
          ..shader = ui.Gradient.radial(Offset.zero, wide, [
            color.withValues(alpha: lit ? .20 : .22),
            color.withValues(alpha: 0),
          ]),
      );
      canvas.restore();
    }
    canvas.restore();

    // the grass, from the water's edge to our feet
    final grass = Blades();
    final green = turfLit, deep = Color.lerp(turf, Colors.black, .30)!;
    const rows = 9;
    for (var r = 0; r < rows; r++) {
      final f = r / (rows - 1);
      final dark = f * .62;
      var X = -4.0;
      while (X < 404) {
        final v = _bankAt(X) + .5 + 19.5 * math.pow(f, 1.25) + rnd.nextDouble() * 1.4 * (r == 0 ? .2 : 1);
        final m = metre(v);
        final clump = valueNoise(X * .07, r * 2.7, 9) * .75 + valueNoise(X * .31, r * 1.9, 10) * .45;
        // on the open ground it stands in tufts; along the edge it is closer
        final there = r == 0 ? clump > .22 : clump > .52 + .10 * snow;
        if (there) {
          final tall = (.10 + .34 * clump * (.5 + .7 * rnd.nextDouble())) * m * (1 - .30 * snow) * (r == 0 ? .82 : 1);
          final lean = (rnd.nextDouble() - .42) * tall * .75;
          final foot = Color.lerp(deep, Colors.black, dark)!;
          final tip = Color.lerp(green, deep, (dark * 1.05 + .35 * rnd.nextDouble()).clamp(0.0, 1.0))!;
          grass.add(
            x(X),
            y(v),
            tall * u,
            lean * u,
            (.018 + .010 * rnd.nextDouble()) * m * u,
            covered(foot, .10 * _day),
            covered(tip, (.10 + .30 * rnd.nextDouble()) * (.4 + .6 * _day)),
          );
        }
        X += (.42 + .50 * rnd.nextDouble()) * (.8 + .5 * f);
      }
    }
    grass.paint(canvas);

    // a few flowers in the grass in spring and summer, by day
    final bloom = _day * scene.treeLeaves * (1 - scene.treeFallen) * (1 - snow);
    if (bloom > .45) {
      for (var k = 0; k < 34; k++) {
        final X = rnd.nextDouble() * 400;
        final v = _bankAt(X) + 1.5 + 13 * rnd.nextDouble();
        final kind = rnd.nextInt(3), r = .035 * metre(v) * u * (.8 + .5 * rnd.nextDouble());
        if (rnd.nextDouble() > bloom) continue;
        final color = const [Color(0xFFF7F4E8), Color(0xFFF3D36B), Color(0xFFC9A6E0)][kind];
        canvas.drawCircle(
          Offset(x(X), y(v) - .22 * metre(v) * u),
          r,
          Paint()..color = dim(Color.lerp(turf, color, .8)!),
        );
      }
    }
  }

  Color _snowOn(double strength) => dim(_snow).withValues(alpha: strength.clamp(0.0, 1.0));

  // ---------- The big tree ----------

  /// Where the big tree meets the ground: a good step back from the water, so there is earth behind it and before it.
  static const double _treeV = 86.2;

  /// Where the big tree's foot is, and how big one of its units is on the screen.
  static (Offset, double) treeFor(Size size) {
    final unit = heightFor(size) / 100;
    return (Offset(76 / 400 * size.width, size.height - heightFor(size) + _treeV * unit), unit * .86);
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
      turf: dim(Color.lerp(turf, Colors.black, .22)!),
      turfLit: dim(turfLit),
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
