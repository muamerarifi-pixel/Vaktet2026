import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';

import 'sheet.dart';

/// The big still pictures (the sky, the land, the tree, the frosted sky in the glass) change with the light, about once
/// a minute. Painted all together they take as long as several frames, and the phone would skip those.
///
/// So they are painted here in small steps, one after a frame, and the old pictures stay on the screen until the last
/// new one is there: then all of them change together. Nothing is painted while something slides, while a finger is on
/// the screen, or just after it.
class Bakes extends ChangeNotifier {
  Bakes._();

  static final Bakes shared = Bakes._();

  /// How long after a touch the phone is left alone.
  static const Duration _afterTouch = Duration(milliseconds: 350);

  final Map<Object, _Bake> _todo = {};
  final List<_Bake> _done = [];
  bool _asked = false, _listening = false;
  final Set<int> _fingers = {};
  Duration _touched = const Duration(days: -1);

  /// Whether something is still to be painted (for tests).
  bool get busy => _todo.isNotEmpty;

  DateTime? _rushUntil;

  /// The app is back after a while: the old light may be hours old, so the new one is painted at once, whole, and does
  /// not wait for a finger to be lifted.
  void rush() => _rushUntil = DateTime.now().add(const Duration(milliseconds: 600));

  bool get _rushing => _rushUntil != null && DateTime.now().isBefore(_rushUntil!);

  /// Knows from here on when a finger is on the screen.
  void listen() {
    if (_listening) return;
    _listening = true;
    GestureBinding.instance.pointerRouter.addGlobalRoute(_finger);
    SkyRest.shared.addListener(_ask);
  }

  /// Paints for [owner] what it shows at [stamp], step by step; [show] puts it on the screen, [drop] throws away what
  /// was painted when it is not needed any more. Asking again for the same [stamp] changes nothing.
  void add(
    Object owner,
    Object stamp,
    List<VoidCallback> steps, {
    required VoidCallback show,
    required VoidCallback drop,
  }) {
    if (_todo[owner]?.stamp == stamp || _done.any((b) => b.owner == owner && b.stamp == stamp)) return;
    forget(owner);
    _todo[owner] = _Bake(owner, stamp, List.of(steps), show, drop);
    listen();
    _ask();
  }

  /// [owner] is gone, or painted itself.
  void forget(Object owner) {
    _todo.remove(owner)?.drop();
    _done.removeWhere((b) {
      if (b.owner != owner) return false;
      b.drop();
      return true;
    });
  }

  void _finger(PointerEvent e) {
    if (e is PointerDownEvent) _fingers.add(e.pointer);
    if (e is PointerUpEvent || e is PointerCancelEvent || e is PointerRemovedEvent) _fingers.remove(e.pointer);
    _touched = SchedulerBinding.instance.currentSystemFrameTimeStamp;
  }

  void _ask() {
    if (_asked || (_todo.isEmpty && _done.isEmpty) || SkyRest.shared.resting) return;
    _asked = true;
    SchedulerBinding.instance
      ..addPostFrameCallback((_) => _step())
      ..scheduleFrame();
  }

  void _step() {
    _asked = false;
    // told again when the slide is over
    if (SkyRest.shared.resting) return;
    final since = SchedulerBinding.instance.currentSystemFrameTimeStamp - _touched;
    final quiet = _fingers.isEmpty && (since.isNegative || since >= _afterTouch);
    final rush = _rushing;
    while ((quiet || rush) && _todo.isNotEmpty) {
      final bake = _todo.values.first;
      bake.steps.removeAt(0)();
      if (bake.steps.isEmpty) {
        _todo.remove(bake.owner);
        _done.add(bake);
      }
      if (!rush) break;
    }
    if (_todo.isEmpty && _done.isNotEmpty) {
      final all = List.of(_done);
      _done.clear();
      for (final bake in all) {
        bake.show();
      }
      notifyListeners();
    }
    _ask();
  }
}

class _Bake {
  _Bake(this.owner, this.stamp, this.steps, this.show, this.drop);

  final Object owner, stamp;
  final List<VoidCallback> steps;
  final VoidCallback show, drop;
}

/// A picture on the screen, in one piece or in strips from the top down.
class Strips {
  Strips(this.images);

  final List<ui.Image> images;

  int get width => images.first.width;
  int get height => images.fold(0, (sum, i) => sum + i.height);

  void paint(ui.Canvas canvas, ui.Rect to) {
    final paint = ui.Paint()..filterQuality = ui.FilterQuality.low;
    final scale = to.height / height;
    var y = 0;
    for (final image in images) {
      canvas.drawImageRect(
        image,
        ui.Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
        ui.Rect.fromLTRB(to.left, to.top + y * scale, to.right, to.top + (y + image.height) * scale),
        paint,
      );
      y += image.height;
    }
  }

  Strips clone() => Strips([for (final i in images) i.clone()]);

  void dispose() {
    for (final i in images) {
      i.dispose();
    }
  }
}
