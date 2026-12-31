import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'relief.dart';

/// Where the big tree goes into the ground: the trunk widens into roots that run out over the earth, each lower and
/// thinner the farther it goes, until the ground has closed over it. A surface with a height at every point, seen from
/// the same low eye as the rest of the land, so there is no line where the wood stops and the ground begins.
///
/// In the units of the tree; the middle of the trunk at (0, 0), across to the right, near towards the eye.
class TreeFoot {
  TreeFoot._() {
    for (var j = 0; j <= rings; j++) {
      for (var i = 0; i <= turns; i++) {
        final a = i / turns * 2 * math.pi, r = _radius(j);
        final k = j * (turns + 1) + i;
        final X = math.cos(a) * r, Z = math.sin(a) * r;
        final h = height(X, Z);
        _x[k] = X - lean * h;
        _y[k] = Z * tilt - h;
        _h[k] = h;
        const e = .22;
        final sx = (height(X + e, Z) - height(X - e, Z)) / (2 * e);
        final sz = (height(X, Z + e) - height(X, Z - e)) / (2 * e);
        final n = 1 / math.sqrt(sx * sx + sz * sz + 1);
        _nx[k] = -sx * n;
        _ny[k] = n;
        _nz[k] = -sz * n;
        // the folds between the roots, where little light comes in
        const o = 1.5;
        final round = (height(X + o, Z) + height(X - o, Z) + height(X, Z + o) + height(X, Z - o)) / 4;
        _fold[k] = ((round - h) * .55).clamp(0.0, 1.0);
        // the bark runs along the roots
        _grain[k] = valueNoise(a * 9 + 40, r * .42, 61) * .6 + valueNoise(a * 21 + 40, r * .9, 62) * .4;
        // close to the wood the ground is in its shade
        _near[k] = _smooth(1 - (r - 5.5) / 15) * .55 + _smooth(round / .9) * .45;
      }
    }
    // from the back to the front
    final cells = [
      for (var j = 0; j < rings; j++)
        for (var i = 0; i < turns; i++) (j, i),
    ];
    double front((int, int) c) => math.sin((c.$2 + .5) / turns * 2 * math.pi) * _radius(c.$1);
    cells.sort((a, b) => front(a).compareTo(front(b)));
    var n = 0;
    for (final (j, i) in cells) {
      final a = j * (turns + 1) + i, b = a + turns + 1;
      for (final p in [a, a + 1, b, a + 1, b + 1, b]) {
        _faces[n++] = p;
      }
    }
  }

  static final TreeFoot shared = TreeFoot._();

  static const int turns = 132, rings = 42;
  static const int _count = (turns + 1) * (rings + 1);

  /// How flat the ground lies to the eye: the height of the eye over how far away the tree stands.
  static const double tilt = .24;

  /// The trunk leans to the left as it goes up.
  static const double lean = .25;

  /// Half the width of the trunk [z] over the ground.
  static double trunk(double z) => 3.5 + 2.7 * math.exp(-z / 5);

  static const double _top = 13;
  static double _radius(int j) => 3.56 + 20 * math.pow(j / rings, 2.1);

  /// The roots: which way they go (0 to the right, a quarter turn towards the eye), how far, how high they leave the
  /// trunk, how thick they are and how much they bend.
  static const _roots = [
    (.08, 23.0, 6.2, 2.6, .30),
    (.47, 17.0, 3.6, 1.7, -.22),
    (.98, 19.0, 5.4, 2.5, .34),
    (1.62, 15.0, 3.2, 2.7, -.30),
    (2.22, 20.0, 5.6, 2.4, .26),
    (2.72, 16.0, 3.4, 1.7, -.20),
    (3.10, 22.0, 6.4, 2.7, .20),
    (3.80, 14.0, 4.2, 2.2, .30),
    (5.60, 14.0, 4.6, 2.2, -.30),
  ];

  /// How high the wood stands over the ground there; 0 where there is only ground.
  static double height(double X, double Z) {
    final r = math.sqrt(X * X + Z * Z);
    final flare = r <= 3.52 ? _top : (r >= 6.2 ? 0.0 : math.min(_top, -5 * math.log((r - 3.5) / 2.7)));
    var sum = flare * flare * flare;
    final a = math.atan2(Z, X);
    for (final (way, far, high, thick, bend) in _roots) {
      final s = r / far;
      if (s >= 1) continue;
      var off = a - (way + bend * s + .10 * math.sin(s * 8 + way * 5));
      off -= (off / (2 * math.pi)).round() * 2 * math.pi;
      if (off.abs() > 1.4) continue;
      final d = r * math.sin(off) / (thick * (1 - .62 * s));
      if (d.abs() >= 1) continue;
      final one = high * math.pow(1 - s, 1.7) * math.pow(1 - d * d, .8);
      sum += one * one * one;
    }
    final h = math.pow(sum, 1 / 3).toDouble();
    if (h <= 0) return 0;
    return math.max(0, h + (valueNoise(X * .55 + 9, Z * .55 + 9, 63) - .5) * .8 * math.min(1, h * .6));
  }

  final Float32List _x = Float32List(_count), _y = Float32List(_count), _h = Float32List(_count);
  final Float32List _nx = Float32List(_count), _ny = Float32List(_count), _nz = Float32List(_count);
  final Float32List _fold = Float32List(_count), _grain = Float32List(_count), _near = Float32List(_count);
  final Uint16List _faces = Uint16List(turns * rings * 6);

  void paint(
    ui.Canvas canvas, {
    required ui.Color bark,
    required ui.Color lit,
    required double shine,
    required ui.Color dark,
    required double side,
    required ui.Color snowColor,
    required double snow,
  }) {
    final points = Float32List(_count * 2);
    final colors = Int32List(_count);
    int mix(double a, double b, double t) => ((a + (b - a) * t) * 255).round().clamp(0, 255);
    for (var k = 0; k < _count; k++) {
      points[k * 2] = _x[k];
      points[k * 2 + 1] = _y[k];
      final h = _h[k];
      final face = _nx[k] * side * .74 + _nz[k] * .34 + _ny[k] * .54;
      final light = _smooth((face - .22) / .70) * shine * (1 - .8 * _fold[k]) * (.55 + .75 * _grain[k]);
      final shade = (_smooth((.34 - face) / .7) * .42 + _fold[k] * .55 + (.62 - _grain[k]).clamp(0.0, 1.0) * .30).clamp(
        0.0,
        .85,
      );
      var r = bark.r + (dark.r - bark.r) * shade;
      var g = bark.g + (dark.g - bark.g) * shade;
      var b = bark.b + (dark.b - bark.b) * shade;
      r += (lit.r - r) * light * .42;
      g += (lit.g - g) * light * .42;
      b += (lit.b - b) * light * .42;
      if (snow > .02) {
        // it stays in patches on the flat backs of the roots
        final s = snow * _smooth((_ny[k] - .58) / .30) * _smooth(h / .5) * _smooth((_grain[k] - .30) / .35) * .72;
        r += (snowColor.r - r) * s;
        g += (snowColor.g - g) * s;
        b += (snowColor.b - b) * s;
      }
      // the ground closes over the wood; above, it goes over into the trunk
      final wood = _smooth((h - .06) / .45), up = 1 - _smooth((h - 6.5) / 5.5);
      final shadow = _near[k] * .40 * (1 - .45 * snow);
      final alpha = (shadow + (1 - shadow) * wood) * up;
      final own = alpha <= 0 ? 0.0 : (wood / (shadow + (1 - shadow) * wood)).clamp(0.0, 1.0);
      colors[k] =
          (alpha * 255).round() << 24 |
          mix(dark.r * .5, r, own) << 16 |
          mix(dark.g * .5, g, own) << 8 |
          mix(dark.b * .5, b, own);
    }
    final mesh = ui.Vertices.raw(ui.VertexMode.triangles, points, colors: colors, indices: _faces);
    canvas.drawVertices(mesh, ui.BlendMode.dst, ui.Paint());
    mesh.dispose();
  }
}

double _smooth(double x) {
  final t = x.clamp(0.0, 1.0);
  return t * t * (3 - 2 * t);
}
