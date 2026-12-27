import 'dart:async';
import 'dart:collection';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';

import 'bakes.dart';

/// The small programs that paint the sky, the lake and the tree on the graphics chip.
///
/// They are loaded once, before the first frame. Where they can't be (an old graphics driver), everything is still
/// drawn, more simply, without them.
class SkyShaders {
  SkyShaders._();

  static ui.FragmentProgram? sky, pond, tree, cloud, moon;

  /// Turns true when they are there, so the sky is painted again with them.
  static final ValueNotifier<bool> ready = ValueNotifier(false);

  static Future<void>? _loading;

  static Future<void> load() => _loading ??= _load();

  static Future<void> _load() async {
    try {
      final all = await Future.wait([
        for (final name in const ['sky', 'pond', 'tree', 'cloud', 'moon'])
          ui.FragmentProgram.fromAsset('shaders/$name.frag'),
      ]);
      sky = all[0];
      pond = all[1];
      tree = all[2];
      cloud = all[3];
      moon = all[4];
      ready.value = true;
    } catch (e) {
      debugPrint('The sky is drawn without its shaders: $e');
    }
  }
}

/// Fills a shader's numbers one after the other, in the order the shader names them.
class Uniforms {
  Uniforms(this.shader);

  final ui.FragmentShader shader;
  int _i = 0;

  void f(double v) => shader.setFloat(_i++, v);

  void f2(double a, double b) {
    f(a);
    f(b);
  }

  void f3(double a, double b, double c) {
    f(a);
    f(b);
    f(c);
  }

  void f4(double a, double b, double c, double d) {
    f(a);
    f(b);
    f(c);
    f(d);
  }

  /// A colour, with its alpha as a strength of its own.
  void color(ui.Color c, [double? strength]) => f4(c.r, c.g, c.b, strength ?? c.a);
}

/// A few pictures that are painted once and kept until what they show changes. The last [keep] are kept, so two
/// skies melting into each other don't paint each other's away on every frame.
class Baked {
  Baked({this.keep = 3});

  final int keep;
  final LinkedHashMap<Object, ui.Image> _images = LinkedHashMap();

  /// The key of the picture shown last in each place.
  final Map<Object, Object> _shown = {};

  /// The picture for [key]. If it has to be painted first and there is an older one for the same [place], that one is
  /// shown until the new one is there (see [Bakes]).
  ui.Image of(Object key, Object place, ui.Image Function() paint) {
    final had = _images.remove(key);
    if (had != null) {
      _shown[place] = key;
      return _images[key] = had;
    }
    final old = _images[_shown[place]];
    if (old != null) {
      ui.Image? made;
      Bakes.shared.add(
        (this, place),
        key,
        [() => made = paint()],
        show: () => _keep(key, made!),
        drop: () => made?.dispose(),
      );
      return old;
    }
    Bakes.shared.forget((this, place));
    _shown[place] = key;
    return _keep(key, paint());
  }

  ui.Image _keep(Object key, ui.Image image) {
    _images.remove(key)?.dispose();
    _images[key] = image;
    while (_images.length > keep) {
      _images.remove(_images.keys.first)!.dispose();
    }
    return image;
  }
}

/// Paints [draw] into a picture of [size] on the screen at [scale] pixels each. With [mark], a few rows of plain red
/// are added below it: a shader reads them to know which way up the phone's graphics hand it the picture.
ui.Image bake(ui.Size size, double scale, void Function(ui.Canvas canvas) draw, {int mark = 0}) {
  final w = (size.width * scale).ceil().clamp(1, 4096), h = (size.height * scale).ceil().clamp(1, 4096 - mark);
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  canvas.save();
  canvas.clipRect(ui.Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()));
  canvas.scale(w / size.width, h / size.height);
  draw(canvas);
  canvas.restore();
  if (mark > 0) {
    canvas.drawRect(
      ui.Rect.fromLTWH(0, h.toDouble(), w.toDouble(), mark.toDouble()),
      ui.Paint()
        ..color = const ui.Color(0xFFFF0000)
        ..isAntiAlias = false,
    );
  }
  final picture = recorder.endRecording();
  final image = picture.toImageSync(w, h + mark);
  picture.dispose();
  return image;
}

/// The rows of red under a picture made with [bake].
const int kMark = 6;

/// How much of a baked picture's height its mark is.
double markOf(ui.Image image) => kMark / image.height;
