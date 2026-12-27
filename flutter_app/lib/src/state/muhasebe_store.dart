import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../logic/day.dart';
import '../logic/muhasebe.dart';

/// Muhasebe's notes, kept on the phone with the other settings. It tells its listeners when a mark, the kaza or
/// the list changes; words being typed are saved a moment later, without building the screens again.
class MuhasebeStore extends ChangeNotifier {
  MuhasebeStore(this._prefs) {
    data = MuhasebeData.tryParse(_prefs.getString(_kData) ?? '') ?? MuhasebeData();
    reminderMin = _prefs.getInt(_kReminder) ?? 0;
    if (!reminderChoices.contains(reminderMin)) reminderMin = 0;
  }

  static const _kData = 'muhasebe';
  static const _kReminder = 'muhasebe_reminder';
  static const _kPin = 'muhasebe_pin';

  /// Minutes after Jacia; 0 for no reminder.
  static const List<int> reminderChoices = [0, 15, 30, 60, 90];

  final SharedPreferences _prefs;
  late MuhasebeData data;
  late int reminderMin;
  Timer? _later;

  /// Whether the reminder was ever set (or refused), so switching Muhasebe on asks for it only once.
  bool get reminderChosen => _prefs.containsKey(_kReminder);

  DayLog log(Day day) => data.log(day);

  void _save() {
    _later?.cancel();
    _later = null;
    _prefs.setString(_kData, data.toJson());
  }

  void _changed() {
    _save();
    notifyListeners();
  }

  /// Saves now what was still waiting to be saved.
  void flush() {
    if (_later != null) _save();
  }

  @override
  void dispose() {
    flush();
    super.dispose();
  }

  /// Marks a prayer; the same mark again takes it off.
  void mark(Day day, Fard f, Mark m) {
    data.edit(day, (d) => d.marks[f] == m ? d.marks.remove(f) : d.marks[f] = m);
    _changed();
  }

  void allOnTime(Day day) {
    data.edit(day, (d) {
      for (final f in Fard.values) {
        d.marks[f] = Mark.onTime;
      }
    });
    _changed();
  }

  void toggleDeed(Day day, String id) {
    data.edit(day, (d) => d.deeds.contains(id) ? d.deeds.remove(id) : d.deeds.add(id));
    _changed();
  }

  void setKept(Day day, Kept kept) {
    data.edit(day, (d) => d.kept = d.kept == kept ? null : kept);
    _changed();
  }

  void write(Day day, {String? good, String? plan}) {
    data.edit(day, (d) {
      if (good != null) d.good = good;
      if (plan != null) d.plan = plan;
    });
    _later?.cancel();
    _later = Timer(const Duration(milliseconds: 400), _save);
  }

  void close(Day day, int nowMs) {
    data.edit(day, (d) => d.closed = nowMs);
    _changed();
  }

  void madeUpOne(String id) {
    data.madeUpOne(id);
    _changed();
  }

  void setOwed(String id, int count) {
    data.setOwed(id, count);
    _changed();
  }

  /// Adds a deed of one's own; one of the first ones comes back with its old marks.
  void addDeed(String text) {
    final t = text.trim();
    if (t.isEmpty) return;
    final known = defaultDeeds.where((d) => d.text == t && !data.deeds.any((x) => x.id == d.id));
    data.deeds = [
      ...data.deeds,
      known.isNotEmpty ? known.first : Deed('x${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}', t),
    ];
    _changed();
  }

  void removeDeed(String id) {
    data.deeds = [
      for (final d in data.deeds)
        if (d.id != id) d,
    ];
    _changed();
  }

  void setReminder(int min) {
    reminderMin = min;
    _prefs.setInt(_kReminder, min);
    notifyListeners();
  }

  // ---------- Copies ----------

  void copySaved(int nowMs) {
    data.lastCopy = nowMs;
    _changed();
  }

  void replaceWith(MuhasebeData copy) {
    data = copy;
    _changed();
  }

  /// Forgets everything, the lock too.
  void erase() {
    data = MuhasebeData();
    _prefs.remove(_kPin);
    _changed();
  }

  // ---------- The lock ----------

  bool get locked => _prefs.getString(_kPin) != null;

  static String _hash(String pin, String salt) => sha256Hex(utf8.encode('$salt:$pin'));

  void setPin(String? pin) {
    if (pin == null) {
      _prefs.remove(_kPin);
    } else {
      final random = Random.secure();
      final salt = [for (var i = 0; i < 12; i++) random.nextInt(256).toRadixString(16).padLeft(2, '0')].join();
      _prefs.setString(_kPin, '$salt:${_hash(pin, salt)}');
    }
    notifyListeners();
  }

  bool pinIsRight(String pin) {
    final kept = _prefs.getString(_kPin)?.split(':');
    return kept != null && kept.length == 2 && _hash(pin, kept[0]) == kept[1];
  }
}
