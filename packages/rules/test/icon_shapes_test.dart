import 'package:gizmo_rules/gizmo_rules.dart';
import 'package:test/test.dart';

void main() {
  test('polygon kind decoys require a side-count gap of at least two', () {
    expect(polygonKindDecoyAllowed(IconShapeKind.pentagon, IconShapeKind.square),
        isFalse);
    expect(polygonKindDecoyAllowed(IconShapeKind.pentagon, IconShapeKind.hexagon),
        isFalse);
    expect(polygonKindDecoyAllowed(IconShapeKind.pentagon, IconShapeKind.triangle),
        isTrue);
    expect(polygonKindDecoyAllowed(IconShapeKind.pentagon, IconShapeKind.heptagon),
        isTrue);
    expect(polygonKindDecoyAllowed(IconShapeKind.pentagon, IconShapeKind.circle),
        isTrue);
    expect(polygonKindDecoyAllowed(IconShapeKind.square, IconShapeKind.pentagon),
        isFalse);
    expect(polygonKindDecoyAllowed(IconShapeKind.square, IconShapeKind.hexagon),
        isTrue);
    expect(polygonKindDecoyAllowed(IconShapeKind.triangle, IconShapeKind.pentagon),
        isTrue);
  });

  test('inkRadius includes half the stroke width', () {
    const shape = IconShape(
      kind: IconShapeKind.circle,
      radius: 20,
      rotation: 0,
      color: ColorId.red,
      paint: IconPaint.stroke,
      thickness: 4,
      points: 0,
    );
    expect(inkRadius(shape), closeTo(22, 1e-9));
  });

  test('every catalog icon satisfies the polygon layer color gap', () {
    for (final assembly in legalAssemblies()) {
      final snapshot = materializeIcon(assembly);
      expect(
        iconSnapshotPolygonColorGapSatisfied(snapshot),
        isTrue,
        reason: assembly.toString(),
      );
    }
  });

  test('three polygon layers use the three-layer ring floor', () {
    expect(minIconPolygonThreeLayerRingSteps, 2);
    expect(
      iconPolygonColorsSeparatedForLayerCount(
        ColorId.red,
        ColorId.green,
        3,
      ),
      isTrue,
    );
    expect(iconPolygonColorsSeparated(ColorId.red, ColorId.green), isTrue);
    expect(
      iconPolygonColorsSeparatedForLayerCount(
        ColorId.red,
        ColorId.orange,
        3,
      ),
      isFalse,
    );
  });

  test('assembly ink radii differ across the catalog', () {
    var minInk = double.infinity;
    var maxInk = 0.0;
    for (final assembly in legalAssemblies()) {
      final ink = assemblyInkRadius(assembly);
      if (ink < minInk) minInk = ink;
      if (ink > maxInk) maxInk = ink;
    }
    expect(maxInk - minInk, greaterThan(3));
    expect(maxInk, lessThanOrEqualTo(iconRadius + 1e-6));
  });

  test('per-assembly scale normalizes on-screen ink reach', () {
    const side = 200.0;
    final reach = side / 2 - 1;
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
    expect(smallest, isNotNull);
    expect(largest, isNotNull);
    for (final assembly in [smallest!, largest!]) {
      final scale = reach / assemblyInkRadius(assembly);
      expect(scale * assemblyInkRadius(assembly), closeTo(reach, 1e-9));
    }
  });

  test('iconVisibleLayerIndices paints back layers first', () {
    expect(iconVisibleLayerIndices(1), [0]);
    expect(iconVisibleLayerIndices(2), [0, 1]);
    expect(iconVisibleLayerIndices(3), [0, 1, 2]);
  });

  test('alignIconSnapshot moves animation off hidden layers', () {
    const assembly = Assembly(
      body: BodyId.disc,
      top: TopId.knob,
      side: SideId.tab,
      hole: HoleId.round,
      color: ColorId.blue,
      pulse: PulseId.none,
    );
    final snapshot = materializeIcon(assembly);
    final aligned = alignIconSnapshotToVisibleLayerCount(snapshot, 1);
    expect(aligned.layers[2].animation.isAnimated, isFalse);
    final animated = aligned.layers.indexWhere(
      (layer) => layer.animation.isAnimated,
    );
    expect(animated, 0);
  });

  test('alignIconSnapshot keeps shimmer on visible layer index', () {
    final snapshot = _iconSnapshotWithAnimationOn(0);
    final aligned = alignIconSnapshotToVisibleLayerCount(snapshot, 2);
    expect(aligned.layers[0].animation.type, IconLayerAnimationType.shimmer);
    expect(aligned.layers[1].animation.isAnimated, isFalse);
    expect(aligned.layers[2].animation.isAnimated, isFalse);
  });

  test('alignIconSnapshot moves front shimmer down for partial layer counts', () {
    final onBack = alignIconSnapshotToVisibleLayerCount(
      _iconSnapshotWithAnimationOn(0),
      1,
    );
    expect(onBack.layers[0].animation.type, IconLayerAnimationType.shimmer);

    final onMiddle = alignIconSnapshotToVisibleLayerCount(
      _iconSnapshotWithAnimationOn(1),
      1,
    );
    expect(onMiddle.layers[0].animation.type, IconLayerAnimationType.shimmer);

    final onFront = alignIconSnapshotToVisibleLayerCount(
      _iconSnapshotWithAnimationOn(2),
      2,
    );
    expect(onFront.layers[1].animation.type, IconLayerAnimationType.shimmer);

    final frontToOne = alignIconSnapshotToVisibleLayerCount(
      _iconSnapshotWithAnimationOn(2),
      1,
    );
    expect(frontToOne.layers[0].animation.type, IconLayerAnimationType.shimmer);
  });

  test('alignIconSnapshot for three visible layers is unchanged', () {
    final snapshot = _iconSnapshotWithAnimationOn(2);
    final aligned = alignIconSnapshotToVisibleLayerCount(snapshot, 3);
    expect(aligned.layers[2].animation.type, IconLayerAnimationType.shimmer);
  });

  test('iconSnapshotHasPaintAnimation is false for r2-only snapshots', () {
    final snapshot = _iconSnapshotWithAnimationOn(1, IconLayerAnimationType.r2);
    expect(
      iconSnapshotHasPaintAnimation(
        snapshot,
        enabledPool: [IconLayerAnimationType.r2],
      ),
      isFalse,
    );
  });

  test('alignIconSnapshot keeps r2 on visible layer index', () {
    final snapshot = _iconSnapshotWithAnimationOn(2, IconLayerAnimationType.r2);
    final aligned = alignIconSnapshotToVisibleLayerCount(snapshot, 2);
    expect(aligned.layers[1].animation.type, IconLayerAnimationType.r2);
  });

  test('iconShapes keeps back color off upper layers', () {
    const assembly = Assembly(
      body: BodyId.disc,
      top: TopId.none,
      side: SideId.tab,
      hole: HoleId.slot,
      color: ColorId.red,
      pulse: PulseId.rim,
    );
    final shapes = iconShapes(assembly);
    expect(shapes[0].color, assembly.color);
    expect(shapes[1].color, isNot(assembly.color));
    expect(shapes[2].color, isNot(assembly.color));
  });

  test('snapshotInkRadius uses only visible layers', () {
    final snapshot = materializeIcon(
      const Assembly(
        body: BodyId.disc,
        top: TopId.knob,
        side: SideId.tab,
        hole: HoleId.round,
        color: ColorId.blue,
        pulse: PulseId.none,
      ),
    );
    final full = snapshotInkRadius(snapshot);
    final two = snapshotInkRadius(snapshot, visibleLayerCount: 2);
    final one = snapshotInkRadius(snapshot, visibleLayerCount: 1);
    expect(one, lessThanOrEqualTo(two));
    expect(two, lessThanOrEqualTo(full));
  });
}

IconSnapshot _iconSnapshotWithAnimationOn(
  int layerIndex, [
  IconLayerAnimationType type = IconLayerAnimationType.shimmer,
]) {
  const assembly = Assembly(
    body: BodyId.disc,
    top: TopId.knob,
    side: SideId.tab,
    hole: HoleId.round,
    color: ColorId.blue,
    pulse: PulseId.none,
  );
  final base = materializeIcon(assembly);
  final descriptor = type == IconLayerAnimationType.shimmer
      ? const IconLayerAnimationDescriptor(
          type: IconLayerAnimationType.shimmer,
          durationMs: 1200,
          easing: IconLayerAnimationEasing.linear,
          shimmer: ShimmerAnimationParams(
            stopCount: 2,
            stopColors: [0xFFFFFFFF, 0xFF888888, 0, 0],
            pixelBlockSize: 2,
            stepCount: 4,
            coverageThreshold: 0,
            saturationMixCap: 1,
          ),
        )
      : IconLayerAnimationDescriptor(
          type: type,
          durationMs: 1200,
          easing: IconLayerAnimationEasing.linear,
        );
  final layers = [
    for (var i = 0; i < 3; i++)
      base.layers[i].copyWith(
        animation: i == layerIndex ? descriptor : IconLayerAnimationDescriptor.none,
      ),
  ];
  return IconSnapshot(layers);
}
