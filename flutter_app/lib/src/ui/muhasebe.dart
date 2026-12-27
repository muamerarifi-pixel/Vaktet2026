import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../logic/day.dart';
import '../logic/format.dart';
import '../logic/muhasebe.dart';
import '../state/app_controller.dart';
import '../state/muhasebe_store.dart';
import '../state/notification_service.dart';
import 'colors.dart';
import 'glass.dart';
import 'muhasebe_windows.dart';
import 'settings.dart';
import 'svg_icon.dart';
import 'text.dart';
import 'widgets.dart';

const Color _white = Color(0xFFFFFFFF);
const Color _soft = Color(0xC7FFFFFF);
const Color _dim = Color(0xA8FFFFFF);
const Color _panel = Color(0x14FFFFFF);
const Color _edge = Color(0x26FFFFFF);
const Color _warn = Color(0xFFFFB4BE);

final GlobalKey<_MuhasebeSheetState> _sheet = GlobalKey();

/// Opens Muhasebe over the sky, on the day the account is about now. Only one at a time.
Future<void> showMuhasebe(BuildContext context, AppController controller) async {
  if (_sheet.currentState != null) return;
  if (controller.on(Feature.haptics)) HapticFeedback.lightImpact();
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    barrierColor: const Color(0x8A000000),
    constraints: const BoxConstraints(maxWidth: 560),
    builder: (_) => _MuhasebeSheet(key: _sheet, controller: controller),
  );
}

/// On the sky from Jacia until Imsaku, while the day is not closed: its five windows, and the way in.
class MuhasebeCard extends StatelessWidget {
  const MuhasebeCard({super.key, required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final store = controller.muhasebe;
    final day = controller.muhasebeDay;
    final log = store.locked ? DayLog() : store.log(day);
    return Tap(
      onTap: () => showMuhasebe(context, controller),
      label: 'Muhasebe, një minutë para gjumit',
      child: Glass(
        radius: 18,
        blur: 12,
        fill: const Color(0x1FFFFFFF),
        border: const Color(0x38FFFFFF),
        padding: const EdgeInsets.fromLTRB(12, 7, 12, 7),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final f in Fard.values)
              Padding(
                padding: const EdgeInsets.only(right: 3),
                child: SkyWindow(fard: f, mark: log.marks[f], width: 14),
              ),
            const SizedBox(width: 9),
            Flexible(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Muhasebe', style: vt(13.5, 800, color: _white, height: 1.3)),
                  Text(
                    'Një minutë para gjumit',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: vt(11.5, 600, color: _soft, height: 1.3),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            SvgIcon(VIcon.stepNext, size: 15, color: _soft),
          ],
        ),
      ),
    );
  }
}

/// How many of a prayer are still owed, beside its time.
class KazaChip extends StatelessWidget {
  const KazaChip({super.key, required this.count, this.onSky = true});

  final int count;
  final bool onSky;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1.5),
      decoration: BoxDecoration(
        color: onSky ? const Color(0x1FFFFFFF) : c.accentSoft,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: onSky ? const Color(0x2EFFFFFF) : c.line),
      ),
      child: Text('$count kaza', style: vt(12, 700, color: onSky ? _soft : c.muted, height: 1.35)),
    );
  }
}

enum _Tab { night, kaza, month, more }

class _MuhasebeSheet extends StatefulWidget {
  const _MuhasebeSheet({super.key, required this.controller});

  final AppController controller;

  @override
  State<_MuhasebeSheet> createState() => _MuhasebeSheetState();
}

class _MuhasebeSheetState extends State<_MuhasebeSheet> with WidgetsBindingObserver {
  late final AppController c = widget.controller;
  late final MuhasebeStore store = c.muhasebe;

  _Tab _tab = _Tab.night;
  late Day _day = c.muhasebeDay;
  late (int, int) _month = (_day.y, _day.m);
  Fard? _asked;
  late bool _locked = store.locked;
  DateTime? _hiddenAt;
  String? _note;
  Timer? _noteTimer;

  final TextEditingController _good = TextEditingController();
  final TextEditingController _plan = TextEditingController();
  final TextEditingController _newDeed = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _show(_day);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    store.flush();
    _noteTimer?.cancel();
    _good.dispose();
    _plan.dispose();
    _newDeed.dispose();
    super.dispose();
  }

  /// After a minute out of sight, the lock closes again.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.hidden || state == AppLifecycleState.paused) {
      _hiddenAt ??= DateTime.now();
    } else if (state == AppLifecycleState.resumed) {
      final away = _hiddenAt == null ? Duration.zero : DateTime.now().difference(_hiddenAt!);
      _hiddenAt = null;
      if (store.locked && away.inSeconds > 60) setState(() => _locked = true);
    }
  }

  void _haptic() {
    if (c.on(Feature.haptics)) HapticFeedback.selectionClick();
  }

  void _tell(String text) {
    _noteTimer?.cancel();
    setState(() => _note = text);
    _noteTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _note = null);
    });
  }

  Fard? _firstUnmarked(Day day, [int after = -1]) {
    final marks = store.log(day).marks;
    for (final f in Fard.values) {
      if (f.index > after && !marks.containsKey(f)) return f;
    }
    return null;
  }

  void _show(Day day) {
    final log = store.log(day);
    _day = day;
    _asked = log.closed != null ? null : _firstUnmarked(day);
    _good.text = log.good;
    _plan.text = log.plan;
  }

  void _goTo(_Tab tab) {
    FocusScope.of(context).unfocus();
    store.flush();
    setState(() {
      _tab = tab;
      if (tab == _Tab.month) _month = (_day.y, _day.m);
    });
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    return Padding(
      // the sheet stays above the keyboard while something is written
      padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
      child: DraggableScrollableSheet(
        initialChildSize: .94,
        minChildSize: .5,
        maxChildSize: .94,
        expand: false,
        builder: (context, scroll) => ListenableBuilder(
          listenable: store,
          builder: (context, _) => FrostedGlass(
            radius: 28,
            sigma: 22,
            tint: const Color(0xCC0D1322),
            child: Stack(
              children: [
                Column(
                  children: [
                    const SizedBox(height: 10),
                    Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(color: const Color(0x40FFFFFF), borderRadius: BorderRadius.circular(99)),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 12, 16, 10),
                      child: Row(
                        children: [
                          Expanded(
                            child: Semantics(
                              header: true,
                              child: Text('Muhasebe', style: vt(19, 850, color: _white, height: 1.25)),
                            ),
                          ),
                          RoundIconButton(
                            icon: VIcon.close,
                            label: 'Mbyll',
                            onSky: true,
                            onTap: () => Navigator.of(context).pop(),
                          ),
                        ],
                      ),
                    ),
                    if (_locked)
                      Expanded(child: _Lock(store: store, onOpen: () => setState(() => _locked = false), onErase: _erased))
                    else ...[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                        child: Segmented<_Tab>(
                          options: const [
                            ('Sonte', _Tab.night),
                            ('Kaza', _Tab.kaza),
                            ('Muaji', _Tab.month),
                            ('Më shumë', _Tab.more),
                          ],
                          value: _tab,
                          onChanged: _goTo,
                        ),
                      ),
                      Expanded(
                        child: ListView(
                          key: ValueKey(_tab),
                          controller: scroll,
                          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                          padding: EdgeInsets.fromLTRB(20, 2, 20, 28 + media.padding.bottom),
                          children: switch (_tab) {
                            _Tab.night => _night(context),
                            _Tab.kaza => _kaza(context),
                            _Tab.month => _monthTab(context),
                            _Tab.more => _more(context),
                          },
                        ),
                      ),
                    ],
                  ],
                ),
                if (_note != null)
                  Positioned(
                    left: 20,
                    right: 20,
                    bottom: 18 + media.padding.bottom,
                    child: Semantics(
                      liveRegion: true,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
                        decoration: BoxDecoration(
                          color: const Color(0xF2F1F3F8),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Text(_note!, style: vt(14, 700, color: const Color(0xFF131A2B), height: 1.35)),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ---------- Tonight ----------

  List<Widget> _night(BuildContext context) {
    final log = store.log(_day);
    final now = c.muhasebeDay;
    final isNow = _day == now;
    final promise = store.log(_day.addDays(-1)).plan.trim();
    void step(int n) {
      _haptic();
      FocusScope.of(context).unfocus();
      store.flush();
      setState(() => _show(_day.addDays(n)));
    }

    return [
      Row(
        children: [
          StepButton(next: false, label: 'Dita e mëparshme', onSky: true, onTap: () => step(-1)),
          Expanded(
            child: Text(
              '${weekdayNames[_day.weekday]}, ${_day.d} ${monthNames[_day.m - 1]}',
              textAlign: TextAlign.center,
              style: vt(17, 800, color: _white, height: 1.3),
            ),
          ),
          Opacity(
            opacity: isNow ? 0 : 1,
            child: IgnorePointer(
              ignoring: isNow,
              child: ExcludeSemantics(
                excluding: isNow,
                child: StepButton(next: true, label: 'Dita tjetër', onSky: true, onTap: () => step(1)),
              ),
            ),
          ),
        ],
      ),
      if (isNow && now != c.today)
        Text(
          'Deri në imsak po shënohet ende dita që kaloi.',
          textAlign: TextAlign.center,
          style: vt(12.5, 600, color: _dim, height: 1.4),
        ),
      if (!isNow)
        Center(
          child: Padding(
            padding: const EdgeInsets.only(top: 6),
            child: PillButton(label: 'Kthehu te sot', onSky: true, fontSize: 13, onTap: () => setState(() => _show(now))),
          ),
        ),
      const SizedBox(height: 14),
      WindowsRow(
        day: _day,
        log: log,
        selected: _asked,
        onTap: (f) {
          _haptic();
          setState(() => _asked = _asked == f ? null : f);
        },
      ),
      if (_asked != null) _question(_asked!, log),
      if (log.marks.isEmpty)
        Align(
          alignment: Alignment.centerLeft,
          child: _Link(
            label: 'I fala të gjitha në kohë',
            onTap: () {
              _haptic();
              store.allOnTime(_day);
              setState(() => _asked = null);
            },
          ),
        ),
      if (promise.isNotEmpty) _promise(promise, log),
      const _Heading('Veprat e ditës'),
      if (store.data.deeds.isEmpty)
        Text('Shtoji veprat e tua te „Më shumë“.', style: vt(13.5, 500, color: _soft))
      else
        for (final d in store.data.deeds)
          _DeedRow(
            text: d.text,
            done: log.deeds.contains(d.id),
            onTap: () {
              _haptic();
              store.toggleDeed(_day, d.id);
            },
          ),
      _Heading(isNow ? 'Për çfarë e falënderon Allahun sot?' : 'Për çfarë e falënderove Allahun?'),
      _Writing(
        controller: _good,
        hint: 'P.sh. shëndeti, familja, një ndihmë e papritur',
        onChanged: (t) => store.write(_day, good: t),
      ),
      const _Heading('Çfarë do të përmirësosh nesër?'),
      _Writing(
        controller: _plan,
        hint: 'Një gjë e vogël që mund ta mbash',
        onChanged: (t) => store.write(_day, plan: t),
      ),
      const SizedBox(height: 22),
      if (log.closed == null) _WideButton(label: 'Mbylle ditën', onTap: _close) else ..._closing(),
    ];
  }

  Widget _question(Fard f, DayLog log) => Container(
    margin: const EdgeInsets.only(top: 12),
    padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
    decoration: BoxDecoration(
      color: _panel,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: _edge),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Si e fale ${f.object(_day)}?', style: vt(16, 800, color: _white, height: 1.35)),
        const SizedBox(height: 10),
        Row(
          children: [
            for (final m in Mark.values) ...[
              if (m != Mark.values.first) const SizedBox(width: 7),
              Expanded(
                child: _Choice(
                  label: m.choice,
                  on: log.marks[f] == m,
                  onTap: () {
                    _haptic();
                    final was = log.marks[f];
                    store.mark(_day, f, m);
                    setState(() {
                      if (was != m) _asked = _firstUnmarked(_day, f.index);
                    });
                    if (m == Mark.missed && was != m) _tell('${f.title(_day)} u shtua te kazaja.');
                  },
                ),
              ),
            ],
          ],
        ),
      ],
    ),
  );

  Widget _promise(String text, DayLog log) => Container(
    margin: const EdgeInsets.only(top: 18),
    padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
    decoration: BoxDecoration(
      color: _panel,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: _edge),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Një ditë më parë i premtove vetes:', style: vt(12.5, 600, color: _dim, height: 1.35)),
        const SizedBox(height: 3),
        Text(text, style: vt(15.5, 700, color: _white, height: 1.4)),
        const SizedBox(height: 10),
        Row(
          children: [
            for (final k in Kept.values) ...[
              if (k != Kept.values.first) const SizedBox(width: 7),
              Expanded(
                child: _Choice(
                  label: k.label,
                  on: log.kept == k,
                  onTap: () {
                    _haptic();
                    store.setKept(_day, k);
                  },
                ),
              ),
            ],
          ],
        ),
      ],
    ),
  );

  void _close() {
    FocusScope.of(context).unfocus();
    if (store.log(_day).marks.isEmpty) {
      _tell('Shëno të paktën një namaz para se ta mbyllësh ditën.');
      return;
    }
    if (c.on(Feature.haptics)) HapticFeedback.mediumImpact();
    store.close(_day, DateTime.now().millisecondsSinceEpoch);
    setState(() => _asked = null);
  }

  List<Widget> _closing() {
    final data = store.data;
    final since = data.lastCopy == null ? null : (DateTime.now().millisecondsSinceEpoch - data.lastCopy!) ~/ msPerDay;
    final needsCopy = NotificationService.isSupported && data.days.length >= 7 && (since == null || since >= 30);
    return [
      Container(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
        decoration: BoxDecoration(
          color: _panel,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: _edge),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Dita u mbyll', style: vt(20, 850, color: _white, height: 1.3)),
            const SizedBox(height: 4),
            Text(
              'Për të mirat falënderoje Allahun, për mangësitë kërkoji falje. Nesër fillon një ditë e re.',
              style: vt(14, 550, color: _soft, height: 1.45),
            ),
            const SizedBox(height: 14),
            Text(
              'O robërit e Mi, që i keni bërë keq vetes me gjynahe, mos e humbni shpresën në mëshirën e Allahut! '
              'Allahu, me siguri, i fal të gjitha gjynahet.',
              style: vt(15.5, 650, color: _white, height: 1.5),
            ),
            const SizedBox(height: 5),
            Text('Kurani, Ez-Zumer 53, përkthimi i Hasan Nahit', style: vt(12, 600, color: _dim, height: 1.4)),
            if (needsCopy) ...[
              const SizedBox(height: 14),
              Text(
                since == null
                    ? 'Shënimet janë vetëm në këtë telefon dhe ende nuk ke ruajtur asnjë kopje.'
                    : 'Kopja e fundit është e para $since ditëve.',
                style: vt(13, 550, color: _soft, height: 1.4),
              ),
              const SizedBox(height: 8),
              PillButton(label: 'Ruaj një kopje', onSky: true, fontSize: 13.5, onTap: _saveCopy),
            ],
          ],
        ),
      ),
    ];
  }

  // ---------- Kaza ----------

  List<Widget> _kaza(BuildContext context) {
    final data = store.data;
    final total = data.owedPrayers;
    Widget row(String id, String title, {Fard? fard}) {
      final n = data.owed(id);
      final fast = id == fasting;
      return Container(
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Color(0x1FFFFFFF)))),
        child: Row(
          children: [
            SizedBox(
              width: 32,
              child: fard == null
                  ? SvgIcon(muhasebeIcon, size: 20, color: _dim)
                  : Align(alignment: Alignment.centerLeft, child: SkyWindow(fard: fard, mark: Mark.onTime, width: 20)),
            ),
            Expanded(child: Text(title, style: vt(16, 750, color: _white, height: 1.35))),
            Tap(
              onTap: () => _askCount(id, title),
              label: '$title: $n. Ndrysho numrin',
              child: Container(
                constraints: const BoxConstraints(minWidth: 54, minHeight: 44),
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Text(
                  '$n',
                  style: vt(20, 850, color: n == 0 ? _dim : _white, height: 1.2).copyWith(
                    decoration: TextDecoration.underline,
                    decorationColor: const Color(0x59FFFFFF),
                    decorationThickness: 1,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 6),
            SizedBox(
              width: 104,
              child: Opacity(
                opacity: n == 0 ? .4 : 1,
                child: IgnorePointer(
                  ignoring: n == 0,
                  child: _Choice(
                    label: fast ? 'Agjërova' : 'Fala një',
                    semantics: fast ? 'Agjërova një ditë' : 'Fala një kaza: $title',
                    on: false,
                    onTap: () {
                      _haptic();
                      store.madeUpOne(id);
                      final left = store.data.owed(id);
                      _tell(left == 0 ? 'Allahu e pranoftë. Nuk ka mbetur asnjë.' : 'Allahu e pranoftë. Edhe $left.');
                    },
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    return [
      Text(
        total == 0
            ? 'Nuk ke asnjë namaz kaza të shënuar. Kur shënon një namaz të pafalur, ai shtohet këtu vetë.'
            : 'Ke $total ${total == 1 ? 'namaz' : 'namaze'} për t’i falur kaza. Me nga një prej secilit në ditë, '
                  'i kryen për ${data.daysToFinish} ditë.',
        style: vt(14, 550, color: _soft, height: 1.45),
      ),
      const SizedBox(height: 8),
      for (final f in Fard.values) row(f.name, f.title(null), fard: f),
      const _Heading('Të tjera'),
      row(vitri, 'Vitri'),
      row(fasting, 'Ditë agjërimi'),
      const SizedBox(height: 12),
      Text(
        'Prek numrin për ta vendosur vetë, për shembull për namazet e viteve të kaluara.',
        style: vt(13, 500, color: _dim, height: 1.45),
      ),
    ];
  }

  Future<void> _askCount(String id, String title) async {
    final n = await showDialog<int>(
      context: context,
      builder: (_) => _CountDialog(title: title, fasting: id == fasting, value: store.data.owed(id)),
    );
    if (n != null) store.setOwed(id, n);
  }

  // ---------- The month ----------

  List<Widget> _monthTab(BuildContext context) {
    final (y, m) = _month;
    final last = c.muhasebeDay;
    final isLast = y == last.y && m == last.m;
    void step(int n) {
      _haptic();
      final i = y * 12 + m - 1 + n;
      setState(() => _month = (i ~/ 12, i % 12 + 1));
    }

    final days = Day.daysInMonth(y, m);
    final lead = (Day(y, m, 1).weekday + 6) % 7;
    final kept = <(Day, DayLog)>[];
    final counts = {for (final k in Mark.values) k: 0};
    final weak = {for (final f in Fard.values) f: 0};
    for (var d = 1; d <= days; d++) {
      final day = Day(y, m, d), log = store.log(day);
      if (!log.hasNotes) continue;
      kept.add((day, log));
      log.marks.forEach((f, mark) {
        counts[mark] = counts[mark]! + 1;
        if (mark != Mark.onTime) weak[f] = weak[f]! + 1;
      });
    }
    final most = weak.values.reduce((a, b) => a > b ? a : b);
    final weakest = [for (final f in Fard.values) if (most > 0 && weak[f] == most) f.low];
    final names = weakest.length < 2 ? weakest.join() : '${weakest.sublist(0, weakest.length - 1).join(', ')} dhe ${weakest.last}';
    final thanks = [for (final (day, log) in kept.reversed) if (log.good.trim().isNotEmpty) (day, log.good.trim())];

    Widget cell(int i) {
      final d = i - lead + 1;
      if (d < 1 || d > days) return const SizedBox();
      final day = Day(y, m, d), log = store.log(day);
      final future = day.epochDay > last.epochDay;
      return Opacity(
        opacity: future ? .35 : 1,
        child: IgnorePointer(
          ignoring: future,
          child: Tap(
            label: '$d ${monthNames[m - 1]}${log.hasNotes ? ', e shënuar' : ''}',
            onTap: () {
              _haptic();
              setState(() {
                _show(day);
                _tab = _Tab.night;
              });
            },
            child: Container(
              height: 50,
              padding: const EdgeInsets.fromLTRB(2, 4, 2, 6),
              decoration: BoxDecoration(
                color: log.hasNotes ? const Color(0x1AFFFFFF) : null,
                borderRadius: BorderRadius.circular(11),
                border: Border.all(
                  color: day == last ? const Color(0xE6FFFFFF) : const Color(0x1FFFFFFF),
                  width: day == last ? 1.4 : 1,
                ),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  FittedBox(fit: BoxFit.scaleDown, child: Text('$d', style: vt(12.5, 700, color: _white, height: 1.15))),
                  if (log.hasNotes) Flexible(child: FittedBox(fit: BoxFit.scaleDown, child: DayBars(log: log))),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return [
      Row(
        children: [
          StepButton(next: false, label: 'Muaji i mëparshëm', onSky: true, onTap: () => step(-1)),
          Expanded(
            child: Text(monthTitle(y, m), textAlign: TextAlign.center, style: vt(17, 800, color: _white, height: 1.3)),
          ),
          Opacity(
            opacity: isLast ? 0 : 1,
            child: IgnorePointer(
              ignoring: isLast,
              child: ExcludeSemantics(
                excluding: isLast,
                child: StepButton(next: true, label: 'Muaji tjetër', onSky: true, onTap: () => step(1)),
              ),
            ),
          ),
        ],
      ),
      const SizedBox(height: 8),
      Row(
        children: [
          for (final w in const [1, 2, 3, 4, 5, 6, 0])
            Expanded(
              child: Text(weekdayShort[w], textAlign: TextAlign.center, style: vt(12, 700, color: _dim, height: 1.4)),
            ),
        ],
      ),
      const SizedBox(height: 4),
      for (var r = 0; r < (lead + days + 6) ~/ 7; r++)
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Row(
            children: [
              for (var i = r * 7; i < r * 7 + 7; i++)
                Expanded(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 2), child: cell(i))),
            ],
          ),
        ),
      const SizedBox(height: 6),
      Wrap(
        spacing: 14,
        runSpacing: 4,
        children: [
          for (final f in Fard.values)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(color: fardColor(f), borderRadius: BorderRadius.circular(3)),
                ),
                const SizedBox(width: 6),
                Text(f.title(null), style: vt(12.5, 600, color: _soft, height: 1.4)),
              ],
            ),
        ],
      ),
      if (kept.isEmpty) ...[
        const SizedBox(height: 16),
        Text(
          'Asnjë ditë e shënuar këtë muaj. Prek një ditë për ta plotësuar.',
          style: vt(14, 550, color: _soft, height: 1.45),
        ),
      ] else ...[
        const _Heading('Si shkoi muaji'),
        Text(
          '${counts[Mark.onTime]} namaze në kohë, ${counts[Mark.late]} me vonesë dhe ${counts[Mark.missed]} pa falur.',
          style: vt(14.5, 600, color: _white, height: 1.45),
        ),
        if (most > 0)
          Text(
            weakest.length == 1
                ? 'Më shumë kujdes kërkon $names: $most herë me vonesë ose pa falur.'
                : 'Më shumë kujdes kërkojnë $names: nga $most herë me vonesë ose pa falur.',
            style: vt(14, 550, color: _soft, height: 1.45),
          )
        else if (counts[Mark.onTime]! > 0)
          Text('Të gjitha namazet e shënuara janë falur në kohë. Elhamdulilah.', style: vt(14, 550, color: _soft, height: 1.45)),
        const SizedBox(height: 8),
        for (final d in store.data.deeds)
          _DeedBar(text: d.text, count: kept.where((k) => k.$2.deeds.contains(d.id)).length, of: kept.length),
        if (thanks.isNotEmpty) ...[
          const _Heading('Për çfarë falënderove'),
          for (final (day, text) in thanks)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${day.d} ${monthNames[m - 1]}', style: vt(12, 700, color: _dim, height: 1.4)),
                  Text(text, style: vt(14.5, 600, color: _white, height: 1.45)),
                ],
              ),
            ),
        ],
      ],
    ];
  }

  // ---------- More ----------

  List<Widget> _more(BuildContext context) {
    final data = store.data;
    final copy = data.lastCopy == null ? null : Day.fromUtcMs(data.lastCopy! + kosovoOffsetAt(data.lastCopy!) * msPerMinute);
    return [
      if (NotificationService.isSupported) ...[
        const _Heading('Kujtesa pas jacisë', first: true),
        Text(
          store.reminderMin == 0
              ? 'Zgjidh sa minuta pas jacisë të të kujtojmë. Ora ndjek jacinë e vërtetë të çdo dite.'
              : 'Të kujton çdo natë ${store.reminderMin} minuta pas jacisë. Nëse e ke mbyllur ditën, nuk të shqetëson.',
          style: vt(13.5, 550, color: _soft, height: 1.45),
        ),
        const SizedBox(height: 10),
        Segmented<int>(
          options: [for (final m in MuhasebeStore.reminderChoices) (m == 0 ? 'Fikur' : '$m min', m)],
          value: store.reminderMin,
          onChanged: (m) async {
            final ok = await c.setMuhasebeReminder(m);
            if (!ok && mounted) _tell('Lejo njoftimet e Vaktet te cilësimet e telefonit, pastaj provo prapë.');
          },
        ),
        if (store.reminderMin > 0) ...[
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerLeft,
            child: PillButton(
              label: 'Dërgo një provë',
              onSky: true,
              fontSize: 13.5,
              onTap: () {
                _haptic();
                NotificationService.showMuhasebeTest();
              },
            ),
          ),
        ],
      ],
      _Heading('Veprat që i shënon çdo natë', first: !NotificationService.isSupported),
      for (final d in data.deeds)
        Row(
          children: [
            Expanded(child: Text(d.text, style: vt(14.5, 650, color: _white, height: 1.4))),
            _Link(label: 'Hiqe', semantics: 'Hiqe: ${d.text}', onTap: () => store.removeDeed(d.id)),
          ],
        ),
      const SizedBox(height: 6),
      Row(
        children: [
          Expanded(
            child: _Writing(
              controller: _newDeed,
              hint: 'P.sh. Vizitova prindërit',
              lines: 1,
              maxLength: 120,
              onSubmitted: (_) => _addDeed(),
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(width: 84, child: _Choice(label: 'Shto', on: false, onTap: _addDeed)),
        ],
      ),
      if (NotificationService.isSupported) ...[
        const _Heading('Kopja rezervë'),
        Text(
          'Shënimet janë vetëm në këtë telefon. Nëse e humb ose e çinstalon Vaktet, vetëm një kopje i kthen. '
          '${copy == null ? 'Ende nuk ke asnjë kopje.' : 'Kopja e fundit: ${copy.d} ${monthNames[copy.m - 1]}.'}',
          style: vt(13.5, 550, color: _soft, height: 1.45),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            PillButton(label: 'Ruaj një kopje', onSky: true, fontSize: 13.5, onTap: _saveCopy),
            PillButton(label: 'Rikthe një kopje', onSky: true, fontSize: 13.5, onTap: _restoreCopy),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          'Ke përdorur aplikacionin Muhasebe? Ruaj një kopje atje dhe riktheje këtu.',
          style: vt(12.5, 500, color: _dim, height: 1.45),
        ),
      ],
      const _Heading('Kyçja me PIN'),
      Text(
        'PIN-i i fsheh shënimet nga kush merr telefonin tënd në dorë. Nuk i shifron, dhe nëse e harron, '
        'duhet të fillosh nga e para ose nga një kopje.',
        style: vt(13.5, 550, color: _soft, height: 1.45),
      ),
      const SizedBox(height: 10),
      Align(
        alignment: Alignment.centerLeft,
        child: store.locked
            ? PillButton(
                label: 'Hiqe PIN-in',
                onSky: true,
                fontSize: 13.5,
                onTap: () {
                  store.setPin(null);
                  _tell('PIN-i u hoq.');
                },
              )
            : PillButton(label: 'Vendos një PIN', onSky: true, fontSize: 13.5, onTap: _choosePin),
      ),
      const _Heading('Privatësia'),
      Text(
        'Muhasebja nuk ka llogari apo server. Asgjë që shkruan këtu nuk del nga kjo pajisje, përveç kopjes që e ruan vetë.',
        style: vt(13.5, 550, color: _soft, height: 1.45),
      ),
      const SizedBox(height: 14),
      Align(
        alignment: Alignment.centerLeft,
        child: _Link(
          label: 'Fshi të gjitha shënimet',
          color: _warn,
          onTap: () async {
            final yes = await _confirm(
              context,
              title: 'Të fshihet gjithçka?',
              text: 'Fshihen të gjitha ditët, kazaja dhe shënimet e Muhasebes. Kjo nuk kthehet pa një kopje rezervë.',
              yes: 'Fshi gjithçka',
            );
            if (yes) _erased();
          },
        ),
      ),
    ];
  }

  void _erased() {
    store.erase();
    setState(() {
      _locked = false;
      _tab = _Tab.night;
      _show(c.muhasebeDay);
    });
    _tell('Shënimet u fshinë.');
  }

  void _addDeed() {
    if (_newDeed.text.trim().isEmpty) return;
    store.addDeed(_newDeed.text);
    _newDeed.clear();
    FocusScope.of(context).unfocus();
  }

  Future<void> _saveCopy() async {
    store.flush();
    final saved = await NotificationService.saveText('muhasebe-${c.today}.json', store.data.toJson(copy: true));
    if (!mounted || saved == null) return;
    if (saved) store.copySaved(DateTime.now().millisecondsSinceEpoch);
    _tell(saved ? 'Kopja u ruajt.' : 'Kopja nuk u ruajt. Provo një dosje tjetër.');
  }

  Future<void> _restoreCopy() async {
    final text = await NotificationService.pickText();
    if (!mounted || text == null) return;
    final copy = MuhasebeData.tryParse(text, copy: true);
    if (copy == null) {
      _tell('Ky skedar nuk është kopje e Muhasebes.');
      return;
    }
    final keys = copy.days.keys.toList()..sort();
    final until = keys.isEmpty ? '' : ', deri më ${int.parse(keys.last.substring(8))} ${monthNames[int.parse(keys.last.substring(5, 7)) - 1]}';
    final yes = await _confirm(
      context,
      title: 'Ta rikthej këtë kopje?',
      text: 'Kopja ka ${keys.length} ditë të shënuara$until. Ajo i zëvendëson ${store.data.days.length} ditët që ke tani këtu.',
      yes: 'Riktheje',
    );
    if (!yes || !mounted) return;
    store.replaceWith(copy);
    setState(() => _show(c.muhasebeDay));
    _tell('Kopja u rikthye.');
  }

  Future<void> _choosePin() async {
    final pin = await showDialog<String>(context: context, builder: (_) => const _PinDialog());
    if (pin == null || !mounted) return;
    store.setPin(pin);
    _tell('PIN-i u vendos.');
  }
}

// ---------- Small parts ----------

class _Heading extends StatelessWidget {
  const _Heading(this.text, {this.first = false});

  final String text;
  final bool first;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(top: first ? 2 : 24, bottom: 8),
    child: Semantics(header: true, child: Text(text, style: vt(16, 820, color: _white, height: 1.35))),
  );
}

/// One of a few answers, or a small button.
class _Choice extends StatelessWidget {
  const _Choice({required this.label, required this.on, required this.onTap, this.semantics});

  final String label;
  final bool on;
  final VoidCallback onTap;
  final String? semantics;

  @override
  Widget build(BuildContext context) => Tap(
    onTap: onTap,
    label: semantics ?? label,
    child: Container(
      constraints: const BoxConstraints(minHeight: 44),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 9),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: on ? const Color(0xEBFFFFFF) : const Color(0x1AFFFFFF),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: on ? _white : const Color(0x38FFFFFF)),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          label,
          softWrap: false,
          style: vt(14, on ? 800 : 700, color: on ? const Color(0xFF131A2B) : _white, height: 1.3),
        ),
      ),
    ),
  );
}

class _WideButton extends StatelessWidget {
  const _WideButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tap(
    onTap: onTap,
    label: label,
    child: Container(
      constraints: const BoxConstraints(minHeight: 52),
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(color: const Color(0xF2FFFFFF), borderRadius: BorderRadius.circular(18)),
      child: Text(label, style: vt(16, 820, color: const Color(0xFF131A2B), height: 1.3)),
    ),
  );
}

class _Link extends StatelessWidget {
  const _Link({required this.label, required this.onTap, this.color = _soft, this.semantics});

  final String label;
  final VoidCallback onTap;
  final Color color;
  final String? semantics;

  @override
  Widget build(BuildContext context) => Tap(
    onTap: onTap,
    label: semantics ?? label,
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 44),
      child: Align(
        alignment: Alignment.centerLeft,
        widthFactor: 1,
        child: Text(
          label,
          style: vt(14, 700, color: color, height: 1.35).copyWith(
            decoration: TextDecoration.underline,
            decorationColor: color.withValues(alpha: .45),
          ),
        ),
      ),
    ),
  );
}

class _DeedRow extends StatelessWidget {
  const _DeedRow({required this.text, required this.done, required this.onTap});

  final String text;
  final bool done;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final accent = context.colors.accent;
    return Semantics(
      checked: done,
      label: text,
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Color(0x1FFFFFFF)))),
          child: Row(
            children: [
              AnimatedContainer(
                duration: motion(context) == Duration.zero ? Duration.zero : const Duration(milliseconds: 160),
                width: 24,
                height: 24,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: done ? accent : Colors.transparent,
                  border: Border.all(color: done ? accent : const Color(0x73FFFFFF), width: 1.5),
                ),
                child: done ? SvgIcon(VIcon.check, size: 15, color: const Color(0xFF07130F)) : null,
              ),
              const SizedBox(width: 13),
              Expanded(child: Text(text, style: vt(15, 650, color: _white, height: 1.35))),
            ],
          ),
        ),
      ),
    );
  }
}

class _DeedBar extends StatelessWidget {
  const _DeedBar({required this.text, required this.count, required this.of});

  final String text;
  final int count;
  final int of;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Column(
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: Text(text, style: vt(13.5, 650, color: _white, height: 1.35))),
            const SizedBox(width: 12),
            Text('$count nga $of ditë', style: vt(12.5, 600, color: _dim, height: 1.4)),
          ],
        ),
        const SizedBox(height: 5),
        ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: SizedBox(
            height: 6,
            child: Stack(
              fit: StackFit.expand,
              children: [
                const ColoredBox(color: Color(0x1FFFFFFF)),
                FractionallySizedBox(
                  alignment: Alignment.centerLeft,
                  widthFactor: of == 0 ? 0 : count / of,
                  child: ColoredBox(color: context.colors.accent.withValues(alpha: .85)),
                ),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}

class _Writing extends StatelessWidget {
  const _Writing({
    required this.controller,
    required this.hint,
    this.onChanged,
    this.onSubmitted,
    this.lines = 2,
    this.maxLength = 5000,
  });

  final TextEditingController controller;
  final String hint;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final int lines;
  final int maxLength;

  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    onChanged: onChanged,
    onSubmitted: onSubmitted,
    minLines: lines,
    maxLines: lines == 1 ? 1 : null,
    inputFormatters: [LengthLimitingTextInputFormatter(maxLength)],
    textCapitalization: TextCapitalization.sentences,
    keyboardAppearance: Brightness.dark,
    cursorColor: _white,
    style: vt(15, 600, color: _white, height: 1.45),
    decoration: _field(hint),
  );
}

InputDecoration _field(String hint) {
  OutlineInputBorder border(Color color, [double width = 1]) =>
      OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: color, width: width));
  return InputDecoration(
    hintText: hint,
    hintStyle: vt(15, 500, color: const Color(0x8CFFFFFF), height: 1.45),
    hintMaxLines: 2,
    isDense: true,
    filled: true,
    fillColor: const Color(0x33000000),
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    enabledBorder: border(const Color(0x38FFFFFF)),
    focusedBorder: border(const Color(0xB3FFFFFF), 1.4),
  );
}

// ---------- The lock ----------

class _Lock extends StatefulWidget {
  const _Lock({required this.store, required this.onOpen, required this.onErase});

  final MuhasebeStore store;
  final VoidCallback onOpen;
  final VoidCallback onErase;

  @override
  State<_Lock> createState() => _LockState();
}

class _LockState extends State<_Lock> {
  final TextEditingController _pin = TextEditingController();
  int _wrong = 0;
  DateTime? _waitUntil;
  String _error = '';

  @override
  void dispose() {
    _pin.dispose();
    super.dispose();
  }

  void _try(String pin) {
    if (pin.length < 4) return;
    _pin.clear();
    final wait = _waitUntil;
    if (wait != null && DateTime.now().isBefore(wait)) {
      setState(() => _error = 'Prit pak para se të provosh prapë.');
      return;
    }
    if (widget.store.pinIsRight(pin)) {
      widget.onOpen();
      return;
    }
    _wrong++;
    setState(() {
      if (_wrong % 5 == 0) {
        _waitUntil = DateTime.now().add(const Duration(seconds: 30));
        _error = 'Pesë herë gabim. Provo prapë pas 30 sekondash.';
      } else {
        _error = 'PIN-i nuk është i saktë.';
      }
    });
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: const EdgeInsets.fromLTRB(20, 30, 20, 20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Shkruaj PIN-in', textAlign: TextAlign.center, style: vt(16, 800, color: _white)),
        const SizedBox(height: 12),
        Center(child: SizedBox(width: 190, child: _PinField(controller: _pin, onChanged: _try))),
        const SizedBox(height: 10),
        Text(_error, textAlign: TextAlign.center, style: vt(13.5, 650, color: _warn, height: 1.4)),
        Center(
          child: _Link(
            label: 'Kam harruar PIN-in',
            onTap: () async {
              final yes = await _confirm(
                context,
                title: 'Ke harruar PIN-in?',
                text: 'PIN-i hiqet vetëm duke fshirë të gjitha shënimet e Muhasebes. Pastaj mund të rikthesh një kopje rezervë.',
                yes: 'Fshi dhe fillo nga e para',
              );
              if (yes) widget.onErase();
            },
          ),
        ),
      ],
    ),
  );
}

class _PinField extends StatelessWidget {
  const _PinField({required this.controller, this.onChanged, this.onSubmitted});

  final TextEditingController controller;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'PIN-i, katër shifra',
    child: TextField(
      controller: controller,
      autofocus: true,
      obscureText: true,
      keyboardType: TextInputType.number,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(4)],
      textAlign: TextAlign.center,
      keyboardAppearance: Brightness.dark,
      cursorColor: _white,
      style: vt(24, 800, color: _white, ls: .4, height: 1.3),
      decoration: _field(''),
      onChanged: onChanged,
      onSubmitted: onSubmitted,
    ),
  );
}

// ---------- Dialogs ----------

class _Card extends StatelessWidget {
  const _Card({required this.title, this.text, this.child, required this.yes, required this.onYes, this.danger = false});

  final String title;
  final String? text;
  final Widget? child;
  final String yes;
  final VoidCallback onYes;
  final bool danger;

  @override
  Widget build(BuildContext context) => Dialog(
    backgroundColor: const Color(0xFF18203A),
    surfaceTintColor: Colors.transparent,
    insetPadding: const EdgeInsets.symmetric(horizontal: 22, vertical: 24),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(24),
      side: const BorderSide(color: Color(0x40FFFFFF)),
    ),
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 420),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: vt(18, 830, color: _white, height: 1.35)),
            if (text != null) ...[
              const SizedBox(height: 6),
              Text(text!, style: vt(14, 550, color: _soft, height: 1.45)),
            ],
            if (child != null) ...[const SizedBox(height: 14), child!],
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(child: _Choice(label: 'Anulo', on: false, onTap: () => Navigator.of(context).pop())),
                const SizedBox(width: 8),
                Expanded(child: _Choice(label: yes, on: !danger, onTap: onYes)),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}

Future<bool> _confirm(BuildContext context, {required String title, required String text, required String yes}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) =>
          _Card(title: title, text: text, yes: yes, danger: true, onYes: () => Navigator.of(context).pop(true)),
    ) ??
    false;

class _CountDialog extends StatefulWidget {
  const _CountDialog({required this.title, required this.fasting, required this.value});

  final String title;
  final bool fasting;
  final int value;

  @override
  State<_CountDialog> createState() => _CountDialogState();
}

class _CountDialogState extends State<_CountDialog> {
  late final TextEditingController _text = TextEditingController(text: '${widget.value}')
    ..selection = TextSelection(baseOffset: 0, extentOffset: '${widget.value}'.length);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _done() => Navigator.of(context).pop(int.tryParse(_text.text) ?? 0);

  @override
  Widget build(BuildContext context) => _Card(
    title: widget.fasting ? 'Sa ditë agjërimi ke për t’i kthyer?' : '${widget.title}: sa ke për t’i falur kaza?',
    text: 'Nëse nuk e di saktë, shkruaj numrin që të duket më i afërt.',
    yes: 'Ruaj',
    onYes: _done,
    child: TextField(
      controller: _text,
      autofocus: true,
      keyboardType: TextInputType.number,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(5)],
      keyboardAppearance: Brightness.dark,
      cursorColor: _white,
      style: vt(20, 800, color: _white, height: 1.3),
      decoration: _field('0'),
      onSubmitted: (_) => _done(),
    ),
  );
}

class _PinDialog extends StatefulWidget {
  const _PinDialog();

  @override
  State<_PinDialog> createState() => _PinDialogState();
}

class _PinDialogState extends State<_PinDialog> {
  final TextEditingController _pin = TextEditingController();
  bool _short = false;

  @override
  void dispose() {
    _pin.dispose();
    super.dispose();
  }

  void _done() {
    if (_pin.text.length == 4) {
      Navigator.of(context).pop(_pin.text);
    } else {
      setState(() => _short = true);
    }
  }

  @override
  Widget build(BuildContext context) => _Card(
    title: 'Zgjidh një PIN me 4 shifra',
    text: _short ? 'PIN-i duhet të ketë 4 shifra.' : 'Do të kërkohet sa herë që hapet Muhasebja.',
    yes: 'Vendose',
    onYes: _done,
    child: _PinField(controller: _pin, onSubmitted: (_) => _done()),
  );
}
