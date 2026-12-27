import 'package:flutter/services.dart';

/// The small knocks under the finger. One place for all of them, so they feel the same everywhere, the switch in the
/// settings quiets them all, and one touch never knocks twice.
class Haptics {
  Haptics._();

  static bool enabled = true;
  static final Stopwatch _since = Stopwatch()..start();
  static int _last = -1000;

  static void _knock(Future<void> Function() feel, {bool strong = false}) {
    if (!enabled) return;
    final now = _since.elapsedMilliseconds;
    if (!strong && now - _last < 45) return;
    _last = now;
    feel();
  }

  /// A tick: a button, a choice, a switch, a day passed.
  static void tick() => _knock(HapticFeedback.selectionClick);

  /// Something opens, or water is touched.
  static void light() => _knock(HapticFeedback.lightImpact);

  /// Something is done: a round of 33, a day closed.
  static void medium() => _knock(HapticFeedback.mediumImpact, strong: true);

  /// The hundredth.
  static void heavy() => _knock(HapticFeedback.heavyImpact, strong: true);
}
