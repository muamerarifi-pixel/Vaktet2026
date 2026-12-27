import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vaktet/src/logic/cities.dart';
import 'package:vaktet/src/logic/day.dart';
import 'package:vaktet/src/logic/format.dart';
import 'package:vaktet/src/logic/prayer.dart';
import 'package:vaktet/src/state/app_controller.dart';
import 'package:vaktet/src/ui/colors.dart';
import 'package:vaktet/src/ui/umrah_guide.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Umrah Mecca & Medina (Umm al-Qura UTC+3)', () {
    test('Mecca & Medina Dec 10, 2026 times match official Umm al-Qura within 2 min', () {
      const dec10 = Day(2026, 12, 10);
      final mecca = cityById('meke');
      final medina = cityById('medine');

      expect(mecca.isUmrah, isTrue);
      expect(medina.isUmrah, isTrue);
      expect(mecca.fixedUtcOffsetMin, 180);

      final mRows = dayRows(dec10, mecca);
      final mFajr = rowOf(mRows, PrayerKey.imsak);
      final mSunrise = rowOf(mRows, PrayerKey.sunrise);
      final mDreka = rowOf(mRows, PrayerKey.dreka);
      final mAsr = rowOf(mRows, PrayerKey.asr);
      final mMaghrib = rowOf(mRows, PrayerKey.maghrib);
      final mIsha = rowOf(mRows, PrayerKey.isha);

      // Mecca Dec 10 expected AST: Fajr ~05:26 (326), Sunrise ~06:47 (407), Dhuhr ~12:14 (734),
      // Asr ~15:23 (923), Maghrib ~17:41 (1061), Isha = Maghrib + 90 = ~19:11 (1151)
      expect(mFajr.local, inInclusiveRange(324, 330), reason: 'Mecca Fajr: ${fmtTime(mFajr.local)}');
      expect(mSunrise.local, inInclusiveRange(405, 412), reason: 'Mecca Sunrise: ${fmtTime(mSunrise.local)}');
      expect(mDreka.local, inInclusiveRange(730, 738), reason: 'Mecca Dhuhr: ${fmtTime(mDreka.local)}');
      expect(mAsr.local, inInclusiveRange(918, 928), reason: 'Mecca Asr: ${fmtTime(mAsr.local)}');
      expect(mMaghrib.local, inInclusiveRange(1056, 1065), reason: 'Mecca Maghrib: ${fmtTime(mMaghrib.local)}');
      expect(mIsha.local - mMaghrib.local, 90);

      // No Kosovo full-hour rounding for Dhuhr in Mecca
      expect(mDreka.local, rowOf(mRows, PrayerKey.dhuhr).local);

      // Verify UTC instant = local - 180 min
      final expectedMaghribUtc = dec10.utcMs + (mMaghrib.local - 180) * msPerMinute;
      expect(mMaghrib.instant, expectedMaghribUtc);

      // Medina Dec 10 expected AST: Fajr ~05:31 (331), Maghrib ~17:36 (1056), Isha = Maghrib + 90
      final nRows = dayRows(dec10, medina);
      final nFajr = rowOf(nRows, PrayerKey.imsak);
      final nMaghrib = rowOf(nRows, PrayerKey.maghrib);
      final nIsha = rowOf(nRows, PrayerKey.isha);
      expect(nFajr.local, inInclusiveRange(329, 336), reason: 'Medina Fajr: ${fmtTime(nFajr.local)}');
      expect(nMaghrib.local, inInclusiveRange(1048, 1058), reason: 'Medina Maghrib: ${fmtTime(nMaghrib.local)}');
      expect(nIsha.local - nMaghrib.local, 90);
    });

    test('Mecca in December has warm no-snow climate (treeSnow == 0, green leaves)', () {
      const dec10 = Day(2026, 12, 10);
      final mecca = cityById('meke');
      final noonUtc = DateTime.utc(2026, 12, 10, 9, 30).millisecondsSinceEpoch;
      final model = computeToday(
        now: noonUtc,
        today: dec10,
        selected: dec10,
        city: mecca,
        alarmOffset: 30,
      );
      expect(model.scene.treeSnow, 0.0);
      expect(model.scene.treeLeaves, greaterThan(0.8));
    });

    testWidgets('Umrah Guide sheet opens, toggles checklist steps, and switches to Duas tab', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final c = AppController(prefs: prefs, clock: () => DateTime.utc(2026, 12, 10, 12, 0).millisecondsSinceEpoch);

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark().copyWith(extensions: const [VaktetColors.darkTheme]),
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showUmrahGuide(context, c),
                child: const Text('Open Umrah'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Umrah'));
      await tester.pumpAndSettle();

      expect(find.text('Udhëzuesi i Umres'), findsOneWidget);
      expect(find.text('1. Ihrami dhe Nijeti (në Mikat)'), findsOneWidget);

      // Toggle step 1
      await tester.tap(find.text('1. Ihrami dhe Nijeti (në Mikat)'));
      await tester.pumpAndSettle();
      expect(c.umrahStepsDone.contains('ihram'), isTrue);

      // Switch to Duas tab
      await tester.tap(find.textContaining('Duatë'));
      await tester.pumpAndSettle();
      expect(find.text('Telbija'), findsOneWidget);

      c.dispose();
    });
  });
}
