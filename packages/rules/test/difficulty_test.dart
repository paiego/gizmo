import 'dart:math' as math;

import 'package:gizmo_rules/gizmo_rules.dart';
import 'package:test/test.dart';

void main() {
  test('the catalog has 4320 legal assemblies', () {
    var count = 0;
    for (final _ in BodyId.values) {
      for (final top in TopId.values) {
        for (final side in SideId.values) {
          if (top == TopId.none && side == SideId.none) continue;
          for (final _ in HoleId.values) {
            for (final _ in ColorId.values) {
              for (final _ in PulseId.values) {
                count += 1;
              }
            }
          }
        }
      }
    }
    expect(count, assemblyCount);
    expect(assemblyCount, 4320);
  });

  test('colors form a ring and amber is readable yellow', () {
    expect(adjacentColors(ColorId.red), [ColorId.pink, ColorId.orange]);
    expect(adjacentColors(ColorId.pink), [ColorId.purple, ColorId.red]);
    expect(adjacentColors(ColorId.amber), [ColorId.orange, ColorId.green]);
    expect(nonAdjacentColors(ColorId.red), hasLength(5));
    expect(nonAdjacentColors(ColorId.red), isNot(contains(ColorId.red)));
    expect(nonAdjacentColors(ColorId.red), isNot(contains(ColorId.pink)));
    expect(colorValue[ColorId.amber], 0xFFF9A825);
    expect(colorValue, hasLength(8));
  });

  test('distant colors stay separated on ring and in painted RGB', () {
    var minimum = double.infinity;
    final closest = <(ColorId, ColorId)>[];
    for (final color in ColorId.values) {
      final distant = distantColors(color);
      expect(distant.length, greaterThanOrEqualTo(2));
      expect(distant, isNot(contains(color)));
      for (final neighbor in adjacentColors(color)) {
        expect(distant, isNot(contains(neighbor)));
      }
      for (final other in distant) {
        final distance = colorDistance(color, other);
        expect(distance, greaterThanOrEqualTo(minDecoyColorDistance));
        if (distance < minimum - 1e-9) {
          minimum = distance;
          closest
            ..clear()
            ..add((color, other));
        } else if ((distance - minimum).abs() <= 1e-9) {
          closest.add((color, other));
        }
      }
    }
    expect(minimum, colorDistance(ColorId.amber, ColorId.pink));
    expect(minimum, greaterThanOrEqualTo(minDecoyColorDistance));
    expect(closest, [
      (ColorId.amber, ColorId.pink),
      (ColorId.pink, ColorId.amber),
    ]);
  });

  test('purple color decoys skip same-hue neighbors', () {
    final options = separatedDecoyColors(ColorId.purple);
    expect(options, [ColorId.orange, ColorId.amber]);
    expect(options, isNot(contains(ColorId.green)));
    expect(options, isNot(contains(ColorId.pink)));
    expect(options, isNot(contains(ColorId.blue)));
    expect(options, isNot(contains(ColorId.teal)));
    for (final other in options) {
      expect(colorRingSteps(ColorId.purple, other), greaterThanOrEqualTo(3));
      expect(
        colorDistance(ColorId.purple, other),
        greaterThanOrEqualTo(minDecoyColorDistance),
      );
    }
  });

  test('teal color decoys skew warm for readable contrast', () {
    final options = separatedDecoyColors(ColorId.teal);
    expect(options, [ColorId.red, ColorId.orange]);
    expect(options, isNot(contains(ColorId.pink)));
    expect(options, isNot(contains(ColorId.blue)));
    for (final other in options) {
      expect(colorRingSteps(ColorId.teal, other), greaterThanOrEqualTo(3));
      expect(
        colorDistance(ColorId.teal, other),
        greaterThanOrEqualTo(minDecoyColorDistance),
      );
    }
  });

  test('color decoys avoid occluded layers at similarity 1', () {
    for (final level in [13, 14]) {
      for (var seed = 0; seed < 48; seed++) {
        final round = buildRound(
          level: level,
          random: math.Random(seed),
          decoySimilarity: 1,
        );
        for (final decoy in decoyChoicesOf(round)) {
          final kind = decoy.singleDiffKind;
          if (kind != SingleVisualDiffKind.layer0Color &&
              kind != SingleVisualDiffKind.layer1Color &&
              kind != SingleVisualDiffKind.layer2Color) {
            continue;
          }
          final layer = kind == SingleVisualDiffKind.layer0Color
              ? 0
              : kind == SingleVisualDiffKind.layer1Color
                  ? 1
                  : 2;
          expect(
            colorDecoyLayerIsVisible(round.baseline, layer),
            isTrue,
            reason: 'seed $seed level $level kind $kind',
          );
        }
      }
    }
  });

  test('choice count follows the level bands', () {
    expect(choiceCountForLevel(1), 3);
    expect(choiceCountForLevel(3), 3);
    expect(choiceCountForLevel(4), 4);
    expect(choiceCountForLevel(6), 4);
    expect(choiceCountForLevel(7), 5);
    expect(choiceCountForLevel(10), 5);
    expect(choiceCountForLevel(11), 6);
    expect(choiceCountForLevel(14), 6);
    expect(choiceCountForLevel(15), 7);
    expect(choiceCountForLevel(18), 7);
    expect(choiceCountForLevel(19), 8);
    expect(choiceCountForLevel(41), 8);
  });

  test('pulse is none, core, or rim and is part of identity', () {
    expect(PulseId.values, [PulseId.none, PulseId.core, PulseId.rim]);
    const assembly = Assembly(
      body: BodyId.slab,
      top: TopId.knob,
      side: SideId.tab,
      hole: HoleId.slot,
      color: ColorId.blue,
      pulse: PulseId.none,
    );
    final core = assembly.copyWith(pulse: PulseId.core);
    expect(core, isNot(assembly));
    expect(core.pulse, PulseId.core);
    expect(core.hashCode, isNot(assembly.hashCode));
    expect(assembly.copyWith(), assembly);
    expect(assembly.toString(), 'slab/knob/tab/slot/blue/none');
    expect(parsePulse('rim'), PulseId.rim);
    expect(parsePulse('flash'), isNull);
  });

  test('originals use every body, hole, color, and pulse', () {
    final bodies = <BodyId>{};
    final holes = <HoleId>{};
    final colors = <ColorId>{};
    final pulses = <PulseId>{};
    for (var seed = 0; seed < 200; seed++) {
      final round = buildRound(level: 1, random: math.Random(seed));
      bodies.add(round.original.body);
      holes.add(round.original.hole);
      colors.add(round.original.color);
      pulses.add(round.original.pulse);
      expect(round.original.isLegal, isTrue);
    }
    expect(bodies, BodyId.values.toSet());
    expect(holes, HoleId.values.toSet());
    expect(colors, ColorId.values.toSet());
    expect(pulses, PulseId.values.toSet());
  });

  test('round appearances satisfy the polygon layer color gap', () {
    for (final level in [1, 7, 13, 14]) {
      for (var seed = 0; seed < 64; seed++) {
        final round = buildRound(
          level: level,
          random: math.Random(seed),
          decoySimilarity: level >= 13 ? 1 : 0,
        );
        expect(
          iconSnapshotPolygonColorGapSatisfied(round.baseline),
          isTrue,
          reason: 'baseline seed $seed level $level',
        );
        for (final choice in round.choices) {
          expect(
            iconSnapshotPolygonColorGapSatisfied(choice.appearance),
            isTrue,
            reason: 'choice seed $seed level $level',
          );
        }
      }
    }
  });

  test('a decoy is never equal to the original', () {
    for (final level in [1, 3, 4, 6, 7, 10, 11, 41]) {
      for (var seed = 0; seed < 80; seed++) {
        final round = buildRound(level: level, random: math.Random(seed));
        for (final choice in round.choices) {
          if (choice.appearance == round.baseline) continue;
          expect(samePictureSnapshots(choice.appearance, round.baseline), isFalse);
        }
        expect(
          round.choices.where((c) => c.appearance == round.baseline),
          hasLength(1),
        );
      }
    }
  });

  test('the original is not always in the same cell', () {
    final positions = <int>{};
    for (var seed = 0; seed < 30; seed++) {
      final round = buildRound(level: 1, random: math.Random(seed));
      positions.add(round.indexOfOriginal());
    }
    expect(positions.length, greaterThan(1));
  });

  test('mutation count and color cap tighten with level', () {
    expect(decoyVariationCount(1), 4);
    expect(decoyVariationCount(3), 4);
    expect(decoyVariationCount(4), 3);
    expect(decoyVariationCount(6), 3);
    expect(decoyVariationCount(7), 2);
    expect(decoyVariationCount(10), 2);
    expect(decoyVariationCount(11), 1);
    expect(decoyVariationCount(18), 1);
    expect(decoyVariationCount(19), 1);
    expect(decoyVariationCount(41), 1);
    expect(decoyVariationCount(1), greaterThan(decoyVariationCount(6)));
    expect(decoyVariationCount(6), greaterThan(decoyVariationCount(10)));
    expect(decoyVariationCount(10), greaterThan(decoyVariationCount(19)));
    expect(maxMutationColorDistance(1), double.infinity);
    expect(maxMutationColorDistance(6), double.infinity);
    expect(maxMutationColorDistance(7), 220);
    expect(maxMutationColorDistance(11), 160);
    expect(maxMutationColorDistance(15), 110);
    expect(maxMutationColorDistance(19), 60);
    expect(
      maxMutationColorDistance(7),
      greaterThan(maxMutationColorDistance(19)),
    );
  });

  test('basic look duration steps down then holds', () {
    expect(basicLookDurationMs(1), basicLookDurationFullMs);
    expect(basicLookDurationMs(19), basicLookDurationFullMs ~/ 4);
    expect(basicLookDurationMs(41), basicLookDurationFullMs ~/ 4);
    expect(basicLookDurationMs(10), lessThan(basicLookDurationMs(1)));
  });

  test('advanced look duration ramps monotonically between min and max', () {
    var previous = lookDurationMsForAdvancedLevel(
      level: 1,
      minMs: 750,
      maxMs: 3000,
      rampSlope: 0.5,
    );
    expect(previous, 750);
    for (var level = 2; level <= decoySimilarityRampMaxLevel; level++) {
      final next = lookDurationMsForAdvancedLevel(
        level: level,
        minMs: 750,
        maxMs: 3000,
        rampSlope: 0.5,
      );
      expect(next, greaterThanOrEqualTo(previous));
      previous = next;
    }
    expect(
      lookDurationMsForAdvancedLevel(
        level: 19,
        minMs: 750,
        maxMs: 3000,
        rampSlope: 0.5,
      ),
      768,
    );
    expect(
      lookDurationMsForAdvancedLevel(
        level: 2251,
        minMs: 750,
        maxMs: 3000,
        rampSlope: 0.5,
      ),
      3000,
    );
    expect(
      lookDurationMsForAdvancedLevel(
        level: 1,
        minMs: 750,
        maxMs: 3000,
        rampSlope: 0,
      ),
      750,
    );
    expect(
      lookDurationMsForAdvancedLevel(
        level: 1,
        minMs: 750,
        maxMs: 3000,
        rampSlope: 1,
      ),
      3000,
    );
    expect(
      resolveLookDurationMs(level: 5, levelBasedProximity: false),
      basicLookDurationMs(5),
    );
    expect(
      resolveLookDurationMs(level: 1, levelBasedProximity: true),
      750,
    );
  });

  test('advanced icon layer count ramps between min and max', () {
    expect(
      resolveIconLayerCountForLevel(level: 5, levelBasedProximity: false),
      iconMaterializedLayerCount,
    );
    expect(
      resolveIconLayerCountForLevel(level: 1, levelBasedProximity: true),
      advancedIconLayersMinDefault,
    );
    expect(
      resolveIconLayerCountForLevel(level: 19, levelBasedProximity: true),
      advancedIconLayersMaxDefault,
    );
    expect(
      iconLayerCountForAdvancedLevel(
        level: 1,
        minLayers: 1,
        maxLayers: 3,
        rampSlope: 1,
      ),
      3,
    );
    var previous = iconLayerCountForAdvancedLevel(
      level: 1,
      minLayers: 1,
      maxLayers: 3,
      rampSlope: 0.5,
    );
    for (var level = 2; level <= decoySimilarityRampMaxLevel; level++) {
      final next = iconLayerCountForAdvancedLevel(
        level: level,
        minLayers: 1,
        maxLayers: 3,
        rampSlope: 0.5,
      );
      expect(next, greaterThanOrEqualTo(previous));
      expect(next, lessThanOrEqualTo(3));
      previous = next;
    }
  });

  test('buildRound uses level layer cap only when level-based calculation is on',
      () {
    final basic = buildRound(
      level: 1,
      random: math.Random(1),
      levelBasedProximity: false,
      advancedIconLayersMin: 2,
      advancedIconLayersMax: 2,
    );
    expect(basic.visibleLayerCount, iconMaterializedLayerCount);
    final advanced = buildRound(
      level: 1,
      random: math.Random(1),
      levelBasedProximity: true,
      advancedIconLayersMin: 2,
      advancedIconLayersMax: 2,
      advancedIconLayersRampSlope: 0,
    );
    expect(advanced.visibleLayerCount, 2);
  });

  test('buildRound respects advanced icon layer count', () {
    final round = buildRound(
      level: 1,
      random: math.Random(42),
      levelBasedProximity: true,
      advancedIconLayersMin: 1,
      advancedIconLayersMax: 1,
      advancedIconLayersRampSlope: 0,
    );
    expect(round.visibleLayerCount, 1);
    for (final choice in round.choices) {
      if (snapshotsVisibleLayersEqual(
        choice.appearance,
        round.baseline,
        round.visibleLayerCount,
      )) {
        continue;
      }
      expect(choice.appearance.layers[0], isNot(round.baseline.layers[0]));
    }
  });

  test('advanced decoy count ramps monotonically between min and max', () {
    var previous = decoyCountForAdvancedLevel(
      level: 1,
      minDecoys: 2,
      maxDecoys: 7,
      rampSlope: 0.5,
    );
    for (var level = 2; level <= decoySimilarityRampMaxLevel; level++) {
      final next = decoyCountForAdvancedLevel(
        level: level,
        minDecoys: 2,
        maxDecoys: 7,
        rampSlope: 0.5,
      );
      expect(next, greaterThanOrEqualTo(previous));
      previous = next;
    }
    expect(
      decoyCountForAdvancedLevel(
        level: 1,
        minDecoys: 2,
        maxDecoys: 7,
        rampSlope: 0,
      ),
      2,
    );
    expect(
      decoyCountForAdvancedLevel(
        level: 19,
        minDecoys: 2,
        maxDecoys: 7,
        rampSlope: 0,
      ),
      2,
    );
    expect(
      decoyCountForAdvancedLevel(
        level: 6,
        minDecoys: 2,
        maxDecoys: 7,
        rampSlope: 0.5,
      ),
      7,
    );
    expect(
      decoyCountForAdvancedLevel(
        level: 1,
        minDecoys: 2,
        maxDecoys: 7,
        rampSlope: 1,
      ),
      7,
    );
    expect(
      resolveChoiceCountForLevel(level: 5, levelBasedProximity: false),
      choiceCountForLevel(5),
    );
    expect(
      resolveChoiceCountForLevel(level: 1, levelBasedProximity: true),
      3,
    );
    expect(
      resolveChoiceCountForLevel(level: 19, levelBasedProximity: true),
      8,
    );
    expect(
      resolveChoiceCountForLevel(
        level: 10,
        levelBasedProximity: true,
        minDecoys: 2,
        maxDecoys: 10,
        decoyCountRampSlope: 0,
      ),
      3,
    );
    expect(
      resolveChoiceCountForLevel(
        level: 5,
        levelBasedProximity: true,
        minDecoys: 4,
        maxDecoys: 11,
        decoyCountRampSlope: 0.5,
      ),
      greaterThan(4),
    );
  });

  test('linear ramp slope at one avoids divide by zero', () {
    const nearOne = 0.999999;
    for (final slope in [1.0, nearOne]) {
      final progress = decoySimilarityRampProgress(level: 10, rampSlope: slope);
      expect(progress.isFinite, isTrue, reason: 'slope=$slope');
      expect(progress.isNaN, isFalse, reason: 'slope=$slope');
      expect(progress, 1, reason: 'slope=$slope');
      expect(
        decoyCountForAdvancedLevel(
          level: 10,
          minDecoys: 2,
          maxDecoys: 7,
          rampSlope: slope,
        ),
        7,
        reason: 'slope=$slope',
      );
      expect(
        lookDurationMsForAdvancedLevel(
          level: 10,
          minMs: 750,
          maxMs: 3000,
          rampSlope: slope,
        ),
        3000,
        reason: 'slope=$slope',
      );
    }
  });

  test('decoy similarity ramp progress edge cases', () {
    expect(decoySimilarityRampProgress(level: 1, rampSlope: 0), 0);
    expect(decoySimilarityRampProgress(level: 19, rampSlope: 0), 0);
    expect(decoySimilarityRampProgress(level: 10, rampSlope: 0), 0);
    expect(decoySimilarityRampProgress(level: 1, rampSlope: 1), 1);
    expect(decoySimilarityRampProgress(level: 5, rampSlope: 1), 1);
    expect(decoySimilarityRampProgress(level: 2, rampSlope: 0.5), 1);
    expect(
      decoySimilarityRampProgress(level: 10, rampSlope: 0.5),
      1,
    );
    final mid = decoySimilarityRampProgress(level: 3, rampSlope: 0.25);
    expect(mid, closeTo(2 / 3, 0.001));
    expect(
      activeDecoySimilarityForLevel(
        level: 1,
        startSimilarity: 0.2,
        endSimilarity: 0.8,
        rampSlope: 0,
        levelBasedProximity: true,
      ),
      0.2,
    );
    expect(
      activeDecoySimilarityForLevel(
        level: 3,
        startSimilarity: 0.2,
        endSimilarity: 0.8,
        rampSlope: 1,
        levelBasedProximity: true,
      ),
      0.8,
    );
    expect(
      activeDecoySimilarityForLevel(
        level: 10,
        startSimilarity: 0,
        endSimilarity: 1,
        rampSlope: 0.5,
        levelBasedProximity: false,
      ),
      0,
    );
  });

  test('level ramp uses active similarity at each level', () {
    for (final level in [1, 3, 4, 6, 7, 10, 11, 14, 15, 18, 19, 41]) {
      final effective = activeDecoySimilarityForLevel(
        level: level,
        startSimilarity: 0,
        endSimilarity: 1,
        rampSlope: 0.5,
        levelBasedProximity: true,
      );
      final changes = decoyVariationCountForSimilarity(effective);
      final colorCap = maxMutationColorDistanceForSimilarity(effective);
      for (var seed = 0; seed < 20; seed++) {
        final round = buildRound(
          level: level,
          random: math.Random(seed),
          decoySimilarity: 0,
          decoySimilarityMax: 1,
          decoySimilarityRampSlope: 0.5,
          levelBasedProximity: true,
        );
        expectRoundShape(round, level, levelBasedProximity: true);
        for (final decoy in decoyChoicesOf(round)) {
          if (effective >= 0.75) {
            expect(
              snapshotPropertyDelta(round.baseline, decoy.appearance),
              decoyVisualVariationCountForSimilarity(effective),
            );
            expect(
              samePictureSnapshots(decoy.appearance, round.baseline),
              isFalse,
            );
          } else {
            expect(decoyFieldChanges(round.original, decoy.assembly), changes);
            expect(_unchangedFields(round.original, decoy.assembly), 6 - changes);
            if (decoy.assembly.color != round.original.color) {
              expect(
                colorDistance(round.original.color, decoy.assembly.color),
                lessThanOrEqualTo(colorCap),
              );
            }
          }
        }
      }
    }
  });

  test('early decoys change more fields and sit farther than late ones', () {
    var early = 0.0;
    var mid = 0.0;
    var late = 0.0;
    var earlyCount = 0;
    var midCount = 0;
    var lateCount = 0;
    for (var seed = 0; seed < 24; seed++) {
      final first = buildRound(
        level: 1,
        random: math.Random(seed),
        decoySimilarity: 0,
        decoySimilarityMax: 1,
        decoySimilarityRampSlope: 0.5,
        levelBasedProximity: true,
      );
      final tenth = buildRound(
        level: 10,
        random: math.Random(seed),
        decoySimilarity: 0,
        decoySimilarityMax: 1,
        decoySimilarityRampSlope: 0.5,
        levelBasedProximity: true,
      );
      final last = buildRound(
        level: 19,
        random: math.Random(seed + 100),
        decoySimilarity: 0,
        decoySimilarityMax: 1,
        decoySimilarityRampSlope: 0.5,
        levelBasedProximity: true,
      );
      for (final decoy in decoyAssembliesOf(first)) {
        final distance = decoyDistance(first.original, decoy);
        early += distance;
        earlyCount += 1;
      }
      for (final decoy in decoyAssembliesOf(tenth)) {
        mid += decoyDistance(tenth.original, decoy);
        midCount += 1;
      }
      for (final decoy in decoyAssembliesOf(last)) {
        late += decoyDistance(last.original, decoy);
        lateCount += 1;
      }
    }
    expect(early / earlyCount, greaterThan(late / lateCount));
  });

  test('similarity sets the field count and ignores level', () {
    expect(decoyVariationCountForSimilarity(0), 4);
    expect(decoyVariationCountForSimilarity(0.24), 4);
    expect(decoyVariationCountForSimilarity(0.25), 3);
    expect(decoyVariationCountForSimilarity(0.5), 2);
    expect(decoyVariationCountForSimilarity(0.75), 1);
    expect(decoyVariationCountForSimilarity(1), 1);
    expect(decoyVariationCountForSimilarity(-1), 4);
    expect(decoyVariationCountForSimilarity(2), 1);
    expect(maxMutationColorDistanceForSimilarity(0), double.infinity);
    expect(maxMutationColorDistanceForSimilarity(1), 60);
    expect(maxMutationColorDistanceForSimilarity(0.5), closeTo(190, 0.001));

    for (final similarity in [0.0, 0.25, 0.5]) {
      final changes = decoyVariationCountForSimilarity(similarity);
      final colorCap = maxMutationColorDistanceForSimilarity(similarity);
      for (var seed = 0; seed < 6; seed++) {
        final early = buildRound(
          level: 1,
          random: math.Random(seed),
          decoySimilarity: similarity,
        );
        final late = buildRound(
          level: 99,
          random: math.Random(seed + 50),
          decoySimilarity: similarity,
        );
        expect(early.choiceCount, choiceCountForLevel(1));
        expect(late.choiceCount, choiceCountForLevel(99));
        for (final round in [early, late]) {
          final level = round == early ? 1 : 99;
          expectRoundShape(round, level);
          for (final decoy in decoyAssembliesOf(round)) {
            expect(decoyFieldChanges(round.original, decoy), changes);
            expect(_unchangedFields(round.original, decoy), 6 - changes);
            if (decoy.color != round.original.color) {
              expect(
                colorDistance(round.original.color, decoy.color),
                lessThanOrEqualTo(colorCap),
              );
            }
          }
        }
      }
    }
  });

  test('high similarity uses one rendered property change', () {
    for (final similarity in [0.75, 1.0]) {
      final visualDelta = decoyVisualVariationCountForSimilarity(similarity);
      expect(visualDelta, 1);
      for (var seed = 0; seed < 12; seed++) {
        final round = buildRound(
          level: 6,
          random: math.Random(seed),
          decoySimilarity: similarity,
        );
        expectRoundShape(round, 6);
        for (final decoy in decoyChoicesOf(round)) {
          expect(
            snapshotPropertyDelta(round.baseline, decoy.appearance),
            1,
          );
          expect(
            classifySingleVisualDiff(round.baseline, decoy.appearance),
            isNotNull,
          );
        }
      }
    }
  });

  test('color-only decoys stay separated on the ring and in RGB', () {
  for (final similarity in [0.75, 1.0]) {
      for (var seed = 0; seed < 24; seed++) {
        final round = buildRound(
          level: 19,
          random: math.Random(seed),
          decoySimilarity: similarity,
        );
        for (final decoy in decoyChoicesOf(round)) {
          final kind = classifySingleVisualDiff(
            round.baseline,
            decoy.appearance,
          );
          if (kind == null) continue;
          if (kind == SingleVisualDiffKind.layer0Color) {
            final color = decoy.appearance.layers[0].color;
            expect(separatedDecoyColors(round.original.color), contains(color));
            expect(
              colorDistance(round.original.color, color),
              greaterThanOrEqualTo(minDecoyColorDistance),
            );
            expect(
              colorRingSteps(round.original.color, color),
              greaterThanOrEqualTo(minDecoyColorRingSteps),
            );
          }
          if (kind == SingleVisualDiffKind.layer1Color ||
              kind == SingleVisualDiffKind.layer2Color) {
            final layer =
                kind == SingleVisualDiffKind.layer1Color ? 1 : 2;
            final base = round.baseline.layers[layer].color;
            final color = decoy.appearance.layers[layer].color;
            expect(separatedDecoyColors(base), contains(color));
            expect(colorRingSteps(base, color), greaterThanOrEqualTo(3));
            expect(
              colorDistance(base, color),
              greaterThanOrEqualTo(minDecoyColorDistance),
            );
          }
        }
      }
    }
    for (final similarity in [0.0, 0.25, 0.5, 0.74]) {
      final changes = decoyVariationCountForSimilarity(similarity);
      if (changes != 1) continue;
      for (var seed = 0; seed < 12; seed++) {
        final round = buildRound(
          level: 6,
          random: math.Random(seed),
          decoySimilarity: similarity,
        );
        for (final decoy in decoyAssembliesOf(round)) {
          if (decoy.color == round.original.color) continue;
          if (decoyFieldChanges(round.original, decoy) != 1) continue;
          expect(separatedDecoyColors(round.original.color), contains(decoy.color));
        }
      }
    }
  });

  test('polygon shape decoys widen side count at similarity 1.0', () {
    for (var seed = 0; seed < 48; seed++) {
      final round = buildRound(
        level: 19,
        random: math.Random(seed),
        decoySimilarity: 1,
      );
      for (final decoy in decoyChoicesOf(round)) {
        final kind = decoy.singleDiffKind;
        if (kind != SingleVisualDiffKind.layer1Kind &&
            kind != SingleVisualDiffKind.layer2Kind) {
          continue;
        }
        final layer = kind == SingleVisualDiffKind.layer1Kind ? 1 : 2;
        final from = round.baseline.layers[layer].kind;
        final to = decoy.appearance.layers[layer].kind;
        if (!isRegularPolygonKind(from)) continue;
        expect(
          polygonKindDecoyAllowed(from, to),
          isTrue,
          reason: 'seed $seed $from -> $to',
        );
      }
    }
  });

  test('similarity 1.0 rotates single-diff kinds on snapshots', () {
    for (final level in [4, 6, 19]) {
      final decoyCount = choiceCountForLevel(level) - 1;
      for (var seed = 0; seed < 24; seed++) {
        final round = buildRound(
          level: level,
          random: math.Random(seed),
          decoySimilarity: 1,
        );
        expectRoundShape(round, level);
        final kinds = <SingleVisualDiffKind>{};
        for (final decoy in decoyChoicesOf(round)) {
          expect(snapshotPropertyDelta(round.baseline, decoy.appearance), 1);
          expect(decoy.singleDiffKind, isNotNull);
          kinds.add(decoy.singleDiffKind!);
          expect(
            classifySingleVisualDiff(round.baseline, decoy.appearance),
            decoy.singleDiffKind,
          );
        }
        expect(kinds.length, greaterThan(1));
        if (decoyCount >= 7) {
          // Color kinds may be skipped when a foreground layer shares the hue.
          // Kind kinds may be skipped when a new polygon would break the icon
          // polygon color gap.
          expect(kinds.length, greaterThanOrEqualTo(2));
        }
      }
    }
  });
}

int _unchangedFields(Assembly original, Assembly decoy) {
  var count = 0;
  if (original.body == decoy.body) count += 1;
  if (original.top == decoy.top) count += 1;
  if (original.side == decoy.side) count += 1;
  if (original.hole == decoy.hole) count += 1;
  if (original.color == decoy.color) count += 1;
  if (original.pulse == decoy.pulse) count += 1;
  return count;
}

List<Assembly> decoyAssembliesOf(BuiltRound round) => [
      for (final choice in round.choices)
        if (choice.appearance != round.baseline) choice.assembly,
    ];

List<RoundChoice> decoyChoicesOf(BuiltRound round) => [
      for (final choice in round.choices)
        if (choice.appearance != round.baseline) choice,
    ];

void expectRoundShape(
  BuiltRound round,
  int level, {
  bool levelBasedProximity = false,
  int minDecoys = advancedDecoysMinDefault,
  int maxDecoys = advancedDecoysMaxDefault,
  double decoyCountRampSlope = advancedDecoysRampSlopeDefault,
}) {
  expect(
    round.choiceCount,
    resolveChoiceCountForLevel(
      level: level,
      levelBasedProximity: levelBasedProximity,
      minDecoys: minDecoys,
      maxDecoys: maxDecoys,
      decoyCountRampSlope: decoyCountRampSlope,
    ),
  );
  expect(round.indexOfOriginal(), greaterThanOrEqualTo(0));
  expect(
    round.choices.map((c) => c.appearance).toSet(),
    hasLength(round.choices.length),
  );
  for (final choice in round.choices) {
    expect(choice.assembly.isLegal, isTrue);
    if (choice.appearance == round.baseline) continue;
    expect(choice.appearance, isNot(round.baseline));
  }
}
