import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';

import 'finger.dart';
import 'haptics.dart';

/// What slides over the sky now, or covers it.
///
/// While something slides, the phone draws the whole screen anew on every refresh, up to 120 times a second, and
/// with it all that moves on the sky: the water, the tree, the stars. So for as long as it slides (or lies over the
/// sky) the sky is one still picture, and all of the phone's strength goes into the slide.
class SkyRest extends ChangeNotifier {
  SkyRest._();

  static final SkyRest shared = SkyRest._();

  final Set<Object> _over = {};

  bool get resting => _over.isNotEmpty;

  void set(Object who, bool over) {
    if (over ? !_over.add(who) : !_over.remove(who)) return;
    notifyListeners();
  }
}

/// How everything that slides moves: quick to start, and it comes to rest without a bounce.
const SpringDescription kSlide = SpringDescription(mass: 1, stiffness: 430, damping: 41.5);

const Tolerance _still = Tolerance(distance: .0008, velocity: .01);

/// A slide from [from] to [to]. [fresh]: what slides in is built on the first frame, which can take longer than the
/// others; the slide starts only after it, so it never starts with a jump.
Simulation slide(double from, double to, {double velocity = 0, bool fresh = false}) {
  final spring = _Clamped(SpringSimulation(kSlide, from, to, velocity, tolerance: _still), to);
  return fresh ? _AfterFirstFrame(spring) : spring;
}

/// Never past its end, and exactly on it at the last.
class _Clamped extends Simulation {
  _Clamped(this.spring, this.to);

  final SpringSimulation spring;
  final double to;

  @override
  double x(double time) => spring.isDone(time) ? to : spring.x(time).clamp(0.0, 1.0);

  @override
  double dx(double time) => spring.isDone(time) ? 0 : spring.dx(time);

  @override
  bool isDone(double time) => spring.isDone(time);
}

/// Lets the first two frames pass before it moves (at most a twentieth of a second each).
class _AfterFirstFrame extends Simulation {
  _AfterFirstFrame(this.inner);

  final Simulation inner;
  double _last = 0, _skipped = 0;
  int _frames = 0;

  double _own(double t) {
    if (t > _last) {
      if (_frames < 2) {
        _frames++;
        _skipped += (t - _last).clamp(0.0, .05);
      }
      _last = t;
    }
    return (t - _skipped).clamp(0.0, double.infinity);
  }

  @override
  double x(double time) => inner.x(_own(time));

  @override
  double dx(double time) => inner.dx(_own(time));

  @override
  bool isDone(double time) => inner.isDone(_own(time));
}

/// Moves its child up and down by whole pixels of the screen, and does nothing else on a frame: nothing is built or laid
/// out again, and what is painted stays painted. Between two pixels the letters would sit on one and the shapes
/// between them, and the text trembles.
class Slide extends SingleChildRenderObjectWidget {
  const Slide({super.key, required this.moves, this.from = 1, required super.child});

  /// 0 out of sight … 1 in its place.
  final Animation<double> moves;

  /// Where it comes from, in its own heights: 1 from below, -1 from above.
  final double from;

  @override
  RenderSlide createRenderObject(BuildContext context) =>
      RenderSlide(moves, from, MediaQuery.devicePixelRatioOf(context));

  @override
  void updateRenderObject(BuildContext context, RenderSlide renderObject) => renderObject
    ..moves = moves
    ..pixelRatio = MediaQuery.devicePixelRatioOf(context);
}

class RenderSlide extends RenderProxyBox {
  RenderSlide(this._moves, this.from, this._pixelRatio);

  final double from;

  Animation<double> _moves;
  set moves(Animation<double> value) {
    if (value == _moves) return;
    if (attached) _moves.removeListener(_moved);
    _moves = value;
    if (attached) _moves.addListener(_moved);
    markNeedsPaint();
  }

  double _pixelRatio;
  set pixelRatio(double value) {
    if (value == _pixelRatio) return;
    _pixelRatio = value;
    markNeedsPaint();
  }

  double _painted = double.nan;

  double get _dy => ((1 - _moves.value) * from * size.height * _pixelRatio).roundToDouble() / _pixelRatio;

  void _moved() {
    if (hasSize && _dy != _painted) markNeedsPaint();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _moves.addListener(_moved);
  }

  @override
  void detach() {
    _moves.removeListener(_moved);
    super.detach();
  }

  @override
  bool get isRepaintBoundary => true;

  @override
  void paint(PaintingContext context, Offset offset) {
    _painted = _dy;
    if (child != null) context.paintChild(child!, offset.translate(0, _painted));
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) => result.addWithPaintOffset(
    offset: Offset(0, _dy),
    position: position,
    hitTest: (result, at) => child?.hitTest(result, position: at) ?? false,
  );

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) => hitTestChildren(result, position: position);

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) => transform.translateByDouble(0, _dy, 0, 1);
}

/// Opens a sheet over whatever is on the screen: the settings, the cities, Muhasebe, the Umrah guide, the Sun and the
/// Moon. They all come up the same way, on the same glass, and follow the finger down again.
///
/// A list in it scrolls with [SheetScope.scrollOf]: pulled down at its top, it takes the sheet with it.
Future<T?> showGlassSheet<T>(BuildContext context, WidgetBuilder builder) {
  Haptics.light();
  return Navigator.of(context).push<T>(_SheetRoute<T>(builder, still: MediaQuery.disableAnimationsOf(context)));
}

class _SheetRoute<T> extends PopupRoute<T> {
  _SheetRoute(this.builder, {required this.still});

  final WidgetBuilder builder;

  /// The phone asks for less motion.
  final bool still;
  late final _SheetDrag drag = _SheetDrag(this);

  /// How fast the finger let it go, in heights a second.
  double _speed = 0;

  AnimationController get slideController => controller!;

  @override
  Color get barrierColor => const Color(0x66040815);
  @override
  bool get barrierDismissible => true;
  @override
  String get barrierLabel => 'Mbyll panelin';
  @override
  Duration get transitionDuration => still ? Duration.zero : const Duration(milliseconds: 380);

  @override
  Simulation? createSimulation({required bool forward}) {
    if (still) return null;
    final from = controller!.value;
    return forward ? slide(from, 1, fresh: true) : slide(from, 0, velocity: _speed);
  }

  @override
  void install() {
    super.install();
    SkyRest.shared.set(this, true);
    controller!.addStatusListener((status) {
      if (status == AnimationStatus.dismissed && !isActive) SkyRest.shared.set(this, false);
    });
  }

  @override
  void dispose() {
    drag.dispose();
    super.dispose();
    if (!SkyRest.shared._over.contains(this)) return;
    // taken away without sliding out: told once this frame is over
    SchedulerBinding.instance.addPostFrameCallback((_) => SkyRest.shared.set(this, false));
    SchedulerBinding.instance.scheduleFrame();
  }

  /// Stays open, or goes: with the speed the finger gave it.
  void settle({required bool open, double speed = 0}) {
    if (!isActive) return;
    if (open) {
      controller!.animateWith(slide(controller!.value, 1, velocity: speed));
    } else {
      _speed = speed;
      navigator!.pop();
    }
  }

  @override
  Widget buildPage(BuildContext context, Animation<double> animation, Animation<double> secondary) => _SheetPage(
    route: this,
    child: Builder(builder: builder),
  );

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondary,
    Widget child,
  ) => child;
}

class _SheetPage extends StatelessWidget {
  const _SheetPage({required this.route, required this.child});

  final _SheetRoute<Object?> route;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final drag = route.drag, moves = route.slideController;
    final tall = media.size.height;
    return SheetScope._(
      moves: moves,
      drag: drag,
      child: Align(
        alignment: Alignment.bottomCenter,
        child: Padding(
          // it stays above the keyboard while something is written
          padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: 560,
              maxHeight: (tall - media.viewInsets.bottom - media.padding.top - 10).clamp(120.0, tall * .94),
            ),
            // built and laid out once; a frame of the slide only puts it somewhere else
            child: Slide(
              moves: moves,
              child: Semantics(
                scopesRoute: true,
                explicitChildNodes: true,
                child: RepaintBoundary(
                  child: Listener(
                    onPointerDown: drag.down,
                    onPointerMove: drag.move,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      // a screen reader closes the sheet with its button
                      excludeFromSemantics: true,
                      onVerticalDragStart: (_) => drag.begin(),
                      onVerticalDragEnd: (d) => drag.end(d.primaryVelocity ?? 0),
                      onVerticalDragCancel: () => drag.end(0),
                      child: Material(
                        type: MaterialType.transparency,
                        child: Measured(onSize: (size) => drag.height = size.height, child: child),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// What a sheet gives to what lies in it: how far it is open, and the scrolling that takes it along.
class SheetScope extends InheritedWidget {
  // ignore: prefer_initializing_formals
  const SheetScope._({required this.moves, required _SheetDrag drag, required super.child}) : _drag = drag;

  final Animation<double> moves;
  final _SheetDrag _drag;

  static SheetScope? maybeOf(BuildContext context) => context.dependOnInheritedWidgetOfExactType<SheetScope>();

  /// The scroll controller of the sheet around [context] (null outside a sheet).
  static ScrollController? scrollOf(BuildContext context) => maybeOf(context)?._drag.scroll;

  @override
  bool updateShouldNotify(SheetScope old) => old.moves != moves || old._drag != _drag;
}

/// The list in a sheet. Only its first parts are built on the frame that opens it, and two more on each frame after that,
/// while they are still under the edge of the screen: so no frame has much to do. Further down, a part is built when
/// it is scrolled to.
class SheetList extends StatefulWidget {
  const SheetList({super.key, required this.children, required this.padding, this.keyboard});

  final List<Widget> children;
  final EdgeInsets padding;
  final ScrollViewKeyboardDismissBehavior? keyboard;

  @override
  State<SheetList> createState() => _SheetListState();
}

class _SheetListState extends State<SheetList> {
  int _built = 3;

  void _more() => SchedulerBinding.instance.addPostFrameCallback((_) {
    if (!mounted || _built >= widget.children.length) return;
    setState(() => _built += 2);
    _more();
  });

  @override
  void initState() {
    super.initState();
    _more();
  }

  @override
  Widget build(BuildContext context) {
    final all = widget.children;
    final scope = SheetScope.maybeOf(context);
    return ListView(
      controller: SheetScope.scrollOf(context),
      keyboardDismissBehavior: widget.keyboard,
      padding: widget.padding,
      // out of a sheet (the warm-up) all of it at once
      children: scope == null || _built >= all.length ? all : all.sublist(0, _built),
    );
  }
}

/// The finger on a sheet. The sheet is put where the finger is on every frame of the screen (see [FingerTrack]),
/// and not on every touch, which come out of step with the frames.
class _SheetDrag {
  _SheetDrag(this.route);

  final _SheetRoute<Object?> route;
  final FingerTrack _finger = FingerTrack();
  late final Ticker _ticker = route.navigator!.createTicker(_follow);
  late final ScrollController scroll = _SheetScroll(this);
  bool _scrollMade = false, _tickerMade = false;

  double height = 600;
  double _fromValue = 1, _fromY = 0;
  int? _pointer;

  bool dragging = false;

  void down(PointerDownEvent e) {
    if (dragging) return;
    _pointer = e.pointer;
    _finger.start(e.timeStamp, e.position.dy);
  }

  void move(PointerMoveEvent e) {
    if (e.pointer == _pointer) _finger.add(e.timeStamp, e.position.dy);
  }

  /// From here the sheet goes with the finger.
  void begin() {
    if (dragging || !route.isActive || _finger.last == null) return;
    dragging = _tickerMade = true;
    route.slideController.stop();
    _fromValue = route.slideController.value;
    _fromY = _finger.last!;
    _ticker.start();
  }

  double _openAt(double y) => _fromValue - (y - _fromY) / height;

  /// Whether the finger has brought the sheet all the way up again.
  bool get isBack => _openAt(_finger.last ?? _fromY) >= 1;

  void _follow(Duration _) {
    final y = _finger.at(SchedulerBinding.instance.currentSystemFrameTimeStamp);
    if (y != null) route.slideController.value = _openAt(y).clamp(.001, 1.0);
  }

  /// The list goes on scrolling from here.
  void leave() {
    if (!dragging) return;
    dragging = false;
    _ticker.stop();
    route.slideController.value = 1;
  }

  /// The finger lets go, moving down at [speed] pixels a second: a flick decides, otherwise how far it was pulled.
  void end(double speed) {
    if (!dragging) return;
    dragging = false;
    _ticker.stop();
    final at = _openAt(_finger.last ?? _fromY).clamp(.001, 1.0);
    route.settle(open: speed < 450 && (at > .68 || speed < -250), speed: -speed / height);
  }

  void dispose() {
    if (_tickerMade) _ticker.dispose();
    if (_scrollMade) scroll.dispose();
  }
}

class _SheetScroll extends ScrollController {
  _SheetScroll(this.drag) {
    drag._scrollMade = true;
  }

  final _SheetDrag drag;

  @override
  ScrollPosition createScrollPosition(ScrollPhysics physics, ScrollContext context, ScrollPosition? oldPosition) =>
      _SheetScrollPosition(sheet: drag, physics: physics, context: context, oldPosition: oldPosition);
}

/// A list's place in a sheet: pulled down at its top, the finger moves the sheet and not the list.
class _SheetScrollPosition extends ScrollPositionWithSingleContext {
  _SheetScrollPosition({required this.sheet, required super.physics, required super.context, super.oldPosition});

  final _SheetDrag sheet;

  @override
  void applyUserOffset(double delta) {
    if (sheet.dragging) {
      if (delta >= 0 || !sheet.isBack) return;
      sheet.leave();
    } else if (delta > 0 && pixels <= minScrollExtent) {
      sheet.begin();
      if (sheet.dragging) return;
    }
    super.applyUserOffset(delta);
  }

  @override
  void goBallistic(double velocity) {
    if (sheet.dragging) {
      sheet.end(-velocity);
      velocity = 0;
    }
    super.goBallistic(velocity);
  }
}

/// Tells [onSize] the size its child was laid out at.
class Measured extends SingleChildRenderObjectWidget {
  const Measured({super.key, required this.onSize, required super.child});

  final ValueChanged<Size> onSize;

  @override
  RenderObject createRenderObject(BuildContext context) => RenderMeasured(onSize);

  @override
  void updateRenderObject(BuildContext context, RenderMeasured renderObject) => renderObject.onSize = onSize;
}

class RenderMeasured extends RenderProxyBox {
  RenderMeasured(this.onSize);

  ValueChanged<Size> onSize;

  @override
  void performLayout() {
    super.performLayout();
    onSize(size);
  }
}
