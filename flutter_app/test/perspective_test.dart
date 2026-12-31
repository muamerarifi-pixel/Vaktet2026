import 'dart:math' as math;

// One eye, one horizon: everything on the ground is as large as its distance makes it.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vaktet/src/logic/day.dart';
import 'package:vaktet/src/logic/sky_scene.dart';
import 'package:vaktet/src/ui/landscape.dart';
import 'package:vaktet/src/ui/relief.dart';
import 'package:vaktet/src/ui/tree_foot.dart';

void main() {
  test('the big tree is a tree of about eleven metres, standing on the near ground', () {
    const size = Size(411, 891);
    final (foot, unit) = Landscape.treeFor(size);
    final box = Landscape.heightFor(size);
    final v = (foot.dy - (size.height - box)) / box * 100;
    final metres = 122 * unit / (box / 100) / Landscape.metre(v);
    expect(metres, inInclusiveRange(9, 13));
  });

  test('a metre is smaller across the lake than halfway, and largest at our feet', () {
    expect(Landscape.metre(46), lessThan(Landscape.metre(52)));
    expect(Landscape.metre(52), lessThan(Landscape.metre(86)));
    expect(Landscape.metre(46), greaterThan(0));
  });

  test('the mountains stand over the hills, with one great summit right of the middle', () {
    final ridge = Relief.shared.ridge;
    final top = ridge.reduce((a, b) => b.$2 < a.$2 ? b : a);
    expect(top.$1, inInclusiveRange(.52, .72));
    // the land's picture reaches half a box over the land
    expect(top.$2, greaterThan(-48));
    for (final (_, v) in ridge) {
      expect(v, lessThan(Relief.foot));
    }
  });

  test('snow on the mountains: deep in January, going in May, none in August', () {
    expect(peakSnowOn(const Day(2027, 1, 15)), 1);
    expect(peakSnowOn(const Day(2027, 5, 15)), inExclusiveRange(0, .6));
    expect(peakSnowOn(const Day(2027, 8, 15)), 0);
    expect(peakSnowOn(const Day(2027, 11, 20)), inExclusiveRange(0, 1));
  });

  test('the mountains come down to the valley floor and do not end in the air', () {
    for (final v in Relief.shared.lowerEdge) {
      expect(v, closeTo(Relief.foot, .5));
    }
  });

  test('the roots of the tree run out into the ground on every side', () {
    for (var a = 0.0; a < 6.28; a += .05) {
      expect(TreeFoot.height(math.cos(a) * 23.6, math.sin(a) * 23.6), 0);
      expect(TreeFoot.height(math.cos(a) * 3.6, math.sin(a) * 3.6), greaterThan(8));
    }
  });
}
