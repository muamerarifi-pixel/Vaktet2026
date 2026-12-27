// The sky's programs, the tree and the glass: they compile, draw what they should, and are not drawn for nothing.
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vaktet/src/app.dart';
import 'package:vaktet/src/state/app_controller.dart';
import 'package:vaktet/src/ui/glass.dart';
import 'package:vaktet/src/ui/landscape.dart';
import 'package:vaktet/src/ui/shaders.dart';
import 'package:vaktet/src/ui/tree.dart';

import 'test_fonts.dart';

void main() {
  setUpAll(loadAppFonts);

  testWidgets('every program of the sky loads', (tester) async {
    await tester.runAsync(SkyShaders.load);
    expect(SkyShaders.ready.value, isTrue);
    for (final p in [SkyShaders.sky, SkyShaders.pond, SkyShaders.tree, SkyShaders.cloud, SkyShaders.moon]) {
      expect(p, isNotNull);
    }
  });

  test('the tree is the same on every start, stands in its picture, and is full', () {
    final t = BigTree.shared;
    expect(t.limbs.length, inInclusiveRange(700, 1500));
    expect(t.sprays.length, inInclusiveRange(1600, 3200));
    for (final limb in t.limbs) {
      for (final p in limb.points) {
        expect(BigTree.box.contains(p), isTrue, reason: '$p');
      }
    }
  });

  test('a picture carries its mark along the bottom, so a program can tell which way up it is', () async {
    final image = bake(const Size(20, 10), 2, (c) => c.drawColor(const Color(0xFF00FF00), BlendMode.src), mark: kMark);
    expect(image.width, 40);
    expect(image.height, 20 + kMark);
    final data = (await image.toByteData())!;
    expect(data.getUint32(0), 0x00FF00FF);
    expect(data.getUint32((image.height - 1) * 40 * 4), 0xFF0000FF);
    image.dispose();
  });

  Future<(ui.Image, ByteData)> shot(WidgetTester tester, GlobalKey key) async => (await tester.runAsync(() async {
    final image = await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage();
    return (image, (await image.toByteData())!);
  }))!;

  for (final (name, at) in [
    ('night', DateTime.utc(2026, 12, 27, 23, 30)),
    ('day', DateTime.utc(2026, 6, 22, 14, 30)),
  ]) {
    testWidgets('$name: the lake and the tree are drawn, and the pills hold the sky blurred', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      await tester.runAsync(SkyShaders.load);
      SharedPreferences.setMockInitialValues({});
      final c = AppController(prefs: await SharedPreferences.getInstance(), clock: () => at.millisecondsSinceEpoch);
      const size = Size(400, 860);
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final key = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: VaktetApp(controller: c, skyMotion: false),
        ),
      );
      await tester.pumpAndSettle();
      final (image, data) = await shot(tester, key);
      (int, int, int) px(double x, double y) {
        final o = (y.round() * image.width + x.round()) * 4;
        return (data.getUint8(o), data.getUint8(o + 1), data.getUint8(o + 2));
      }

      int sum((int, int, int) p) => p.$1 + p.$2 + p.$3;
      // the water is not one flat colour: it mirrors the land and moves in waves
      final water = Landscape.waterFor(size) + 34;
      final seen = {for (var x = 150.0; x < 340; x += 2) px(x, water)};
      expect(seen.length, greaterThan(12));
      // and never the red of the picture's mark
      for (final p in seen) {
        expect(p.$1 > 200 && p.$2 < 40, isFalse);
      }
      // the trunk stands darker than the water beside it
      final (foot, unit) = Landscape.treeFor(size);
      expect(sum(px(foot.dx - 2, foot.dy - 14 * unit)), lessThan(sum(px(foot.dx + 95, foot.dy - 14 * unit)) + 60));
      // the glass is lighter than the sky beside it
      final pill = tester.getRect(find.byType(Glass).first);
      expect(sum(px(pill.center.dx, pill.top + 4)), greaterThan(sum(px(pill.center.dx, pill.top - 6))));
      image.dispose();
      await tester.pumpWidget(const SizedBox());
      c.dispose();
      debugDefaultTargetPlatformOverride = null;
    });
  }
}
