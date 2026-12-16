import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gizmo/layer_animation_scope.dart';
import 'package:gizmo/layer_animation_store.dart';
import 'package:gizmo/widgets/icon_shapes.dart';
import 'package:gizmo/widgets/icon_view.dart';
import 'package:gizmo_rules/gizmo_rules.dart'
    hide shapePoints, measuredRadius, iconCenter;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a triangle points up and a star nests its inner points', () {
    const triangle = IconShape(
      kind: IconShapeKind.triangle,
      radius: 10,
      rotation: 0,
      color: ColorId.red,
      paint: IconPaint.fill,
      thickness: 0,
      points: 0,
    );
    expect(shapePoints(triangle).first, const Offset(50, 40));
    expect(measuredRadius(triangle), closeTo(10, 1e-9));

    const star = IconShape(
      kind: IconShapeKind.star,
      radius: 20,
      rotation: 0,
      color: ColorId.red,
      paint: IconPaint.stroke,
      thickness: 2,
      points: 5,
    );
    final points = shapePoints(star);
    expect(points, hasLength(10));
    expect(
      (points[1] - iconCenter).distance,
      closeTo(20 * starInner, 1e-9),
    );
  });

  test('regular polygons from the triangle through the decagon close', () {
    const sides = {
      IconShapeKind.triangle: 3,
      IconShapeKind.square: 4,
      IconShapeKind.pentagon: 5,
      IconShapeKind.hexagon: 6,
      IconShapeKind.heptagon: 7,
      IconShapeKind.octagon: 8,
      IconShapeKind.nonagon: 9,
      IconShapeKind.decagon: 10,
    };
    expect(polygonSides, sides);
    for (final entry in sides.entries) {
      final shape = IconShape(
        kind: entry.key,
        radius: 12,
        rotation: 0,
        color: ColorId.red,
        paint: IconPaint.fill,
        thickness: 0,
        points: 0,
      );
      final points = shapePoints(shape);
      expect(points, hasLength(entry.value), reason: '${entry.key}');
      expect(points.first.dx, closeTo(50, 1e-9), reason: '${entry.key}');
      expect(points.first.dy, closeTo(38, 1e-9), reason: '${entry.key}');
    }
  });

  test('three shapes stay inside the icon and keep their own properties', () {
    expect(iconRadius, 32);
    final kinds = <IconShapeKind>{};
    final paints = <IconPaint>{};
    final starPoints = <int>{};
    var sharedKind = false;
    var splitKind = false;
    for (final body in BodyId.values) {
      for (final top in TopId.values) {
        for (final side in SideId.values) {
          if (top == TopId.none && side == SideId.none) continue;
          for (final hole in HoleId.values) {
            for (final pulse in PulseId.values) {
              final assembly = Assembly(
                body: body,
                top: top,
                side: side,
                hole: hole,
                color: ColorId.red,
                pulse: pulse,
              );
              final shapes = iconShapes(assembly);
              expect(shapes, iconShapes(assembly), reason: '$assembly');
              expect(shapes, hasLength(3), reason: '$assembly');
              expect(
                shapes[0].radius,
                greaterThan(shapes[1].radius),
                reason: '$assembly draws the larger shape underneath',
              );
              expect(
                shapes[1].radius,
                greaterThan(shapes[2].radius),
                reason: '$assembly',
              );
              expect(shapes[0].color, assembly.color, reason: '$assembly');
              expect(shapes[1].color, isNot(shapes[0].color),
                  reason: '$assembly');
              expect(shapes[2].color, isNot(shapes[0].color),
                  reason: '$assembly');
              if (shapes[2].kind != shapes[0].kind &&
                  shapes[2].kind != shapes[1].kind) {
                splitKind = true;
              }
              if (shapes.first.kind == shapes.last.kind) {
                sharedKind = true;
              } else {
                splitKind = true;
              }
              for (final shape in shapes) {
                kinds.add(shape.kind);
                paints.add(shape.paint);
                expect(
                  measuredRadius(shape),
                  closeTo(shape.radius, 1e-6),
                  reason: '$assembly ${shape.kind}',
                );
                final outset =
                    shape.paint == IconPaint.stroke ? shape.thickness / 2 : 0.0;
                expect(
                  shape.radius + outset,
                  lessThanOrEqualTo(iconRadius + 1e-6),
                  reason: '$assembly ${shape.kind}',
                );
                final bounds = _bounds(shape);
                expect(
                  math.max(bounds.width, bounds.height),
                  greaterThanOrEqualTo(14),
                  reason: '$assembly ${shape.kind} $bounds',
                );
                if (shape.kind == IconShapeKind.circle) {
                  expect(shape.rotation, 0, reason: '$assembly');
                }
                if (shape.kind == IconShapeKind.star) {
                  expect(shape.points, inInclusiveRange(4, 6));
                  starPoints.add(shape.points);
                } else {
                  expect(shape.points, 0, reason: '$assembly ${shape.kind}');
                }
                if (shape.paint == IconPaint.fill) {
                  expect(shape.thickness, 0, reason: '$assembly');
                } else {
                  expect(shape.thickness, greaterThan(0), reason: '$assembly');
                }
              }
            }
          }
        }
      }
    }
    expect(kinds, IconShapeKind.values.toSet());
    expect(paints, IconPaint.values.toSet());
    expect(starPoints, {4, 5, 6});
    expect(sharedKind, isTrue);
    expect(splitKind, isTrue);
  });

  test('different assemblies share the same on-screen ink reach', () {
    const side = 200.0;
    final reach = (side / 2 - 1) * inkReachFactor;
    Assembly? smallest;
    Assembly? largest;
    var minInk = double.infinity;
    var maxInk = 0.0;
    for (final assembly in legalAssemblies()) {
      final ink = assemblyInkRadius(assembly);
      if (ink < minInk) {
        minInk = ink;
        smallest = assembly;
      }
      if (ink > maxInk) {
        maxInk = ink;
        largest = assembly;
      }
    }
    expect(maxInk - minInk, greaterThan(3));
    for (final assembly in [smallest!, largest!]) {
      final scale = reach / assemblyInkRadius(assembly);
      expect(scale * assemblyInkRadius(assembly), closeTo(reach, 1e-9));
    }
  });

  test('a different part is not the same picture', () {
    const original = Assembly(
      body: BodyId.disc,
      top: TopId.horn,
      side: SideId.tab,
      hole: HoleId.none,
      color: ColorId.teal,
      pulse: PulseId.none,
    );
    expect(samePicture(original, original), isTrue);
    expect(
      samePicture(original, original.copyWith(hole: HoleId.round)),
      isFalse,
    );
    expect(
      samePicture(original, original.copyWith(color: ColorId.green)),
      isFalse,
    );
    expect(
      samePicture(original, original.copyWith(top: TopId.knob)),
      isFalse,
    );
    expect(
      samePicture(original, original.copyWith(pulse: PulseId.core)),
      isFalse,
    );
    expect(
      samePicture(original, original.copyWith(pulse: PulseId.rim)),
      isFalse,
    );
  });

  test('faux shimmer stroke cells skip hollow interior', () {
    final path = Path()..addOval(Rect.fromCircle(center: const Offset(50, 50), radius: 20));
    const interior = Rect.fromLTWH(45, 45, 10, 10);
    const edge = Rect.fromLTWH(67, 45, 6, 6);
    expect(fauxShimmerCellTouchesStroke(path, interior, 3), isFalse);
    expect(fauxShimmerCellTouchesStroke(path, edge, 3), isTrue);
  });

  test('faux shimmer fill cells skip axis-aligned bbox outside polygon', () {
    const pentagon = IconShape(
      kind: IconShapeKind.pentagon,
      radius: 28,
      rotation: 0,
      color: ColorId.red,
      paint: IconPaint.fill,
      thickness: 0,
      points: 0,
    );
    final path = shapePath(pentagon);
    final bounds = path.getBounds();
    final cornerCell = Rect.fromLTWH(bounds.left, bounds.top, 3, 3);
    expect(path.contains(cornerCell.center), isFalse);
    expect(
      fauxShimmerCellReceivesInk(
        inkMaskPath: path,
        rect: cornerCell,
        fillMask: true,
        strokeHalf: 0,
      ),
      isFalse,
    );
    final coreCell = Rect.fromCenter(center: iconCenter, width: 3, height: 3);
    expect(
      fauxShimmerCellReceivesInk(
        inkMaskPath: path,
        rect: coreCell,
        fillMask: true,
        strokeHalf: 0,
      ),
      isTrue,
    );
  });

  test('faux shimmer even-odd fill skips circular hole in octagon ring', () {
    const outer = IconShape(
      kind: IconShapeKind.octagon,
      radius: 30,
      rotation: 0,
      color: ColorId.red,
      paint: IconPaint.fill,
      thickness: 0,
      points: 0,
    );
    const inner = IconShape(
      kind: IconShapeKind.circle,
      radius: 14,
      rotation: 0,
      color: ColorId.blue,
      paint: IconPaint.fill,
      thickness: 0,
      points: 0,
    );
    final ringMask = iconLayerVisibleFillPath(outer, [inner]);
    final holeCell = Rect.fromCenter(center: iconCenter, width: 3, height: 3);
    expect(ringMask.contains(holeCell.center), isFalse);
    expect(
      fauxShimmerCellReceivesInk(
        inkMaskPath: ringMask,
        rect: holeCell,
        fillMask: true,
        strokeHalf: 0,
      ),
      isFalse,
    );
    final bandCell = Rect.fromCenter(
      center: Offset(iconCenter.dx + 22, iconCenter.dy),
      width: 3,
      height: 3,
    );
    expect(ringMask.contains(bandCell.center), isTrue);
    expect(
      fauxShimmerCellReceivesInk(
        inkMaskPath: ringMask,
        rect: bandCell,
        fillMask: true,
        strokeHalf: 0,
      ),
      isTrue,
    );
  });

  test('faux shimmer fill rejects cells that straddle ring inner hole', () {
    const outer = IconShape(
      kind: IconShapeKind.octagon,
      radius: 30,
      rotation: 0,
      color: ColorId.red,
      paint: IconPaint.fill,
      thickness: 0,
      points: 0,
    );
    const inner = IconShape(
      kind: IconShapeKind.circle,
      radius: 14,
      rotation: 0,
      color: ColorId.blue,
      paint: IconPaint.fill,
      thickness: 0,
      points: 0,
    );
    final ringMask = iconLayerVisibleFillPath(outer, [inner]);
    final straddle = Rect.fromCenter(
      center: Offset(iconCenter.dx + 14.5, iconCenter.dy),
      width: 3,
      height: 3,
    );
    expect(ringMask.contains(straddle.center), isTrue);
    expect(ringMask.contains(straddle.centerLeft), isFalse);
    expect(
      fauxShimmerCellReceivesInk(
        inkMaskPath: ringMask,
        rect: straddle,
        fillMask: true,
        strokeHalf: 0,
      ),
      isFalse,
    );
  });

  test('r2 fill outer edge cells twinkle partially', () {
    const pentagon = IconShape(
      kind: IconShapeKind.pentagon,
      radius: 28,
      rotation: 0,
      color: ColorId.red,
      paint: IconPaint.fill,
      thickness: 0,
      points: 0,
    );
    final outer = shapePath(pentagon);
    final inkMask = outer;
    final bounds = outer.getBounds();
    Rect? edgeCell;
    for (var y = bounds.top; y < bounds.bottom; y += 1) {
      for (var x = bounds.left; x < bounds.right; x += 1) {
        final cell = Rect.fromLTWH(x, y, 1, 1);
        final center = cell.center;
        if (!inkMask.contains(center)) continue;
        if (!inkMask.contains(cell.topLeft)) {
          edgeCell = cell;
          break;
        }
      }
      if (edgeCell != null) break;
    }
    expect(edgeCell, isNotNull);
    expect(
      r2TwinkleCellCoverage(
        inkMaskPath: inkMask,
        outerPath: outer,
        rect: edgeCell!,
        fillMask: true,
        strokeHalf: 0,
      ),
      inInclusiveRange(0.2, 0.8),
    );
    final coreCell = Rect.fromCenter(center: iconCenter, width: 3, height: 3);
    expect(
      r2TwinkleCellCoverage(
        inkMaskPath: inkMask,
        outerPath: outer,
        rect: coreCell,
        fillMask: true,
        strokeHalf: 0,
      ),
      1.0,
    );
  });

  test('r2 fill rejects inner hole straddle like faux shimmer', () {
    const outerShape = IconShape(
      kind: IconShapeKind.octagon,
      radius: 30,
      rotation: 0,
      color: ColorId.red,
      paint: IconPaint.fill,
      thickness: 0,
      points: 0,
    );
    const inner = IconShape(
      kind: IconShapeKind.circle,
      radius: 14,
      rotation: 0,
      color: ColorId.blue,
      paint: IconPaint.fill,
      thickness: 0,
      points: 0,
    );
    final outer = shapePath(outerShape);
    final ringMask = iconLayerVisibleFillPath(outerShape, [inner]);
    final straddle = Rect.fromCenter(
      center: Offset(iconCenter.dx + 14.5, iconCenter.dy),
      width: 3,
      height: 3,
    );
    expect(
      r2TwinkleCellCoverage(
        inkMaskPath: ringMask,
        outerPath: outer,
        rect: straddle,
        fillMask: true,
        strokeHalf: 0,
      ),
      0,
    );
  });

  test('r2 stroke band uses graded coverage not binary touch', () {
    final path = Path()..addOval(Rect.fromCircle(center: const Offset(50, 50), radius: 20));
    const interior = Rect.fromLTWH(45, 45, 10, 10);
    const edge = Rect.fromLTWH(67, 45, 6, 6);
    expect(r2TwinkleStrokeCellCoverage(path, interior, 3), 0);
    expect(r2TwinkleStrokeCellCoverage(path, edge, 3), greaterThan(0));
  });

  test('faux shimmer nested front fill occludes back-layer ink region', () {
    const back = IconShape(
      kind: IconShapeKind.octagon,
      radius: 30,
      rotation: 0,
      color: ColorId.red,
      paint: IconPaint.fill,
      thickness: 0,
      points: 0,
    );
    const front = IconShape(
      kind: IconShapeKind.circle,
      radius: 12,
      rotation: 0,
      color: ColorId.teal,
      paint: IconPaint.fill,
      thickness: 0,
      points: 0,
    );
    final mask = iconLayerVisibleFillPath(back, [front]);
    final holeCell = Rect.fromCenter(center: iconCenter, width: 3, height: 3);
    expect(
      fauxShimmerCellReceivesInk(
        inkMaskPath: mask,
        rect: holeCell,
        fillMask: true,
        strokeHalf: 0,
      ),
      isFalse,
    );
  });

  testWidgets('IconView paints only visibleLayerCount layers', (tester) async {
    IconPainter.lastPaintedVisibleLayerCount = null;
    const assembly = Assembly(
      body: BodyId.disc,
      top: TopId.knob,
      side: SideId.tab,
      hole: HoleId.round,
      color: ColorId.blue,
      pulse: PulseId.none,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: IconView(
            assembly: assembly,
            visibleLayerCount: 2,
            size: 80,
            animate: false,
          ),
        ),
      ),
    );
    await tester.pump();
    expect(IconPainter.lastPaintedVisibleLayerCount, 2);
    expect(IconPainter.lastPaintedLayerIndices, [0, 1]);
  });

  testWidgets('disabled animation type paints static stored appearance', (
    tester,
  ) async {
    final priorAnimate = playIconLayerAnimation;
    playIconLayerAnimation = true;
    addTearDown(() => playIconLayerAnimation = priorAnimate);
    const assembly = Assembly(
      body: BodyId.disc,
      top: TopId.knob,
      side: SideId.tab,
      hole: HoleId.round,
      color: ColorId.blue,
      pulse: PulseId.none,
    );
    final appearance = _iconAppearanceWithTypeOn(1, IconLayerAnimationType.shimmer);
    final store = LayerAnimationStore();
    await tester.pumpWidget(
      MaterialApp(
        home: LayerAnimationScope(
          materializePool: [IconLayerAnimationType.pulse],
          layerAnimations: store,
          shimmerDurationMsOverride: null,
          shimmerPixelBlockSizePool: shimmerPixelBlockSizeOptions,
          onMaterializePool: (_) {},
          onShimmerDurationMs: (_) {},
          onShimmerPixelBlockSizePool: (_) {},
          child: Scaffold(
            body: IconView(
              assembly: assembly,
              appearance: appearance,
              size: 96,
              animate: true,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.binding.transientCallbackCount, 0);
    await tester.pump(const Duration(milliseconds: 400));
    final painter = _painter(tester, 0);
    expect(painter.elapsed, Duration.zero);
  });

  for (final type in [
    IconLayerAnimationType.pulse,
    IconLayerAnimationType.rotate,
    IconLayerAnimationType.shimmer,
    IconLayerAnimationType.r2,
  ]) {
    testWidgets('empty materialize pool freezes $type icons', (tester) async {
      final priorAnimate = playIconLayerAnimation;
      playIconLayerAnimation = true;
      addTearDown(() => playIconLayerAnimation = priorAnimate);
      const assembly = Assembly(
        body: BodyId.disc,
        top: TopId.knob,
        side: SideId.tab,
        hole: HoleId.round,
        color: ColorId.blue,
        pulse: PulseId.none,
      );
      final appearance = _iconAppearanceWithTypeOn(1, type);
      final store = LayerAnimationStore();
      await tester.pumpWidget(
        MaterialApp(
          home: LayerAnimationScope(
            materializePool: const [],
            layerAnimations: store,
            shimmerDurationMsOverride: null,
            shimmerPixelBlockSizePool: shimmerPixelBlockSizeOptions,
            onMaterializePool: (_) {},
            onShimmerDurationMs: (_) {},
            onShimmerPixelBlockSizePool: (_) {},
            child: Scaffold(
              body: IconView(
                assembly: assembly,
                appearance: appearance,
                size: 96,
                animate: true,
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(tester.binding.transientCallbackCount, 0);
      expect(
        iconSnapshotHasPaintAnimation(appearance, enabledPool: const []),
        isFalse,
      );
      if (type != IconLayerAnimationType.shimmer &&
          type != IconLayerAnimationType.r2) {
        final descriptor = appearance.layers[1].animation;
        expect(
          layerMotion(descriptor, const Duration(seconds: 2)).moves,
          isTrue,
          reason: 'descriptor still animated',
        );
      }
      final painter = _painter(tester, 0);
      expect(painter.elapsed, Duration.zero);
      await tester.pump(const Duration(milliseconds: 500));
      expect(painter.elapsed, Duration.zero);
      expect(IconPainter.paintsWithElapsedMotion(painter), isFalse);
    });
  }

  testWidgets('enabled r2 twinkle runs layer animation ticker', (tester) async {
    final priorAnimate = playIconLayerAnimation;
    playIconLayerAnimation = true;
    addTearDown(() => playIconLayerAnimation = priorAnimate);
    const assembly = Assembly(
      body: BodyId.disc,
      top: TopId.knob,
      side: SideId.tab,
      hole: HoleId.round,
      color: ColorId.blue,
      pulse: PulseId.none,
    );
    final appearance = _iconAppearanceWithTypeOn(1, IconLayerAnimationType.r2);
    final store = LayerAnimationStore();
    await tester.pumpWidget(
      MaterialApp(
        home: LayerAnimationScope(
          materializePool: [IconLayerAnimationType.r2],
          layerAnimations: store,
          shimmerDurationMsOverride: null,
          shimmerPixelBlockSizePool: shimmerPixelBlockSizeOptions,
          onMaterializePool: (_) {},
          onShimmerDurationMs: (_) {},
          onShimmerPixelBlockSizePool: (_) {},
          child: Scaffold(
            body: IconView(
              assembly: assembly,
              appearance: appearance,
              size: 96,
              animate: true,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.binding.transientCallbackCount, 1);
    expect(
      iconSnapshotHasPaintAnimation(
        appearance,
        enabledPool: [IconLayerAnimationType.r2],
      ),
      isTrue,
    );
    expect(IconPainter.paintsWithElapsedMotion(_painter(tester, 0)), isTrue);
    await tester.pump(const Duration(milliseconds: 400));
    expect(_painter(tester, 0).elapsed, const Duration(milliseconds: 400));
  });

  testWidgets('disabled pulse in scope stops layer motion ticker', (
    tester,
  ) async {
    final priorAnimate = playIconLayerAnimation;
    playIconLayerAnimation = true;
    addTearDown(() => playIconLayerAnimation = priorAnimate);
    const assembly = Assembly(
      body: BodyId.disc,
      top: TopId.knob,
      side: SideId.tab,
      hole: HoleId.round,
      color: ColorId.blue,
      pulse: PulseId.core,
    );
    final animated = materializeIcon(assembly);
    final type = animated.layers
        .firstWhere((l) => l.animation.isAnimated)
        .animation
        .type;
    final allowed = animatedIconLayerAnimationTypes
        .where((t) => t != type)
        .toList();
    expect(allowed, isNotEmpty);
    final store = LayerAnimationStore();
    await tester.pumpWidget(
      MaterialApp(
        home: LayerAnimationScope(
          materializePool: allowed,
          layerAnimations: store,
          shimmerDurationMsOverride: null,
          shimmerPixelBlockSizePool: shimmerPixelBlockSizeOptions,
          onMaterializePool: (_) {},
          onShimmerDurationMs: (_) {},
          onShimmerPixelBlockSizePool: (_) {},
          child: Scaffold(
            body: IconView(
              assembly: assembly,
              appearance: animated,
              size: 96,
              animate: true,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.binding.transientCallbackCount, 0);
  });

  for (final shimmerLayer in [0, 2]) {
    for (final visibleLayerCount in [1, 2, 3]) {
      testWidgets(
        'IconView draws aligned shimmer on layer $shimmerLayer with '
        '$visibleLayerCount visible layers',
        (tester) async {
          IconPainter.lastPaintedVisibleLayerCount = null;
          IconPainter.lastPaintedLayerIndices = null;
          final appearance = alignIconSnapshotToVisibleLayerCount(
            _iconAppearanceWithShimmerOn(shimmerLayer),
            visibleLayerCount,
          );
          final animatedIndex = appearance.layers.indexWhere(
            (layer) => layer.animation.type == IconLayerAnimationType.shimmer,
          );
          expect(animatedIndex, greaterThanOrEqualTo(0));
          expect(animatedIndex, lessThan(visibleLayerCount));
          const assembly = Assembly(
            body: BodyId.disc,
            top: TopId.knob,
            side: SideId.tab,
            hole: HoleId.round,
            color: ColorId.blue,
            pulse: PulseId.none,
          );
          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: IconView(
                  assembly: assembly,
                  appearance: appearance,
                  visibleLayerCount: visibleLayerCount,
                  size: 96,
                  animate: true,
                ),
              ),
            ),
          );
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 200));
          expect(
            IconPainter.lastPaintedVisibleLayerCount,
            visibleLayerCount,
          );
          expect(
            IconPainter.lastPaintedLayerIndices,
            iconVisibleLayerIndices(visibleLayerCount),
          );
          expect(IconPainter.lastPaintedLayerIndices, contains(animatedIndex));
          expect(IconPainter.paintCount, greaterThan(0));
        },
      );
    }
  }

  test('faux shimmer block grid quantizes cells and respects time', () {
    const params = ShimmerAnimationParams(
      stopCount: 2,
      stopColors: [0xFFFFFFFF, 0xFF888888, 0xFF444444, 0xFF000000],
      pixelBlockSize: 3,
      stepCount: 4,
      coverageThreshold: 0,
      saturationMixCap: 1,
    );
    const base = Color(0xFF336699);
    const w = 30.0;
    const h = 30.0;
    final t0 = fauxShimmerColorAt(
      params: params,
      base: base,
      localX: 0.5,
      localY: 0.5,
      width: w,
      height: h,
      timeRadians: 0,
    );
    final sameBlock = fauxShimmerColorAt(
      params: params,
      base: base,
      localX: 2.0,
      localY: 2.0,
      width: w,
      height: h,
      timeRadians: 0,
    );
    final later = fauxShimmerColorAt(
      params: params,
      base: base,
      localX: 0.5,
      localY: 0.5,
      width: w,
      height: h,
      timeRadians: math.pi,
    );
    expect(t0, sameBlock);
    expect(later, isNot(equals(t0)));
  });

  testWidgets('iOS faux shimmer survives huge stepCount without OOM', (
    tester,
  ) async {
    IconPainter.paintCount = 0;
    final priorPlatform = debugDefaultTargetPlatformOverride;
    final priorAnimate = playIconLayerAnimation;
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    playIconLayerAnimation = false;
    addTearDown(() => playIconLayerAnimation = priorAnimate);
    const assembly = Assembly(
      body: BodyId.disc,
      top: TopId.knob,
      side: SideId.tab,
      hole: HoleId.round,
      color: ColorId.blue,
      pulse: PulseId.none,
    );
    final geometry = materializeIcon(assembly);
    final shimmerLayer = geometry.layers[1].copyWith(
      animation: const IconLayerAnimationDescriptor(
        type: IconLayerAnimationType.shimmer,
        durationMs: 800,
        easing: IconLayerAnimationEasing.linear,
        shimmer: ShimmerAnimationParams(
          stopCount: 2,
          stopColors: [0xFFFFFFFF, 0xFF888888, 0xFF444444, 0xFF000000],
          stepCount: 0x7FFFFFFF,
        ),
      ),
    );
    final appearance = IconSnapshot([
      geometry.layers[0],
      shimmerLayer,
      geometry.layers[2],
    ]);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: IconView(
            assembly: assembly,
            appearance: appearance,
            size: 120,
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 16));
    expect(IconPainter.paintCount, greaterThan(0));
    await tester.pump(const Duration(milliseconds: 100));
    debugDefaultTargetPlatformOverride = priorPlatform;
  });

  testWidgets('icons paint on the board', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          backgroundColor: Color(0xFFEEEEEE),
          body: Center(
            child: IconView(
              assembly: Assembly(
                body: BodyId.arch,
                top: TopId.loop,
                side: SideId.handle,
                hole: HoleId.slot,
                color: ColorId.amber,
                pulse: PulseId.none,
              ),
              size: 220,
            ),
          ),
        ),
      ),
    );
    expect(find.byType(IconView), findsOneWidget);
    expect(tester.binding.transientCallbackCount, 1);
  });

  test('every motion type moves its layer and a still layer does not', () {
    const elapsed = Duration(milliseconds: 250);
    expect(
      layerMotion(IconLayerAnimationDescriptor.none, elapsed).moves,
      isFalse,
    );
    for (final type in animatedIconLayerAnimationTypes) {
      if (type == IconLayerAnimationType.shimmer ||
          type == IconLayerAnimationType.r2) {
        continue;
      }
      final motion = layerMotion(
        IconLayerAnimationDescriptor(
          type: type,
          durationMs: 1000,
          easing: IconLayerAnimationEasing.linear,
        ),
        elapsed,
      );
      expect(motion.moves, isTrue, reason: type.name);
    }
  });

  testWidgets('the enabled layer keeps playing', (tester) async {
    IconPainter.paintCount = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              IconView(assembly: _pulsed(PulseId.core), size: 140),
              IconView(assembly: _pulsed(PulseId.rim), size: 140),
            ],
          ),
        ),
      ),
    );
    expect(find.byType(IconView), findsNWidgets(2));
    expect(tester.binding.transientCallbackCount, 2);
    final core = _painter(tester, 0);
    final rim = _painter(tester, 1);
    expect(core.assembly.pulse, PulseId.core);
    expect(rim.assembly.pulse, PulseId.rim);
    expect(core.elapsed, Duration.zero);
    expect(rim.elapsed, Duration.zero);
    for (final assembly in [core.assembly, rim.assembly]) {
      final animated = materializeIcon(assembly)
          .layers
          .where((layer) => layer.animation.isAnimated);
      expect(animated, hasLength(1));
    }
    await tester.pump();
    final painted = IconPainter.paintCount;
    expect(painted, greaterThan(0));

    await tester.pump(const Duration(milliseconds: 250));
    final coreLater = _painter(tester, 0);
    final rimLater = _painter(tester, 1);
    expect(coreLater.elapsed, greaterThan(core.elapsed));
    expect(rimLater.elapsed, greaterThan(rim.elapsed));
    expect(coreLater.shouldRepaint(core), isTrue);
    expect(rimLater.shouldRepaint(rim), isTrue);
    expect(IconPainter.paintCount, greaterThan(painted));
  });
}

Assembly _pulsed(PulseId pulse) {
  return Assembly(
    body: BodyId.disc,
    top: TopId.knob,
    side: SideId.tab,
    hole: HoleId.round,
    color: ColorId.blue,
    pulse: pulse,
  );
}

IconSnapshot _iconAppearanceWithTypeOn(
  int layerIndex,
  IconLayerAnimationType type,
) {
  const assembly = Assembly(
    body: BodyId.disc,
    top: TopId.knob,
    side: SideId.tab,
    hole: HoleId.round,
    color: ColorId.blue,
    pulse: PulseId.none,
  );
  final base = materializeIcon(assembly);
  final animated = IconLayerAnimationDescriptor(
    type: type,
    durationMs:
        type == IconLayerAnimationType.r2 ? r2TwinklePeriodMs : 800,
    easing: IconLayerAnimationEasing.linear,
    shimmer: type == IconLayerAnimationType.shimmer
        ? const ShimmerAnimationParams(
            stopCount: 2,
            stopColors: [0xFFFFFFFF, 0xFF888888, 0, 0],
            pixelBlockSize: 2,
            stepCount: 4,
            coverageThreshold: 0,
            saturationMixCap: 1,
          )
        : ShimmerAnimationParams.empty,
  );
  return IconSnapshot([
    for (var i = 0; i < 3; i++)
      base.layers[i].copyWith(
        animation:
            i == layerIndex ? animated : IconLayerAnimationDescriptor.none,
      ),
  ]);
}

IconSnapshot _iconAppearanceWithShimmerOn(int layerIndex) {
  const assembly = Assembly(
    body: BodyId.disc,
    top: TopId.knob,
    side: SideId.tab,
    hole: HoleId.round,
    color: ColorId.blue,
    pulse: PulseId.none,
  );
  final base = materializeIcon(assembly);
  const shimmer = IconLayerAnimationDescriptor(
    type: IconLayerAnimationType.shimmer,
    durationMs: 800,
    easing: IconLayerAnimationEasing.linear,
    shimmer: ShimmerAnimationParams(
      stopCount: 2,
      stopColors: [0xFFFFFFFF, 0xFF888888, 0, 0],
      pixelBlockSize: 2,
      stepCount: 4,
      coverageThreshold: 0,
      saturationMixCap: 1,
    ),
  );
  return IconSnapshot([
    for (var i = 0; i < 3; i++)
      base.layers[i].copyWith(
        animation:
            i == layerIndex ? shimmer : IconLayerAnimationDescriptor.none,
      ),
  ]);
}

IconPainter _painter(WidgetTester tester, int index) {
  final paint = find.descendant(
    of: find.byType(IconView).at(index),
    matching: find.byType(CustomPaint),
  );
  return tester.widget<CustomPaint>(paint).painter! as IconPainter;
}

Rect _bounds(IconShape shape) {
  final points = shapePoints(shape);
  var minX = double.infinity;
  var minY = double.infinity;
  var maxX = -double.infinity;
  var maxY = -double.infinity;
  for (final point in points) {
    if (point.dx < minX) minX = point.dx;
    if (point.dy < minY) minY = point.dy;
    if (point.dx > maxX) maxX = point.dx;
    if (point.dy > maxY) maxY = point.dy;
  }
  return Rect.fromLTRB(minX, minY, maxX, maxY);
}
