import 'dart:math';

import 'package:gizmo_rules/gizmo_rules.dart';
import 'package:test/test.dart';

void main() {
  group('ShimmerAnimationParams.random', () {
    test('deterministic for a fixed seed', () {
      final a = ShimmerAnimationParams.random(Random(99));
      final b = ShimmerAnimationParams.random(Random(99));
      expect(a, b);
    });

    test('encode decode round-trip on wire', () {
      final params = ShimmerAnimationParams.random(Random(7));
      final wire = params.encodeWire();
      expect(wire.length, shimmerAnimationWireFieldCount);
      final decoded = ShimmerAnimationParams.decodeWire(wire, 0);
      expect(decoded, params);
    });
  });
}