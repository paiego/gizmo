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
      final rng = Random(99);
      Assembly? picked;
      for (final assembly in legalAssemblies()) {
        if (rng.nextBool()) {
          picked = assembly;
          break;
        }
      }
      picked ??= legalAssemblies().first;
      final snapshot = materializeIcon(picked);
      final v1 = <num>[
        1,
        ...encodeIconSnapshot(snapshot).skip(1).take(21),
      ];
      expect(v1.length, 22);
      final decoded = decodeIconSnapshot(v1);
      expect(decoded.layerAnimation, isNull);
      expect(decoded, snapshot);
    });
  });

  group('icon layer animation codec', () {
    test('none sentinel round-trip', () {
      final snapshot = materializeIcon(legalAssemblies().first);
      expect(
        decodeIconSnapshot(encodeIconSnapshot(snapshot)),
        snapshot,
      );
      final vec = encodeIconSnapshot(snapshot);
      expect(vec.length, 26);
      expect(vec[22], iconLayerAnimationNone);
    });

    test('each layer index round-trips', () {
      final base = materializeIcon(legalAssemblies().first);
      for (var layer = 0; layer < 3; layer++) {
        final animated = IconSnapshot(
          base.layers,
          layerAnimation: IconLayerAnimation(
            layerIndex: layer,
            type: layer.isEven
                ? IconLayerAnimationType.pulse
                : IconLayerAnimationType.rotate,
            durationMs: 800 + layer * 100,
            easing: IconLayerAnimationEasing.values[layer],
          ),
        );
        expect(decodeIconSnapshot(encodeIconSnapshot(animated)), animated);
      }
    });

    test('reject invalid animated layer index', () {
      final base = encodeIconSnapshot(materializeIcon(legalAssemblies().first));
      final bad = List<num>.from(base);
      bad[22] = 3;
      expect(() => decodeIconSnapshot(bad), throwsFormatException);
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