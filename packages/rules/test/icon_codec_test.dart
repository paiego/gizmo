import 'dart:math';

import 'package:gizmo_rules/gizmo_rules.dart';
import 'package:test/test.dart';

void main() {
  group('assembly codec', () {
    test('encode decode round-trip', () {
      const assembly = Assembly(
        body: BodyId.wedge,
        top: TopId.horn,
        side: SideId.wing,
        hole: HoleId.slot,
        color: ColorId.teal,
        pulse: PulseId.rim,
      );
      final vector = encodeAssembly(assembly);
      expect(vector.first, iconCodecVersion);
      expect(decodeAssembly(vector), assembly);
    });
  });

  group('icon snapshot codec v1 compat', () {
    test('v1 vectors decode without animation', () {
      final snapshot = materializeIcon(legalAssemblies().first);
      final paintOnly = snapshot.layers
          .expand((layer) => encodeIconShape(layer))
          .toList();
      final v1 = <num>[1, ...paintOnly];
      expect(v1.length, _iconSnapshotV1Length);
      final decoded = decodeIconSnapshot(v1);
      for (var i = 0; i < 3; i++) {
        expect(
          decoded.layers[i],
          snapshot.layers[i].copyWith(
            animation: IconLayerAnimationDescriptor.none,
          ),
        );
      }
    });
  });

  group('icon layer animation codec', () {
    test('materialized icons encode one animated layer in v6 vector', () {
      final snapshot = materializeIcon(legalAssemblies().first);
      final vec = encodeIconSnapshot(snapshot);
      expect(vec.length, _iconSnapshotV6Length);
      expect(vec.first, iconCodecVersion);
      var animatedCount = 0;
      for (var layer = 0; layer < 3; layer++) {
        final typeIndex = vec[1 + layer * iconLayerWireFieldCount + 7].toInt();
        if (typeIndex != IconLayerAnimationType.none.index) animatedCount++;
      }
      expect(animatedCount, 1);
      expect(decodeIconSnapshot(encodeIconSnapshot(snapshot)), snapshot);
    });

    test('v5 snapshot vectors decode with zero slide offset angle', () {
      final snapshot = materializeIcon(legalAssemblies().first);
      final v6 = encodeIconSnapshot(snapshot);
      final v5 = <num>[5];
      for (var layer = 0; layer < 3; layer++) {
        final off = 1 + layer * iconLayerWireFieldCount;
        v5.addAll(
          v6.sublist(
            off,
            off + iconShapePaintFieldCount + iconLayerAnimationWireFieldCount,
          ),
        );
        v5.addAll(
          v6.sublist(
            off +
                iconShapePaintFieldCount +
                iconLayerAnimationWireFieldCount +
                iconLayerSlideOffsetAngleWireFieldCount,
            off + iconLayerWireFieldCount,
          ),
        );
      }
      expect(v5.length, _iconSnapshotV5Length);
      final decoded = decodeIconSnapshot(v5);
      expect(decoded.layers.length, 3);
      for (final layer in decoded.layers) {
        expect(layer.animation.slideOffsetAngleRadians, 0);
      }
    });

    test('v4 snapshot vectors decode with default 3x3 shimmer blocks', () {
      final snapshot = materializeIcon(legalAssemblies().first);
      final v6 = encodeIconSnapshot(snapshot);
      final v4 = <num>[4];
      for (var layer = 0; layer < 3; layer++) {
        final off = 1 + layer * iconLayerWireFieldCount;
        v4.addAll(
          v6.sublist(
            off,
            off + iconShapePaintFieldCount + iconLayerAnimationWireFieldCount,
          ),
        );
        v4.addAll(
          v6.sublist(
            off +
                iconShapePaintFieldCount +
                iconLayerAnimationWireFieldCount +
                iconLayerSlideOffsetAngleWireFieldCount,
            off +
                iconShapePaintFieldCount +
                iconLayerAnimationWireFieldCount +
                iconLayerSlideOffsetAngleWireFieldCount +
                shimmerAnimationWireFieldCountV4,
          ),
        );
      }
      expect(v4.length, _iconSnapshotV4Length);
      final decoded = decodeIconSnapshot(v4);
      expect(decoded.layers.length, 3);
      for (final layer in decoded.layers) {
        if (layer.animation.type == IconLayerAnimationType.shimmer) {
          expect(layer.animation.shimmer.pixelBlockSize, 3);
        }
      }
    });

    test('v3 vectors decode with empty shimmer params', () {
      final base = materializeIcon(legalAssemblies().first);
      final layers = [
        for (var i = 0; i < 3; i++)
          base.layers[i].copyWith(
            animation: IconLayerAnimationDescriptor(
              type: i == 1 ? IconLayerAnimationType.pulse : IconLayerAnimationType.none,
              durationMs: i == 1 ? 800 : 0,
              easing: IconLayerAnimationEasing.linear,
            ),
          ),
      ];
      final snapshot = IconSnapshot(layers);
      final v6 = encodeIconSnapshot(snapshot);
      final v3 = <num>[3];
      for (var layer = 0; layer < 3; layer++) {
        final offset = 1 + layer * iconLayerWireFieldCount;
        v3.addAll(v6.sublist(offset, offset + iconLayerWireFieldCountV3));
      }
      expect(v3.length, _iconSnapshotV3Length);
      final decoded = decodeIconSnapshot(v3);
      expect(decoded.layers[1].animation.shimmer, ShimmerAnimationParams.empty);
    });

    test('multiple layers animate independently', () {
      final base = materializeIcon(legalAssemblies().first);
      final layers = [
        base.layers[0].copyWith(
          animation: const IconLayerAnimationDescriptor(
            type: IconLayerAnimationType.pulse,
            durationMs: 600,
            easing: IconLayerAnimationEasing.easeIn,
          ),
        ),
        base.layers[1].copyWith(
          animation: const IconLayerAnimationDescriptor(
            type: IconLayerAnimationType.rotate,
            durationMs: 1200,
            easing: IconLayerAnimationEasing.linear,
          ),
        ),
        base.layers[2].copyWith(
          animation: const IconLayerAnimationDescriptor(
            type: IconLayerAnimationType.none,
          ),
        ),
      ];
      final snapshot = IconSnapshot(layers);
      final vec = encodeIconSnapshot(snapshot);
      expect(vec[1 + 7], IconLayerAnimationType.pulse.index);
      expect(
        vec[1 + iconLayerWireFieldCount + 7],
        IconLayerAnimationType.rotate.index,
      );
      expect(
        vec[1 + iconLayerWireFieldCount * 2 + 7],
        IconLayerAnimationType.none.index,
      );
      expect(decodeIconSnapshot(vec), snapshot);
    });

    test('all three layers can animate at once', () {
      final base = materializeIcon(legalAssemblies().first);
      final types = [
        IconLayerAnimationType.pulse,
        IconLayerAnimationType.rotate,
        IconLayerAnimationType.pulse,
      ];
      final layers = [
        for (var i = 0; i < 3; i++)
          base.layers[i].copyWith(
            animation: IconLayerAnimationDescriptor(
              type: types[i],
              durationMs: 500 + i * 50,
              easing: IconLayerAnimationEasing.values[i],
            ),
          ),
      ];
      final snapshot = IconSnapshot(layers);
      expect(decodeIconSnapshot(encodeIconSnapshot(snapshot)), snapshot);
    });

    test('every IconLayerAnimationType index round-trips on wire', () {
      final base = materializeIcon(legalAssemblies().first).layers[0];
      for (final type in IconLayerAnimationType.values) {
        if (type == IconLayerAnimationType.none) continue;
        final shape = base.copyWith(
          animation: IconLayerAnimationDescriptor(
            type: type,
            durationMs: 400,
            easing: IconLayerAnimationEasing.easeInOut,
            shimmer: type == IconLayerAnimationType.shimmer
                ? ShimmerAnimationParams.random(Random(type.index))
                : ShimmerAnimationParams.empty,
          ),
        );
        final layers = [shape, base, base];
        final snapshot = IconSnapshot(layers);
        final decoded = decodeIconSnapshot(encodeIconSnapshot(snapshot));
        expect(decoded.layers[0].animation.type, type);
        expect(
          describeIconShape(decoded.layers[0], layer: 0),
          contains('anim ${type.name}'),
        );
      }
    });

    test('rejects out-of-range animation type index', () {
      final vec = List<num>.from(
        encodeIconSnapshot(materializeIcon(legalAssemblies().first)),
      );
      vec[8] = IconLayerAnimationType.values.length;
      expect(() => decodeIconSnapshot(vec), throwsFormatException);
    });

    test('legacy v2 trailer decodes onto one layer', () {
      final base = materializeIcon(legalAssemblies().first);
      final paintOnly =
          base.layers.expand((layer) => encodeIconShape(layer)).toList();
      final v2 = <num>[
        2,
        ...paintOnly,
        1,
        1,
        900,
        IconLayerAnimationEasing.easeOut.index,
      ];
      expect(v2.length, _iconSnapshotV2Length);
      final decoded = decodeIconSnapshot(v2);
      expect(decoded.layers[0].animation.isAnimated, isFalse);
      expect(decoded.layers[1].animation.type, IconLayerAnimationType.rotate);
      expect(decoded.layers[1].animation.durationMs, 900);
      expect(decoded.layers[2].animation.isAnimated, isFalse);
    });
  });

  group('icon snapshot codec', () {
    test('encode decode round-trip', () {
      final rng = Random(42);
      Assembly? picked;
      for (final assembly in legalAssemblies()) {
        if (rng.nextBool()) {
          picked = assembly;
          break;
        }
      }
      picked ??= Assembly(
        body: BodyId.disc,
        top: TopId.knob,
        side: SideId.tab,
        hole: HoleId.round,
        color: ColorId.purple,
        pulse: PulseId.core,
      );
      final snapshot = materializeIcon(picked);
      final vector = encodeIconSnapshot(snapshot);
      expect(decodeIconSnapshot(vector), snapshot);
    });
  });

  group('materialize compare', () {
    test('decode assembly materializes to same picture', () {
      for (final assembly in legalAssemblies().take(80)) {
        final snapshot = materializeIcon(assembly);
        final fromAssembly = materializeIcon(decodeAssembly(encodeAssembly(assembly)));
        expect(fromAssembly, snapshot);
        final fromSnapshot = decodeIconSnapshot(encodeIconSnapshot(snapshot));
        expect(fromSnapshot, snapshot);
      }
    });

    test('high-similarity decoy round-trip snapshot equality', () {
      final round = buildRound(
        level: 7,
        random: Random(7),
        decoySimilarity: 1,
        levelBasedProximity: false,
      );
      for (final choice in round.choices) {
        expect(
          decodeIconSnapshot(encodeIconSnapshot(choice.appearance)),
          choice.appearance,
        );
        expect(decodeAssembly(encodeAssembly(choice.assembly)), choice.assembly);
      }
      expect(
        decodeIconSnapshot(encodeIconSnapshot(round.baseline)),
        round.baseline,
      );
    });
  });
}

const _iconSnapshotV1Length = 22;
const _iconSnapshotV2Length = 26;
const _iconSnapshotV3Length = 31;
const _iconSnapshotV4Length = 85;
const _iconSnapshotV5Length = 88;
const _iconSnapshotV6Length = 91;