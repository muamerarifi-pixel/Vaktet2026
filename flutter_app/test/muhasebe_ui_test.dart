// Muhasebe on the real screens: hidden until switched on, the card from Jacia to Imsaku, a whole night's account,
// the kaza in the times, the reminder that follows Jacia, the lock, and no overflow on small phones.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vaktet/src/app.dart';
import 'package:vaktet/src/logic/cities.dart';
import 'package:vaktet/src/logic/day.dart';
import 'package:vaktet/src/logic/muhasebe.dart';
import 'package:vaktet/src/logic/prayer.dart';
import 'package:vaktet/src/state/app_controller.dart';
import 'package:vaktet/src/state/notification_service.dart';
import 'package:vaktet/src/ui/muhasebe.dart';

import 'test_fonts.dart';

/// Sunday 27 December 2026 in Kosovo: Jacia is at about 17:45.
int _at(int hour, [int minute = 0, int day = 27]) =>
    DateTime.utc(2026, 12, day, hour - 1, minute).millisecondsSinceEpoch;

Future<AppController> _start(
  WidgetTester tester, {
  required int Function() clock,
  Map<String, Object> prefs = const {'f_muhasebe': true},
  Size size = const Size(390, 844),
}) async {
  SharedPreferences.setMockInitialValues(prefs);
  final c = AppController(prefs: await SharedPreferences.getInstance(), clock: clock);
  tester.view.physicalSize = size * 2;
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(VaktetApp(controller: c, skyMotion: false));
  await tester.pumpAndSettle();
  return c;
}

Future<void> _end(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pumpAndSettle();
}

Future<void> _tab(WidgetTester tester, String name) async {
  await tester.tap(find.text(name));
  await tester.pumpAndSettle();
}

/// Drags the open sheet's list until [target] can be tapped.
Future<void> _scrollTo(WidgetTester tester, Finder target) async {
  for (var i = 0; i < 30 && target.hitTestable().evaluate().isEmpty; i++) {
    await tester.drag(find.byType(ListView).last, const Offset(0, -150));
    await tester.pumpAndSettle();
  }
}

void main() {
  setUpAll(loadAppFonts);

  testWidgets('it is not there until it is switched on', (tester) async {
    final c = await _start(tester, clock: () => _at(21), prefs: {});
    expect(c.on(Feature.muhasebe), isFalse);
    expect(find.byType(MuhasebeCard), findsNothing);
    expect(find.bySemanticsLabel('Muhasebe'), findsNothing);
    c.setFeature(Feature.muhasebe, true);
    await tester.pumpAndSettle();
    expect(find.byType(MuhasebeCard), findsOneWidget);
    await _end(tester);
  });

  testWidgets('the card shows from Jacia until Imsaku, and the night belongs to the day before', (tester) async {
    var now = _at(16);
    final c = await _start(tester, clock: () => now);
    expect(find.byType(MuhasebeCard), findsNothing);
    now = _at(19);
    c.tick();
    await tester.pumpAndSettle();
    expect(find.byType(MuhasebeCard), findsOneWidget);
    expect(c.muhasebeDay, const Day(2026, 12, 27));
    // 02:00 the next night: still the 27th
    now = _at(2, 0, 28);
    c.tick();
    await tester.pumpAndSettle();
    expect(c.today, const Day(2026, 12, 28));
    expect(c.muhasebeDay, const Day(2026, 12, 27));
    expect(find.byType(MuhasebeCard), findsOneWidget);
    // after Imsaku a new day has begun
    now = _at(7, 0, 28);
    c.tick();
    await tester.pumpAndSettle();
    expect(c.muhasebeDay, const Day(2026, 12, 28));
    expect(find.byType(MuhasebeCard), findsNothing);
    await _end(tester);
  });

  testWidgets('a whole night: the five prayers, a deed, tomorrow, and the day closes', (tester) async {
    var now = _at(21);
    final c = await _start(tester, clock: () => now);
    await tester.tap(find.byType(MuhasebeCard));
    await tester.pumpAndSettle();
    expect(find.text('Si e fale sabahun?'), findsOneWidget);
    for (final answer in ['Me vonesë', 'Në kohë', 'Në kohë', 'Në kohë', 'Nuk e fala']) {
      await tester.tap(find.text(answer));
      await tester.pumpAndSettle();
    }
    expect(find.textContaining('Si e fale'), findsNothing);
    expect(find.text('Jacia u shtua te kazaja.'), findsOneWidget);
    await tester.tap(find.text('Lexova Kuran'));
    await _scrollTo(tester, find.text('Mbylle ditën'));
    await tester.enterText(find.byType(TextField).last, 'Të zgjohem para sabahut');
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text('Mbylle ditën'));
    await tester.pumpAndSettle(const Duration(seconds: 4));
    expect(find.text('Dita u mbyll'), findsOneWidget);
    final log = c.muhasebe.log(const Day(2026, 12, 27));
    expect(log.marks[Fard.sabah], Mark.late);
    expect(log.marks[Fard.jaci], Mark.missed);
    expect(log.deeds, {'kuran'});
    expect(log.plan, 'Të zgjohem para sabahut');
    await tester.tapAt(const Offset(195, 20));
    await tester.pumpAndSettle();
    expect(find.byType(MuhasebeCard), findsNothing); // closed: the sky is quiet again

    // it is all still there after a restart, with the kaza beside Jacia in the times
    final again = AppController(prefs: await SharedPreferences.getInstance(), clock: () => now);
    expect(again.muhasebe.log(const Day(2026, 12, 27)).plan, 'Të zgjohem para sabahut');
    expect(again.kazaOf(PrayerKey.isha), 1);
    expect(again.kazaOf(PrayerKey.sabah), 0);
    again.dispose();
    await tester.tap(find.text('Rrëshqit lart për vaktet'));
    await tester.pumpAndSettle();
    expect(find.text('1 kaza'), findsOneWidget);

    // the next night asks about the promise
    now = _at(20, 0, 28);
    c.tick();
    showMuhasebe(tester.element(find.byType(Scaffold).first), c);
    await tester.pumpAndSettle();
    expect(find.text('Të zgjohem para sabahut'), findsOneWidget);
    await tester.tap(find.text('E mbajta'));
    await tester.pumpAndSettle();
    expect(c.muhasebe.log(const Day(2026, 12, 28)).kept, Kept.yes);
    await _tab(tester, 'Kaza');
    expect(find.textContaining('Ke 1 namaz për'), findsOneWidget);
    await tester.tap(find.text('Fala një').at(4));
    await tester.pumpAndSettle(const Duration(seconds: 4));
    expect(c.muhasebe.data.owedPrayers, 0);
    await _end(tester);
  });

  test('the reminder follows each day’s own Jacia, and skips a closed day', () {
    final city = cityById('prishtine');
    final now = _at(12);
    final all = NotificationService.buildMuhasebeSchedule(
      city: city,
      afterMin: 30,
      nowUtcMs: now,
      closed: (_) => false,
    );
    int isha(Day d) => dayRows(d, city).firstWhere((r) => r.key == PrayerKey.isha).instant;
    expect(all.first, isha(const Day(2026, 12, 27)) + 30 * msPerMinute);
    expect(all[7], isha(const Day(2027, 1, 3)) + 30 * msPerMinute);
    expect(all.length, 30);
    final closed = NotificationService.buildMuhasebeSchedule(
      city: city,
      afterMin: 30,
      nowUtcMs: now,
      closed: (d) => d == const Day(2026, 12, 27),
    );
    expect(closed.first, isha(const Day(2026, 12, 28)) + 30 * msPerMinute);
  });

  testWidgets('switching it on asks for notifications once and sets the reminder; closing the day quiets it', (
    tester,
  ) async {
    final calls = <MethodCall>[];
    const channel = MethodChannel('com.vaktet.vaktet/notifications');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return switch (call.method) {
        'requestPermission' => true,
        'takeOpen' => null,
        _ => null,
      };
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));
    final c = await _start(tester, clock: () => _at(12), prefs: {});
    await c.setMuhasebeOn(true);
    await tester.pumpAndSettle();
    expect(c.muhasebe.reminderMin, 30);
    Map<Object?, Object?> last() =>
        calls.lastWhere((x) => x.method == 'scheduleMuhasebe').arguments as Map<Object?, Object?>;
    expect((last()['at']! as List).length, 30);
    expect(last()['quiet'], false);
    c.muhasebe.allOnTime(c.muhasebeDay);
    c.muhasebe.close(c.muhasebeDay, 1);
    await tester.pumpAndSettle();
    expect(last()['quiet'], true);
    expect((last()['at']! as List).length, 29);
    await c.setMuhasebeOn(false);
    expect(last()['at'], isEmpty);
    await c.setMuhasebeOn(true);
    expect(calls.where((x) => x.method == 'requestPermission').length, 1);
    await _end(tester);
  });

  testWidgets('a tap on the reminder opens it', (tester) async {
    const channel = MethodChannel('com.vaktet.vaktet/notifications');
    var ask = true;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'takeOpen' && ask) {
        ask = false;
        return 'muhasebe';
      }
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));
    await _start(tester, clock: () => _at(21));
    expect(find.text('Si e fale sabahun?'), findsOneWidget);
    await _end(tester);
  });

  testWidgets('a copy from the Muhasebe app is brought over', (tester) async {
    const channel = MethodChannel('com.vaktet.vaktet/notifications');
    final text = File('test/fixtures/muhasebe_copy.json').readAsStringSync();
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      channel,
      (call) async => call.method == 'pickText' ? text : null,
    );
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));
    final c = await _start(tester, clock: () => _at(21));
    await tester.tap(find.byType(MuhasebeCard));
    await tester.pumpAndSettle();
    await _tab(tester, 'Më shumë');
    await _scrollTo(tester, find.text('Rikthe një kopje'));
    await tester.tap(find.text('Rikthe një kopje'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Riktheje'));
    await tester.pumpAndSettle(const Duration(seconds: 4));
    expect(c.muhasebe.data.owed(vitri), 3);
    expect(c.muhasebe.data.days.length, 23);
    await _end(tester);
  });

  testWidgets('with a PIN the notes stay hidden until it is right', (tester) async {
    final c = await _start(tester, clock: () => _at(21));
    c.muhasebe.setOwed('sabah', 9);
    c.muhasebe.setPin('4821');
    await tester.pumpAndSettle();
    expect(c.kazaOf(PrayerKey.sabah), 0);
    await tester.tap(find.byType(MuhasebeCard));
    await tester.pumpAndSettle();
    expect(find.text('Shkruaj PIN-in'), findsOneWidget);
    expect(find.text('Kaza'), findsNothing);
    await tester.enterText(find.byType(TextField), '1111');
    await tester.pumpAndSettle();
    expect(find.text('PIN-i nuk është i saktë.'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '4821');
    await tester.pumpAndSettle();
    expect(find.text('Si e fale sabahun?'), findsOneWidget);
    await _end(tester);
  });

  for (final size in const [Size(320, 568), Size(360, 640), Size(412, 915), Size(768, 1024), Size(1280, 800)]) {
    for (final scale in [1.0, 1.3]) {
      testWidgets('no overflow at ${size.width.toInt()}x${size.height.toInt()}, text ×$scale', (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearAllTestValues);
        for (final city in ['dragash', 'meke']) {
          final c = await _start(
            tester,
            clock: () => _at(21),
            size: size,
            prefs: {
              'f_muhasebe': true,
              'city': city,
              'fontScale': 1.25,
              'muhasebe': File('test/fixtures/muhasebe_copy.json').readAsStringSync(),
            },
          );
          for (final f in Fard.values) {
            c.muhasebe.setOwed(f.name, 1234);
          }
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: 'home $city');
          expect(find.byType(MuhasebeCard), findsOneWidget);
          await tester.ensureVisible(find.byType(MuhasebeCard));
          await tester.pumpAndSettle();
          await tester.tap(find.byType(MuhasebeCard));
          await tester.pumpAndSettle();
          for (final tab in ['Kaza', 'Muaji', 'Më shumë', 'Sonte']) {
            await _tab(tester, tab);
            await tester.drag(find.byType(ListView).last, const Offset(0, -600));
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull, reason: '$tab $city');
          }
          await _end(tester);
        }
      });
    }
  }
}
