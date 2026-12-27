import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import 'sheet.dart';

/// Keeps the times of the last frames, so a stutter can be found on the phone it happens on: where it was (a card or the
/// sky), and what took too long (building the screen, or drawing it). Nothing leaves the phone.
///
/// The report is shown by holding a finger on the last lines of the settings.
class Frames {
  Frames._();

  static final Frames shared = Frames._();
  static const int _keep = 1500;
  static const MethodChannel _phone = MethodChannel('com.vaktet.vaktet/notifications');

  final List<(FrameTiming, bool)> _seen = [];

  /// The frames between which a card was over the sky.
  final List<(int, int?)> _cards = [];
  bool _on = false;

  void start() {
    if (_on) return;
    _on = true;
    SchedulerBinding.instance.addTimingsCallback((all) {
      for (final t in all) {
        _seen.add((t, _overSky(t.frameNumber)));
      }
      if (_seen.length > _keep) _seen.removeRange(0, _seen.length - _keep);
    });
    SkyRest.shared.addListener(() {
      final now = ui.PlatformDispatcher.instance.frameData.frameNumber;
      if (SkyRest.shared.resting) {
        _cards.add((now, null));
        if (_cards.length > 60) _cards.removeAt(0);
      } else if (_cards.isNotEmpty) {
        _cards.last = (_cards.last.$1, now);
      }
    });
  }

  bool _overSky(int frame) => _cards.any((c) => frame >= c.$1 && (c.$2 == null || frame <= c.$2!));

  Future<String> report() async {
    Map<Object?, Object?> phone = const {};
    try {
      phone = await _phone.invokeMapMethod<Object?, Object?>('screen') ?? const {};
    } catch (e) {
      debugPrint('No word from the phone: $e');
    }
    String hz(Object? v) => v is double && v > 0 ? v.toStringAsFixed(0) : '–';
    final rate = phone['rate'];
    final beat = 1e6 / (rate is double && rate > 20 ? rate : 60);
    return [
      'Vaktet ${phone['version'] ?? ''} · ekrani ${hz(rate)} Hz (kërkuar ${hz(phone['asked'])}, kufiri ${hz(phone['limit'])})'
          ' · kursimi i baterisë: ${switch (phone['saver']) {
            true => 'ndezur',
            false => 'fikur',
            _ => '–',
          }}',
      'Kartat: ${_line([for (final (t, card) in _seen)
        if (card) t], beat)}',
      'Qielli: ${_line([for (final (t, card) in _seen)
        if (!card) t], beat)}',
    ].join('\n');
  }

  static String _line(List<FrameTiming> frames, double beat) {
    if (frames.length < 2) return '–';
    var skipped = 0, build = 0, draw = 0;
    int? before;
    final builds = <int>[], draws = <int>[];
    for (final t in frames) {
      final at = t.timestampInMicroseconds(ui.FramePhase.vsyncStart);
      final gap = before == null ? 0 : at - before;
      before = at;
      // a longer gap is a pause in which nothing moved
      if (gap > beat * 1.5 && gap < 120000) skipped += (gap / beat).round() - 1;
      final b = t.buildDuration.inMicroseconds, d = t.rasterDuration.inMicroseconds;
      builds.add(b);
      draws.add(d);
      build = math.max(build, b);
      draw = math.max(draw, d);
    }
    String ms(num v) => (v / 1000).toStringAsFixed(1);
    int middle(List<int> l) => (l..sort())[l.length ~/ 2];
    return '${frames.length} korniza, $skipped të humbura · ndërtimi ${ms(middle(builds))} (më së shumti ${ms(build)}) ms'
        ' · vizatimi ${ms(middle(draws))} (më së shumti ${ms(draw)}) ms';
  }
}
