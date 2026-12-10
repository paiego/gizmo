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
      final decoded = ShimmerAnimationParams.decodeWire(
        wire,
        0,
        wireFieldCount: shimmerAnimationWireFieldCount,
      );
      expect(decoded, params);
    });

    test('v4 wire omits pixel block size and decodes as 3', () {
      final params = ShimmerAnimationParams.random(Random(3));
      final wire = params.encodeWire().sublist(0, shimmerAnimationWireFieldCountV4);
      final decoded = ShimmerAnimationParams.decodeWire(
        wire,
        0,
        wireFieldCount: shimmerAnimationWireFieldCountV4,
      );
      expect(decoded.pixelBlockSize, shimmerPixelBlockSizeDefault);
    });

    test('random picks 1, 2, and 3 pixel blocks', () {
      final blocks = <int>{};
      for (var seed = 0; seed < 400; seed++) {
        blocks.add(ShimmerAnimationParams.random(Random(seed)).pixelBlockSize);
      }
      expect(blocks, containsAll(const [1, 2, 3]));
    });

    test('random respects pixel block size pool', () {
      final blocks = <int>{};
      for (var seed = 0; seed < 80; seed++) {
        blocks.add(
          ShimmerAnimationParams.random(
            Random(seed),
            pixelBlockSizes: const [2],
          ).pixelBlockSize,
        );
      }
      expect(blocks, {2});
    });
  });
}