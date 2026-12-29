import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

/// Holding a finger on an empty place of the sky takes everything off it, and only the view stays; lifting the finger
/// brings it back. What lies on the sky is wrapped in [OnSky].
class BareSky extends InheritedWidget {
  const BareSky({super.key, required this.bare, required super.child});

  /// 0 as always … 1 nothing but the view.
  final Animation<double> bare;

  static Animation<double>? _of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<BareSky>()?.bare;

  @override
  bool updateShouldNotify(BareSky oldWidget) => bare != oldWidget.bare;
}

/// Something on the sky that goes away while the view is held. With [things], what it holds can be pressed: a finger
/// resting on one of them is not a finger on the sky.
class OnSky extends StatelessWidget {
  const OnSky({super.key, this.things = false, required this.child});

  final bool things;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final bare = BareSky._of(context);
    if (bare == null) return child;
    return Listener(
      onPointerDown: things ? (e) => HoldSky._onThing = e.pointer : null,
      child: FadeTransition(opacity: ReverseAnimation(bare), child: child),
    );
  }
}

/// A finger that rests on the sky, and not on one of the things on it.
class HoldSky extends LongPressGestureRecognizer {
  HoldSky({required this.allowed}) : super(duration: const Duration(milliseconds: 400));

  final bool Function() allowed;

  /// The last finger that came down on a thing (it hears of the finger before the sky under it does).
  static int? _onThing;

  @override
  bool isPointerAllowed(PointerDownEvent event) =>
      event.pointer != _onThing && allowed() && super.isPointerAllowed(event);
}
