// Holding an empty place of the sky leaves only the view; lifting the finger brings everything back.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vaktet/src/app.dart';
import 'package:vaktet/src/state/app_controller.dart';

import 'test_fonts.dart';

void main() {
  setUpAll(loadAppFonts);

  Future<AppController> open(WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({'f_muhasebe': true});
    final now = DateTime.utc(2026, 12, 27, 21, 10).millisecondsSinceEpoch;
    final c = AppController(prefs: await SharedPreferences.getInstance(), clock: () => now);
    tester.view.physicalSize = const Size(400, 860);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(VaktetApp(controller: c, skyMotion: false));
    await tester.pumpAndSettle();
    return c;
  }

  double seen(WidgetTester tester, Finder f) => tester
      .widgetList<FadeTransition>(find.ancestor(of: f, matching: find.byType(FadeTransition)))
      .fold(1, (v, w) => v * w.opacity.value);

  Future<void> close(WidgetTester tester, AppController c) async {
    await tester.pumpWidget(const SizedBox());
    c.dispose();
  }

  testWidgets('a held finger clears the sky, and lifting it brings all back', (tester) async {
    final c = await open(tester);
    final all = [
      find.text('Kosovë').first,
      find.text('Imsaku').first,
      find.text('deri në fillim'),
      find.text('Muhasebe'),
      find.textContaining('27 dhjetor'),
    ];
    final finger = await tester.startGesture(const Offset(200, 230));
    await tester.pump(const Duration(milliseconds: 450));
    await tester.pumpAndSettle();
    for (final f in all) {
      expect(seen(tester, f), 0, reason: '$f');
    }
    // the finger may wander: the times don't come up
    await finger.moveBy(const Offset(0, -200));
    await tester.pumpAndSettle();
    expect(seen(tester, all.first), 0);
    await finger.up();
    await tester.pumpAndSettle();
    for (final f in all) {
      expect(seen(tester, f), 1, reason: '$f');
    }
    expect(find.text('Sabahu'), findsNothing);
    await close(tester, c);
  });

  testWidgets('not on a button, and a swipe still opens the times', (tester) async {
    final c = await open(tester);
    final finger = await tester.startGesture(tester.getCenter(find.text('Muhasebe')));
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pump(const Duration(milliseconds: 400));
    expect(seen(tester, find.text('deri në fillim')), 1);
    await finger.cancel();
    await tester.pumpAndSettle();
    await tester.flingFrom(const Offset(200, 600), const Offset(0, -260), 1200);
    await tester.pumpAndSettle();
    expect(find.text('Sabahu'), findsOneWidget);
    await close(tester, c);
  });
}
