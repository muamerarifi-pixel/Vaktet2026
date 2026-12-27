// What slides over the sky: it follows the finger, the sky is one still picture meanwhile, and nothing is blurred live.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vaktet/src/app.dart';
import 'package:vaktet/src/state/app_controller.dart';
import 'package:vaktet/src/ui/sheet.dart';
import 'package:vaktet/src/ui/sky.dart';
import 'package:vaktet/src/ui/widgets.dart';

import 'test_fonts.dart';

const _frame = Duration(microseconds: 8333);

void main() {
  setUpAll(loadAppFonts);

  Future<AppController> open(WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({'f_muhasebe': true});
    final at = DateTime.utc(2026, 12, 27, 19, 50).millisecondsSinceEpoch;
    final c = AppController(prefs: await SharedPreferences.getInstance(), clock: () => at);
    tester.view.physicalSize = const Size(400, 860);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(VaktetApp(controller: c));
    await tester.pump(const Duration(milliseconds: 100));
    return c;
  }

  Future<void> frames(WidgetTester tester, int n) async {
    for (var i = 0; i < n; i++) {
      await tester.pump(_frame);
    }
  }

  Future<void> close(WidgetTester tester, AppController c) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
    c.dispose();
    expect(SkyRest.shared.resting, isFalse);
    expect(SkyClock.shared.running, isFalse);
  }

  testWidgets('the prayer times: the sky rests while they slide, and lives on when they stand', (tester) async {
    final c = await open(tester);
    expect(SkyClock.shared.running, isTrue);
    final finger = await tester.startGesture(const Offset(200, 600));
    await finger.moveBy(const Offset(0, -40));
    await tester.pump(_frame);
    await finger.moveBy(const Offset(0, -80));
    await tester.pump(_frame);
    expect(find.text('VAKTET E SOTME'), findsOneWidget);
    expect(SkyRest.shared.resting, isTrue);
    expect(SkyClock.shared.running, isFalse);
    expect(find.byType(BackdropFilter), findsNothing);
    await finger.up();
    await frames(tester, 120);
    expect(SkyRest.shared.resting, isFalse);
    expect(SkyClock.shared.running, isTrue);
    expect(find.byType(BackdropFilter), findsNothing);
    await close(tester, c);
  });

  testWidgets('a sheet is laid out once, and a slide only moves it', (tester) async {
    final c = await open(tester);
    await tester.tap(find.bySemanticsLabel('Cilësimet'));
    await frames(tester, 4);
    final sheet = find.byType(GlassSheet);
    final tall = tester.getSize(sheet);
    var last = tester.getTopLeft(sheet).dy;
    var steps = 0;
    for (var i = 0; i < 100; i++) {
      await tester.pump(_frame);
      final now = tester.getTopLeft(sheet).dy;
      // always upwards, never by a jump, and never another size
      expect(now, lessThanOrEqualTo(last + .01));
      expect(last - now, lessThan(tall.height * .09));
      expect(tester.getSize(sheet), tall);
      if (last - now > .5) steps++;
      last = now;
    }
    expect(steps, greaterThan(20));
    expect(tester.getBottomLeft(sheet).dy, closeTo(860, .5));
    await close(tester, c);
  });

  testWidgets('a sheet goes down with the finger from the top of its list, and comes back or closes', (tester) async {
    final c = await open(tester);
    await tester.tap(find.bySemanticsLabel('Cilësimet'));
    await frames(tester, 140);
    final sheet = find.byType(GlassSheet);
    final top = tester.getTopLeft(sheet).dy;

    // the list scrolls first
    await tester.dragFrom(const Offset(200, 600), const Offset(0, -200));
    await frames(tester, 60);
    expect(tester.getTopLeft(sheet).dy, closeTo(top, .5));
    await tester.dragFrom(const Offset(200, 300), const Offset(0, 200));
    await frames(tester, 60);
    expect(tester.getTopLeft(sheet).dy, closeTo(top, .5));

    // at its top the finger takes the sheet along, and a little pull lets it spring back
    final finger = await tester.startGesture(const Offset(200, 300));
    for (var i = 0; i < 12; i++) {
      await finger.moveBy(const Offset(0, 10));
      await tester.pump(_frame);
    }
    expect(tester.getTopLeft(sheet).dy, greaterThan(top + 60));
    // back up again, and the list goes on from there
    for (var i = 0; i < 16; i++) {
      await finger.moveBy(const Offset(0, -10));
      await tester.pump(_frame);
    }
    expect(tester.getTopLeft(sheet).dy, closeTo(top, .5));
    await tester.pump(const Duration(milliseconds: 200));
    await finger.up();
    await frames(tester, 80);
    expect(sheet, findsOneWidget);

    // by its head, far enough down: it closes, and the sky moves again
    await tester.drag(find.text('Cilësimet'), const Offset(0, 420));
    await frames(tester, 140);
    expect(sheet, findsNothing);
    expect(SkyRest.shared.resting, isFalse);
    expect(SkyClock.shared.running, isTrue);
    await close(tester, c);
  });

  testWidgets('the month comes down over the sky and goes up again', (tester) async {
    final c = await open(tester);
    c.setView(HomeView.month);
    await tester.pump();
    await frames(tester, 6);
    expect(SkyRest.shared.resting, isTrue);
    await frames(tester, 140);
    expect(find.text('Dhjetor 2026'), findsOneWidget);
    // the sky under it is not drawn at all
    expect(find.text('Rrëshqit lart për vaktet'), findsNothing);
    c.setView(HomeView.today);
    await tester.pump();
    await frames(tester, 150);
    expect(find.text('Dhjetor 2026'), findsNothing);
    expect(find.text('Rrëshqit lart për vaktet'), findsOneWidget);
    expect(SkyClock.shared.running, isTrue);
    await close(tester, c);
  });
}
