import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../logic/format.dart';
import '../logic/prayer.dart' show PrayerKey;
import '../state/app_controller.dart';
import '../state/notification_service.dart';
import 'bakes.dart';
import 'bare_sky.dart';
import 'colors.dart';
import 'finger.dart';
import 'glass.dart';
import 'haptics.dart';
import 'month_view.dart';
import 'muhasebe.dart';
import 'muhasebe_windows.dart';
import 'next_card.dart';
import 'pond.dart';
import 'pulse.dart';
import 'settings.dart';
import 'sheet.dart';
import 'sky.dart';
import 'svg_icon.dart';
import 'text.dart';
import 'tree_interaction.dart';
import 'today_view.dart';
import 'suret.dart';
import 'umrah_guide.dart';
import 'warm_up.dart';
import 'widgets.dart';

const double _wideBreakpoint = 900;
const double _maxContentWidth = 1120;

class HomePage extends StatefulWidget {
  const HomePage({super.key, required this.controller, this.skyMotion = true});

  final AppController controller;

  /// Whether the sky moves (tests turn it off, so the screen can settle).
  final bool skyMotion;

  @override
  State<HomePage> createState() => _HomePageState();
}

enum _Drag { none, ignored, sheet }

class _HomePageState extends State<HomePage> with WidgetsBindingObserver, TickerProviderStateMixin {
  final SkyClock _sky = SkyClock.shared;

  /// How far the prayer-times sheet of the full-screen sky is open, 0–1.
  late final AnimationController _sheet = AnimationController(vsync: this)..addListener(_sheetMoved);

  /// Whether any of the sheet shows (open, or on its way). Only the few things that change with it listen, so
  /// a swipe never builds the screen again: its frames only move what is already there.
  final ValueNotifier<bool> _sheetShown = ValueNotifier(false);

  /// The sky blurred once, for the pills that lie on it.
  final FrostHost _frost = FrostHost();

  /// How far the month is down over the sky, 0–1 (a phone).
  late final AnimationController _month = AnimationController(
    vsync: this,
    value: widget.controller.view == HomeView.month ? 1 : 0,
  )..addStatusListener(_monthMoved);

  final SnapshotController _monthShot = SnapshotController();

  /// How far everything on the sky is gone, while a finger holds the view (see [BareSky]).
  late final AnimationController _bare = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 320),
    reverseDuration: const Duration(milliseconds: 240),
  );
  late final Animation<double> _bareEased = CurvedAnimation(parent: _bare, curve: Curves.easeInOut);

  void _holdView(bool on) {
    if (on) Haptics.light();
    if (MediaQuery.disableAnimationsOf(context)) {
      _bare.value = on ? 1 : 0;
    } else {
      on ? _bare.forward() : _bare.reverse();
    }
  }

  /// Whether the month is open, or on its way to be.
  late bool _monthOpen = _month.value > 0;

  /// How tall the sheet is on the screen, so it follows the finger exactly.
  double _sheetSize = 380;

  /// While a finger drags the sheet, the sheet is put where the finger is on every frame of the screen (not on
  /// every touch, which come out of step with the frames; see [FingerTrack]).
  late final _follow = createTicker(_followFinger);
  final FingerTrack _finger = FingerTrack();

  /// Where the sheet and the finger were when the drag began.
  double _dragFromValue = 0;
  double _dragFromY = 0;

  /// Whether the app is in front (the sky's clock stops while it is not).
  bool _resumed = true;

  /// Whether a moving sky is on the screen (not while the app is out of sight, not when the living sky is off).
  bool _living = false;

  /// Runs the sky's clock while the sky is seen, and rests it while something slides over it or covers it.
  void _syncSky([bool? living]) {
    if (living != null) _living = living;
    final want = _living && !SkyRest.shared.resting;
    if (want == _sky.isHeldBy(this)) return;
    if (SchedulerBinding.instance.schedulerPhase != SchedulerPhase.persistentCallbacks) {
      want ? _sky.hold(this) : _sky.release(this);
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _syncSky();
    });
  }

  void _restMoved() {
    _frost.rest.allowSnapshotting = SkyRest.shared.resting && widget.skyMotion;
    _syncSky();
  }

  void _sheetMoved() => _sheetShown.value = _sheet.value > 0;

  /// Each change of layout gets a key of its own, so going back to a layout that is still fading out
  /// (a quick tap back and forth) never puts two pages with the same key on the screen.
  String? _layout;
  int _switches = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    Bakes.shared.listen();
    widget.controller.start();
    SkyRest.shared.addListener(_restMoved);
    if (_monthOpen) SkyRest.shared.set(_month, true);
    _openAsked();
  }

  /// A tap on Muhasebe's reminder opens it, once the sky is on the screen.
  Future<void> _openAsked() async {
    if (!widget.controller.on(Feature.muhasebe)) return;
    if (await NotificationService.takeOpen() != 'muhasebe') return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) showMuhasebe(context, widget.controller);
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  @override
  void didUpdateWidget(HomePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.stop();
      widget.controller.start();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.controller.stop();
    TreeInteraction.shared.clear();
    Pond.shared.clear();
    _sky.release(this);
    SkyRest.shared
      ..removeListener(_restMoved)
      ..set(_month, false)
      ..set(_sheet, false);
    _month.dispose();
    _monthShot.dispose();
    _bare.dispose();
    _frost.dispose();
    _follow.dispose();
    _sheet.dispose();
    _sheetShown.dispose();
    super.dispose();
  }

  /// Stop ticking while the app is out of sight, and catch up as soon as it comes back.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      Bakes.shared.rush();
      widget.controller.start();
      if (!_resumed) setState(() => _resumed = true);
      _openAsked();
    } else if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      widget.controller.stop();
      TreeInteraction.shared.clear();
      Pond.shared.clear();
      _sky.release(this);
      _bare.value = 0;
      if (_resumed) setState(() => _resumed = false);
    }
  }

  void _haptic() => Haptics.tick();

  // ---------- Swiping the prayer times up over the full-screen sky ----------

  _Drag _drag = _Drag.none;
  bool _edgeDrag = false;

  /// A swipe that starts down at the bottom edge — the phone's own home gesture — doesn't open the sheet, so going
  /// to the home screen doesn't pull up the times by accident.
  void _downVertical(DragDownDetails d) {
    final mq = MediaQuery.of(context);
    final bottom = math.max(mq.systemGestureInsets.bottom, mq.padding.bottom) + 28;
    _edgeDrag = _sheet.value == 0 && d.globalPosition.dy > mq.size.height - bottom;
    _drag = _Drag.none;
  }

  void _startVerticalDrag(DragStartDetails d) => _finger.start(d.sourceTimeStamp, d.globalPosition.dy);

  void _updateVerticalDrag(DragUpdateDetails d) {
    final dy = d.primaryDelta!;
    if (_drag == _Drag.none) {
      // the first movement decides: up (or an open sheet) moves the sheet; a swipe down on the sky does nothing
      final sheet = _sheet.value > 0 || _sheet.isAnimating || dy < 0;
      _drag = sheet && !_edgeDrag ? _Drag.sheet : _Drag.ignored;
      if (_drag == _Drag.sheet) {
        // caught on its way: it goes on from where it is now
        _sheet.stop();
        _dragFromValue = _sheet.value;
        _dragFromY = d.globalPosition.dy - dy;
        if (!_follow.isActive) _follow.start();
        SkyRest.shared.set(_sheet, true);
      }
    }
    if (_drag == _Drag.sheet) _finger.add(d.sourceTimeStamp, d.globalPosition.dy);
  }

  /// How far open the sheet is with the finger at [y].
  double _openAt(double y) => (_dragFromValue - (y - _dragFromY) / _sheetSize).clamp(0.0, 1.0);

  /// On each frame of a drag: the sheet goes where the finger is for that frame.
  void _followFinger(Duration _) {
    final y = _finger.at(WidgetsBinding.instance.currentSystemFrameTimeStamp);
    if (y == null) return;
    final v = _openAt(y);
    if (v != _sheet.value) _sheet.value = v;
  }

  /// A flick decides; otherwise it goes to whichever side is nearer (where the finger let go, not where the
  /// last frame showed it). The spring starts from where the sheet is on the screen, so nothing jumps.
  void _endVerticalDrag(DragEndDetails d) {
    final vy = d.velocity.pixelsPerSecond.dy;
    if (_drag == _Drag.sheet) {
      _follow.stop();
      final last = _finger.last;
      final at = last == null ? _sheet.value : _openAt(last);
      final open = vy.abs() > 300 ? vy < 0 : at > .4;
      _settleSheet(open, velocity: -vy / _sheetSize);
    }
    _drag = _Drag.none;
    _edgeDrag = false;
  }

  void _cancelVerticalDrag() {
    if (_drag == _Drag.sheet) {
      _follow.stop();
      _settleSheet(_sheet.value > .4);
    }
    _drag = _Drag.none;
    _edgeDrag = false;
  }

  /// A tap on the date opens the month of the day shown.
  void _openMonth() {
    _haptic();
    final c = widget.controller;
    // the month of the day shown
    c.select(c.selected);
    c.setView(HomeView.month);
  }

  /// Springs the sheet open or shut.
  void _settleSheet(bool open, {double velocity = 0}) {
    final target = open ? 1.0 : 0.0;
    void rested() {
      if (mounted && !_sheet.isAnimating && !_follow.isActive) SkyRest.shared.set(_sheet, false);
    }

    if (_sheet.value == target && !_sheet.isAnimating) return rested();
    SkyRest.shared.set(_sheet, true);
    _sheet.animateWith(slide(_sheet.value, target, velocity: velocity)).whenCompleteOrCancel(rested);
  }

  // ---------- The month ----------

  void _monthMoved(AnimationStatus status) {
    if (!status.isDismissed && !status.isCompleted) return;
    _monthShot.allowSnapshotting = false;
    // it covers the sky, or is gone: what can't be seen is not drawn
    if (status.isDismissed) SkyRest.shared.set(_month, false);
    if (mounted) setState(() {});
  }

  /// Brings the month down over the sky, or takes it up again. It is built on this frame and moves from the next, so
  /// the time that takes is not seen in the slide.
  void _moveMonth(bool open) {
    if (open == _monthOpen) return;
    _monthOpen = open;
    final instant = MediaQuery.disableAnimationsOf(context);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      SkyRest.shared.set(_month, true);
      final to = _monthOpen ? 1.0 : 0.0;
      if (instant) {
        _month.value = to;
      } else {
        _monthShot.allowSnapshotting = true;
        final way = slide(_month.value, to, fresh: _monthOpen);
        _monthOpen ? _month.animateWith(way) : _month.animateBackWith(way);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () => c.stepDay(-1),
        const SingleActivator(LogicalKeyboardKey.arrowRight): () => c.stepDay(1),
      },
      child: Focus(
        autofocus: true,
        child: ListenableBuilder(listenable: c, builder: (context, _) => _page(context, c)),
      ),
    );
  }

  Widget _page(BuildContext context, AppController c) {
    final size = MediaQuery.sizeOf(context);
    final wide = size.width >= _wideBreakpoint;
    final colors = context.colors;
    final model = c.model;
    // on a phone, today is the sky itself; the times and the tips are swiped up over it, the date opens the month
    final fullSky = !wide && c.view == HomeView.today;
    // the sky moves whenever it is on the screen, under the prayer times too
    final live =
        widget.skyMotion &&
        !MediaQuery.disableAnimationsOf(context) &&
        c.on(Feature.skyLife) &&
        _resumed &&
        (_warm || wide);
    Haptics.enabled = c.on(Feature.haptics);
    _syncSky(live);
    final clock = live ? _sky : null;
    if (!fullSky && (_sheet.value != 0 || _sheet.isAnimating)) {
      // the sheet starts closed the next time the sky fills the screen
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _sheet.stop();
        _sheet.value = 0;
      });
    }

    // The status bar takes the page colour, or the top of the sky when the sky fills the screen.
    final lightIcons = fullSky || colors.dark;
    final overlay = SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: lightIcons ? Brightness.light : Brightness.dark,
      statusBarBrightness: lightIcons ? Brightness.dark : Brightness.light,
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarDividerColor: Colors.transparent,
      systemNavigationBarIconBrightness: lightIcons ? Brightness.light : Brightness.dark,
      systemNavigationBarContrastEnforced: false,
    );

    final header = _Header(controller: c, onSky: !wide, wide: wide);

    Widget body;
    String layout;
    if (wide) {
      layout = 'wide';
      body = Column(
        children: [
          header,
          Expanded(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: _maxContentWidth),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 400,
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.only(bottom: 24),
                          child: TodayPanel(controller: c, clock: clock),
                        ),
                      ),
                      const SizedBox(width: 32),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 16),
                          child: _MonthHost(controller: c, onPick: () {}),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    } else {
      layout = 'phone';
      _moveMonth(!fullSky);
      body = _phone(c, header, clock);
    }

    final instant = MediaQuery.disableAnimationsOf(context);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: overlay,
      child: FrostScope(
        host: _frost,
        child: Scaffold(
          backgroundColor: colors.bg,
          body: AnimatedSwitcher(
            duration: instant ? Duration.zero : const Duration(milliseconds: 340),
            layoutBuilder: (current, previous) => Stack(fit: StackFit.expand, children: [...previous, ?current]),
            child: Stack(
              key: ValueKey(_switchKey(layout)),
              fit: StackFit.expand,
              children: [
                if (wide) ColoredBox(color: colors.bg),
                if (wide) PageGlow(phase: model.phase),
                body,
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _switchKey(String layout) {
    if (layout != _layout) {
      _layout = layout;
      _switches++;
    }
    return '$layout-$_switches';
  }

  /// How far the month has been pulled up past its end, in pixels.
  double _overscroll = 0;

  /// The month's page, kept while it is away, so opening it doesn't build its two hundred numbers again.
  Widget? _monthKept;
  bool _monthKeptOpen = false;

  /// Whether the cards were built once, out of sight (see [WarmUp]).
  late bool _warm = !WarmUp.enabled || !widget.skyMotion;

  /// A phone: the sky, and the month that slides down over it.
  Widget _phone(AppController c, Widget header, SkyClock? clock) {
    final month = _monthOpen || _month.value > 0;
    if (month || _monthKeptOpen || (_monthKept == null && _warm && WarmUp.enabled)) {
      _monthKept = _monthPage(c, header);
      _monthKeptOpen = _monthOpen;
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        // under the sky, where it is painted and not seen
        if (!_warm)
          WarmUp(
            pages: [
              for (final f in CountdownFont.values)
                (_) => Text('0123456789:', style: vt(24, c.countdownWeight.toDouble()).copyWith(fontFamily: f.family)),
              for (final f in FontChoice.values)
                (_) => Text(f.label, style: vt(14, 700).copyWith(fontFamily: f.family)),
              (_) => settingsSheet(c),
              if (c.on(Feature.muhasebe)) (_) => muhasebeSheet(c),
              (_) => umrahGuideSheet(c),
              (_) => suretSheet(c, PrayerKey.asr),
              (_) => SkyTimesSheet(controller: c),
              (_) => _monthPage(c, header),
            ],
            onDone: () => setState(() => _warm = true),
          ),
        Offstage(
          // under the open month nothing of the sky is seen
          offstage: _monthOpen && _month.isCompleted,
          child: _fullSky(c, header, clock),
        ),
        if (_monthKept != null)
          Offstage(
            offstage: !month,
            child: Slide(
              moves: _month,
              from: -1,
              child: RepaintBoundary(child: _monthKept),
            ),
          ),
      ],
    );
  }

  /// The month on a phone: it slides down over the sky; pulling up past its end (or Back, or the bar at the
  /// bottom) returns.
  Widget _monthPage(AppController c, Widget header) {
    void back() {
      _haptic();
      c.setView(HomeView.today);
    }

    return PopScope(
      canPop: !_monthOpen,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _monthOpen) back();
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          FrostPage(color: context.colors.bg),
          // nothing goes through to the sky under it
          GestureDetector(behavior: HitTestBehavior.opaque, onTap: () {}, excludeFromSemantics: true),
          Column(
            children: [
              header,
              Expanded(
                child: NotificationListener<ScrollNotification>(
                  onNotification: (n) {
                    // pulling up past the end of the month goes back to the sky
                    if (n is OverscrollNotification && n.dragDetails != null && n.overscroll > 0) {
                      _overscroll += n.overscroll;
                      if (_overscroll > 80) {
                        _overscroll = -1e9;
                        back();
                      }
                    } else if (n is ScrollStartNotification) {
                      _overscroll = 0;
                    }
                    return false;
                  },
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
                    child: _MonthHost(controller: c, onPick: () => c.setView(HomeView.today)),
                  ),
                ),
              ),
              _MonthFooter(onBack: back, hint: c.on(Feature.hints)),
            ],
          ),
        ],
      ),
    );
  }

  /// The sky fills the screen with only the countdown; the day's times are swiped up from the bottom, and
  /// swiped down again (or a tap on the sky, or Back) to hide them. A tap on the date opens the month.
  Widget _fullSky(AppController c, Widget header, SkyClock? clock) {
    final fadeOut = ReverseAnimation(_sheet);
    final model = c.model;
    final friday = c.on(Feature.fridayLook);
    final options = SkyOptions(
      landscape: c.on(Feature.landscape),
      life: c.on(Feature.skyLife),
      fridayNight: friday && model.fridayNightAt(c.viewNow),
      mosque: friday && (model.friday || model.fridayNightAt(c.viewNow)),
    );
    final card = model.card;
    final second = card?.altText == null
        ? null
        : ValueListenableBuilder(
            valueListenable: c.time,
            builder: (context, now, _) => SmallLine(text: '${card!.altText} ${fmtCount(card.altTarget! - now)}'),
          );
    final hints = c.on(Feature.hints);
    final alarm = c.on(Feature.homeAlarm) ? model.homeAlarm : null;
    final nafile = c.on(Feature.nafile) ? model.nafile : null;
    final muhasebe = c.muhasebeDue;
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    return ValueListenableBuilder(
      valueListenable: _sheetShown,
      builder: (context, shown, child) => PopScope(
        canPop: !shown,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _settleSheet(false);
        },
        child: child!,
      ),
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onVerticalDragDown: _downVertical,
        onVerticalDragStart: _startVerticalDrag,
        onVerticalDragUpdate: _updateVerticalDrag,
        onVerticalDragEnd: _endVerticalDrag,
        onVerticalDragCancel: _cancelVerticalDrag,
        onTapDown: (details) {
          if (_sheet.value > 0) return;
          final size = MediaQuery.sizeOf(context);
          if (c.on(Feature.landscape) && TreeInteraction.isTreeHit(details.localPosition, size)) {
            final isDay = (skyPalettes[c.model.phase]?.stars ?? 0) < 0.75;
            TreeInteraction.shared.tap(details.localPosition, size, c.model.scene, isDay: isDay);
          }
        },
        onTapUp: (details) {
          if (_sheet.value > 0) {
            _settleSheet(false);
          }
        },
        child: RawGestureDetector(
          behavior: HitTestBehavior.translucent,
          excludeFromSemantics: true,
          gestures: {
            HoldSky: GestureRecognizerFactoryWithHandlers<HoldSky>(
              () => HoldSky(allowed: () => _sheet.value == 0),
              (hold) => hold
                ..onLongPressStart = ((_) => _holdView(true))
                ..onLongPressEnd = ((_) => _holdView(false))
                ..onLongPressCancel = (() {
                  if (_bare.value > 0) _holdView(false);
                }),
            ),
          },
          child: BareSky(
            bare: _bareEased,
            child: Listener(
              behavior: HitTestBehavior.translucent,
              onPointerDown: (e) => _water(e.localPosition, down: true),
              onPointerMove: (e) => _water(e.localPosition),
              onPointerUp: (_) => Pond.shared.lift(),
              onPointerCancel: (_) => Pond.shared.lift(),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  // another day: its sky fades in over the last one
                  FadeSwap(
                    value: c.selected.epochDay,
                    duration: const Duration(milliseconds: 280),
                    expand: true,
                    child: NextCard(
                      model: model,
                      time: c.time,
                      mode: SkyMode.full,
                      clock: clock,
                      countdownWeight: c.countdownWeight,
                      countdownSize: c.countdownSize,
                      countdownFont: c.countdownFont.family,
                      reveal: _sheet,
                      options: options,
                    ),
                  ),
                  PrayerPulse(
                    target: model.card?.target,
                    now: c.now,
                    // a moment of light when a prayer time comes: it lasts a few seconds
                    enabled:
                        widget.skyMotion &&
                        !MediaQuery.disableAnimationsOf(context) &&
                        c.isToday &&
                        c.on(Feature.pulse),
                  ),
                  Column(
                    children: [
                      OnSky(things: true, child: header),
                      Expanded(
                        child: Stack(
                          children: [
                            Padding(
                              padding: EdgeInsets.fromLTRB(16, 4, 16, 14 + bottomInset),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  FadeTransition(
                                    opacity: fadeOut,
                                    child: OnSky(
                                      things: true,
                                      child: DateRow(controller: c, onSky: true, onTapDate: _openMonth),
                                    ),
                                  ),
                                  if (!c.isToday)
                                    FadeTransition(
                                      opacity: fadeOut,
                                      child: Center(
                                        child: Padding(
                                          padding: const EdgeInsets.only(top: 8),
                                          child: OnSky(
                                            things: true,
                                            child: PillButton(
                                              label: 'Kthehu te sot',
                                              onTap: c.selectToday,
                                              onSky: true,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  const Spacer(),
                                  // the sheet comes up over these: they stay as they are, and can't be reached
                                  ValueListenableBuilder(
                                    valueListenable: _sheetShown,
                                    builder: (context, shown, child) => IgnorePointer(
                                      ignoring: shown,
                                      child: ExcludeSemantics(excluding: shown, child: child),
                                    ),
                                    child: OnSky(
                                      things: true,
                                      child: RepaintBoundary(
                                        child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            if (muhasebe) ...[MuhasebeCard(controller: c), const SizedBox(height: 8)],
                                            if (alarm != null) ...[HomeAlarm(alarm: alarm), const SizedBox(height: 8)],
                                            if (second != null) ...[second, const SizedBox(height: 4)],
                                            if (nafile != null) ...[
                                              SmallLine(text: nafile.text),
                                              const SizedBox(height: 4),
                                            ],
                                            if (hints) SwipeHint(onTap: () => _settleSheet(true)),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Positioned.fill(
                              child: ClipRect(
                                child: LayoutBuilder(
                                  // the sheet is always laid out, so it is ready (and its height known) for the first
                                  // swipe; it is painted only while open, and moves as one finished picture (drawn
                                  // once, then only moved on each frame of the swipe)
                                  builder: (context, box) => ValueListenableBuilder(
                                    valueListenable: _sheetShown,
                                    builder: (context, shown, sheet) => Offstage(offstage: !shown, child: sheet),
                                    child: Align(
                                      alignment: Alignment.bottomCenter,
                                      child: ConstrainedBox(
                                        constraints: BoxConstraints(maxHeight: box.maxHeight),
                                        child: Slide(
                                          moves: _sheet,
                                          child: RepaintBoundary(
                                            child: Measured(
                                              onSize: (size) {
                                                if (size.height > 0) _sheetSize = size.height;
                                              },
                                              child: FittedBox(
                                                fit: BoxFit.scaleDown,
                                                alignment: Alignment.bottomCenter,
                                                child: SizedBox(
                                                  width: box.maxWidth,
                                                  child: Padding(
                                                    padding: EdgeInsets.only(bottom: bottomInset),
                                                    child: SkyTimesSheet(controller: c, moves: _sheet),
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
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// A finger on the lake: rings where it comes down, and behind it as it goes.
  void _water(Offset p, {bool down = false}) {
    final c = widget.controller;
    if (_sheet.value > 0 || !c.on(Feature.landscape) || !widget.skyMotion || MediaQuery.disableAnimationsOf(context)) {
      return;
    }
    final size = MediaQuery.sizeOf(context);
    if (!Pond.isWater(p, size) || TreeInteraction.isTreeHit(p, size)) return Pond.shared.lift();
    down ? Pond.shared.touch(p) : Pond.shared.trail(p);
  }
}

/// The month table, built again only when what it shows changes (not on every tick of the clock).
class _MonthHost extends StatefulWidget {
  const _MonthHost({required this.controller, required this.onPick});

  final AppController controller;
  final VoidCallback onPick;

  @override
  State<_MonthHost> createState() => _MonthHostState();
}

class _MonthHostState extends State<_MonthHost> {
  String? _key;
  Widget? _child;

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final key =
        '${c.cursorY}-${c.cursorM}-${c.today}-${c.selected}-${c.city.id}-${c.hijriAdj}-${c.settingsVersion.value}';
    if (key != _key || _child == null) {
      _key = key;
      _child = MonthPanel(controller: c, onPick: widget.onPick);
    }
    return _child!;
  }
}

/// The bottom of the month on a phone: a still arrow and the way back to the sky.
class _MonthFooter extends StatelessWidget {
  const _MonthFooter({required this.onBack, required this.hint});

  final VoidCallback onBack;
  final bool hint;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final bottom = MediaQuery.paddingOf(context).bottom;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      // a swipe up on the footer goes back too
      onVerticalDragEnd: (d) {
        if (d.velocity.pixelsPerSecond.dy < -200) onBack();
      },
      child: Container(
        padding: EdgeInsets.fromLTRB(16, 8, 16, 8 + bottom),
        decoration: BoxDecoration(
          color: const Color(0x33050914),
          border: Border(top: BorderSide(color: c.line)),
        ),
        child: Tap(
          onTap: onBack,
          label: 'Kthehu te qielli',
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SvgIcon(VIcon.chevUp, size: 18, color: c.muted),
              Text(hint ? 'Rrëshqit lart për t\'u kthyer' : 'Kthehu', style: vt(13, 700, color: c.muted, height: 1.3)),
            ],
          ),
        ),
      ),
    );
  }
}

/// The brand, the city picker and the settings button.
class _Header extends StatelessWidget {
  const _Header({required this.controller, required this.onSky, required this.wide});

  final AppController controller;
  final bool onSky;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    // with the Umrah button and Muhasebe both there, a small phone has no room for the name
    final crowded =
        controller.city.isUmrah &&
        controller.on(Feature.muhasebe) &&
        MediaQuery.sizeOf(context).width / MediaQuery.textScalerOf(context).scale(1) < 400;
    return Center(
      heightFactor: 1,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: _maxContentWidth),
        child: Padding(
          padding: EdgeInsets.fromLTRB(16, top + (wide ? 26 : 14), 16, 6),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Brand(onSky: onSky, wordmark: !crowded),
              const SizedBox(width: 12),
              // the city pill shrinks (with an ellipsis) before anything overflows
              Flexible(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (controller.city.isUmrah) ...[
                      Tap(
                        onTap: () => showUmrahGuide(context, controller),
                        label: 'Udhëzuesi i Umres',
                        child: Glass(
                          gold: true,
                          child: SizedBox(
                            height: 42,
                            child: Center(
                              widthFactor: 1,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 13),
                                child: Text('Umre', style: vt(13.5, 800, color: const Color(0xFFFFE8AE), height: 1.2)),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                    ],
                    Flexible(
                      child: CityPicker(city: controller.city, onSelected: controller.setCity, onSky: onSky),
                    ),
                    const SizedBox(width: 8),
                    if (controller.on(Feature.muhasebe)) ...[
                      RoundIconButton(
                        icon: muhasebeIcon,
                        label: 'Muhasebe',
                        onSky: onSky,
                        onTap: () => showMuhasebe(context, controller),
                      ),
                      const SizedBox(width: 8),
                    ],
                    RoundIconButton(
                      icon: VIcon.settings,
                      label: 'Cilësimet',
                      onSky: onSky,
                      onTap: () => showSettings(context, controller),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
