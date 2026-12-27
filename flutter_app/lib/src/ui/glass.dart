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

  /// While this allows it, the sky itself is shown as one picture (something slides over it, or covers it).
  final SnapshotController rest = SnapshotController();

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
    rest.dispose();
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

  /// None inside a sheet: what lies on glass is not frosted again.
  final FrostHost? host;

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

  /// A warm edge and a warm light in the glass: the Umrah guide.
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
    this.moves,
    this.sheet = false,
    this.below = 0,
    required super.child,
  });

  final FrostHost? host;
  final double radius;
  final bool gold, shadow;
  final Color? tint;

  /// Painted again whenever this says so: the glass moves, and the sky behind it stays.
  final Listenable? moves;

  /// A sheet: a quieter light in the glass, and no sky to show through where there is none.
  final bool sheet;

  /// How far it goes on below its box (a sheet whose lower corners lie under the edge of the screen).
  final double below;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderFrost(host, moves, (radius, gold, shadow, tint, sheet, below));

  @override
  void updateRenderObject(BuildContext context, _RenderFrost r) => r
    ..host = host
    ..moves = moves
    ..look = (radius, gold, shadow, tint, sheet, below);
}

typedef _Look = (double, bool, bool, Color?, bool, double);

class _RenderFrost extends RenderProxyBox {
  _RenderFrost(this._host, this._moves, this._look);

  FrostHost? _host;
  set host(FrostHost? value) {
    if (value == _host) return;
    if (attached) _host?.removeListener(markNeedsPaint);
    _host = value;
    if (attached) _host?.addListener(markNeedsPaint);
    markNeedsPaint();
  }

  Listenable? _moves;
  set moves(Listenable? value) {
    if (value == _moves) return;
    if (attached) _moves?.removeListener(markNeedsPaint);
    _moves = value;
    if (attached) _moves?.addListener(markNeedsPaint);
  }

  _Look _look;
  set look(_Look value) {
    if (value == _look) return;
    _look = value;
    markNeedsPaint();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _host?.addListener(markNeedsPaint);
    _moves?.addListener(markNeedsPaint);
  }

  @override
  void detach() {
    _host?.removeListener(markNeedsPaint);
    _moves?.removeListener(markNeedsPaint);
    super.detach();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final (radius, gold, shadow, tint, sheet, below) = _look;
    final rect = Rect.fromLTWH(offset.dx, offset.dy, size.width, size.height + below);
    final shape = RRect.fromRectAndRadius(rect, Radius.circular(math.min(radius, rect.shortestSide / 2)));
    final host = _host, image = host?.image;
    final sky = image == null ? null : _skyShader(image, host!._place, offset);
    paintGlass(context.canvas, shape, sky: sky, gold: gold, shadow: shadow, tint: tint, sheet: sheet);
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

// saturate(1.35): the blurred sky keeps its colour instead of turning grey
const double _s = 1.35;
const ui.ColorFilter kVivid = ui.ColorFilter.matrix(<double>[
  .2126 * (1 - _s) + _s, .7152 * (1 - _s), .0722 * (1 - _s), 0, 0, //
  .2126 * (1 - _s), .7152 * (1 - _s) + _s, .0722 * (1 - _s), 0, 0,
  .2126 * (1 - _s), .7152 * (1 - _s), .0722 * (1 - _s) + _s, 0, 0,
  0, 0, 0, 1, 0,
]);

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
void paintGlass(
  Canvas canvas,
  RRect shape, {
  ui.Shader? sky,
  bool gold = false,
  bool shadow = true,
  Color? tint,
  bool sheet = false,
}) {
  final rect = shape.outerRect;
  if (rect.isEmpty) return;
  if (sheet) return _paintSheetGlass(canvas, shape, sky, tint ?? const Color(0x00000000));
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

/// The glass of what slides. It covers most of the screen and is painted on every frame of a slide, so its light and its
/// tint are one wash over the sky, and the shadow is a few thin lines around it: two coats of paint where there were six.
void _paintSheetGlass(Canvas canvas, RRect shape, ui.Shader? sky, Color tint) {
  final rect = shape.outerRect;
  if (sky != null) {
    for (final (out, shade) in const [(6.0, 0x0D000000), (3.5, 0x17000000), (1.2, 0x24000000)]) {
      canvas.drawRRect(
        shape.inflate(out),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.6
          ..color = Color(shade),
      );
    }
    canvas.drawRRect(shape, Paint()..shader = sky);
  }
  // where there is no sky to show, a sheet is dark by itself
  final ground = sky == null ? Color.alphaBlend(tint, const Color(0xFF0C1222)) : tint;
  Color lit(double light) => Color.alphaBlend(Color.fromRGBO(255, 255, 255, light), ground);
  canvas.drawRRect(
    shape,
    Paint()
      ..shader = ui.Gradient.linear(
        rect.topLeft,
        Offset(rect.left + rect.width * .55, rect.bottom + rect.height * .25),
        [lit(.15), lit(.07), lit(.04)],
        const [0, .5, 1],
      ),
  );
  paintGlassEdge(canvas, shape);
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

/// The same glass for what slides over the sky (the prayer times, the sheets), under a dark tint so what is on it reads
/// over any sky.
///
/// It shows the sky blurred beforehand, too, held in its place while the glass moves over it: on a frame of a slide
/// only this one shape is painted again, and what lies on the glass is only put somewhere else.
class SheetGlass extends StatelessWidget {
  const SheetGlass({
    super.key,
    required this.child,
    this.moves,
    this.radius = Shape.sheet,
    this.padding = EdgeInsets.zero,
    this.tint = const Color(0x8C0A0F22),
    this.top = false,
  });

  final Widget child;

  /// What moves it.
  final Listenable? moves;
  final double radius;
  final EdgeInsetsGeometry padding;
  final Color tint;

  /// Only the top corners are round: a sheet that stands on the bottom edge of the screen.
  final bool top;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.passthrough,
    children: [
      Positioned.fill(
        child: RepaintBoundary(
          child: _FrostBox(
            host: FrostScope.maybeOf(context),
            radius: radius,
            gold: false,
            shadow: true,
            tint: tint,
            moves: moves,
            sheet: true,
            below: top ? radius + 2 : 0,
            child: const SizedBox.expand(),
          ),
        ),
      ),
      RepaintBoundary(
        child: FrostScope(
          host: null,
          child: Padding(padding: padding, child: child),
        ),
      ),
    ],
  );
}
