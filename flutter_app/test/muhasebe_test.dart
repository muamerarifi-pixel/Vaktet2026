// Muhasebe: the marks, the kaza, the copies shared with the Muhasebe app, and the lock.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vaktet/src/logic/day.dart';
import 'package:vaktet/src/logic/muhasebe.dart';

void main() {
  const day = Day(2026, 12, 27);

  test('a missed prayer is owed until it is made up, and a correction never takes the count below zero', () {
    final d = MuhasebeData();
    d.edit(day, (x) => x.marks[Fard.sabah] = Mark.missed);
    expect(d.owed('sabah'), 1);
    d.madeUpOne('sabah');
    expect(d.owed('sabah'), 0);
    d.madeUpOne('sabah'); // nothing left: nothing happens
    // it was prayed after all, and then another day is missed
    d.edit(day, (x) => x.marks[Fard.sabah] = Mark.late);
    expect(d.owed('sabah'), 0);
    d.edit(day.addDays(1), (x) => x.marks[Fard.sabah] = Mark.missed);
    expect(d.owed('sabah'), 1);
    d.setOwed('sabah', 40);
    d.setOwed(vitri, 3);
    expect(d.owed('sabah'), 40);
    expect(d.owedPrayers, 43);
    expect(d.daysToFinish, 40);
    d.setOwed('sabah', 0);
    expect(d.owed('sabah'), 0);
  });

  test('an emptied day is forgotten', () {
    final d = MuhasebeData();
    d.edit(day, (x) => x.deeds.add('kuran'));
    d.edit(day, (x) => x.deeds.remove('kuran'));
    expect(d.days, isEmpty);
  });

  test('a copy from the Muhasebe app comes over whole, and goes back the same', () {
    final text = File('test/fixtures/muhasebe_copy.json').readAsStringSync();
    final raw = jsonDecode(text) as Map<String, dynamic>;
    final d = MuhasebeData.tryParse(text, copy: true)!;
    expect(d.days.length, (raw['days'] as Map).length);
    expect(d.log(const Day(2026, 12, 23)).plan, 'Të zgjohem 10 minuta para sabahut.');
    expect(d.log(const Day(2026, 12, 24)).kept, Kept.yes);
    expect(d.owed('sabah'), greaterThanOrEqualTo(12));
    expect(d.owed(vitri), 3);
    final back = jsonDecode(d.toJson(copy: true)) as Map<String, dynamic>;
    expect(back['days'], raw['days']);
    expect(back['deeds'], raw['deeds']);
    expect(back['app'], 'muhasebe');
  });

  test('other files are refused, and broken fields are left out', () {
    expect(MuhasebeData.tryParse('not json', copy: true), isNull);
    expect(MuhasebeData.tryParse('{"app":"x","days":{}}', copy: true), isNull);
    expect(MuhasebeData.tryParse('[1,2]'), isNull);
    final d = MuhasebeData.tryParse(
      '{"app":"muhasebe","days":{"bad":{},"2026-12-01":{"p":{"sabah":"zz","dreke":"k"},"d":{"kuran":1,"b d":1},"good":7,"closed":"x"}},"kaza":{"sabah":{"base":"9"}},"deeds":[{"id":"a","text":" "},5]}',
      copy: true,
    )!;
    expect(d.days.keys, ['2026-12-01']);
    expect(d.log(const Day(2026, 12, 1)).marks, {Fard.dreke: Mark.onTime});
    expect(d.log(const Day(2026, 12, 1)).deeds, {'kuran'});
    expect(d.owed('sabah'), 0);
    expect(d.deeds, isEmpty);
  });

  test('SHA-256 is the real one', () {
    expect(sha256Hex(utf8.encode('')), 'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855');
    expect(sha256Hex(utf8.encode('abc')), 'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad');
    expect(sha256Hex(List.filled(200, 97)), 'c2a908d98f5df987ade41b5fce213067efbcc21ef2240212a41e54b5e7c28ae5');
  });
}
