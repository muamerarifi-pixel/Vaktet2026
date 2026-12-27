/// Muhasebe: the nightly account with oneself. The marks of the day, the missed prayers still owed (kaza), and
/// the copy format it shares with the Muhasebe app, so notes can move from one to the other.
library;

import 'dart:convert';
import 'dart:math' as math;

import 'day.dart';
import 'prayer.dart';

/// The five daily prayers, with the names the Muhasebe app keeps them under.
enum Fard {
  sabah('Sabahu', 'sabahun', 'sabahu', PrayerKey.sabah),
  dreke('Dreka', 'drekën', 'dreka', PrayerKey.dreka),
  ikindi('Ikindia', 'ikindinë', 'ikindia', PrayerKey.asr),
  aksham('Akshami', 'akshamin', 'akshami', PrayerKey.maghrib),
  jaci('Jacia', 'jacinë', 'jacia', PrayerKey.isha);

  const Fard(this._title, this._object, this.low, this.key);

  final String _title;
  final String _object;

  /// Inside a sentence ("… kërkon sabahu").
  final String low;

  /// Its row in the day's times.
  final PrayerKey key;

  /// On Fridays, Dreka is Xhumaja.
  String title(Day? day) => this == dreke && day?.weekday == 5 ? 'Xhumaja' : _title;

  /// After "Si e fale …?".
  String object(Day? day) => this == dreke && day?.weekday == 5 ? 'xhumanë' : _object;
}

enum Mark {
  onTime('k', 'në kohë', 'Në kohë'),
  late('v', 'me vonesë', 'Me vonesë'),
  missed('h', 'pa falur', 'Nuk e fala');

  const Mark(this.code, this.label, this.choice);

  final String code;
  final String label;
  final String choice;

  static Mark? of(Object? code) {
    for (final m in values) {
      if (m.code == code) return m;
    }
    return null;
  }
}

/// How yesterday's promise went.
enum Kept {
  yes('po', 'E mbajta'),
  partly('pj', 'Pjesërisht'),
  no('jo', 'Jo këtë herë');

  const Kept(this.code, this.label);

  final String code;
  final String label;
}

/// What can be owed besides the five: Vitri and fasting days, counted by hand.
const String vitri = 'vitri';
const String fasting = 'agjerim';

class Deed {
  const Deed(this.id, this.text);

  final String id;
  final String text;
}

const List<Deed> defaultDeeds = [
  Deed('kuran', 'Lexova Kuran'),
  Deed('dhikr1', 'Bëra dhikrin e mëngjesit'),
  Deed('dhikr2', 'Bëra dhikrin e mbrëmjes'),
  Deed('sadaka', 'Dhashë sadaka ose ndihmova dikë'),
  Deed('gjuha', 'E ruajta gjuhën nga përgojimi'),
  Deed('shikimi', 'E ula shikimin'),
  Deed('familja', 'U solla mirë me familjen'),
  Deed('istigfar', 'Bëra istigfar'),
];

class DayLog {
  final Map<Fard, Mark> marks = {};
  final Set<String> deeds = {};
  String good = '';
  String plan = '';
  Kept? kept;

  /// When the day was closed, in epoch milliseconds.
  int? closed;

  bool get hasNotes => marks.isNotEmpty || deeds.isNotEmpty || good.trim().isNotEmpty || plan.trim().isNotEmpty;
  bool get isEmpty => !hasNotes && closed == null && kept == null;
}

final RegExp _dayKey = RegExp(r'^\d{4}-\d{2}-\d{2}$');
final RegExp _deedId = RegExp(r'^[\w-]{1,40}$');
const int _maxText = 5000;

String _cut(Object? v, int max) => v is! String ? '' : (v.length > max ? v.substring(0, max) : v);

class MuhasebeData {
  MuhasebeData();

  final Map<String, DayLog> days = {};

  /// Per prayer (and Vitri, fasting): what was owed to begin with, and how many were made up since.
  final Map<String, ({int base, int made})> _owed = {
    for (final f in Fard.values) f.name: (base: 0, made: 0),
    vitri: (base: 0, made: 0),
    fasting: (base: 0, made: 0),
  };

  List<Deed> deeds = [...defaultDeeds];
  int? lastCopy;

  /// Reads only the fields it knows, with the right types: what is kept on the phone and copies from a file.
  /// Null when it is not a Muhasebe copy at all.
  static MuhasebeData? tryParse(String text, {bool copy = false}) {
    Object? raw;
    try {
      raw = jsonDecode(text);
    } on FormatException {
      return null;
    }
    if (raw is! Map || raw['days'] is! Map) return null;
    if (copy && raw['app'] != 'muhasebe') return null;
    final data = MuhasebeData();
    (raw['days'] as Map).forEach((k, v) {
      if (k is! String || !_dayKey.hasMatch(k) || v is! Map) return;
      final log = DayLog();
      if (v['p'] case final Map p) {
        for (final f in Fard.values) {
          final m = Mark.of(p[f.name]);
          if (m != null) log.marks[f] = m;
        }
      }
      if (v['d'] case final Map d) {
        d.forEach((id, on) {
          if (id is String && _deedId.hasMatch(id) && (on == 1 || on == true)) log.deeds.add(id);
        });
      }
      log.good = _cut(v['good'], _maxText);
      log.plan = _cut(v['plan'], _maxText);
      for (final kept in Kept.values) {
        if (kept.code == v['kept']) log.kept = kept;
      }
      if (v['closed'] case final num at) log.closed = at.toInt();
      if (!log.isEmpty) data.days[k] = log;
    });
    if (raw['kaza'] case final Map kaza) {
      for (final id in data._owed.keys.toList()) {
        if (kaza[id] case final Map one) {
          int whole(Object? n) => n is num && n.isFinite ? n.toInt().clamp(-999999, 999999) : 0;
          data._owed[id] = (base: whole(one['base']), made: whole(one['made']));
        }
      }
    }
    if (raw['deeds'] case final List list) {
      data.deeds = [
        for (final d in list)
          if (d is Map &&
              d['id'] is String &&
              _deedId.hasMatch(d['id'] as String) &&
              _cut(d['text'], 120).trim().isNotEmpty)
            Deed(d['id'] as String, _cut(d['text'], 120).trim()),
      ];
    }
    if (raw['lastBackup'] case final num at) data.lastCopy = at.toInt();
    data._settle();
    return data;
  }

  String toJson({bool copy = false}) => jsonEncode({
    if (copy) 'app': 'muhasebe',
    'v': 1,
    'days': {
      for (final e in days.entries)
        e.key: {
          'p': {for (final m in e.value.marks.entries) m.key.name: m.value.code},
          'd': {for (final id in e.value.deeds) id: 1},
          'good': e.value.good,
          'plan': e.value.plan,
          if (e.value.kept != null) 'kept': e.value.kept!.code,
          if (e.value.closed != null) 'closed': e.value.closed,
        },
    },
    'kaza': {
      for (final e in _owed.entries) e.key: {'base': e.value.base, 'made': e.value.made},
    },
    'deeds': [
      for (final d in deeds) {'id': d.id, 'text': d.text},
    ],
    if (lastCopy != null) 'lastBackup': lastCopy,
  });

  DayLog log(Day day) => days['$day'] ?? DayLog();

  /// Changes a day, and forgets it when nothing is left in it.
  void edit(Day day, void Function(DayLog) change) {
    final log = days['$day'] ?? DayLog();
    change(log);
    if (log.isEmpty) {
      days.remove('$day');
    } else {
      days['$day'] = log;
    }
    _settle();
  }

  int _sum(String id) {
    final o = _owed[id]!;
    var missed = 0;
    for (final f in Fard.values) {
      if (f.name == id) missed = days.values.where((d) => d.marks[f] == Mark.missed).length;
    }
    return o.base + missed - o.made;
  }

  /// How many of [id] (a [Fard]'s name, [vitri] or [fasting]) are still owed.
  int owed(String id) => math.max(0, _sum(id));

  int get owedPrayers => [for (final f in Fard.values) owed(f.name), owed(vitri)].fold(0, (a, b) => a + b);

  /// With one of each a day: the days until nothing is owed.
  int get daysToFinish => [for (final f in Fard.values) owed(f.name), owed(vitri)].fold(0, math.max);

  void madeUpOne(String id) {
    if (owed(id) == 0) return;
    final o = _owed[id]!;
    _owed[id] = (base: o.base, made: o.made + 1);
  }

  void setOwed(String id, int count) {
    final o = _owed[id]!;
    _owed[id] = (base: o.base + count.clamp(0, 99999) - _sum(id), made: o.made);
  }

  /// When a day is corrected after its kaza was made up, the count goes back to zero, not below it.
  void _settle() {
    for (final id in _owed.keys.toList()) {
      final s = _sum(id);
      if (s < 0) _owed[id] = (base: _owed[id]!.base - s, made: _owed[id]!.made);
    }
  }
}

/// SHA-256 as hex. The lock only hides the notes from someone holding the phone, so no package is added for it.
String sha256Hex(List<int> message) {
  const mask = 0xFFFFFFFF;
  bool prime(int n) {
    for (var i = 2; i * i <= n; i++) {
      if (n % i == 0) return false;
    }
    return true;
  }

  // the first 32 bits of the fractional part of a root, exactly: floor(root(n) · 2^32) mod 2^32
  int root(int n, int k) {
    final target = BigInt.from(n) << (32 * k);
    var lo = BigInt.zero, hi = BigInt.one << 40;
    while (hi - lo > BigInt.one) {
      final mid = (lo + hi) >> 1;
      if (mid.pow(k) <= target) {
        lo = mid;
      } else {
        hi = mid;
      }
    }
    return (lo & BigInt.from(mask)).toInt();
  }

  final primes = <int>[
    for (var n = 2; n < 312; n++)
      if (prime(n)) n,
  ];
  final k = [for (final p in primes.take(64)) root(p, 3)];
  final h = [for (final p in primes.take(8)) root(p, 2)];
  int rotr(int x, int n) => ((x >> n) | (x << (32 - n))) & mask;

  final bytes = [...message, 0x80];
  while (bytes.length % 64 != 56) {
    bytes.add(0);
  }
  final bits = message.length * 8;
  bytes.addAll([0, 0, 0, 0, for (var s = 24; s >= 0; s -= 8) (bits >> s) & 0xFF]);
  for (var o = 0; o < bytes.length; o += 64) {
    final w = [
      for (var i = 0; i < 16; i++)
        bytes[o + i * 4] << 24 | bytes[o + i * 4 + 1] << 16 | bytes[o + i * 4 + 2] << 8 | bytes[o + i * 4 + 3],
    ];
    for (var i = 16; i < 64; i++) {
      final a = w[i - 15], b = w[i - 2];
      final s0 = rotr(a, 7) ^ rotr(a, 18) ^ (a >> 3), s1 = rotr(b, 17) ^ rotr(b, 19) ^ (b >> 10);
      w.add((w[i - 16] + s0 + w[i - 7] + s1) & mask);
    }
    final v = [...h];
    for (var i = 0; i < 64; i++) {
      final s1 = rotr(v[4], 6) ^ rotr(v[4], 11) ^ rotr(v[4], 25);
      final ch = (v[4] & v[5]) ^ (~v[4] & mask & v[6]);
      final t1 = (v[7] + s1 + ch + k[i] + w[i]) & mask;
      final s0 = rotr(v[0], 2) ^ rotr(v[0], 13) ^ rotr(v[0], 22);
      final maj = (v[0] & v[1]) ^ (v[0] & v[2]) ^ (v[1] & v[2]);
      v
        ..insert(0, (t1 + s0 + maj) & mask)
        ..removeLast();
      v[4] = (v[4] + t1) & mask;
    }
    for (var i = 0; i < 8; i++) {
      h[i] = (h[i] + v[i]) & mask;
    }
  }
  return [for (final x in h) x.toRadixString(16).padLeft(8, '0')].join();
}
