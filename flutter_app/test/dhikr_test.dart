import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vaktet/src/state/app_controller.dart';
import 'package:vaktet/src/ui/dhikr.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Home-screen Dhikr (Tesbih)', () {
    test('Tesbih mode flows SubhanAllah (33) -> Elhamdulilah (33) -> Allahu Ekber (33) -> La ilahe il-lAllah (100)', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final c = AppController(prefs: prefs, clock: () => DateTime.utc(2026, 6, 15, 12, 0).millisecondsSinceEpoch);

      expect(c.dhikr.value.mode, DhikrMode.tesbih);
      expect(c.dhikr.value.count, 0);

      // Tap 1..33 -> SubhanAllah
      for (var i = 1; i <= 32; i++) {
        expect(c.tapDhikr(), DhikrMilestone.none);
      }
      expect(c.tapDhikr(), DhikrMilestone.cycle33);
      expect(c.dhikr.value.phrase, 'SubhanAllah');
      expect(c.dhikr.value.displayCount, 33);

      // Tap 34 -> Elhamdulilah 1/33
      expect(c.tapDhikr(), DhikrMilestone.none);
      expect(c.dhikr.value.phrase, 'Elhamdulilah');
      expect(c.dhikr.value.displayCount, 1);

      // Tap 35..66 -> Elhamdulilah 33/33
      for (var i = 35; i <= 65; i++) {
        c.tapDhikr();
      }
      expect(c.tapDhikr(), DhikrMilestone.cycle33);
      expect(c.dhikr.value.phrase, 'Elhamdulilah');
      expect(c.dhikr.value.displayCount, 33);

      // Tap 67..99 -> Allahu Ekber 33/33
      for (var i = 67; i <= 98; i++) {
        c.tapDhikr();
      }
      expect(c.tapDhikr(), DhikrMilestone.cycle33);
      expect(c.dhikr.value.phrase, 'Allahu Ekber');
      expect(c.dhikr.value.displayCount, 33);

      // Tap 100 -> La ilahe il-lAllah completion milestone
      expect(c.tapDhikr(), DhikrMilestone.complete100);
      expect(c.dhikr.value.phrase, 'La ilahe il-lAllah');
      expect(c.dhikr.value.displayCount, 100);
      expect(c.dhikr.value.dailyTotal, 100);

      // Tap 101 -> wraps cleanly back to SubhanAllah 1/33 while dailyTotal keeps growing
      expect(c.tapDhikr(), DhikrMilestone.none);
      expect(c.dhikr.value.phrase, 'SubhanAllah');
      expect(c.dhikr.value.displayCount, 1);
      expect(c.dhikr.value.dailyTotal, 101);

      c.dispose();
    });

    test('mode switching, reset, persistence across restarts, and Kosovo midnight daily reset', () async {
      var clockMs = DateTime.utc(2026, 6, 15, 21, 59).millisecondsSinceEpoch; // 23:59 Kosovo CEST
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final c1 = AppController(prefs: prefs, clock: () => clockMs);

      c1.tapDhikr();
      c1.tapDhikr();
      c1.nextDhikrMode(); // -> istighfar
      expect(c1.dhikr.value.mode, DhikrMode.istighfar);
      expect(c1.dhikr.value.count, 0);
      expect(c1.dhikr.value.dailyTotal, 2);

      c1.tapDhikr();
      expect(c1.dhikr.value.phrase, 'Estagfirullah');
      expect(c1.dhikr.value.count, 1);
      expect(c1.dhikr.value.dailyTotal, 3);
      c1.dispose();

      // Reopen app same day -> persists mode, count, and daily total
      final c2 = AppController(prefs: prefs, clock: () => clockMs);
      expect(c2.dhikr.value.mode, DhikrMode.istighfar);
      expect(c2.dhikr.value.count, 1);
      expect(c2.dhikr.value.dailyTotal, 3);

      // Long-press reset clears active count, preserves daily total
      c2.resetDhikr();
      expect(c2.dhikr.value.count, 0);
      expect(c2.dhikr.value.dailyTotal, 3);

      // Advance past Kosovo midnight -> daily total resets cleanly to 0
      clockMs = DateTime.utc(2026, 6, 15, 22, 5).millisecondsSinceEpoch; // 00:05 next day CEST
      c2.tick();
      expect(c2.dhikr.value.dailyTotal, 0);
      c2.dispose();
    });

    testWidgets('DhikrPill fades in on tap, switches mode on pill tap, resets on long-press, and auto-hides', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final c = AppController(prefs: prefs);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: DhikrPill(
                state: c.dhikr,
                enabled: true,
                haptics: false,
                onSwitchMode: c.nextDhikrMode,
                onReset: c.resetDhikr,
              ),
            ),
          ),
        ),
      );

      // Initially hidden
      AnimatedOpacity opacity() => tester.widget<AnimatedOpacity>(find.byType(AnimatedOpacity));
      expect(opacity().opacity, 0.0);

      // Tap count -> fades in
      c.tapDhikr();
      await tester.pump();
      expect(opacity().opacity, 1.0);
      expect(find.text('SubhanAllah'), findsOneWidget);
      expect(find.text('1'), findsOneWidget);

      // Tap pill -> switches to Estagfirullah
      await tester.tap(find.text('SubhanAllah'));
      await tester.pumpAndSettle();
      expect(find.text('Estagfirullah'), findsOneWidget);

      // Count + long-press pill -> resets to 0
      c.tapDhikr();
      await tester.pump();
      await tester.longPress(find.text('Estagfirullah'));
      await tester.pumpAndSettle();
      expect(c.dhikr.value.count, 0);

      // Stillness for 4.3s -> melts away cleanly
      await tester.pump(const Duration(milliseconds: 4300));
      expect(opacity().opacity, 0.0);

      c.dispose();
    });
  });
}
