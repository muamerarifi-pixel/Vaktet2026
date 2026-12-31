import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../logic/prayer.dart';
import 'bakes.dart';
import 'colors.dart';
import 'haptics.dart';
import 'landscape.dart';
import 'shaders.dart';
import 'sky.dart' show SkyClock;
import 'tree.dart';
import 'tree_interaction.dart';

/// The rings on the lake: where it is touched, where a leaf lands, and now and then one of its own (a fish).
///
/// While a ring runs the sky's clock beats with the screen, so it opens smoothly under the finger.
class Pond extends ChangeNotifier {
  Pond._();

  static final Pond shared = Pond._();

  static const int most = 5;
  static const double lasts = 3.6;

  final List<(Offset, double, double)> _rings = [];
  Offset? _last;
  bool _held = false;

  bool get active => _rings.isNotEmpty;

  /// Whether [p] is on the water between the pines.
  static bool isWater(Offset p, Size size) {
    final top = Landscape.waterFor(size);
    return p.dy > top + 2 && p.dy < size.height - Landscape.heightFor(size) * .15;
  }

  /// A finger comes down on the water at [p] (on the whole screen).
  void touch(Offset p) {
    _last = p;
    ring(p, 1);
    Haptics.light();
  }

  /// A finger drawn through the water leaves rings behind it.
  void trail(Offset p) {
    final last = _last;
    if (last != null && (p - last).distance < 26) return;
    _last = p;
    ring(p, .55);
    Haptics.tick();
  }

  void lift() => _last = null;

  /// A ring at [p], [strength] 0–1. It can be added while a frame is painted: the clock shows it on the next one.
  void ring(Offset p, double strength) {
    _rings.add((p, SkyClock.shared.seconds, strength));
    if (_rings.length > most) _rings.removeAt(0);
    if (!_held) {
      _held = true;
      SkyClock.shared.hold(this);
      SkyClock.shared.addListener(_tick);
    }
  }

  void _tick() {
    final t = SkyClock.shared.seconds;
    _rings.removeWhere((r) => t - r.$2 > lasts);
    if (_rings.isEmpty) _release();
    notifyListeners();
  }

  void _release() {
    if (!_held) return;
    _held = false;
    SkyClock.shared.removeListener(_tick);
    SkyClock.shared.release(this);
  }

  void clear() {
    _rings.clear();
    _last = null;
    _release();
  }

  /// The rings now, for the water at [origin]: x, y, age, strength. The last one is the lake's own.
  List<(double, double, double, double)> at(double t, Offset origin, Size water) {
    final out = [for (final (p, from, s) in _rings) (p.dx - origin.dx, p.dy - origin.dy, t - from, s)];
    const every = 9.5;
    final n = (t / every).floor();
    final rnd = math.Random(n * 811 + 5);
    if (rnd.nextDouble() < .7) {
      out.add((
        (.30 + rnd.nextDouble() * .62) * water.width,
        (.12 + rnd.nextDouble() * .55) * water.height,
        t - n * every,
        .30 + rnd.nextDouble() * .22,
      ));
    }
    return out;
  }
}

/// The still pictures the water and the tree are drawn from, each painted again only when the light changes.
final Baked _mirrors = Baked();
final Baked _trees = Baked();

/// The lake, on every beat of the sky's clock: one small program over a strip of the screen.
///
/// [paintBehind] paints what the water mirrors (the sky and the land) as on the whole screen.
class PondPainter extends CustomPainter {
  PondPainter({
    required this.screen,
    required this.pal,
    required this.scene,
    required this.dim,
    required this.dark,
    this.mosque = false,
    required this.live,
    required this.pixelRatio,
    required this.programs,
    required this.behindKey,
    required this.paintBehind,
  }) : super(repaint: Listenable.merge([Bakes.shared, live ? SkyClock.shared : Pond.shared]));

  /// The size of the whole sky; the water is the strip of it this paints on.
  final Size screen;
  final SkyPalette pal;
  final SkyScene scene;
  final Color Function(Color) dim;
  final bool dark, live, programs, mosque;
  final double pixelRatio;
  final Object behindKey;
  final void Function(Canvas canvas, Size size) paintBehind;

  static ui.FragmentShader? _shader;
  late final Landscape _land = Landscape(size: screen, pal: pal, scene: scene, dim: dim, mosque: mosque);

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final top = Landscape.waterFor(screen);
    final program = SkyShaders.pond;
    if (!programs || program == null) {
      canvas.save();
      canvas.translate(0, -top);
      _land.paintStillWater(canvas);
      canvas.restore();
      return;
    }
    // what is mirrored: the strip of sky and land over the water, as tall as the water is deep
    final strip = size.height * 1.24;
    final scale = math.min(1.5, pixelRatio);
    final mirror = _mirrors.of(
      (screen, behindKey, scale),
      (screen, scale),
      () => bake(Size(size.width, strip), scale, mark: kMark, (c) {
        c.translate(0, strip - top);
        paintBehind(c, screen);
        _land.paintMirrored(c, flat: 1.18);
      }),
    );
    final t = SkyClock.shared.seconds;
    final light = _land.lightPath;
    final shader = _shader ??= program.fragmentShader();
    final u = Uniforms(shader)
      ..f2(size.width, size.height)
      ..f(t)
      ..f(_land.dayPart)
      ..f(strip)
      ..f(markOf(mirror))
      ..color(_land.waterDeep)
      ..color(_land.waterMist, _land.waterHaze)
      ..color(light?.$2 ?? const Color(0xFF000000), light?.$3 ?? 0)
      ..f(light?.$1 ?? 0);
    final rings = Pond.shared.at(t, Offset(0, top), size);
    for (var i = 0; i < 6; i++) {
      if (i < rings.length) {
        final (x, y, age, s) = rings[i];
        u.f4(x, y, age, s);
      } else {
        u.f4(0, 0, 0, 0);
      }
    }
    shader.setImageSampler(0, mirror);
    canvas.drawRect(Offset.zero & size, Paint()..shader = shader);
  }

  @override
  bool shouldRepaint(PondPainter old) =>
      old.screen != screen ||
      old.scene != scene ||
      old.pal != pal ||
      old.dark != dark ||
      old.live != live ||
      old.mosque != mosque ||
      old.programs != programs ||
      old.pixelRatio != pixelRatio ||
      old.behindKey != behindKey;
}

/// The big tree: its picture, bent by the breeze and by a touch, and what falls from it.
class TreePainter extends CustomPainter {
  TreePainter({
    required this.pal,
    required this.scene,
    required this.dim,
    required this.dark,
    required this.live,
    required this.pixelRatio,
    required this.programs,
  }) : super(repaint: Listenable.merge([Bakes.shared, TreeInteraction.shared, if (live) SkyClock.shared]));

  final SkyPalette pal;
  final SkyScene scene;
  final Color Function(Color) dim;
  final bool dark, live, programs;
  final double pixelRatio;

  static ui.FragmentShader? _shader;

  /// The land and the leaves in this light, worked out once and not on every frame.
  Landscape? _known;
  late TreeLeafPalette _leaves;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    var land = _known;
    if (land == null || land.size != size) {
      land = _known = Landscape(size: size, pal: pal, scene: scene, dim: dim);
      _leaves = land.leafPalette;
    }
    final look = land.look;
    final (foot, unit) = Landscape.treeFor(size);
    const box = BigTree.box;
    final place = Rect.fromLTRB(
      foot.dx + box.left * unit,
      foot.dy + box.top * unit,
      foot.dx + box.right * unit,
      foot.dy + box.bottom * unit,
    );
    final picture = _trees.of(
      (size, look.key, dark, pixelRatio),
      (size, pixelRatio),
      () => bake(place.size, math.min(pixelRatio, 3), mark: kMark, (c) {
        c.scale(unit);
        c.translate(-box.left, -box.top);
        BigTree.shared.paint(c, look);
      }),
    );
    final t = SkyClock.shared.seconds;
    final touch = TreeInteraction.shared;
    final program = SkyShaders.tree;
    canvas.save();
    canvas.translate(place.left, place.top);
    if (programs && program != null) {
      final shader = _shader ??= program.fragmentShader();
      final u = Uniforms(shader)
        ..f2(place.width, place.height)
        ..f2(foot.dx - place.left, foot.dy - place.top)
        ..f(unit)
        ..f(t)
        ..f(live ? 1 : 0)
        ..f(markOf(picture))
        ..f(touch.reedSwayAt(t) * 1.4);
      final pushes = touch.pushesAt(t);
      for (var i = 0; i < 4; i++) {
        if (i < pushes.length) {
          final (at, by, wide) = pushes[i];
          u.f4(at.dx, at.dy, by, wide);
        } else {
          u.f4(0, 0, 0, 1);
        }
      }
      shader.setImageSampler(0, picture);
      canvas.drawRect(Offset.zero & place.size, Paint()..shader = shader);
    } else {
      final part = 1 - markOf(picture);
      canvas.drawImageRect(
        picture,
        Rect.fromLTWH(0, 0, picture.width.toDouble(), picture.height * part),
        Offset.zero & place.size,
        Paint()..filterQuality = FilterQuality.medium,
      );
    }
    canvas.restore();
    touch.paint(canvas, size, t, land.dayPart > .3, scene, palette: _leaves);
  }

  @override
  bool shouldRepaint(TreePainter old) =>
      old.scene != scene ||
      old.pal != pal ||
      old.dark != dark ||
      old.live != live ||
      old.programs != programs ||
      old.pixelRatio != pixelRatio;
}
