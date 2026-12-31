import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

/// Smooth noise, the same on every start.
double _hash(int x, int y, int seed) {
  var h = (x * 374761393 + y * 668265263 + seed * 982451653) & 0x7FFFFFFF;
  h = ((h ^ (h >> 13)) * 1274126177) & 0x7FFFFFFF;
  return ((h ^ (h >> 16)) & 0xFFFFFF) / 0xFFFFFF;
}

double valueNoise(double x, double y, int seed) {
  final i = x.floor(), j = y.floor();
  final fx = x - i, fy = y - j;
  final u = fx * fx * (3 - 2 * fx), v = fy * fy * (3 - 2 * fy);
  final a = _hash(i, j, seed), b = _hash(i + 1, j, seed);
  final c = _hash(i, j + 1, seed), d = _hash(i + 1, j + 1, seed);
  final top = a + (b - a) * u;
  return top + (c + (d - c) * u - top) * v;
}

double _smooth(double x) {
  final t = x.clamp(0.0, 1.0);
  return t * t * (3 - 2 * t);
}

/// The colours of the mountains in one light.
class ReliefLight {
  const ReliefLight({
    required this.rock,
    required this.lit,
    required this.dark,
    required this.snowLit,
    required this.snowDark,
    required this.wood,
    required this.air,
    required this.mist,
    required this.haze,
    required this.fog,
    required this.side,
    required this.snow,
  });

  final ui.Color rock, lit, dark, snowLit, snowDark;

  /// The forests on the lower slopes.
  final ui.Color wood;

  /// The colour of the air, and how much of it lies over the farthest ground (0–1).
  final ui.Color air;
  final double haze;

  /// The mist in the valleys, and how thick it is (0–1).
  final ui.Color mist;
  final double fog;

  /// Where the light comes from: -1 the left … 1 the right.
  final double side;

  /// How far down the snow lies: 0 none … 1 nearly to the foot.
  final double snow;

  Object get key => Object.hash(rock, lit, dark, snowLit, snowDark, wood, air, haze, mist, fog, side, snow);
}

/// The mountains as ground with a height, seen from the lake: rows of it from the farthest to the nearest, each as
/// large as its distance makes it, the nearer ones hiding what is behind them. So the spurs come towards the eye, the
/// summits behind are smaller and paler, and the light falls on slopes that are really there.
///
/// The shape is worked out once; a new light only colours it again.
class Relief {
  Relief._() {
    final heights = Float64List(_count);
    // the ground is wider the farther away it is
    double far(int r) => 2.35 - 1.35 * math.pow(r / rows, .82);
    double across(int c, int r) => (c / cols - .5) * 416 * far(r) + 200;
    double deep(int r) => (far(r) - 1) * 150;
    for (var r = 0; r <= rows; r++) {
      for (var c = 0; c <= cols; c++) {
        heights[r * (cols + 1) + c] = _height(across(c, r), deep(r));
      }
    }
    for (var r = 0; r <= rows; r++) {
      final d = far(r);
      for (var c = 0; c <= cols; c++) {
        final i = r * (cols + 1) + c;
        final h = heights[i];
        _across[i] = (c / cols - .5) * 1.04 + .5;
        _v[i] = foot - h / d;
        _away[i] = (d - 1) / 1.35;
        _rise[i] = h / 100;
        final X = across(c, r), Z = deep(r);
        _patch[i] = valueNoise(X * .075 + 50, Z * .10 + 50, 81);
        _leaf[i] = valueNoise(X * .42 + 50, Z * .42 + 50, 82);
        // the slope across and towards the eye, from the ground on each side of it
        final l = math.max(0, c - 1), q = math.min(cols, c + 1);
        final sx = (heights[i - c + q] - heights[i - c + l]) / (across(q, r) - across(l, r));
        final o = math.max(0, r - 1), p = math.min(rows, r + 1);
        final up = heights[o * (cols + 1) + c], down = heights[p * (cols + 1) + c];
        final sz = (down - up - sx * (across(c, p) - across(c, o))) / (deep(p) - deep(o));
        final n = 1 / math.sqrt(sx * sx + sz * sz + 1);
        _nx[i] = -sx * n;
        _ny[i] = n;
        _nz[i] = sz * n;
      }
    }
    var i = 0;
    for (var r = 0; r < rows; r++) {
      for (var c = 0; c < cols; c++) {
        final a = r * (cols + 1) + c, b = a + cols + 1;
        for (final p in [a, a + 1, b, a + 1, b + 1, b]) {
          _faces[i++] = p;
        }
      }
    }
  }

  static final Relief shared = Relief._();

  static const int cols = 250, rows = 112;
  static const int _count = (cols + 1) * (rows + 1);

  /// The height of the foot of the mountains, in the units of the land.
  static const double foot = 15;

  /// The summits: across, away, how high, how wide. After the Sharr: a long broad ridge on the left, the one great
  /// peak right of the middle, a lower one over the right shore, and a higher range far behind.
  static const _summits = [
    (-20.0, 60.0, 34.0, 120.0),
    (66.0, 66.0, 40.0, 104.0),
    (140.0, 84.0, 34.0, 92.0),
    (262.0, 66.0, 76.0, 112.0),
    (352.0, 80.0, 40.0, 96.0),
    (436.0, 62.0, 42.0, 110.0),
    (10.0, 178.0, 70.0, 150.0),
    (150.0, 186.0, 80.0, 140.0),
    (330.0, 182.0, 66.0, 140.0),
    (470.0, 176.0, 74.0, 150.0),
    (-170.0, 170.0, 66.0, 150.0),
  ];

  static double _height(double X, double Z) {
    // the summits as smooth swells of the ground …
    var swell = 0.0;
    for (final (sx, sz, high, wide) in _summits) {
      final dx = (X - sx) / wide, dz = (Z - sz) / (wide * .74);
      final d = math.sqrt(dx * dx + dz * dz);
      if (d >= 1.6) continue;
      // steep under the top, running out below
      final one = high * math.pow(1 - d / 1.6, 1.30);
      swell = math.max(swell, one) + math.min(swell, one) * .16;
    }
    // … cut by water into ridges and valleys: each finer cut goes with the ridges of the coarser one
    var sum = 0.0, weight = 1.0, size = 1.0, wave = .019;
    var x = X + 14 * (valueNoise(X * .02, Z * .02, 71) - .5), z = Z + 14 * (valueNoise(X * .02, Z * .02, 72) - .5);
    for (var o = 0; o < 6; o++) {
      var n = 1 - (2 * valueNoise(x * wave, z * wave, 40 + o) - 1).abs();
      n *= n;
      sum += n * size * weight;
      weight = (n * 1.7).clamp(0.0, 1.0);
      size *= .50;
      wave *= 2.03;
      // turned a little each time, so nothing lines up
      final t = x * .86 - z * .51;
      z = x * .51 + z * .86;
      x = t;
    }
    // towards the eye the slopes run out into the valley, some spurs farther than others: nothing ends in the air
    final spur = 46 * valueNoise(X * .021 + 7, 3.5, 73) + 22 * valueNoise(X * .062 + 7, 8.5, 74);
    final out = _smooth((Z - 3) / (34 + spur));
    return (swell * (.55 + .30 * sum) + 2.2 * sum) * out + 1.6 * sum * (1 - out) * _smooth(Z / 12);
  }

  final Float32List _across = Float32List(_count), _v = Float32List(_count), _away = Float32List(_count);
  final Float32List _rise = Float32List(_count), _patch = Float32List(_count), _leaf = Float32List(_count);
  final Float32List _nx = Float32List(_count), _ny = Float32List(_count), _nz = Float32List(_count);
  final Uint16List _faces = Uint16List(cols * rows * 6);

  /// The mountains, [w] wide, their heights placed by [y], in this light.
  void paint(ui.Canvas canvas, double w, double Function(double v) y, ReliefLight light) => canvas.drawVertices(
    _meshes.of((w, y(0), y(100), light.key), () => _colour(w, y, light)),
    ui.BlendMode.dst,
    ui.Paint(),
  );

  /// The land, its reflection and the glass show the same mountains: they are coloured once for all three.
  static final Meshes _meshes = Meshes();

  ui.Vertices _colour(double w, double Function(double v) y, ReliefLight light) {
    final points = Float32List(_count * 2);
    final colors = Int32List(_count);
    final rock = _Rgb(light.rock), lit = _Rgb(light.lit), dark = _Rgb(light.dark);
    final air = _Rgb(light.air), mist = _Rgb(light.mist), wood = _Rgb(light.wood);
    final bright = _Rgb(light.snowLit), dim = _Rgb(light.snowDark);
    final line = .74 - .70 * light.snow, cover = math.min(1.0, light.snow * 6);
    // the light comes from the side, from above and a little from behind the eye
    final lx = light.side * .74, lz = .34, ly = .56;
    for (var i = 0; i < _count; i++) {
      points[i * 2] = _across[i] * w;
      points[i * 2 + 1] = y(_v[i]);
      final flat = _ny[i], h = _rise[i];
      final face = _nx[i] * lx + flat * ly + _nz[i] * lz;
      final a = _smooth((face - .42) / .52), b = _smooth((.44 - face) / .62);
      var r = rock.r + (lit.r - rock.r) * a, g = rock.g + (lit.g - rock.g) * a, bl = rock.b + (lit.b - rock.b) * a;
      r += (dark.r - r) * b;
      g += (dark.g - g) * b;
      bl += (dark.b - bl) * b;
      // forests climb the lower slopes, thinning out upwards
      final trees = _smooth((.24 + .16 * _patch[i] - h) / .10) * _smooth((flat - .22) / .30) * .92;
      final tone = (.70 + .52 * a - .22 * b) * (.80 + .40 * _leaf[i]);
      r += (wood.r * tone - r) * trees;
      g += (wood.g * tone - g) * trees;
      bl += (wood.b * tone - bl) * trees;
      if (cover > 0) {
        // it lies where the ground can hold it; the steep walls stay bare
        final k = _smooth((h - line) / .13) * _smooth((flat - .40) / .26) * cover;
        final s = _smooth((face - .12) / .68);
        r += (dim.r + (bright.r - dim.r) * s - r) * k;
        g += (dim.g + (bright.g - dim.g) * s - g) * k;
        bl += (dim.b + (bright.b - dim.b) * s - bl) * k;
      }
      final m = light.haze * _away[i];
      r += (air.r - r) * m;
      g += (air.g - g) * m;
      bl += (air.b - bl) * m;
      // the mist lies low between the mountains and the hills before them: what is near stands clear of it, so each
      // spur is darker than the slope behind it, the way hills look in the distance
      final f = light.fog * _smooth(1 - h / .30) * (.34 + .66 * _smooth(_away[i] / .50));
      r += (mist.r - r) * f;
      g += (mist.g - g) * f;
      bl += (mist.b - bl) * f;
      colors[i] = 0xFF000000 | (r.round() & 0xFF) << 16 | (g.round() & 0xFF) << 8 | (bl.round() & 0xFF);
    }
    return ui.Vertices.raw(ui.VertexMode.triangles, points, colors: colors, indices: _faces);
  }

  /// The lower edge of the mountains, nearest the eye: it has to lie on the valley floor, behind the wooded hills.
  List<double> get lowerEdge => [for (var c = 0; c <= cols; c++) _v[rows * (cols + 1) + c]];

  /// The outline against the sky: the highest point at each step across, 0–1 and in the units of the land.
  late final List<(double, double)> ridge = [
    for (var c = 0; c <= cols; c++)
      (_across[c], [for (var r = 0; r <= rows; r++) _v[r * (cols + 1) + c]].reduce(math.min)),
  ];
}

class _Rgb {
  _Rgb(ui.Color c) : r = c.r * 255, g = c.g * 255, b = c.b * 255;

  final double r, g, b;
}

/// The last few meshes, so what is painted more than once in the same light is worked out once.
class Meshes {
  final Map<Object, ui.Vertices> _kept = {};

  ui.Vertices of(Object key, ui.Vertices Function() make) {
    final had = _kept.remove(key);
    if (had != null) return _kept[key] = had;
    while (_kept.length > 3) {
      _kept.remove(_kept.keys.first)!.dispose();
    }
    return _kept[key] = make();
  }
}

/// A wooded slope: thousands of trees scattered over it from the ridge down, so no two stand in a row, those farther
/// down nearer and larger. The slope has folds of its own that turn to the light or away from it.
class Forest {
  Forest(double Function(double X) ridge, double bottom, int seed, this.count, double far, double near)
    : _x = Float32List(count),
      _v = Float32List(count),
      _tall = Float32List(count),
      _half = Float32List(count),
      _down = Float32List(count),
      _turn = Float32List(count),
      _own = Float32List(count) {
    final rnd = math.Random(seed);
    final down = [for (var k = 0; k < count; k++) rnd.nextDouble()]..sort();
    double fold(double X, double t) =>
        valueNoise(X * .030 + 1.6 * t + 9, t * 1.5 + 9, seed) +
        .45 * valueNoise(X * .085 + 2.4 * t + 9, t * 3 + 9, seed + 1);
    for (var k = 0; k < count; k++) {
      final t = down[k], X = -4 + 408 * rnd.nextDouble();
      final top = ridge(X);
      final tall = (far + (near - far) * t) * (.60 + .70 * rnd.nextDouble());
      _x[k] = X / 400;
      _v[k] = top + (bottom - top) * t + tall * .45;
      _tall[k] = tall;
      _half[k] = tall * (.26 + .16 * rnd.nextDouble());
      _down[k] = t;
      _turn[k] = fold(X + 5, t) - fold(X - 5, t);
      _own[k] = rnd.nextDouble() - .5;
    }
  }

  final int count;
  final Float32List _x, _v, _tall, _half, _down, _turn, _own;

  /// The trees [w] wide, a unit [u] large: lit where the slope turns to [side], and going over into [foot] by [lost] at
  /// the bottom.
  ui.Vertices mesh(
    double w,
    double Function(double v) y,
    double u,
    ui.Color lit,
    ui.Color dark,
    ui.Color foot,
    double side,
    double lost,
  ) {
    final points = Float32List(count * 12);
    final colors = Int32List(count * 6);
    final a = _Rgb(dark), b = _Rgb(lit), c = _Rgb(foot);
    int tone(double open, double gone) {
      var r = a.r + (b.r - a.r) * open, g = a.g + (b.g - a.g) * open, bl = a.b + (b.b - a.b) * open;
      r += (c.r - r) * gone;
      g += (c.g - g) * gone;
      bl += (c.b - bl) * gone;
      return 0xFF000000 | (r.round() & 0xFF) << 16 | (g.round() & 0xFF) << 8 | (bl.round() & 0xFF);
    }

    for (var k = 0; k < count; k++) {
      final x = _x[k] * w, v = y(_v[k]), t = _down[k];
      final tall = _tall[k] * u, half = _half[k] * u;
      final open = (.42 + 1.15 * _turn[k] * side + .26 * _own[k]).clamp(0.0, 1.0);
      final gone = lost * t * t;
      final bright = tone(open, gone), shade = tone(open * .62, gone), low = tone(open * .30, gone);
      final l = side > 0 ? shade : bright, r = side > 0 ? bright : shade;
      final p = k * 12, q = k * 6;
      points[p] = x - half;
      points[p + 1] = v;
      points[p + 2] = x;
      points[p + 3] = v - tall;
      points[p + 4] = x;
      points[p + 5] = v;
      points[p + 6] = x;
      points[p + 7] = v;
      points[p + 8] = x;
      points[p + 9] = v - tall;
      points[p + 10] = x + half;
      points[p + 11] = v;
      colors[q] = low;
      colors[q + 1] = l;
      colors[q + 2] = low;
      colors[q + 3] = low;
      colors[q + 4] = r;
      colors[q + 5] = low;
    }
    return ui.Vertices.raw(ui.VertexMode.triangles, points, colors: colors);
  }
}

/// Blades of grass, many at once: each bends over to its tip and is lighter there than at its foot.
class Blades {
  final List<double> _points = [];
  final List<int> _colors = [];

  void add(double x, double y, double tall, double lean, double wide, ui.Color foot, ui.Color tip) {
    final mid = ui.Color.lerp(foot, tip, .45)!.toARGB32();
    final a = foot.toARGB32(), c = tip.toARGB32();
    final mx = x + lean * .32, my = y - tall * .56, h = wide / 2, g = wide * .34;
    _points.addAll([x - h, y, x + h, y, mx - g, my, x + h, y, mx + g, my, mx - g, my]);
    _colors.addAll([a, a, mid, a, mid, mid]);
    _points.addAll([mx - g, my, mx + g, my, x + lean, y - tall]);
    _colors.addAll([mid, mid, c]);
  }

  void paint(ui.Canvas canvas) {
    if (_colors.isEmpty) return;
    final mesh = ui.Vertices.raw(
      ui.VertexMode.triangles,
      Float32List.fromList(_points),
      colors: Int32List.fromList(_colors),
    );
    canvas.drawVertices(mesh, ui.BlendMode.dst, ui.Paint());
    mesh.dispose();
  }
}
