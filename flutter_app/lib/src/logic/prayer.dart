/// Prayer times and everything derived from them: the rows of a day, the forbidden times,
/// the sky phase, the sun/moon position, the "next prayer" card and the Sabah alarm suggestion.
///
/// Times come from the BIK Takvim, stored in standard time (UTC+1); summer time is added here.
library;

import 'dart:math' as math;

import '../data/vaktet_base.dart';
import 'calendar_notes.dart';
import 'cities.dart';
import 'day.dart';
import 'format.dart';
import 'sky_scene.dart';
import 'umm_al_qura.dart';

export 'sky_scene.dart' show MoonState, SkyBlend, SkyScene;

enum PrayerKey { imsak, sabah, sunrise, dhuhr, dreka, asr, maghrib, isha }

class DayTime {
  const DayTime(this.local, this.instant);

  /// Minutes after local midnight.
  final int local;

  /// Epoch milliseconds.
  final int instant;
}

class PrayerRow {
  const PrayerRow(this.name, this.key, this.local, this.instant);

  final String name;
  final PrayerKey key;

  /// Minutes after local midnight.
  final int local;

  /// Epoch milliseconds.
  final int instant;
}

/// Index into the base table. The Takvim repeats every year by calendar date; 29 Feb uses 28 Feb.
int baseIndex(Day day) {
  final d = day.m == 2 && day.d == 29 ? 28 : day.d;
  return DateTime.utc(2026, day.m, d).difference(DateTime.utc(2026, 1, 1)).inDays;
}

/// The seven daily times: imsak, sabah, sunrise, dhuhr, asr, maghrib, isha.
/// Uses official BIK Takvim for Kosovo cities and offline Umm al-Qura for Mecca & Medina.
List<DayTime> dayTimes(Day day, City city) {
  if (city.isUmrah && city.lat != null && city.lon != null && city.fixedUtcOffsetMin != null) {
    final off = city.fixedUtcOffsetMin!;
    final mins = ummAlQuraMinutes(day, lat: city.lat!, lon: city.lon!, utcOffsetMin: off);
    final midnightUtc = day.utcMs;
    return List<DayTime>.generate(7, (i) => DayTime(mins[i], midnightUtc + (mins[i] - off) * msPerMinute));
  }
  final idx = baseIndex(day) * 7;
  final off = kosovoOffsetForDay(day);
  final midnightUtc = day.utcMs;
  return List<DayTime>.generate(7, (i) {
    final std = vaktetBase[idx + i] + city.off; // minutes after midnight, UTC+1
    return DayTime(std + (off - 60), midnightUtc + (std - 60) * msPerMinute);
  });
}

final Map<String, List<PrayerRow>> _rowsCache = {};

/// Rows for one day, in time order (the countdown targets).
/// Obligatory times follow the BIK Takvim (Dreka on the full hour) for Kosovo,
/// and exact Umm al-Qura Haram/Nabawi Adhan times for Mecca & Medina.
List<PrayerRow> dayRows(Day day, City city) {
  final cacheKey = '$day:${city.id}';
  final hit = _rowsCache[cacheKey];
  if (hit != null) return hit;
  final t = dayTimes(day, city);
  final friday = day.weekday == 5;
  final dh = t[3];
  final drekaLocal = city.isUmrah ? dh.local : (dh.local % 60 == 0 ? dh.local : (dh.local ~/ 60 + 1) * 60);
  final rows = <PrayerRow>[
    PrayerRow(city.isUmrah ? 'Fexhri (Sabahu)' : 'Imsaku', PrayerKey.imsak, t[0].local, t[0].instant),
    PrayerRow('Sabahu', PrayerKey.sabah, t[1].local, t[1].instant),
    PrayerRow('Lindja e diellit', PrayerKey.sunrise, t[2].local, t[2].instant),
    PrayerRow(friday ? 'Hyrja e xhumasë' : 'Hyrja e drekës', PrayerKey.dhuhr, dh.local, dh.instant),
    PrayerRow(
      friday ? 'Xhumaja' : 'Dreka',
      PrayerKey.dreka,
      drekaLocal,
      dh.instant + (drekaLocal - dh.local) * msPerMinute,
    ),
    PrayerRow('Ikindia', PrayerKey.asr, t[4].local, t[4].instant),
    PrayerRow('Akshami', PrayerKey.maghrib, t[5].local, t[5].instant),
    PrayerRow('Jacia', PrayerKey.isha, t[6].local, t[6].instant),
  ];
  if (_rowsCache.length > 200) _rowsCache.clear();
  return _rowsCache[cacheKey] = rows;
}

PrayerRow rowOf(List<PrayerRow> rows, PrayerKey key) => rows.firstWhere((r) => r.key == key);

// ---------- Forbidden times ----------

class ForbiddenWindow {
  const ForbiddenWindow(this.name, this.start, this.end, this.label);

  final String name;
  final int start;
  final int end;
  final String label;
}

/// Prohibited times: 15 min after sunrise, 10 min before dhuhr begins, 15 min before sunset (Akshami).
List<ForbiddenWindow> forbiddenWindows(List<PrayerRow> rows) {
  ForbiddenWindow w(String name, PrayerRow r, int from, int to) => ForbiddenWindow(
    name,
    r.instant + from * msPerMinute,
    r.instant + to * msPerMinute,
    '${fmtTime(r.local + from)} – ${fmtTime(r.local + to)}',
  );
  return [
    w('Lindja e diellit', rowOf(rows, PrayerKey.sunrise), 0, 15),
    w('Zeniti', rowOf(rows, PrayerKey.dhuhr), -10, 0),
    w('Perëndimi i diellit', rowOf(rows, PrayerKey.maghrib), -15, 0),
  ];
}

// ---------- Sky ----------

/// night = Jacia · dawn = Sabahu · morning = after sunrise · noon = Dreka · afternoon = Ikindia · dusk = Akshami.
enum SkyPhase { night, dawn, morning, noon, afternoon, dusk }

SkyPhase skyPhase(List<PrayerRow> rows, int now) {
  int at(PrayerKey k) => rowOf(rows, k).instant;
  if (now < at(PrayerKey.imsak)) return SkyPhase.night;
  if (now < at(PrayerKey.sunrise)) return SkyPhase.dawn;
  if (now < at(PrayerKey.dhuhr)) return SkyPhase.morning;
  if (now < at(PrayerKey.asr)) return SkyPhase.noon;
  if (now < at(PrayerKey.maghrib)) return SkyPhase.afternoon;
  if (now < at(PrayerKey.isha)) return SkyPhase.dusk;
  return SkyPhase.night;
}

/// Where the sun or moon is, as fractions of the card's width and height.
class OrbState {
  const OrbState({required this.sun, required this.x, required this.y, required this.yFocus, required this.yFull});

  final bool sun;
  final double x;

  /// Normal card.
  final double y;

  /// Taller centred card (prayer list hidden): a flatter arc in its own band of sky above the text.
  final double yFocus;

  /// Full-screen sky: a wide arc between the header and the prayer name.
  final double yFull;
}

/// The sun travels from sunrise to sunset along an arc; the moon from sunset to the next sunrise.
OrbState orbAt(List<PrayerRow> rows, int now) {
  final rise = rowOf(rows, PrayerKey.sunrise).instant;
  final set = rowOf(rows, PrayerKey.maghrib).instant;
  var sun = true;
  double p;
  if (now >= rise && now <= set) {
    p = (now - rise) / (set - rise);
  } else {
    sun = false;
    final from = now > set ? set : set - msPerDay;
    final to = now > set ? rise + msPerDay : rise;
    p = (now - from) / (to - from);
  }
  p = p.clamp(0.0, 1.0);
  final s = math.sin(math.pi * p);
  return OrbState(sun: sun, x: 0.12 + 0.76 * p, y: 0.34 - 0.24 * s, yFocus: 0.16 - 0.08 * s, yFull: 0.3 - 0.1 * s);
}

// ---------- The "next prayer" card ----------

class NextCardModel {
  const NextCardModel({
    required this.forbidden,
    required this.intro,
    required this.name,
    required this.time,
    required this.countdownLabel,
    required this.target,
    this.altText,
    this.altTarget,
    this.currentPrayerText,
    this.endsAt,
    this.ending = false,
  });

  /// True while a forbidden time is running (the card turns red).
  final bool forbidden;
  final String intro;
  final String name;
  final String time;
  final String countdownLabel;

  /// Epoch milliseconds the big countdown runs to.
  final int target;
  final String? altText;
  final int? altTarget;

  /// Which prayer has already entered, e.g. "Ikindia hyri".
  final String? currentPrayerText;

  /// When the current prayer's time runs out (epoch ms), if a prayer's time is running.
  final int? endsAt;

  /// The last 20 minutes of the current prayer's time: the countdown turns orange, then red.
  final bool ending;
}

/// How long a prayer's entry is told ("Akshami tashmë ka hyrë"), and when "Koha e akshamit po mbaron" starts.
const int justEnteredMinutes = 30;
const int endingMinutes = 20;

NextCardModel nextCard({required int now, required Day day, required List<PrayerRow> rows, required City city}) {
  var intro = 'Namazi i ardhshëm';
  PrayerRow? next;
  for (final r in rows) {
    if (r.instant > now) {
      next = r;
      break;
    }
  }
  if (next == null) {
    next = dayRows(day.addDays(1), city).first;
    intro = 'Nesër';
  }

  ForbiddenWindow? active;
  for (final w in forbiddenWindows(rows)) {
    if (now >= w.start && now < w.end) {
      active = w;
      break;
    }
  }

  if (active != null) {
    final showNext = next.instant != active.end;
    return NextCardModel(
      forbidden: true,
      intro: 'Kohë e ndaluar për namaz',
      name: active.name,
      time: active.label,
      countdownLabel: 'deri sa të kalojë',
      target: active.end,
      altText: showNext ? 'Namazi i ardhshëm: ${next.name} ${fmtTime(next.local)}' : null,
      altTarget: showNext ? next.instant : null,
    );
  }

  String? altText;
  int? altTarget;
  // After midnight, while waiting for Imsaku, also show when Sabahu can be prayed.
  if (next.key == PrayerKey.imsak && intro != 'Nesër') {
    final sabah = rowOf(rows, PrayerKey.sabah);
    altText = 'Sabahu mund të falet në ${fmtTime(sabah.local)}, pas';
    altTarget = sabah.instant;
  }
  String? currentPrayerText;
  final imsak = rowOf(rows, PrayerKey.imsak);
  final sabah = rowOf(rows, PrayerKey.sabah);
  final sunrise = rowOf(rows, PrayerKey.sunrise);
  final dreka = rowOf(rows, PrayerKey.dreka);
  final asr = rowOf(rows, PrayerKey.asr);
  final maghrib = rowOf(rows, PrayerKey.maghrib);
  final isha = rowOf(rows, PrayerKey.isha);

  // The prayer whose time is running: its name, its name in the genitive, and when its time starts and ends.
  ({String nom, String gen, int start, int end})? cur;
  if (now >= isha.instant) {
    cur = (
      nom: 'Jacia',
      gen: 'jacisë',
      start: isha.instant,
      end: rowOf(dayRows(day.addDays(1), city), PrayerKey.imsak).instant,
    );
  } else if (now >= maghrib.instant) {
    cur = (nom: 'Akshami', gen: 'akshamit', start: maghrib.instant, end: isha.instant);
  } else if (now >= asr.instant) {
    cur = (nom: 'Ikindia', gen: 'ikindisë', start: asr.instant, end: maghrib.instant);
  } else if (now >= dreka.instant) {
    cur = day.weekday == 5
        ? (nom: 'Xhumaja', gen: 'xhumasë', start: dreka.instant, end: asr.instant)
        : (nom: 'Dreka', gen: 'drekës', start: dreka.instant, end: asr.instant);
  } else if (now >= sunrise.instant) {
    currentPrayerText = 'Dielli tashmë ka lindur';
  } else if (now >= sabah.instant) {
    cur = (nom: 'Sabahu', gen: 'sabahut', start: sabah.instant, end: sunrise.instant);
  } else if (now >= imsak.instant) {
    currentPrayerText = 'Imsaku tashmë ka hyrë';
  } else {
    cur = (
      nom: 'Jacia',
      gen: 'jacisë',
      start: rowOf(dayRows(day.addDays(-1), city), PrayerKey.isha).instant,
      end: imsak.instant,
    );
  }
  var ending = false;
  if (cur != null) {
    if (cur.end - now <= endingMinutes * msPerMinute) {
      ending = true;
      currentPrayerText = 'Koha e ${cur.gen} po mbaron';
    } else if (now - cur.start < justEnteredMinutes * msPerMinute) {
      currentPrayerText = '${cur.nom} tashmë ka hyrë';
    } else {
      currentPrayerText = 'Koha për namazin e ${cur.gen}';
    }
  }

  return NextCardModel(
    forbidden: false,
    intro: intro,
    name: next.name,
    time: fmtTime(next.local),
    countdownLabel: 'deri në fillim',
    target: next.instant,
    altText: altText,
    altTarget: altTarget,
    currentPrayerText: currentPrayerText,
    endsAt: cur?.end,
    ending: ending,
  );
}

// ---------- Sabah alarm suggestion ----------

class AlarmModel {
  const AlarmModel(this.time, this.sub);

  final String time;
  final String sub;
}

/// Suggested alarm for Sabahu: a set number of minutes before sunrise (default 30).
/// Shown after Jacia has passed (for tomorrow) and after midnight until the alarm time (for today).
({int local, int instant, int sunrise}) _alarmOf(List<PrayerRow> r, int offsetMinutes) {
  final sun = rowOf(r, PrayerKey.sunrise);
  final sabah = rowOf(r, PrayerKey.sabah);
  var local = sun.local - offsetMinutes;
  var instant = sun.instant - offsetMinutes * msPerMinute;
  if (instant < sabah.instant) {
    local = sabah.local;
    instant = sabah.instant;
  }
  return (local: local, instant: instant, sunrise: sun.local);
}

AlarmModel? alarmSuggestion({
  required int now,
  required Day day,
  required List<PrayerRow> rows,
  required City city,
  required int offsetMinutes,
}) {
  ({int local, int instant, int sunrise}) alarmOf(List<PrayerRow> r) => _alarmOf(r, offsetMinutes);

  final todayAlarm = alarmOf(rows);
  final isha = rowOf(rows, PrayerKey.isha);
  ({int local, int instant, int sunrise})? alarm;
  var when = '';
  if (now >= isha.instant) {
    alarm = alarmOf(dayRows(day.addDays(1), city));
    when = 'Nesër';
  } else if (now < todayAlarm.instant) {
    alarm = todayAlarm;
    when = 'Sot';
  }
  if (alarm == null) return null;
  return AlarmModel(
    fmtTime(alarm.local),
    '$when, $offsetMinutes min para lindjes së diellit (${fmtTime(alarm.sunrise)})',
  );
}

/// The Sabah alarm on the home screen: from Jacia until Imsaku, for the morning that is coming.
AlarmModel? homeAlarmSuggestion({
  required int now,
  required Day day,
  required List<PrayerRow> rows,
  required City city,
  required int offsetMinutes,
}) {
  final isha = rowOf(rows, PrayerKey.isha), imsak = rowOf(rows, PrayerKey.imsak);
  final String when;
  final ({int local, int instant, int sunrise}) alarm;
  if (now >= isha.instant) {
    alarm = _alarmOf(dayRows(day.addDays(1), city), offsetMinutes);
    when = 'nesër';
  } else if (now < imsak.instant) {
    alarm = _alarmOf(rows, offsetMinutes);
    when = 'sot';
  } else {
    return null;
  }
  return AlarmModel(
    fmtTime(alarm.local),
    '$offsetMinutes min para lindjes së diellit ($when ${fmtTime(alarm.sunrise)})',
  );
}

// ---------- Everything the Today screen shows ----------

class TodayModel {
  const TodayModel({
    required this.day,
    required this.isToday,
    required this.rows,
    required this.nextRow,
    required this.card,
    required this.alarm,
    required this.phase,
    required this.orb,
    required this.scene,
    required this.dayFraction,
    this.homeAlarm,
    this.nafile,
    this.notes = const [],
  });

  /// The Sabah alarm shown on the sky itself, from Jacia until Imsaku (today only).
  final AlarmModel? homeAlarm;

  /// A voluntary prayer whose time it is (today only).
  final NafileHint? nafile;

  /// What the calendar notes for the day shown.
  final List<DayNote> notes;

  /// The day shown is a Friday (Xhumaja).
  bool get friday => day.weekday == 5;

  /// The night before Friday: from Akshami on Thursday until Imsaku on Friday.
  bool fridayNightAt(int now) =>
      (day.weekday == 4 && now >= rowOf(rows, PrayerKey.maghrib).instant) ||
      (day.weekday == 5 && now < rowOf(rows, PrayerKey.imsak).instant);

  final Day day;
  final bool isToday;
  final List<PrayerRow> rows;

  /// The row to highlight in the list (today only; none once Jacia has passed).
  final PrayerRow? nextRow;
  final NextCardModel? card;
  final AlarmModel? alarm;
  final SkyPhase phase;
  final OrbState orb;

  /// The Moon and the scenes of the current hour.
  final SkyScene scene;

  /// How far through today we are, 0–1 (for the line under the card).
  final double dayFraction;

  bool isPast(PrayerRow r, int now) => isToday && r.instant <= now;
}

TodayModel computeToday({
  required int now,
  required Day today,
  required Day selected,
  required City city,
  required int alarmOffset,
  int hijriAdj = 0,
}) {
  final isToday = selected == today;
  final rows = dayRows(selected, city);
  final todayRows = isToday ? rows : dayRows(today, city);
  PrayerRow? nextRow;
  if (isToday) {
    for (final r in rows) {
      if (r.instant > now) {
        nextRow = r;
        break;
      }
    }
  }
  final midnight = today.utcMs - cityOffsetForDay(today, city.fixedUtcOffsetMin) * msPerMinute;
  return TodayModel(
    day: selected,
    isToday: isToday,
    rows: rows,
    nextRow: nextRow,
    card: isToday ? nextCard(now: now, day: selected, rows: rows, city: city) : null,
    alarm: isToday
        ? alarmSuggestion(now: now, day: selected, rows: rows, city: city, offsetMinutes: alarmOffset)
        : null,
    phase: skyPhase(todayRows, now),
    orb: orbAt(todayRows, now),
    scene: skySceneAt(todayRows, now, today, warmClimate: city.isUmrah),
    dayFraction: ((now - midnight) / msPerDay).clamp(0.0, 1.0),
    homeAlarm: isToday
        ? homeAlarmSuggestion(now: now, day: selected, rows: rows, city: city, offsetMinutes: alarmOffset)
        : null,
    nafile: isToday ? nafileAt(now: now, day: selected, rows: rows, city: city) : null,
    notes: notesFor(selected, hijriAdj: hijriAdj, city: city),
  );
}
