import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'text.dart';

/// Supported home-screen tap dhikr modes.
enum DhikrMode {
  /// Classic post-prayer Tesbih: 33× SubhanAllah → 33× Elhamdulilah → 33× Allahu Ekber → 1× La ilahe il-lAllah (100).
  tesbih('Tesbih'),

  /// Estagfirullah in 33-bead cycles.
  istighfar('Estagfirullah'),

  /// Salavat in 33-bead cycles.
  salavat('Salavat'),

  /// Unlimited free counter.
  free('Dhikër');

  const DhikrMode(this.shortName);

  final String shortName;

  DhikrMode get next => DhikrMode.values[(index + 1) % DhikrMode.values.length];
}

/// Milestone reached on a dhikr tap.
enum DhikrMilestone { none, cycle33, complete100 }

/// Immutable snapshot of the current dhikr state.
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
  /// - [DhikrMode.free]: 0..∞
  final int count;

  /// Total dhikr taps recorded today (auto-resets at Kosovo midnight).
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
  };

  /// Number shown for the active phrase/cycle.
  int get displayCount => switch (mode) {
    DhikrMode.tesbih => switch (count) {
      0 => 0,
      <= 33 => count,
      <= 66 => count - 33,
      <= 99 => count - 66,
      _ => 100,
    },
    DhikrMode.istighfar || DhikrMode.salavat => count,
    DhikrMode.free => count,
  };

  /// Target denominator for the active cycle, or null for free mode / 100th completion.
  int? get cycleTarget => switch (mode) {
    DhikrMode.tesbih => count >= 100 ? null : 33,
    DhikrMode.istighfar || DhikrMode.salavat => 33,
    DhikrMode.free => null,
  };

  /// Normalized progress (0..1) for the pill's hairline bar.
  double get progress => switch (mode) {
    DhikrMode.tesbih => count >= 100 ? 1.0 : (displayCount / 33.0).clamp(0.0, 1.0),
    DhikrMode.istighfar || DhikrMode.salavat => (count / 33.0).clamp(0.0, 1.0),
    DhikrMode.free => count == 0 ? 0.0 : (((count - 1) % 33 + 1) / 33.0).clamp(0.0, 1.0),
  };

  /// Computes the next snapshot after a single dhikr tap.
  DhikrSnapshot incremented() {
    final int nextCount;
    final DhikrMilestone hit;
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
      dailyTotal: dailyTotal + 1,
      revision: revision + 1,
      milestone: hit,
    );
  }
}

/// Serene frosted-glass Dhikr pill floating above the lakeside horizon.
///
/// Appears effortlessly on empty-screen taps, pulses softly per bead, glows warm gold on
/// 33/66/99/100 milestones, and melts away cleanly after ~4.2s of stillness.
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
    final showDaily = snap.dailyTotal > snap.displayCount && snap.dailyTotal > 0;
    final gold = _goldGlow || snap.milestone == DhikrMilestone.complete100;

    final borderColor = gold ? const Color(0xAAF5D27E) : const Color(0x3DFFFFFF);
    final fillColor = gold ? const Color(0x30F5D27E) : const Color(0x22FFFFFF);
    final dotColor = gold ? const Color(0xFFFFE29A) : const Color(0xD8FFFFFF);
    final barColor = gold ? const Color(0xE8F5D27E) : const Color(0x99FFFFFF);

    return IgnorePointer(
      ignoring: !_visible,
      child: AnimatedOpacity(
        opacity: _visible ? 1.0 : 0.0,
        duration: _visible ? const Duration(milliseconds: 220) : const Duration(milliseconds: 420),
        curve: _visible ? Curves.easeOutCubic : Curves.easeInOutCubic,
        child: AnimatedSlide(
          offset: _visible ? Offset.zero : const Offset(0, 0.22),
          duration: _visible ? const Duration(milliseconds: 240) : const Duration(milliseconds: 380),
          curve: Curves.easeOutCubic,
          child: Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: AnimatedBuilder(
              animation: _pulse,
              builder: (context, child) {
                // Smooth quick bead-tap micro-bump: 1.0 -> 1.032 -> 1.0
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
                                  if (showDaily) ...[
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
