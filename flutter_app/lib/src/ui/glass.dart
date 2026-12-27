import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';

/// The app's shapes. Every button, card and sheet takes its corners from here, so they belong together.
class Shape {
  Shape._();

  /// Buttons and pills.
  static const double pill = 999;

  /// The sheets that come up over the sky, and the big panels.
  static const double sheet = 30;

  /// Cards on a page or in a sheet.
  static const double card = 22;

  /// What lies inside a card: a row that is picked out, a field.
  static const double inner = 14;
}

/// The sky behind the glass, blurred once (again only when the light changes), and where it is on the screen.
///
/// Glass that lies on the sky shows its own part of this picture. So it is truly frosted, over the stars, the hills
/// and the water, and costs a frame nothing: a live blur would have to be made again on every one of them.
class FrostHost extends ChangeNotifier {
  ui.Image? _image;

  /// From a point of the picture to a point of the screen. It stays true after the sky has made room for a page,
  /// so the glass of the page still shows it.
  Matrix4 _place = Matrix4.identity();

  ui.Image? get image => _image;

  void show(RenderBox on, ui.Image blurred) {
    _place = on.getTransformTo(null)
      ..multiply(Matrix4.diagonal3Values(on.size.width / blurred.width, on.size.height / blurred.height, 1));
    _image?.dispose();
    _image = blurred;
    // the glass over the sky is painted after it, in the same frame; what is already painted follows on the next
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (_image != null) notifyListeners();
    });
    SchedulerBinding.instance.scheduleFrame();
  }

  @override
  void dispose() {
    _image?.dispose();
    _image = null;
    super.dispose();
  }
}

/// A page's ground: the blurred sky, darkened, so a page belongs to the hour as much as the sky does.
class FrostPage extends StatelessWidget {
  const FrostPage({super.key, required this.color});

  /// The plain ground, where there is no sky to show.
  final Color color;

  @override
  Widget build(BuildContext context) {
    final host = FrostScope.maybeOf(context);
    if (host == null) return ColoredBox(color: color);
    return ListenableBuilder(
      listenable: host,
      builder: (context, _) {
        final image = host.image;
        if (image == null) return ColoredBox(color: color);
        return Stack(
          fit: StackFit.expand,
          children: [
            RawImage(image: image, fit: BoxFit.fill, filterQuality: FilterQuality.medium),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0x8A050914), Color(0xB8050914)],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Hands the blurred sky to the glass under it.
class FrostScope extends InheritedWidget {
  const FrostScope({super.key, required this.host, required super.child});

  final FrostHost host;

  static FrostHost? maybeOf(BuildContext context) => context.dependOnInheritedWidgetOfExactType<FrostScope>()?.host;

  @override
  bool updateShouldNotify(FrostScope old) => old.host != host;
}

/// Frosted glass lying on the sky: the sky behind it blurred and a little more vivid, a wash of light from the top
/// left, a fine grain, an edge that catches the light and a soft shadow under it.
///
/// Every pill, button and card on the sky is made of it. Off the sky it is a clear tint with the same edge.
class Glass extends StatelessWidget {
  const Glass({
    super.key,
    required this.child,
    this.radius = Shape.pill,
    this.padding = EdgeInsets.zero,
    this.gold = false,
    this.shadow = true,
    this.tint,
  });

  final Widget child;
  final double radius;
  final EdgeInsetsGeometry padding;

  /// A warm edge and a warm light in the glass: Fridays, the rounds of dhikr, the Umrah guide.
  final bool gold;
  final bool shadow;

  /// A colour in the glass.
  final Color? tint;

  @override
  Widget build(BuildContext context) => _FrostBox(
    host: FrostScope.maybeOf(context),
    radius: radius,
    gold: gold,
    shadow: shadow,
    tint: tint,
    child: Padding(padding: padding, child: child),
  );
}

class _FrostBox extends SingleChildRenderObjectWidget {
  const _FrostBox({
    required this.host,
    required this.radius,
    required this.gold,
    required this.shadow,
    required this.tint,
    required super.child,
  });

  final FrostHost? host;
  final double radius;
  final bool gold, shadow;
  final Color? tint;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderFrost(host, radius, gold, shadow, tint);

  @override
  void updateRenderObject(BuildContext context, _RenderFrost r) => r
    ..host = host
    ..look = (radius, gold, shadow, tint);
}

class _RenderFrost extends RenderProxyBox {
  _RenderFrost(this._host, this._radius, this._gold, this._shadow, this._tint);

  FrostHost? _host;
  set host(FrostHost? value) {
    if (value == _host) return;
    if (attached) _host?.removeListener(markNeedsPaint);
    _host = value;
    if (attached) _host?.addListener(markNeedsPaint);
    markNeedsPaint();
  }

  double _radius;
  bool _gold, _shadow;
  Color? _tint;
  set look((double, bool, bool, Color?) v) {
    if (v == (_radius, _gold, _shadow, _tint)) return;
    _radius = v.$1;
    _gold = v.$2;
    _shadow = v.$3;
    _tint = v.$4;
    markNeedsPaint();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _host?.addListener(markNeedsPaint);
  }

  @override
  void detach() {
    _host?.removeListener(markNeedsPaint);
    super.detach();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final rect = offset & size;
    final canvas = context.canvas;
    final shape = RRect.fromRectAndRadius(rect, Radius.circular(math.min(_radius, size.shortestSide / 2)));
    final host = _host, image = host?.image;
    final sky = image == null ? null : _skyShader(image, host!._place, offset);
    paintGlass(canvas, shape, sky: sky, gold: _gold, shadow: _shadow, tint: _tint);
    super.paint(context, offset);
  }

  /// The blurred sky, lying where the sky is on the screen, seen from here.
  ui.Shader? _skyShader(ui.Image image, Matrix4 place, Offset offset) {
    final back = Matrix4.tryInvert(getTransformTo(null));
    if (back == null) return null;
    final m = Matrix4.translationValues(offset.dx, offset.dy, 0)
      ..multiply(back)
      ..multiply(place);
    return ui.ImageShader(image, TileMode.clamp, TileMode.clamp, m.storage, filterQuality: FilterQuality.medium);
  }
}

/// A tile of fine grain, the same on every start: what makes the glass look sanded and not wet.
final ui.Image _grain = () {
  const n = 96;
  final rnd = math.Random(9);
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  final light = <double>[], dark = <double>[];
  for (var y = 0; y < n; y++) {
    for (var x = 0; x < n; x++) {
      final v = rnd.nextDouble();
      if (v > .62) light.addAll([x + .5, y + .5]);
      if (v < .30) dark.addAll([x + .5, y + .5]);
    }
  }
  final dot = Paint()
    ..strokeWidth = 1
    ..isAntiAlias = false;
  canvas.drawRawPoints(ui.PointMode.points, Float32List.fromList(light), dot..color = const Color(0x0AFFFFFF));
  canvas.drawRawPoints(ui.PointMode.points, Float32List.fromList(dark), dot..color = const Color(0x0A000000));
  final picture = recorder.endRecording();
  final image = picture.toImageSync(n, n);
  picture.dispose();
  return image;
}();

const Color _goldLight = Color(0xFFF4D58D);

/// Draws the glass itself: its shadow, the [sky] blurred in it (or a tint in its place), the light and the edge.
void paintGlass(Canvas canvas, RRect shape, {ui.Shader? sky, bool gold = false, bool shadow = true, Color? tint}) {
  final rect = shape.outerRect;
  if (rect.isEmpty) return;
  if (shadow && sky != null) {
    canvas.drawRRect(
      shape.shift(const Offset(0, 5)).inflate(-1),
      Paint()
        ..color = const Color(0x38000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9),
    );
  }
  if (sky != null) canvas.drawRRect(shape, Paint()..shader = sky);
  // a little shade under the light, so white letters stay clear over the brightest cloud
  if (sky != null) canvas.drawRRect(shape, Paint()..color = const Color(0x2E0C1630));
  if (tint != null) canvas.drawRRect(shape, Paint()..color = tint);
  // light falls in from the top left
  final warm = gold ? _goldLight : const Color(0xFFFFFFFF);
  canvas.drawRRect(
    shape,
    Paint()
      ..shader = ui.Gradient.linear(
        rect.topLeft,
        Offset(rect.left + rect.width * .55, rect.bottom + rect.height * .25),
        [
          warm.withValues(alpha: gold ? .34 : .27),
          warm.withValues(alpha: gold ? .20 : .14),
          warm.withValues(alpha: gold ? .15 : .10),
        ],
        const [0, .5, 1],
      ),
  );
  if (sky != null) {
    canvas.drawRRect(
      shape,
      Paint()
        ..shader = ui.ImageShader(
          _grain,
          TileMode.repeated,
          TileMode.repeated,
          (Matrix4.diagonal3Values(.5, .5, 1)..setTranslationRaw(rect.left, rect.top, 0)).storage,
        ),
    );
  }
  paintGlassEdge(canvas, shape, gold: gold);
}

/// The glass's rim: bright where the light falls (top left), fading along the sides, a little light again at the
/// bottom right.
void paintGlassEdge(Canvas canvas, RRect shape, {bool gold = false}) {
  final rect = shape.outerRect;
  final light = gold ? const Color(0xC8F4D58D) : const Color(0x94FFFFFF);
  final mid = gold ? const Color(0x48E9C46A) : const Color(0x2BFFFFFF);
  final end = gold ? const Color(0x80E9C46A) : const Color(0x52FFFFFF);
  canvas.drawRRect(
    shape.deflate(.5),
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..shader = ui.Gradient.linear(rect.topLeft, rect.bottomRight, [light, mid, end], const [0, .5, 1]),
  );
}

/// The same glass for what moves over the sky or over a page (the sheets): it blurs live what is behind it.
///
/// [live] blurs; without it (while the glass fades out, where a blur can't see the sky) the same glass is drawn as a
/// denser tint. Glass under a [BackdropGroup] shares one picture of the sky with the other glass there.
class FrostedGlass extends StatelessWidget {
  const FrostedGlass({
    super.key,
    required this.child,
    this.live = true,
    this.radius = Shape.sheet,
    this.sigma = 22,
    this.padding = EdgeInsets.zero,
    this.gold = false,
    this.tint = const Color(0x8C0A0F22),
    this.top = false,
  });

  final Widget child;
  final bool live;

  /// A colour laid under the glass's light wash, so what is on it reads over any sky.
  final Color? tint;
  final double radius;
  final double sigma;
  final EdgeInsetsGeometry padding;
  final bool gold;

  /// Only the top corners are round: a sheet that stands on the bottom edge of the screen.
  final bool top;

  // saturate(1.35): the blurred sky behind the glass keeps its colour instead of turning grey
  static const double _s = 1.35;
  static const ui.ColorFilter vivid = ui.ColorFilter.matrix(<double>[
    .2126 * (1 - _s) + _s, .7152 * (1 - _s), .0722 * (1 - _s), 0, 0, //
    .2126 * (1 - _s), .7152 * (1 - _s) + _s, .0722 * (1 - _s), 0, 0,
    .2126 * (1 - _s), .7152 * (1 - _s), .0722 * (1 - _s) + _s, 0, 0,
    0, 0, 0, 1, 0,
  ]);

  @override
  Widget build(BuildContext context) {
    final r = Radius.circular(radius);
    return ClipRRect(
      borderRadius: top ? BorderRadius.vertical(top: r) : BorderRadius.all(r),
      child: BackdropFilter.grouped(
        enabled: live,
        filter: ui.ImageFilter.compose(
          outer: vivid,
          inner: ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
        ),
        child: CustomPaint(
          painter: _SheetGlassPainter(radius: radius, gold: gold, tint: tint, live: live, top: top),
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

class _SheetGlassPainter extends CustomPainter {
  const _SheetGlassPainter({
    required this.radius,
    required this.gold,
    required this.tint,
    required this.live,
    required this.top,
  });

  final double radius;
  final bool gold, live, top;
  final Color? tint;

  @override
  void paint(Canvas canvas, Size size) {
    // a sheet standing on the bottom edge: its lower corners and edge lie below the screen
    final rect = Rect.fromLTWH(0, 0, size.width, size.height + (top ? radius + 2 : 0));
    final shape = RRect.fromRectAndRadius(rect, Radius.circular(radius));
    final under = tint ?? const Color(0x00000000);
    // without the blur, a soft dark wash stands in for it
    canvas.drawRRect(shape, Paint()..color = live ? under : Color.alphaBlend(under, const Color(0xE60A0F20)));
    canvas.drawRRect(
      shape,
      Paint()
        ..shader = ui.Gradient.linear(
          rect.topLeft,
          Offset(rect.width * .7, rect.height),
          const [Color(0x26FFFFFF), Color(0x12FFFFFF), Color(0x0AFFFFFF)],
          const [0, .45, 1],
        ),
    );
    paintGlassEdge(canvas, shape, gold: gold);
  }

  @override
  bool shouldRepaint(_SheetGlassPainter old) =>
      old.radius != radius || old.gold != gold || old.tint != tint || old.live != live || old.top != top;
}
