import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import 'relief.dart';
import 'tree_foot.dart';

/// What the tree looks like now: how much of it is in leaf, the season's extras, and its colours in this light.
class TreeLook {
  const TreeLook({
    required this.leaves,
    required this.blossom,
    required this.fallen,
    required this.snow,
    required this.side,
    required this.lit,
    required this.day,
    required this.bark,
    required this.barkLit,
    required this.ground,
    required this.turf,
    required this.turfLit,
    required this.shade,
    required this.mid,
    required this.light,
    required this.crest,
    required this.snowColor,
    required this.reed,
    required this.reedLit,
    required this.plume,
    required this.stone,
    required this.stoneLit,
    required this.blossomWhite,
    required this.blossomPink,
    required this.fallenColors,
  });

  final double leaves, blossom, fallen, snow;

  /// Where the light comes from: -1 the left … 1 the right.
  final double side;

  /// How much light falls on it, and how much of it is daylight.
  final double lit, day;
  final Color bark, barkLit, ground, turf, turfLit;
  final Color shade, mid, light, crest;
  final Color snowColor, reed, reedLit, plume, stone, stoneLit, blossomWhite, blossomPink;
  final List<Color> fallenColors;

  /// The same for two looks no eye could tell apart, so the tree is painted again only when it would show.
  Object get key {
    int step(double v, int steps) => (v * steps).round();
    return Object.hashAll([
      step(leaves, 100),
      step(blossom, 100),
      step(fallen, 100),
      step(snow, 100),
      step(side, 12),
      step(lit, 40),
      step(day, 40),
      for (final c in [
        bark,
        barkLit,
        ground,
        shade,
        mid,
        light,
        crest,
        snowColor,
        reedLit,
        stoneLit,
        turf,
        turfLit,
        blossomPink,
        ...fallenColors, //
      ]) ...[step(c.r, 96), step(c.g, 96), step(c.b, 96)],
    ]);
  }
}

/// One rounded mass of the crown.
class _Mass {
  const _Mass(this.c, this.rx, this.ry, this.share);

  final Offset c;
  final double rx, ry;

  /// How many of the twigs' goals lie in it.
  final double share;
}

const List<_Mass> _masses = [
  _Mass(Offset(3, -103), 30, 19, .24),
  _Mass(Offset(-27, -85), 25, 17, .19),
  _Mass(Offset(35, -88), 25, 17, .19),
  _Mass(Offset(8, -84), 27, 18, .15),
  _Mass(Offset(37, -62), 20, 11.5, .11),
  _Mass(Offset(-29, -64), 17, 10, .08),
  _Mass(Offset(-50, -76), 10, 8, .04),
];

class _Node {
  _Node(this.p, this.parent);

  Offset p;
  final int parent;
  final List<int> kids = [];
  double r = 0;
  int depth = 0;
}

/// A limb: a run of points with its half-width at each.
typedef TreeLimb = ({List<Offset> points, List<double> half, double thick});

/// A spray of leaves: where, how it is turned, its size, when in the year it is there (0–1), how it faces (from the
/// middle of its mass), a small difference of its own, how far to the front it hangs, and which of the drawn sprays.
typedef TreeSpray = ({
  Offset p,
  double angle,
  double size,
  double order,
  Offset facing,
  double tone,
  double depth,
  int kind,
});

/// The big tree on the shore: its limbs grow towards light spread through the crown, the way a real tree fills its
/// space, so no two forks are alike and the winter tree is as full of fine twigs as the summer one is of leaves. In
/// units of its own: the foot at (0, 0), up negative, about 122 tall. The same tree on every start.
class BigTree {
  BigTree._(this.limbs, this.sprays, this.blossoms, this.fallen);

  final List<TreeLimb> limbs;
  final List<TreeSpray> sprays;
  final List<(Offset, double, double, bool)> blossoms;
  final List<(Offset, double, double, double, int)> fallen;

  static final BigTree shared = _grow();

  /// The picture that holds the whole tree, in its units.
  static const Rect box = Rect.fromLTRB(-74, -137, 78, 10);

  static BigTree _grow() {
    final rnd = math.Random(2027);
    double spread() => rnd.nextDouble() * 2 - 1;

    // the goals the twigs reach for
    final goals = <Offset>[];
    for (final m in _masses) {
      final n = (1150 * m.share).round();
      for (var i = 0; i < n; i++) {
        final a = rnd.nextDouble() * 2 * math.pi;
        // more of them near the outside, where the light is
        final d = math.pow(rnd.nextDouble(), .42).toDouble();
        goals.add(m.c + Offset(math.cos(a) * m.rx * d, math.sin(a) * m.ry * d));
      }
    }

    // the trunk, leaning a little over the water
    final nodes = <_Node>[];
    Offset trunk(double s) {
      const a = Offset(0, 4), b = Offset(-2.2, -11), c = Offset(-6.5, -29), d = Offset(4.0, -45);
      final u = 1 - s;
      return a * (u * u * u) + b * (3 * u * u * s) + c * (3 * u * s * s) + d * (s * s * s);
    }

    for (var i = 0; i <= 24; i++) {
      nodes.add(_Node(trunk(i / 24), i - 1));
      if (i > 0) nodes[i - 1].kids.add(i);
    }

    const reach = 34.0, near = 3.5, step = 2.0;
    final closest = List<int>.filled(goals.length, -1);
    final dist = List<double>.filled(goals.length, double.infinity);
    final gone = List<bool>.filled(goals.length, false);
    void look(int from) {
      for (var g = 0; g < goals.length; g++) {
        if (gone[g]) continue;
        for (var i = from; i < nodes.length; i++) {
          // the foot of the trunk grows no limbs
          if (i < 15) continue;
          final d = (goals[g] - nodes[i].p).distanceSquared;
          if (d < dist[g]) {
            dist[g] = d;
            closest[g] = i;
          }
        }
        if (dist[g] < near * near) gone[g] = true;
      }
    }

    look(0);
    for (var round = 0; round < 90; round++) {
      final pull = <int, Offset>{};
      for (var g = 0; g < goals.length; g++) {
        if (gone[g] || closest[g] < 0 || dist[g] > reach * reach * (round < 14 ? 4 : 1)) continue;
        final n = nodes[closest[g]];
        final d = goals[g] - n.p;
        pull[closest[g]] = (pull[closest[g]] ?? Offset.zero) + d / math.max(d.distance, .01);
      }
      if (pull.isEmpty) break;
      final from = nodes.length;
      for (final e in pull.entries) {
        final n = nodes[e.key];
        if (n.kids.length > 3) continue;
        var dir = e.value;
        if (dir.distance < .05) continue;
        dir = dir / dir.distance;
        // a limb keeps going the way it was going, a little
        if (n.parent >= 0) {
          final was = n.p - nodes[n.parent].p;
          if (was.distance > .01) dir = dir + was / was.distance * .55;
        }
        dir = dir + Offset(spread() * .22, spread() * .22 - .05);
        dir = dir / math.max(dir.distance, .01);
        final p = n.p + dir * step;
        if (n.kids.any((k) => (nodes[k].p - p).distance < step * .45)) continue;
        n.kids.add(nodes.length);
        nodes.add(_Node(p, e.key));
      }
      if (nodes.length == from || nodes.length > 4200) break;
      look(from);
    }

    // fine twigs along the outer limbs, on one side and then the other, each with twigs of its own
    bool inside(Offset p, [double room = 1.12]) => _masses.any((m) {
      final x = (p.dx - m.c.dx) / m.rx, y = (p.dy - m.c.dy) / m.ry;
      return x * x + y * y < room * room;
    });
    void twig(int from, double angle, double len, int level) {
      var at = from;
      var a = angle;
      final bend = spread() * .05;
      final n = math.max(2, (len / 1.55).round());
      for (var i = 0; i < n; i++) {
        // upwards, as it goes
        a += bend + (-math.pi / 2 - a) * .035 + spread() * .09;
        final p = nodes[at].p + Offset(math.cos(a), math.sin(a)) * 1.55;
        if (i > 1 && !inside(p)) break;
        nodes[at].kids.add(nodes.length);
        nodes.add(_Node(p, at));
        at = nodes.length - 1;
        if (level > 0 && i > 0 && rnd.nextDouble() < .55) {
          twig(
            at,
            a + (rnd.nextBool() ? 1 : -1) * (.45 + rnd.nextDouble() * .5),
            len * (.40 + rnd.nextDouble() * .3),
            level - 1,
          );
        }
      }
    }

    final limbNodes = nodes.length;
    final heavy = List<int>.filled(limbNodes, 1);
    for (var i = limbNodes - 1; i > 0; i--) {
      heavy[nodes[i].parent] += heavy[i];
    }
    var hand = 1.0;
    for (var i = 25; i < limbNodes; i++) {
      final n = nodes[i];
      if (heavy[i] > 90) continue;
      final d = n.p - nodes[n.parent].p;
      final a = math.atan2(d.dy, d.dx);
      if (n.kids.isEmpty) {
        twig(i, a, 7 + rnd.nextDouble() * 5, 1);
      } else if (rnd.nextDouble() > .56) {
        continue;
      }
      hand = -hand;
      twig(i, a + hand * (.55 + rnd.nextDouble() * .55), 6 + rnd.nextDouble() * 8, 1);
    }

    // a branch is as thick as what it carries
    const tip = .12, power = 2.45;
    for (var i = nodes.length - 1; i >= 0; i--) {
      final n = nodes[i];
      if (n.kids.isEmpty) {
        n.r = tip;
      } else {
        var sum = 0.0;
        for (final k in n.kids) {
          sum += math.pow(nodes[k].r, power);
        }
        n.r = math.pow(sum, 1 / power).toDouble() + .004;
      }
    }
    final scale = 3.5 / nodes[14].r;
    for (final n in nodes) {
      n.r = n.r < .35 ? n.r * (1 + (scale - 1) * (n.r - tip).clamp(0.0, .18) / .18) : n.r * scale;
    }
    // no kinks: every point drawn towards the middle of its neighbours
    for (var pass = 0; pass < 3; pass++) {
      final moved = [for (final n in nodes) n.p];
      for (var i = 1; i < nodes.length; i++) {
        final n = nodes[i];
        if (n.kids.isEmpty || n.parent < 0) continue;
        var big = n.kids.first;
        for (final k in n.kids) {
          if (nodes[k].r > nodes[big].r) big = k;
        }
        moved[i] = n.p * .5 + (nodes[n.parent].p + nodes[big].p) * .25;
      }
      for (var i = 0; i < nodes.length; i++) {
        nodes[i].p = moved[i];
      }
    }

    // limbs: from each fork the thickest child goes on, the others start limbs of their own
    final limbs = <TreeLimb>[];
    final starts = <(int, int)>[(-1, 0)];
    while (starts.isNotEmpty) {
      final (from, first) = starts.removeLast();
      final points = <Offset>[], half = <double>[];
      if (from >= 0) {
        points.add(nodes[from].p);
        half.add(math.min(nodes[from].r, nodes[first].r * 1.35));
      }
      var i = first;
      while (true) {
        final n = nodes[i];
        // the trunk widens towards its roots and ends inside them (see [TreeFoot])
        if (i > 24 || n.p.dy < -.6) {
          points.add(n.p);
          final wide = i > 24 ? 1.0 : TreeFoot.trunk(-n.p.dy) / 3.5;
          half.add(n.r * (1 + (wide - 1) * .86));
        }
        if (n.kids.isEmpty) break;
        var big = n.kids.first;
        for (final k in n.kids) {
          if (nodes[k].r > nodes[big].r) big = k;
        }
        for (final k in n.kids) {
          if (k != big) starts.add((i, k));
        }
        i = big;
      }
      if (points.length > 1) limbs.add((points: points, half: half, thick: half.reduce(math.max)));
    }
    limbs.sort((a, b) => b.thick.compareTo(a.thick));

    // the leaves hang on the fine twigs
    final sprays = <TreeSpray>[];
    final blossoms = <(Offset, double, double, bool)>[];
    _Mass massOf(Offset p) {
      var best = _masses.first;
      var least = double.infinity;
      for (final m in _masses) {
        final d = math.pow((p.dx - m.c.dx) / m.rx, 2) + math.pow((p.dy - m.c.dy) / m.ry, 2);
        if (d < least) {
          least = d.toDouble();
          best = m;
        }
      }
      return best;
    }

    for (var i = 25; i < nodes.length; i++) {
      final n = nodes[i];
      if (n.r > .62) continue;
      final m = massOf(n.p);
      final facing = Offset((n.p.dx - m.c.dx) / m.rx, (n.p.dy - m.c.dy) / m.ry);
      final many = n.kids.isEmpty ? 1 : (rnd.nextDouble() < .30 ? 1 : 0);
      final along = n.p - nodes[n.parent].p;
      for (var k = 0; k < many; k++) {
        final p = n.p + Offset(spread() * 2.2, spread() * 1.9);
        sprays.add((
          p: p,
          // out along the twig, hanging a little
          angle: math.atan2(along.dy + .35, along.dx) + spread() * 1.0,
          size: 5.6 + rnd.nextDouble() * 3.0,
          // the outside of the crown thins first
          order: (.12 + .62 * rnd.nextDouble() + .26 * facing.distance.clamp(0.0, 1.0)).clamp(0.0, 1.0),
          facing: facing + Offset(spread() * .22, spread() * .22),
          tone: spread(),
          depth: rnd.nextDouble(),
          kind: rnd.nextInt(4),
        ));
      }
      if (rnd.nextDouble() < .20) {
        blossoms.add((
          n.p + Offset(spread() * 1.5, spread() * 1.5),
          .5 + rnd.nextDouble() * .6,
          rnd.nextDouble(),
          rnd.nextDouble() < .42,
        ));
      }
    }
    // back to front, and in each depth the lower ones first, so the lit tops lie over them
    sprays.sort((a, b) => (a.depth * 3 - a.facing.dy * .9).compareTo(b.depth * 3 - b.facing.dy * .9));

    final fallen = <(Offset, double, double, double, int)>[];
    for (var k = 0; k < 130; k++) {
      final s = .2 + .8 * rnd.nextDouble();
      fallen.add((
        Offset(spread() * 48 * s + 2, 1.2 + rnd.nextDouble() * 6.5 * s),
        2.0 + rnd.nextDouble() * 1.0,
        spread() * .5,
        rnd.nextDouble(),
        rnd.nextInt(3),
      ));
    }
    return BigTree._(limbs, sprays, blossoms, fallen);
  }

  // ---------- Painting ----------

  /// Four sprays of leaves, drawn once in white and shades of it, and coloured where they are used.
  static final ui.Image _sheet = _drawSheet();
  static const double _cell = 112;

  static void leaf(Path path, Offset base, double len, double wid, double angle) {
    final u = Offset(math.cos(angle), math.sin(angle)), n = Offset(-u.dy, u.dx);
    final tip = base + u * len;
    final a1 = base + u * (len * .30) + n * (wid * .62), a2 = base + u * (len * .72) + n * (wid * .44);
    final b1 = base + u * (len * .30) - n * (wid * .62), b2 = base + u * (len * .72) - n * (wid * .44);
    path
      ..moveTo(base.dx, base.dy)
      ..cubicTo(a1.dx, a1.dy, a2.dx, a2.dy, tip.dx, tip.dy)
      ..cubicTo(b2.dx, b2.dy, b1.dx, b1.dy, base.dx, base.dy)
      ..close();
  }

  static ui.Image _drawSheet() {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final rnd = math.Random(77);
    for (var k = 0; k < 4; k++) {
      canvas.save();
      canvas.translate(k * _cell, 0);
      final from = Offset(_cell * .10, _cell * (.5 + (rnd.nextDouble() - .5) * .1));
      final bend = (rnd.nextDouble() - .5) * .34;
      final pairs = 4 + (k.isEven ? 1 : 0);
      final stem = Path()..moveTo(from.dx, from.dy);
      final spots = <(Offset, double, double)>[];
      var p = from;
      var a = 0.0;
      for (var i = 0; i < pairs; i++) {
        a += bend / pairs;
        p += Offset(math.cos(a), math.sin(a)) * (_cell * .60 / pairs);
        stem.lineTo(p.dx, p.dy);
        final f = i / (pairs - 1);
        for (final s in const [-1.0, 1.0]) {
          spots.add((
            p - Offset(rnd.nextDouble() * 5, 0),
            a + s * (.95 - .42 * f + (rnd.nextDouble() - .5) * .3),
            _cell * (.335 - .10 * f + (rnd.nextDouble() - .5) * .05),
          ));
        }
      }
      spots.add((p, a, _cell * .30));
      canvas.drawPath(
        stem,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..color = const Color(0xFF8A8A8A),
      );
      for (final (at, angle, len) in spots) {
        final wid = len * .44;
        final shape = Path();
        leaf(shape, at, len, wid, angle);
        final u = Offset(math.cos(angle), math.sin(angle));
        final g = .74 + rnd.nextDouble() * .20;
        Color grey(double v) => Color.from(alpha: 1, red: v, green: v, blue: v);
        canvas.drawPath(
          shape,
          Paint()..shader = ui.Gradient.linear(at, at + u * len, [grey(g * .70), grey(math.min(1, g * 1.10))]),
        );
        // one half of the blade a little darker, along its vein
        final half = Path();
        final n = Offset(-u.dy, u.dx), tip = at + u * len;
        final b1 = at + u * (len * .30) + n * (wid * .62), b2 = at + u * (len * .72) + n * (wid * .44);
        half
          ..moveTo(at.dx, at.dy)
          ..cubicTo(b1.dx, b1.dy, b2.dx, b2.dy, tip.dx, tip.dy)
          ..close();
        canvas.drawPath(half, Paint()..color = const Color(0x24000000));
      }
      canvas.restore();
    }
    final picture = recorder.endRecording();
    final image = picture.toImageSync((_cell * 4).toInt(), _cell.toInt());
    picture.dispose();
    return image;
  }

  Path _ribbon(TreeLimb limb, {double grow = 1, Offset shift = Offset.zero, double least = 0}) {
    final pts = limb.points, half = limb.half;
    final left = <Offset>[], right = <Offset>[];
    for (var i = 0; i < pts.length; i++) {
      final a = pts[math.max(0, i - 1)], b = pts[math.min(pts.length - 1, i + 1)];
      final d = b - a;
      final len = math.max(d.distance, .001);
      final n = Offset(-d.dy / len, d.dx / len) * math.max(half[i] * grow, least);
      left.add(pts[i] - n + shift);
      right.add(pts[i] + n + shift);
    }
    final path = Path()..moveTo(left.first.dx, left.first.dy);
    void through(List<Offset> run) {
      for (var i = 0; i < run.length - 1; i++) {
        final m = (run[i] + run[i + 1]) / 2;
        path.quadraticBezierTo(run[i].dx, run[i].dy, m.dx, m.dy);
      }
      path.lineTo(run.last.dx, run.last.dy);
    }

    through(left);
    path.lineTo(right.last.dx, right.last.dy);
    through(right.reversed.toList());
    path.close();
    return path;
  }

  /// Paints the tree, its foot at (0, 0) of [canvas], in its own units.
  void paint(Canvas canvas, TreeLook look) {
    _shadow(canvas, look);
    _fallenLeaves(canvas, look);
    _reeds(canvas, look, front: false);
    _reeds(canvas, look, front: true);
    // the leaves behind the limbs
    _foliage(canvas, look, 0, .34);
    _wood(canvas, look);
    TreeFoot.shared.paint(
      canvas,
      bark: look.bark,
      lit: look.barkLit,
      shine: look.lit,
      dark: Color.lerp(look.bark, look.ground, .75)!,
      side: look.side.abs() < .15 ? .15 * (look.side < 0 ? -1 : 1) : look.side,
      snowColor: look.snowColor,
      // as much as lies on the ground round it: at night that is hardly seen
      snow: look.snow * (.22 + .78 * look.day),
    );
    _foliage(canvas, look, .34, 1.01);
    if (look.blossom > .02) _bloom(canvas, look);
    _stones(canvas, look);
    _grass(canvas, look);
  }

  /// The shade of its crown on the ground, away from the light.
  void _shadow(Canvas canvas, TreeLook look) {
    void pool(Offset at, double wide, double flat, double much) {
      canvas.save();
      canvas.translate(at.dx, at.dy);
      canvas.scale(1, flat);
      canvas.drawCircle(
        Offset.zero,
        wide,
        Paint()
          ..shader = ui.Gradient.radial(
            Offset.zero,
            wide,
            [
              Color.from(alpha: much, red: 0, green: .01, blue: .03),
              Color.from(alpha: much * .62, red: 0, green: .01, blue: .03),
              const Color(0x00000000),
            ],
            const [0, .45, 1],
          ),
      );
      canvas.restore();
    }

    pool(Offset(-look.side * 15, 1.2), 44, .15, .12 + .22 * look.lit);
  }

  /// The grass that grows round its foot: between the roots, over the ends of them and before the trunk, so it stands in
  /// the ground and not on it.
  void _grass(Canvas canvas, TreeLook look) {
    final rnd = math.Random(912);
    final blades = Blades();
    final bare = 1 - .45 * look.snow;
    for (final (at, wood) in _tufts) {
      final (x, near) = (at.dx, at.dy);
      final clump = valueNoise(x * .34 + 20, near * .22 + 20, 5);
      final out = ((x.abs() - 12) / 16).clamp(0.0, 1.0);
      // close against the wood it is thick; farther out it goes over into the grass of the shore
      if (rnd.nextDouble() > (clump * 1.05 + .30 * wood) * bare * (1 - out)) continue;
      final tall = (1.0 + 2.5 * clump * (.4 + .8 * rnd.nextDouble())) * (.72 + .28 * bare);
      final lit = (.10 + .75 * rnd.nextDouble()) * (1 - .35 * wood);
      blades.add(
        x,
        near * TreeFoot.tilt + .25,
        tall,
        (rnd.nextDouble() - .45) * tall * .9,
        .20 + .12 * rnd.nextDouble(),
        Color.lerp(look.turf, look.ground, .22 + .30 * wood)!,
        Color.lerp(look.turf, look.turfLit, .15 + .85 * lit)!,
      );
    }
    blades.paint(canvas);
  }

  /// Where grass can grow round the foot, from the back to the front, and how close to the wood that is (0–1).
  static final List<(Offset, double)> _tufts = () {
    final rnd = math.Random(77);
    final out = <(Offset, double)>[];
    for (var k = 0; k < 2600; k++) {
      final x = (rnd.nextDouble() * 2 - 1) * 28, near = -8 + 36 * rnd.nextDouble();
      if (TreeFoot.height(x, near) > .30) continue;
      final round = [
        for (final (dx, dz) in const [(1.4, 0.0), (-1.4, 0.0), (0.0, 2.2), (0.0, -2.2)])
          TreeFoot.height(x + dx, near + dz),
      ].reduce(math.max);
      out.add((Offset(x, near), (round / 1.4).clamp(0.0, 1.0)));
    }
    out.sort((a, b) => a.$1.dy.compareTo(b.$1.dy));
    return out;
  }();

  void _wood(Canvas canvas, TreeLook look) {
    final thick = Path(), fine = Path();
    for (final limb in limbs) {
      (limb.thick > .42 ? thick : fine).addPath(_ribbon(limb, least: .10), Offset.zero);
    }
    // the finest twigs are a little lost in the air
    canvas.drawPath(fine, Paint()..color = Color.lerp(look.bark, look.shade, .25)!.withValues(alpha: .92));
    canvas.drawPath(
      thick,
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(0, -100),
          const Offset(0, 5),
          [look.bark, look.bark, Color.lerp(look.bark, look.ground, .22)!],
          const [0, .74, 1],
        ),
    );
    // light along the side that faces it, on the limbs thick enough to be round
    final s = look.side.abs() < .15 ? .15 * (look.side < 0 ? -1 : 1) : look.side;
    canvas.save();
    canvas.clipPath(thick);
    for (final limb in limbs) {
      if (limb.thick < .8) break;
      final n = limb.points.length;
      for (var pass = 0; pass < 2; pass++) {
        final path = Path();
        final widths = [for (final h in limb.half) h * (pass == 0 ? .62 : .26)];
        final off = Offset(s * (pass == 0 ? .50 : .74), -.16);
        final shifted = [for (var i = 0; i < n; i++) limb.points[i] + off * limb.half[i]];
        path.addPath(_ribbon((points: shifted, half: widths, thick: limb.thick)), Offset.zero);
        canvas.drawPath(
          path,
          Paint()
            ..shader = ui.Gradient.linear(const Offset(0, -60), const Offset(0, 4), [
              look.barkLit.withValues(alpha: (pass == 0 ? .30 : .34) * look.lit),
              look.barkLit.withValues(alpha: 0),
            ])
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, pass == 0 ? .7 : .35),
        );
      }
    }
    // the grain of the bark
    final rnd = math.Random(31);
    final trunk = limbs.first;
    final grain = Path();
    for (var k = 0; k < 11; k++) {
      final f = (k + .5) / 11 * 2 - 1;
      // short cracks one over the other, all running up the trunk, none across another
      var i = rnd.nextInt(3);
      while (i < trunk.points.length - 4) {
        final to = math.min(trunk.points.length - 1, i + 3 + rnd.nextInt(5));
        final shift = f + (rnd.nextDouble() - .5) * .10;
        for (var j = i; j <= to; j++) {
          final d = trunk.points[math.min(j + 1, trunk.points.length - 1)] - trunk.points[math.max(0, j - 1)];
          final nrm = Offset(-d.dy, d.dx) / math.max(d.distance, .001);
          // round the trunk they crowd towards its sides
          final p = trunk.points[j] + nrm * (trunk.half[j] * math.sin(shift * 1.35) * .96);
          j == i ? grain.moveTo(p.dx, p.dy) : grain.lineTo(p.dx, p.dy);
        }
        i = to + 1 + rnd.nextInt(3);
      }
    }
    canvas.drawPath(
      grain,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = .34
        ..color = Color.lerp(look.bark, const Color(0xFF000000), .62)!.withValues(alpha: .30 + .22 * look.day),
    );
    canvas.restore();

    if (look.snow > .02) _snow(canvas, look);
  }

  /// Snow lying along the upper side of the limbs, thicker where they are level.
  void _snow(Canvas canvas, TreeLook look) {
    final caps = Path();
    for (final limb in limbs) {
      if (limb.thick < .15 || limb.points.last.dy > 0) continue;
      final pts = limb.points;
      var run = <(Offset, Offset, double)>[];
      void close() {
        final n = run.length;
        if (n > 3) {
          final up = <Offset>[], low = <Offset>[];
          for (var k = 0; k < n; k++) {
            final (foot, normal, deep) = run[k];
            // thin at both ends
            final ends = math.min(1.0, math.min(k, n - 1 - k) / 3.0);
            low.add(foot);
            up.add(foot + normal * (deep * ends));
          }
          caps.addPolygon([...up, ...low.reversed], true);
        }
        run = [];
      }

      for (var i = limb.thick > .8 ? 3 : 1; i < pts.length; i++) {
        final a = pts[math.max(0, i - 1)], b = pts[math.min(pts.length - 1, i + 1)];
        final d = b - a;
        final level = d.dx.abs() / math.max(d.distance, .001);
        if (level < .30) {
          close();
          continue;
        }
        var n = Offset(-d.dy, d.dx) / math.max(d.distance, .001);
        if (n.dy > 0) n = -n;
        final h = limb.half[i];
        final lump = .70 + .30 * math.sin(pts[i].dx * 1.1 + pts[i].dy * 1.7);
        final deep = look.snow * lump * (level - .22) * (.26 + math.min(h, 1.6) * .62);
        run.add((pts[i] + n * (h * .55), n, h * .40 + deep));
      }
      close();
    }
    canvas.drawPath(caps, Paint()..color = look.snowColor);
  }

  void _foliage(Canvas canvas, TreeLook look, double from, double to) {
    if (look.leaves <= .01) return;
    final transforms = <double>[], rects = <double>[];
    final colors = <int>[];
    // buds and young leaves are small
    final grow = .62 + .38 * look.leaves;
    final light = Offset(look.side * .62, -.80);
    for (final s in sprays) {
      if (s.depth < from || s.depth >= to || s.order > look.leaves * 1.02) continue;
      final size = s.size * grow * (.9 + .2 * s.depth);
      final k = size / _cell;
      final c = math.cos(s.angle) * k, n = math.sin(s.angle) * k;
      // turned about the foot of the spray
      const ax = _cell * .18, ay = _cell * .5;
      transforms
        ..add(c)
        ..add(n)
        ..add(s.p.dx - c * ax + n * ay)
        ..add(s.p.dy - n * ax - c * ay);
      rects
        ..add(s.kind * _cell)
        ..add(0)
        ..add((s.kind + 1) * _cell)
        ..add(_cell);
      final f = s.facing.dx * light.dx + s.facing.dy * light.dy;
      // deeper in the crown it is darker
      final v = (.46 + .52 * f + .30 * (s.depth - .55) + .10 * s.tone).clamp(0.0, 1.0);
      var col = v < .42
          ? Color.lerp(look.shade, look.mid, v / .42)!
          : (v < .80
                ? Color.lerp(look.mid, look.light, (v - .42) / .38)!
                : Color.lerp(look.light, look.crest, (v - .80) / .20)!);
      if (look.snow > .05 && s.facing.dy < -.25 && s.depth > .55) {
        col = Color.lerp(col, look.snowColor, .42 * look.snow * (-s.facing.dy).clamp(0.0, 1.0))!;
      }
      colors.add(col.toARGB32());
    }
    if (colors.isEmpty) return;
    canvas.drawRawAtlas(
      _sheet,
      Float32List.fromList(transforms),
      Float32List.fromList(rects),
      Int32List.fromList(colors),
      BlendMode.modulate,
      null,
      Paint()
        ..filterQuality = FilterQuality.medium
        ..isAntiAlias = true,
    );
  }

  void _bloom(Canvas canvas, TreeLook look) {
    final white = Path(), pink = Path(), hearts = Path();
    for (final (p, r, order, rose) in blossoms) {
      if (order > look.blossom) continue;
      final to = rose ? pink : white;
      for (var k = 0; k < 5; k++) {
        final a = k * 2 * math.pi / 5 + order * 9;
        to.addOval(Rect.fromCircle(center: p + Offset(math.cos(a), math.sin(a)) * (r * .62), radius: r * .56));
      }
      hearts.addOval(Rect.fromCircle(center: p, radius: r * .26));
    }
    canvas.drawPath(pink, Paint()..color = look.blossomPink);
    canvas.drawPath(white, Paint()..color = look.blossomWhite);
    canvas.drawPath(hearts, Paint()..color = Color.lerp(look.blossomPink, look.crest, .5)!);
  }

  void _fallenLeaves(Canvas canvas, TreeLook look) {
    if (look.fallen <= .02) return;
    final heaps = [Path(), Path(), Path()];
    for (final (p, len, angle, order, tone) in fallen) {
      if (order < look.fallen) leaf(heaps[tone], p, len, len * .42, angle);
    }
    for (var i = 0; i < 3; i++) {
      canvas.drawPath(heaps[i], Paint()..color = look.fallenColors[i]);
    }
  }

  static const _stoneList = <(Offset, double, double, double)>[
    (Offset(-29.5, 1.4), 2.9, 1.4, -.06),
    (Offset(-25.8, 2.6), 1.7, .8, .09),
    (Offset(26.2, 4.6), 3.1, 1.5, .05),
    (Offset(30.6, 3.8), 1.6, .8, -.08),
  ];

  void _stones(Canvas canvas, TreeLook look) {
    for (final (c, rx, ry, tilt) in _stoneList) {
      canvas.save();
      canvas.translate(c.dx, c.dy);
      canvas.rotate(tilt);
      final rect = Rect.fromCenter(center: Offset.zero, width: rx * 2, height: ry * 2);
      canvas.drawOval(
        rect,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment(look.side * .7, -1),
            end: Alignment(-look.side * .5, 1),
            colors: [look.stoneLit, look.stone, look.ground],
            stops: const [0, .58, 1],
          ).createShader(rect),
      );
      if (look.snow > .05) {
        final white = look.snowColor.withValues(alpha: look.snowColor.a * .8 * look.snow * (.35 + .65 * look.day));
        canvas.drawOval(
          rect,
          Paint()
            ..shader = ui.Gradient.linear(
              Offset(0, -ry),
              Offset(0, ry),
              [white, white, white.withValues(alpha: 0)],
              const [0, .28, .62],
            ),
        );
      }
      canvas.restore();
    }
  }

  /// Reeds at the water's edge: where, how tall, which way they lean, with a plume, in front.
  static final List<(double, double, double, double, bool, bool)> _reedList = () {
    final rnd = math.Random(58);
    final out = <(double, double, double, double, bool, bool)>[];
    for (final (x, n, lean) in const [(-36.0, 10, -1.0), (33.0, 13, 1.0)]) {
      for (var i = 0; i < n; i++) {
        final d = (rnd.nextDouble() - .5) * 11;
        out.add((
          x + d,
          8 + rnd.nextDouble() * 11 - d.abs() * .5,
          lean * (1 + rnd.nextDouble() * 3.4) + d * .22,
          .55 + rnd.nextDouble() * .4,
          rnd.nextDouble() < .32,
          rnd.nextDouble() < .55,
        ));
      }
    }
    return out;
  }();

  void _reeds(Canvas canvas, TreeLook look, {required bool front}) {
    final blades = Path(), plumes = Path();
    for (final (x, height, lean, wid, plume, isFront) in _reedList) {
      if (isFront != front) continue;
      // at the water's edge, a step behind the tree
      final foot = x < 0 ? -5.4 : -1.4;
      final tip = Offset(x + lean, foot - height), ctrl = Offset(x + lean * .30, foot - height * .58);
      blades
        ..moveTo(x - wid * .5, foot + .4)
        ..quadraticBezierTo(ctrl.dx - wid * .3, ctrl.dy, tip.dx, tip.dy)
        ..quadraticBezierTo(ctrl.dx + wid * .3, ctrl.dy, x + wid * .5, foot + .4)
        ..close();
      if (plume) {
        final d = tip - ctrl;
        final u = d / math.max(d.distance, .01), n = Offset(-u.dy, u.dx);
        final m = tip - u * 1.2;
        final low = tip - u * 4.0, top = tip + u * .9;
        plumes
          ..moveTo(low.dx, low.dy)
          ..quadraticBezierTo(m.dx + n.dx * 1.0, m.dy + n.dy * 1.0, top.dx, top.dy)
          ..quadraticBezierTo(m.dx - n.dx * 1.0, m.dy - n.dy * 1.0, low.dx, low.dy)
          ..close();
      }
    }
    final body = front ? look.reedLit : look.reed;
    canvas.drawPath(
      blades,
      Paint()..shader = ui.Gradient.linear(const Offset(0, -14), const Offset(0, 3), [body, look.ground]),
    );
    canvas.drawPath(plumes, Paint()..color = front ? look.plume : Color.lerp(look.plume, look.ground, .35)!);
  }
}
