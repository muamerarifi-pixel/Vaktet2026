// The surahs of each prayer, opened from the prayer times.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vaktet/src/app.dart';
import 'package:vaktet/src/data/suret_data.dart';
import 'package:vaktet/src/logic/prayer.dart';
import 'package:vaktet/src/logic/suret.dart';
import 'package:vaktet/src/state/app_controller.dart';
import 'package:vaktet/src/ui/suret.dart' show tajweedSpans;

import 'test_fonts.dart';

final _shot = GlobalKey();

Future<AppController> _open(WidgetTester tester, DateTime at, {Size size = const Size(390, 844)}) async {
  SharedPreferences.setMockInitialValues({});
  final c = AppController(prefs: await SharedPreferences.getInstance(), clock: () => at.millisecondsSinceEpoch);
  tester.view.physicalSize = size * 2;
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    RepaintBoundary(
      key: _shot,
      child: VaktetApp(controller: c, skyMotion: false),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('Rrëshqit lart për vaktet'));
  await tester.pumpAndSettle();
  return c;
}

/// With SHOT_DIR set, keeps a picture of the screen.
Future<void> _keep(WidgetTester tester, String name) async {
  final dir = Platform.environment['SHOT_DIR'];
  if (dir == null) return;
  await tester.runAsync(() async {
    final image = await (_shot.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 2);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    await File('$dir/suret_$name.png').writeAsBytes(bytes!.buffer.asUint8List());
  });
}

Future<void> _close(WidgetTester tester, AppController c) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pumpAndSettle();
  c.dispose();
}

Finder _tap(String label) => find.bySemanticsLabel(label);

void main() {
  setUpAll(loadAppFonts);

  test('every rekat has its text, whole in all three', () {
    for (final key in PrayerKey.values.where((k) => hasSuret(k, umrah: false))) {
      for (final verses in [false, true]) {
        for (final friday in [false, true]) {
          for (final part in suretFor(key, verses: verses, friday: friday).parts) {
            expect(part.rekats.isNotEmpty || part.note != null, isTrue);
            for (final r in part.rekats.where((r) => r.surah != null)) {
              expect(r.text, isNotNull, reason: r.surah);
            }
          }
        }
      }
    }
    for (final s in [...surahs.values, kunut, bismillah]) {
      expect(s.arabic.length, s.letters.length);
      expect(s.albanian.length, s.letters.length);
      for (final t in [...s.letters, ...s.arabic]) {
        final plain = (tajweedSpans(t, colours: false).single as TextSpan).text!;
        expect(tajweedSpans(t, colours: true).map((e) => (e as TextSpan).text).join(), plain);
        expect(plain, isNot(contains('{')));
      }
    }
  });

  test('Imsaku and the sunrise are not prayers; in Mekë the first row is Sabahu', () {
    expect(hasSuret(PrayerKey.imsak, umrah: false), isFalse);
    expect(hasSuret(PrayerKey.sunrise, umrah: false), isFalse);
    expect(suretFor(PrayerKey.imsak, verses: false, umrah: true).name, 'Sabahu');
  });

  testWidgets('a tap on a prayer opens its surahs, and a tap on a rekat the text', (tester) async {
    final handle = tester.ensureSemantics();
    final c = await _open(tester, DateTime.utc(2026, 10, 3, 16, 38));
    await _keep(tester, '0times');
    await tester.tap(find.text('Ikindia').last);
    await tester.pumpAndSettle();
    expect(find.text('4 Rekate Farz'), findsOneWidget);
    expect(find.text('Rekatet 3 dhe 4: vetëm El-Fatiha'), findsOneWidget);
    await _keep(tester, '1list');
    await tester.tap(_tap('Rekati 1, Al-Kawthar'));
    await tester.pumpAndSettle();
    expect(find.text('Al-Kawthar'), findsOneWidget);
    await _keep(tester, '2read');
    await tester.tap(_tap('Pamja e tekstit'));
    await tester.pumpAndSettle();
    await tester.tap(_tap('Arabisht'));
    await tester.tap(_tap('Shqip'));
    await tester.pumpAndSettle();
    expect(c.suret.arabic && c.suret.albanian, isTrue);
    await _keep(tester, '3all');
    for (var i = 0; i < 3; i++) {
      await tester.tap(_tap('Vazhdo'));
      await tester.pumpAndSettle();
    }
    expect(find.text('Në këtë rekat lexohet vetëm El-Fatiha.'), findsOneWidget);
    // back: first to the list, then to the times
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('4 Rekate Farz'), findsOneWidget);
    expect(_tap('Rekati 1, Al-Kawthar'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('VAKTET E SOTME'), findsOneWidget);
    expect(tester.takeException(), isNull);
    handle.dispose();
    await _close(tester, c);
  });

  testWidgets('on a Friday the midday prayer is Xhumaja, and Dreka is one tap away', (tester) async {
    final c = await _open(tester, DateTime.utc(2027, 1, 1, 14, 38));
    await tester.tap(find.text('Xhumaja').last);
    await tester.pumpAndSettle();
    expect(find.text('Lexon imami. Ti e dëgjon.'), findsOneWidget);
    await _keep(tester, '4friday');
    final dreka = find.text('E fal Drekën në vend të Xhumasë');
    await tester.scrollUntilVisible(dreka, 200, scrollable: find.byType(Scrollable).last);
    await tester.ensureVisible(dreka);
    await tester.pumpAndSettle();
    await tester.tap(dreka);
    await tester.pumpAndSettle();
    expect(find.text('10 rekate · 4 Synet + 4 Farz + 2 Synet'), findsOneWidget);
    await _close(tester, c);
  });

  testWidgets('it fits a small phone, with the largest letters', (tester) async {
    final handle = tester.ensureSemantics();
    final c = await _open(tester, DateTime.utc(2026, 10, 3, 16, 38), size: const Size(320, 568));
    c.suret
      ..setSize(99)
      ..show(arabic: true, albanian: true);
    final row = find.text('Jacia').last;
    await tester.ensureVisible(row);
    await tester.pumpAndSettle();
    await tester.tap(row);
    await tester.pumpAndSettle();
    await tester.tap(_tap('Rekati 1, At-Tin'));
    await tester.pumpAndSettle();
    await tester.tap(_tap('Pamja e tekstit'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    handle.dispose();
    await _close(tester, c);
  });
}
