import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../logic/prayer.dart';
import 'colors.dart' show SkyPalette, skyPalettes;
import 'sky.dart' show SkyClock;
import 'text.dart';

/// Supported home-screen tap dhikr & Umrah ritual modes.
enum DhikrMode {
  /// Classic post-prayer Tesbih: 33× SubhanAllah → 33× Elhamdulilah → 33× Allahu Ekber → 1× La ilahe il-lAllah (100).
  tesbih('Tesbih'),

  /// Estagfirullah in 33-bead cycles.
  istighfar('Estagfirullah'),

  /// Salavat in 33-bead cycles.
  salavat('Salavat'),

  /// Unlimited free counter.
  free('Dhikër'),

  /// Umrah Tawaf: 7 rounds around the Kaaba (with 2s anti-double-tap guard & persistent visibility).
  tawaf('Tavafi'),

  /// Umrah Sa'i: 7 laps between Safa & Marwa (with direction hint, 2s guard & persistent visibility).
  sai('Saji');

  const DhikrMode(this.shortName);

  final String shortName;

  /// True for Tawaf & Sa'i (7-round Umrah rituals with 2s anti-accidental-tap guard).
  bool get isRitual => this == DhikrMode.tawaf || this == DhikrMode.sai;

  DhikrMode get next => DhikrMode.values[(index + 1) % DhikrMode.values.length];
}

/// Milestone reached on a dhikr or ritual tap.
enum DhikrMilestone { none, cycle33, complete100 }

/// Immutable snapshot of the current dhikr / ritual state.
class DhikrSnapshot {
  const DhikrSnapshot({
    required this.mode,
    required this.count,
    required this.dailyTotal,
    required this.revision,
    required this.milestone,
    this.wasReset = false,
  });

  final DhikrMode mode;

  /// Current count in the active mode:
  /// - [DhikrMode.tesbih]: 0..100 (wraps to 1 after 100)
  /// - [DhikrMode.istighfar] / [DhikrMode.salavat]: 0..33 (wraps to 1 after 33)
  /// - [DhikrMode.tawaf] / [DhikrMode.sai]: 0..7 (wraps to 1 after 7)
  /// - [DhikrMode.free]: 0..∞
  final int count;

  /// Total dhikr taps recorded today (auto-resets at local midnight).
  final int dailyTotal;

  /// Monotonically increasing revision on every tap/switch/reset (drives visibility & pulse).
  final int revision;

  /// Milestone triggered by the most recent tap.
  final DhikrMilestone milestone;

  /// True immediately after a manual reset.
  final bool wasReset;

  /// Active phrase label displayed in the pill.
  String get phrase => switch (mode) {
    DhikrMode.tesbih => switch (count) {
      <= 33 => 'SubhanAllah',
      <= 66 => 'Elhamdulilah',
      <= 99 => 'Allahu Ekber',
      _ => 'La ilahe il-lAllah',
    },
    DhikrMode.istighfar => 'Estagfirullah',
    DhikrMode.salavat => 'Salavat',
    DhikrMode.free => 'Dhikër',
    DhikrMode.tawaf => 'Tavafi',
    DhikrMode.sai => 'Saji',
  };

  /// Direction hint shown during Sa'i (odd rounds: Safa → Merve, even rounds: Merve → Safa).
  String? get directionHint {
    if (mode != DhikrMode.sai) return null;
    if (count == 0) return 'Safa → Merve';
    return count.isOdd ? 'Safa → Merve' : 'Merve → Safa';
  }

  /// True while actively walking through Tawaf or Sa'i (rounds 1..6), keeping the pill softly visible.
  bool get keepSoftlyVisible => mode.isRitual && count > 0 && count < 7;

  /// Number shown for the active phrase/cycle.
  int get displayCount => switch (mode) {
    DhikrMode.tesbih => switch (count) {
      0 => 0,
      <= 33 => count,
      <= 66 => count - 33,
      <= 99 => count - 66,
      _ => 100,
    },
    DhikrMode.istighfar || DhikrMode.salavat || DhikrMode.tawaf || DhikrMode.sai => count,
    DhikrMode.free => count,
  };

  /// Target denominator for the active cycle, or null for free mode / 100th completion.
  int? get cycleTarget => switch (mode) {
    DhikrMode.tesbih => count >= 100 ? null : 33,
    DhikrMode.istighfar || DhikrMode.salavat => 33,
    DhikrMode.tawaf || DhikrMode.sai => 7,
    DhikrMode.free => null,
  };

  /// Normalized progress (0..1) for the pill's hairline bar.
  double get progress => switch (mode) {
    DhikrMode.tesbih => count >= 100 ? 1.0 : (displayCount / 33.0).clamp(0.0, 1.0),
    DhikrMode.istighfar || DhikrMode.salavat => (count / 33.0).clamp(0.0, 1.0),
    DhikrMode.tawaf || DhikrMode.sai => (count / 7.0).clamp(0.0, 1.0),
    DhikrMode.free => count == 0 ? 0.0 : (((count - 1) % 33 + 1) / 33.0).clamp(0.0, 1.0),
  };

  /// Computes the next snapshot after a single tap.
  DhikrSnapshot incremented() {
    final int nextCount;
    final DhikrMilestone hit;
    final int nextDaily = mode.isRitual ? dailyTotal : dailyTotal + 1;
    switch (mode) {
      case DhikrMode.tesbih:
        nextCount = count >= 100 ? 1 : count + 1;
        hit = nextCount == 100
            ? DhikrMilestone.complete100
            : (nextCount == 33 || nextCount == 66 || nextCount == 99)
            ? DhikrMilestone.cycle33
            : DhikrMilestone.none;
      case DhikrMode.istighfar:
      case DhikrMode.salavat:
        nextCount = count >= 33 ? 1 : count + 1;
        hit = nextCount == 33 ? DhikrMilestone.cycle33 : DhikrMilestone.none;
      case DhikrMode.tawaf:
      case DhikrMode.sai:
        nextCount = count >= 7 ? 1 : count + 1;
        hit = nextCount == 7 ? DhikrMilestone.complete100 : DhikrMilestone.none;
      case DhikrMode.free:
        nextCount = count + 1;
        hit = (nextCount % 100 == 0)
            ? DhikrMilestone.complete100
            : (nextCount % 33 == 0)
            ? DhikrMilestone.cycle33
            : DhikrMilestone.none;
    }
    return DhikrSnapshot(
      mode: mode,
      count: nextCount,
      dailyTotal: nextDaily,
      revision: revision + 1,
      milestone: hit,
    );
  }
}

/// Serene frosted-glass Dhikr & Umrah Tawaf/Sa'i pill floating above the lakeside horizon.
///
/// Appears effortlessly on empty-screen taps, pulses softly per bead/round, glows warm gold on
/// 33/66/99/100 (or 7/7 Tawaf/Sa'i) milestones, stays softly visible while mid-Tawaf/Sa'i,
/// and melts away cleanly after ~4.2s of stillness otherwise.
class DhikrPill extends StatefulWidget {
  const DhikrPill({
    super.key,
    required this.state,
    required this.enabled,
    required this.haptics,
    required this.onSwitchMode,
    required this.onReset,
  });

  final ValueNotifier<DhikrSnapshot> state;
  final bool enabled;
  final bool haptics;
  final VoidCallback onSwitchMode;
  final VoidCallback onReset;

  @override
  State<DhikrPill> createState() => _DhikrPillState();
}

class _DhikrPillState extends State<DhikrPill> with TickerProviderStateMixin {
  static const Duration _idleHideDelay = Duration(milliseconds: 4200);
  static const Duration _goldGlowDuration = Duration(milliseconds: 950);

  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 170),
  );

  Timer? _hideTimer;
  Timer? _goldTimer;
  bool _visible = false;
  bool _goldGlow = false;
  int _lastRevision = 0;

  @override
  void initState() {
    super.initState();
    _lastRevision = widget.state.value.revision;
    widget.state.addListener(_onChanged);
  }

  @override
  void didUpdateWidget(DhikrPill old) {
    super.didUpdateWidget(old);
    if (old.state != widget.state) {
      old.state.removeListener(_onChanged);
      _lastRevision = widget.state.value.revision;
      widget.state.addListener(_onChanged);
    }
    if (!widget.enabled && _visible) {
      _hideTimer?.cancel();
      _goldTimer?.cancel();
      _visible = false;
      _goldGlow = false;
    }
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    _goldTimer?.cancel();
    widget.state.removeListener(_onChanged);
    _pulse.dispose();
    super.dispose();
  }

  void _onChanged() {
    final snap = widget.state.value;
    if (!widget.enabled || snap.revision == _lastRevision) return;
    _lastRevision = snap.revision;

    _hideTimer?.cancel();
    _hideTimer = Timer(_idleHideDelay, () {
      if (mounted) setState(() => _visible = false);
    });

    final isMilestone = snap.milestone != DhikrMilestone.none;
    if (isMilestone) {
      _goldTimer?.cancel();
      _goldGlow = true;
      _goldTimer = Timer(_goldGlowDuration, () {
        if (mounted) setState(() => _goldGlow = false);
      });
    } else if (snap.wasReset) {
      _goldTimer?.cancel();
      _goldGlow = false;
    }

    _pulse.forward(from: 0.0);
    if (!_visible) {
      setState(() => _visible = true);
    } else {
      setState(() {});
    }
  }

  void _handleTapPill() {
    if (widget.haptics) HapticFeedback.selectionClick();
    widget.onSwitchMode();
  }

  void _handleLongPressPill() {
    if (widget.haptics) HapticFeedback.mediumImpact();
    widget.onReset();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return const SizedBox.shrink();
    final snap = widget.state.value;
    final dirHint = snap.directionHint;
    final showDaily = !snap.mode.isRitual && snap.dailyTotal > snap.displayCount && snap.dailyTotal > 0;
    final gold = _goldGlow || snap.milestone == DhikrMilestone.complete100;

    final staySoft = snap.keepSoftlyVisible;
    final targetOpacity = _visible ? 1.0 : (staySoft ? 0.72 : 0.0);
    final interactive = _visible || staySoft;

    final borderColor = gold ? const Color(0xAAF5D27E) : const Color(0x3DFFFFFF);
    final fillColor = gold ? const Color(0x30F5D27E) : const Color(0x22FFFFFF);
    final dotColor = gold ? const Color(0xFFFFE29A) : const Color(0xD8FFFFFF);
    final barColor = gold ? const Color(0xE8F5D27E) : const Color(0x99FFFFFF);

    return IgnorePointer(
      ignoring: !interactive,
      child: AnimatedOpacity(
        opacity: targetOpacity,
        duration: _visible ? const Duration(milliseconds: 220) : const Duration(milliseconds: 420),
        curve: _visible ? Curves.easeOutCubic : Curves.easeInOutCubic,
        child: AnimatedSlide(
          offset: interactive ? Offset.zero : const Offset(0, 0.22),
          duration: _visible ? const Duration(milliseconds: 240) : const Duration(milliseconds: 380),
          curve: Curves.easeOutCubic,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: AnimatedBuilder(
              animation: _pulse,
              builder: (context, child) {
                final p = _pulse.value;
                final bump = p < 0.35 ? (p / 0.35) : (1.0 - (p - 0.35) / 0.65);
                final scale = 1.0 + bump.clamp(0.0, 1.0) * (gold ? 0.042 : 0.026);
                return Transform.scale(scale: scale, child: child);
              },
              child: Semantics(
                button: true,
                label: '${snap.phrase}, ${snap.displayCount}',
                hint: 'Prek për të ndërruar dhikrin, mbaj shtypur për zero',
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _handleTapPill,
                  onLongPress: _handleLongPressPill,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 260),
                      curve: Curves.easeOut,
                      decoration: BoxDecoration(
                        color: const Color(0x240A0E1E),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 260),
                        curve: Curves.easeOut,
                        decoration: BoxDecoration(
                          color: fillColor,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: borderColor, width: gold ? 1.2 : 1.0),
                        ),
                        child: Stack(
                          children: [
                            Padding(
                              padding: const EdgeInsets.fromLTRB(14, 7, 14, 9),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  AnimatedContainer(
                                    duration: const Duration(milliseconds: 260),
                                    width: 5.5,
                                    height: 5.5,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: dotColor,
                                      boxShadow: gold
                                          ? const [BoxShadow(color: Color(0x99F5D27E), blurRadius: 6, spreadRadius: 1)]
                                          : null,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  AnimatedSwitcher(
                                    duration: const Duration(milliseconds: 180),
                                    child: Text(
                                      snap.phrase,
                                      key: ValueKey(snap.phrase),
                                      style: vt(
                                        13,
                                        600,
                                        color: gold ? const Color(0xFFFFF3D1) : const Color(0xEBFFFFFF),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  AnimatedSwitcher(
                                    duration: const Duration(milliseconds: 130),
                                    transitionBuilder: (child, anim) => FadeTransition(
                                      opacity: anim,
                                      child: SlideTransition(
                                        position: Tween<Offset>(
                                          begin: const Offset(0, 0.24),
                                          end: Offset.zero,
                                        ).animate(CurvedAnimation(parent: anim, curve: Curves.easeOutCubic)),
                                        child: child,
                                      ),
                                    ),
                                    child: Text(
                                      '${snap.displayCount}',
                                      key: ValueKey('${snap.mode.name}-${snap.displayCount}'),
                                      style: vt(
                                        13.5,
                                        800,
                                        color: gold ? const Color(0xFFFFE6A8) : Colors.white,
                                      ),
                                    ),
                                  ),
                                  if (snap.cycleTarget != null)
                                    Text(
                                      '/${snap.cycleTarget}',
                                      style: vt(
                                        11.5,
                                        600,
                                        color: const Color(0x99FFFFFF),
                                      ),
                                    ),
                                  if (dirHint != null) ...[
                                    Container(
                                      margin: const EdgeInsets.symmetric(horizontal: 9),
                                      width: 1,
                                      height: 11,
                                      color: const Color(0x38FFFFFF),
                                    ),
                                    Text(
                                      dirHint,
                                      style: vt(
                                        11.5,
                                        650,
                                        color: gold ? const Color(0xFFFFE6A8) : const Color(0xC7FFFFFF),
                                      ),
                                    ),
                                  ] else if (showDaily) ...[
                                    Container(
                                      margin: const EdgeInsets.symmetric(horizontal: 9),
                                      width: 1,
                                      height: 11,
                                      color: const Color(0x38FFFFFF),
                                    ),
                                    Text(
                                      'Sot ${snap.dailyTotal}',
                                      style: vt(
                                        11.5,
                                        500,
                                        color: const Color(0x9EFFFFFF),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            // Whisper-thin luminous progress line along the bottom curve
                            Positioned(
                              left: 12,
                              right: 12,
                              bottom: 0,
                              child: SizedBox(
                                height: 2.0,
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(2),
                                  child: Align(
                                    alignment: Alignment.centerLeft,
                                    child: TweenAnimationBuilder<double>(
                                      tween: Tween<double>(end: snap.progress),
                                      duration: const Duration(milliseconds: 190),
                                      curve: Curves.easeOutCubic,
                                      builder: (context, value, _) => FractionallySizedBox(
                                        widthFactor: value.clamp(0.0, 1.0),
                                        heightFactor: 1.0,
                                        child: ColoredBox(color: barColor),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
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

class _DhikrWaterRipple {
  const _DhikrWaterRipple({
    required this.center,
    required this.spawnTime,
    required this.duration,
    required this.startRadius,
    required this.maxRadius,
    required this.milestone,
  });

  final Offset center;
  final double spawnTime;
  final double duration;
  final double startRadius;
  final double maxRadius;
  final DhikrMilestone milestone;
}

/// Serene, subtle liquid-water ripples spawned at the fingertip on every home-screen dhikr tap.
///
/// Zero idle frame cost: holds [SkyClock.shared] only while at least one ripple is expanding,
/// and releases immediately once the last ripple finishes dissolving.
class DhikrWaterRipples extends ChangeNotifier {
  DhikrWaterRipples._();

  static final DhikrWaterRipples shared = DhikrWaterRipples._();

  static const int _maxRipples = 10;

  final List<_DhikrWaterRipple> _ripples = [];
  bool _clockHeld = false;

  /// Whether any water ripple is currently expanding.
  bool get hasActive => _ripples.isNotEmpty;

  /// Active ripple count (exposed for tests).
  int get activeCount => _ripples.length;

  void _ensureClock() {
    if (_clockHeld) return;
    _clockHeld = true;
    SkyClock.shared.hold(this);
    SkyClock.shared.addListener(_onTick);
  }

  void _releaseClock() {
    if (!_clockHeld) return;
    _clockHeld = false;
    SkyClock.shared.removeListener(_onTick);
    SkyClock.shared.release(this);
  }

  void _onTick() {
    final t = SkyClock.shared.seconds;
    _ripples.removeWhere((r) => t - r.spawnTime > r.duration + 0.36);
    if (_ripples.isEmpty) {
      _releaseClock();
    }
    notifyListeners();
  }

  /// Spawns a subtle concentric water ripple at [pos] for a dhikr tap.
  void spawn(Offset pos, {DhikrMilestone milestone = DhikrMilestone.none}) {
    final t = SkyClock.shared.seconds;
    final (duration, startR, maxR) = switch (milestone) {
      DhikrMilestone.complete100 => (1.85, 6.0, 114.0),
      DhikrMilestone.cycle33 => (1.60, 5.5, 90.0),
      DhikrMilestone.none => (1.35, 5.0, 68.0),
    };
    if (_ripples.length >= _maxRipples) {
      _ripples.removeAt(0);
    }
    _ripples.add(
      _DhikrWaterRipple(
        center: pos,
        spawnTime: t,
        duration: duration,
        startRadius: startR,
        maxRadius: maxR,
        milestone: milestone,
      ),
    );
    _ensureClock();
    notifyListeners();
  }

  /// Clears all active ripples and releases [SkyClock.shared] immediately (e.g. app pause/dispose).
  void clear() {
    final had = _ripples.isNotEmpty || _clockHeld;
    _ripples.clear();
    _releaseClock();
    if (had) notifyListeners();
  }

  /// Derives serene liquid-surface crest & refraction colors matching the live sky phase.
  static ({Color crest, Color shimmer, Color core}) paletteFor(
    SkyPhase phase, {
    bool dark = false,
    bool gold = false,
  }) {
    if (gold) {
      const crest = Color(0xFFFFF3D1);
      const shimmer = Color(0xFFF5D27E);
      const core = Color(0xFFFFF8E6);
      if (dark) {
        return (
          crest: Color.lerp(crest, const Color(0xFF1A1E28), 0.10)!,
          shimmer: Color.lerp(shimmer, const Color(0xFF1A1E28), 0.14)!,
          core: core,
        );
      }
      return (crest: crest, shimmer: shimmer, core: core);
    }

    final SkyPalette? pal = skyPalettes[phase];
    final stars = pal?.stars ?? 0.5;

    final Color crest;
    final Color shimmer;
    final Color core;
    if (stars >= 0.65) {
      crest = const Color(0xFFCDE2FC);
      shimmer = const Color(0xFF88B4E8);
      core = const Color(0xFFEBF4FF);
    } else if (stars >= 0.12 || phase == SkyPhase.dawn || phase == SkyPhase.dusk) {
      final sunTint = pal?.sun ?? const Color(0xFFFFD8B0);
      crest = Color.lerp(const Color(0xFFFFE6CC), sunTint, 0.22)!;
      shimmer = const Color(0xFFE6B48E);
      core = const Color(0xFFFFF5E8);
    } else {
      crest = const Color(0xFFFFFFFF);
      shimmer = const Color(0xFFCBE6F8);
      core = const Color(0xFFFFFFFF);
    }

    if (dark) {
      return (
        crest: Color.lerp(crest, const Color(0xFF0E1622), 0.12)!,
        shimmer: Color.lerp(shimmer, const Color(0xFF0E1622), 0.15)!,
        core: Color.lerp(core, const Color(0xFFDCE8F6), 0.10)!,
      );
    }
    return (crest: crest, shimmer: shimmer, core: core);
  }

  /// Paints all active dhikr water ripples with subtle crest/trough liquid refraction.
  void paint(Canvas canvas, Size size, double t, SkyPhase phase, {bool dark = false}) {
    _ripples.removeWhere((r) => t - r.spawnTime > r.duration + 0.36);
    if (_ripples.isEmpty) return;

    final baseColors = paletteFor(phase, dark: dark);
    ({Color crest, Color shimmer, Color core})? goldColors;

    for (final r in _ripples) {
      final dt = t - r.spawnTime;
      if (dt < 0) continue;

      final isMilestone = r.milestone != DhikrMilestone.none;
      final isComplete = r.milestone == DhikrMilestone.complete100;
      final colors = isMilestone ? (goldColors ??= paletteFor(phase, dark: dark, gold: true)) : baseColors;

      const sheenDur = 0.36;
      if (dt < sheenDur) {
        final sp = (dt / sheenDur).clamp(0.0, 1.0);
        final se = 1.0 - math.pow(1.0 - sp, 2.2);
        final sheenR = 4.0 + se * (isMilestone ? 18.0 : 13.0);
        final sheenA = math.pow(1.0 - sp, 1.7) * (isComplete ? 0.16 : isMilestone ? 0.13 : 0.10);
        if (sheenA > 0.003) {
          final sheenPaint = Paint()
            ..shader = ui.Gradient.radial(
              r.center,
              sheenR,
              [
                colors.core.withValues(alpha: sheenA),
                colors.shimmer.withValues(alpha: sheenA * 0.35),
                colors.shimmer.withValues(alpha: 0.0),
              ],
              const [0.0, 0.5, 1.0],
            );
          canvas.drawCircle(r.center, sheenR, sheenPaint);
        }
      }

      final ringCount = isMilestone ? 3 : 2;
      const delays = [0.0, 0.17, 0.33];
      const radiusScales = [1.0, 0.74, 0.52];
      const alphaWeights = [1.0, 0.56, 0.36];
      final basePeakAlpha = isComplete ? 0.38 : (isMilestone ? 0.34 : 0.28);

      for (var i = 0; i < ringCount; i++) {
        final rDt = dt - delays[i];
        if (rDt <= 0) continue;
        final ringDur = r.duration * (1.0 - i * 0.07);
        if (rDt > ringDur) continue;

        final p = (rDt / ringDur).clamp(0.0, 1.0);
        final eased = 1.0 - math.pow(1.0 - p, 2.75);
        final radius = r.startRadius + eased * (r.maxRadius - r.startRadius) * radiusScales[i];

        final fadeIn = p < 0.09 ? p / 0.09 : 1.0;
        final fadeOut = math.pow(1.0 - p, 1.85);
        final ringAlpha = (fadeIn * fadeOut * basePeakAlpha * alphaWeights[i]).clamp(0.0, 1.0);
        if (ringAlpha <= 0.004 || radius <= 1.0) continue;

        final strokeW = (isComplete ? 1.45 : 1.25) * (1.0 - p * 0.62) * (1.0 - i * 0.18);

        final haloPaint = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = strokeW + 2.6
          ..color = colors.shimmer.withValues(alpha: ringAlpha * 0.18);
        canvas.drawCircle(r.center, radius, haloPaint);

        final troughR = radius - strokeW * 1.15;
        if (troughR > 1.0) {
          final troughPaint = Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = math.max(0.5, strokeW * 0.65)
            ..color = const Color(0xFF040A14).withValues(alpha: ringAlpha * 0.14);
          canvas.drawCircle(r.center, troughR, troughPaint);
        }

        final rect = Rect.fromCircle(center: r.center, radius: radius);
        final crestPaint = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = strokeW
          ..shader = ui.Gradient.linear(
            rect.topLeft,
            rect.bottomRight,
            [
              colors.crest.withValues(alpha: ringAlpha),
              colors.shimmer.withValues(alpha: ringAlpha * 0.42),
              colors.crest.withValues(alpha: ringAlpha * 0.68),
            ],
            const [0.0, 0.52, 1.0],
          );
        canvas.drawCircle(r.center, radius, crestPaint);
      }
    }
  }
}

/// CustomPainter for [DhikrWaterRipples] that repaints only while a dhikr tap ripple is active.
class DhikrWaterRipplePainter extends CustomPainter {
  DhikrWaterRipplePainter({required this.phase, required this.dark}) : super(repaint: DhikrWaterRipples.shared);

  final SkyPhase phase;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    if (!DhikrWaterRipples.shared.hasActive) return;
    DhikrWaterRipples.shared.paint(canvas, size, SkyClock.shared.seconds, phase, dark: dark);
  }

  @override
  bool shouldRepaint(DhikrWaterRipplePainter old) => old.phase != phase || old.dark != dark;
}
