import 'dart:math';

import 'package:gizmo_rules/gizmo_rules.dart';
import 'package:test/test.dart';

int _animatedLayerCount(IconSnapshot snapshot) =>
    snapshot.layers.where((l) => l.animation.isAnimated).length;

int? _animatedLayerIndex(IconSnapshot snapshot) {
  for (var i = 0; i < 3; i++) {
    if (snapshot.layers[i].animation.isAnimated) return i;
  }
  return null;
}

void main() {
  group('materialize random layer animation', () {
    test('every catalog icon has exactly one animated layer', () {
      for (final assembly in legalAssemblies()) {
        final snapshot = materializeIcon(assembly);
        expect(_animatedLayerCount(snapshot), 1);
        for (final layer in snapshot.layers) {
          if (!layer.animation.isAnimated) {
            expect(layer.animation, IconLayerAnimationDescriptor.none);
          } else if (layer.animation.type == IconLayerAnimationType.r2) {
            expect(layer.animation.durationMs, r2TwinklePeriodMs);
          } else {
            expect(layer.animation.durationMs, inInclusiveRange(400, 2000));
          }
        }
      }
    });

    test('same assembly materializes to identical animation', () {
      for (final assembly in legalAssemblies().take(40)) {
        expect(materializeIcon(assembly), materializeIcon(assembly));
      }
    });

    test('layer index varies across catalog', () {
      final hits = {0: 0, 1: 0, 2: 0};
      for (final assembly in legalAssemblies()) {
        final index = _animatedLayerIndex(materializeIcon(assembly))!;
        hits[index] = hits[index]! + 1;
      }
      expect(hits.values.every((c) => c > 0), isTrue,
          reason: 'expected each layer 0–2 animated at least once');
    });

    test('animated types vary across catalog', () {
      final types = <IconLayerAnimationType>{};
      for (final assembly in legalAssemblies()) {
        final index = _animatedLayerIndex(materializeIcon(assembly))!;
        types.add(materializeIcon(assembly).layers[index].animation.type);
      }
      expect(types.length, greaterThan(3),
          reason: 'catalog should hit multiple animation types');
    });

    test('shimmer can land on any layer with random params', () {
      final layerHits = <int>{};
      final seeds = <int>{};
      for (final assembly in legalAssemblies()) {
        final snapshot = materializeIcon(assembly);
        final index = _animatedLayerIndex(snapshot)!;
        final anim = snapshot.layers[index].animation;
        if (anim.type != IconLayerAnimationType.shimmer) continue;
        layerHits.add(index);
        expect(anim.shimmer, isNot(ShimmerAnimationParams.empty));
        seeds.add(anim.shimmer.instanceSeed);
      }
      expect(seeds.length, greaterThan(1),
          reason: 'catalog should materialize shimmer at least once');
      expect(layerHits, containsAll([0, 1, 2]),
          reason: 'shimmer should appear on back, middle, and front layers');
    });

    test('gallery materialization biases shimmer', () {
      var shimmerCount = 0;
      for (final assembly in legalAssemblies().take(400)) {
        final snapshot = materializeIconForGallery(assembly);
        final index = _animatedLayerIndex(snapshot)!;
        if (snapshot.layers[index].animation.type ==
            IconLayerAnimationType.shimmer) {
          shimmerCount++;
        }
      }
      expect(
        shimmerCount,
        greaterThan(100),
        reason: 'gallery should show shimmer much more than uniform ~8%',
      );
    });

    test('play materialization keeps uniform animation types', () {
      var shimmerCount = 0;
      for (final assembly in legalAssemblies().take(400)) {
        final snapshot = materializeIcon(assembly);
        final index = _animatedLayerIndex(snapshot)!;
        if (snapshot.layers[index].animation.type ==
            IconLayerAnimationType.shimmer) {
          shimmerCount++;
        }
      }
      expect(shimmerCount, lessThan(80));
    });

    test('toggle list includes shimmer, r2, and twelve other motion types', () {
      expect(
        animatedIconLayerAnimationTypes,
        contains(IconLayerAnimationType.shimmer),
      );
      expect(
        animatedIconLayerAnimationTypes,
        contains(IconLayerAnimationType.r2),
      );
      expect(animatedIconLayerAnimationTypes.length, 14);
      expect(layerAnimationUsesElapsedTime(IconLayerAnimationType.r2), isTrue);
      expect(layerAnimationUsesElapsedTime(IconLayerAnimationType.pulse), isTrue);
      expect(layerAnimationsEnabledForUser(const []), isFalse);
      expect(layerAnimationsEnabledForUser(null), isTrue);
    });

    test('empty animation pool materializes with no animated layer', () {
      const assembly = Assembly(
        body: BodyId.disc,
        top: TopId.knob,
        side: SideId.tab,
        hole: HoleId.round,
        color: ColorId.blue,
        pulse: PulseId.none,
      );
      final snapshot = materializeIcon(assembly, animationPool: const []);
      expect(_animatedLayerCount(snapshot), 0);
    });

    test('applySingleRandomLayerAnimation only picks from animationPool', () {
      const layers = [
        IconShape(
          kind: IconShapeKind.circle,
          radius: 10,
          rotation: 0,
          color: ColorId.red,
          paint: IconPaint.fill,
          thickness: 0,
          points: 0,
        ),
        IconShape(
          kind: IconShapeKind.square,
          radius: 8,
          rotation: 0,
          color: ColorId.blue,
          paint: IconPaint.fill,
          thickness: 0,
          points: 0,
        ),
        IconShape(
          kind: IconShapeKind.triangle,
          radius: 6,
          rotation: 0,
          color: ColorId.teal,
          paint: IconPaint.fill,
          thickness: 0,
          points: 0,
        ),
      ];
      const pool = [IconLayerAnimationType.wobble];
      for (var seed = 0; seed < 40; seed++) {
        final animated = applySingleRandomLayerAnimation(
          layers,
          Random(seed),
          animationPool: pool,
        );
        final descriptor = animated
            .map((layer) => layer.animation)
            .firstWhere((a) => a.isAnimated);
        expect(descriptor.type, IconLayerAnimationType.wobble);
      }
    });

    test('slide materialization picks a random offset angle', () {
      const layers = [
        IconShape(
          kind: IconShapeKind.circle,
          radius: 10,
          rotation: 0,
          color: ColorId.red,
          paint: IconPaint.fill,
          thickness: 0,
          points: 0,
        ),
        IconShape(
          kind: IconShapeKind.square,
          radius: 8,
          rotation: 0,
          color: ColorId.blue,
          paint: IconPaint.fill,
          thickness: 0,
          points: 0,
        ),
        IconShape(
          kind: IconShapeKind.triangle,
          radius: 6,
          rotation: 0,
          color: ColorId.teal,
          paint: IconPaint.fill,
          thickness: 0,
          points: 0,
        ),
      ];
      const pool = [IconLayerAnimationType.slide];
      final angles = <double>{};
      for (var seed = 0; seed < 80; seed++) {
        final animated = applySingleRandomLayerAnimation(
          layers,
          Random(seed),
          animationPool: pool,
        );
        final descriptor = animated
            .map((layer) => layer.animation)
            .firstWhere((a) => a.isAnimated);
        angles.add(descriptor.slideOffsetAngleRadians);
      }
      expect(angles.length, greaterThan(1));
      for (final angle in angles) {
        expect(angle, inInclusiveRange(0, 2 * pi));
      }
    });

    test('r2 assigns warm color on animated layer only', () {
      const layers = [
        IconShape(
          kind: IconShapeKind.circle,
          radius: 10,
          rotation: 0,
          color: ColorId.red,
          paint: IconPaint.fill,
          thickness: 0,
          points: 0,
        ),
        IconShape(
          kind: IconShapeKind.square,
          radius: 8,
          rotation: 0,
          color: ColorId.blue,
          paint: IconPaint.fill,
          thickness: 0,
          points: 0,
        ),
        IconShape(
          kind: IconShapeKind.triangle,
          radius: 6,
          rotation: 0,
          color: ColorId.teal,
          paint: IconPaint.fill,
          thickness: 0,
          points: 0,
        ),
      ];
      const pool = [IconLayerAnimationType.r2];
      final layerHits = <int>{};
      final colorsOnR2 = <ColorId>{};
      for (var seed = 0; seed < 60; seed++) {
        final animated = applySingleRandomLayerAnimation(
          layers,
          Random(seed),
          animationPool: pool,
        );
        final index = animated.indexWhere((l) => l.animation.isAnimated);
        expect(index, inInclusiveRange(0, 2));
        expect(animated[index].animation.type, IconLayerAnimationType.r2);
        layerHits.add(index);
        colorsOnR2.add(animated[index].color);
        expect(colorRing, contains(animated[index].color));
        for (var i = 0; i < 3; i++) {
          if (i == index) continue;
          expect(animated[i].animation.isAnimated, isFalse);
          expect(animated[i].color, layers[i].color);
        }
      }
      expect(layerHits, containsAll([0, 1, 2]));
      expect(colorsOnR2.length, greaterThan(1));
    });

    test('shimmer duration override fixes materialized durationMs', () {
      const layers = [
        IconShape(
          kind: IconShapeKind.circle,
          radius: 10,
          rotation: 0,
          color: ColorId.red,
          paint: IconPaint.fill,
          thickness: 0,
          points: 0,
        ),
        IconShape(
          kind: IconShapeKind.square,
          radius: 8,
          rotation: 0,
          color: ColorId.blue,
          paint: IconPaint.fill,
          thickness: 0,
          points: 0,
        ),
        IconShape(
          kind: IconShapeKind.triangle,
          radius: 6,
          rotation: 0,
          color: ColorId.teal,
          paint: IconPaint.fill,
          thickness: 0,
          points: 0,
        ),
      ];
      final animated = applyLayerAnimationWithType(
        layers,
        Random(1),
        IconLayerAnimationType.shimmer,
        shimmerDurationMsOverride: 1500,
      );
      final descriptor = animated
          .map((layer) => layer.animation)
          .firstWhere((a) => a.isAnimated);
      expect(descriptor.durationMs, 1500);
    });

    test('applySingleRandomLayerAnimation respects rng', () {
      const layers = [
        IconShape(
          kind: IconShapeKind.circle,
          radius: 10,
          rotation: 0,
          color: ColorId.red,
          paint: IconPaint.fill,
          thickness: 0,
          points: 0,
        ),
        IconShape(
          kind: IconShapeKind.square,
          radius: 8,
          rotation: 0,
          color: ColorId.blue,
          paint: IconPaint.fill,
          thickness: 0,
          points: 0,
        ),
        IconShape(
          kind: IconShapeKind.triangle,
          radius: 6,
          rotation: 0,
          color: ColorId.teal,
          paint: IconPaint.fill,
          thickness: 0,
          points: 0,
        ),
      ];
      final a = applySingleRandomLayerAnimation(layers, Random(1));
      final b = applySingleRandomLayerAnimation(layers, Random(1));
      expect(a, b);
      expect(_animatedLayerCount(IconSnapshot(a)), 1);
    });
  });
}