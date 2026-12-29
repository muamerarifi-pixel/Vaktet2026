// Nothing big is painted on one frame, or while something moves: the sky's pictures change step by step, all at once.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vaktet/src/app.dart';
import 'package:vaktet/src/state/app_controller.dart';
import 'package:vaktet/src/ui/bakes.dart';
import 'package:vaktet/src/ui/frames.dart';
import 'package:vaktet/src/ui/sheet.dart';
import 'package:vaktet/src/ui/sky.dart';
import 'package:vaktet/src/ui/warm_up.dart';

import 'test_fonts.dart';

const _frame = Duration(microseconds: 10417);

void main() {
  setUpAll(loadAppFonts);
  tearDown(() => WarmUp.enabled = false);

  late int now;

  Future<AppController> open(WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({'f_muhasebe': true});
    now = DateTime.utc(2026, 12, 27, 14, 50, 58).millisecondsSinceEpoch;
    final c = AppController(prefs: await SharedPreferences.getInstance(), clock: () => now);
    tester.view.physicalSize = const Size(400, 860);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(VaktetApp(controller: c));
    return c;
  }

  Future<void> frames(WidgetTester tester, int n) async {
    for (var i = 0; i < n; i++) {
      now += 10;
      await tester.pump(_frame);
    }
  }

  Future<void> close(WidgetTester tester, AppController c) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
    c.dispose();
    expect(SkyClock.shared.running, isFalse);
    expect(SkyRest.shared.resting, isFalse);
    expect(Bakes.shared.busy, isFalse);
  }

  testWidgets('a new minute is painted in steps, and not while a finger is on the screen', (tester) async {
    final c = await open(tester);
    await frames(tester, 40);
    expect(Bakes.shared.busy, isFalse);
    var shown = 0;
    void count() => shown++;
    Bakes.shared.addListener(count);
    // a finger comes down just before the minute changes
    final finger = await tester.startGesture(const Offset(200, 420));
    now += 12 * 60000;
    c.tick();
    await frames(tester, 30);
    expect(Bakes.shared.busy, isTrue);
    expect(shown, 0);
    await finger.up();
    await frames(tester, 20);
    expect(shown, 0); // not right after it either
    await frames(tester, 60);
    expect(Bakes.shared.busy, isFalse);
    expect(shown, 1); // all of it together
    Bakes.shared.removeListener(count);
    await close(tester, c);
  });

  testWidgets('back after hours, the new light is there at once, finger or not', (tester) async {
    final c = await open(tester);
    await frames(tester, 40);
    for (final s in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
    now += 5 * 3600000;
    for (final s in [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
    final finger = await tester.startGesture(const Offset(200, 420));
    await frames(tester, 4);
    expect(Bakes.shared.busy, isFalse);
    await finger.up();
    await frames(tester, 40);
    await close(tester, c);
  });

  testWidgets('a new minute waits until a card is closed', (tester) async {
    final c = await open(tester);
    await frames(tester, 40);
    await tester.tap(find.bySemanticsLabel('Cilësimet'));
    await frames(tester, 80);
    now += 12 * 60000;
    c.tick();
    await frames(tester, 60);
    expect(Bakes.shared.busy, isTrue);
    await tester.tap(find.bySemanticsLabel('Mbyll'));
    await frames(tester, 200);
    expect(Bakes.shared.busy, isFalse);
    await close(tester, c);
  });

  testWidgets('another day comes in with the last sky, and is painted after it', (tester) async {
    final c = await open(tester);
    await frames(tester, 40);
    c.stepDay(1);
    await frames(tester, 4);
    expect(Bakes.shared.busy, isTrue);
    for (final sky in tester.renderObjectList<RenderStillSky>(find.byType(StillSky))) {
      expect(sky.hasPicture, isTrue);
    }
    await frames(tester, 120);
    expect(Bakes.shared.busy, isFalse);
    await close(tester, c);
  });

  testWidgets('the cards are built once out of sight, and then the sky begins to move', (tester) async {
    WarmUp.enabled = true;
    final c = await open(tester);
    await frames(tester, 2);
    expect(find.byType(WarmUp), findsOneWidget);
    expect(SkyClock.shared.running, isFalse);
    await frames(tester, 40);
    expect(find.byType(WarmUp), findsNothing);
    expect(SkyClock.shared.running, isTrue);
    // the month is there, away
    expect(find.text('Dhjetor 2026', skipOffstage: false), findsOneWidget);
    expect(find.text('Dhjetor 2026'), findsNothing);
    c.setView(HomeView.month);
    await frames(tester, 120);
    expect(find.text('Dhjetor 2026'), findsOneWidget);
    c.setView(HomeView.today);
    await frames(tester, 120);
    expect(find.text('Dhjetor 2026'), findsNothing);
    await close(tester, c);
  });

  testWidgets('what slides stands on whole pixels', (tester) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final moves = AnimationController(vsync: tester, duration: const Duration(seconds: 1));
    addTearDown(moves.dispose);
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Slide(
          moves: moves,
          child: const SizedBox.expand(key: Key('it')),
        ),
      ),
    );
    for (final v in [.137, .5, .7713, 1.0]) {
      moves.value = v;
      await tester.pump();
      final y = tester.getTopLeft(find.byKey(const Key('it'))).dy;
      expect(y * 2, closeTo((y * 2).roundToDouble(), 1e-6));
      expect(y, closeTo((1 - v) * 600, .3));
    }
  });

  testWidgets('the smoothness report says what the phone does', (tester) async {
    final phone = tester.binding.defaultBinaryMessenger;
    const channel = MethodChannel('com.vaktet.vaktet/notifications');
    phone.setMockMethodCallHandler(
      channel,
      (call) async => {'rate': 96.0, 'asked': 96.0, 'limit': 96.0, 'saver': true},
    );
    addTearDown(() => phone.setMockMethodCallHandler(channel, null));
    final report = await Frames.shared.report();
    expect(report, contains('ekrani 96 Hz'));
    expect(report, contains('kursimi i baterisë: ndezur'));
  });
}
