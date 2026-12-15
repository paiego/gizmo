import 'dart:math' as math;

/// How a layer animates over time (`none` = static layer).
///
/// Wire index order; [enum.name] is what the admin Icon log prints.
enum IconLayerAnimationType {
  none,
  pulse,
  rotate,
  fadeIn,
  fadeOut,
  scaleUp,
  scaleDown,
  slide,
  wobble,
  flip,
  colorCycle,
  blurIn,
  drawOnStroke,
  shimmer,
  r2,
}

/// Timing curve for one animation cycle on a layer.
enum IconLayerAnimationEasing {
  linear,
  easeIn,
  easeOut,
  easeInOut,
}

/// Serialized shimmer shader inputs (materialized once per icon).
///
/// [ShimmerAnimationParams.random] draw order is fixed; codec and tests depend
/// on it.
/// Quantized shimmer fragment pixel block size (1×1, 2×2, or 3×3).
const int shimmerPixelBlockSizeDefault = 3;

/// Allowed shimmer pixel block sizes at materialize and on the wire (v5+).
const List<int> shimmerPixelBlockSizeOptions = [1, 2, 3];

class ShimmerAnimationParams {
  const ShimmerAnimationParams({
    this.stopCount = 0,
    this.stopColors = const [0, 0, 0, 0],
    this.phaseOffsetScale = 0,
    this.periodJitterDepth = 0,
    this.brightnessSwingAmplitude = 0,
    this.stepVsBlend = false,
    this.blendSharpness = 0,
    this.stepCount = 0,
    this.spatialGrainFrequency = 0,
    this.coverageThreshold = 0,
    this.directionalBiasAngle = 0,
    this.directionalBiasWeight = 0,
    this.saturationMixCap = 0,
    this.whitenMixCap = 0,
    this.instanceSeed = 0,
    this.pixelBlockSize = shimmerPixelBlockSizeDefault,
  });

  static const empty = ShimmerAnimationParams();

  /// Color stops on the wire (ARGB bits as unsigned int).
  static const int shimmerStopSlotCount = 4;

  final int stopCount;
  final List<int> stopColors;
  final double phaseOffsetScale;
  final double periodJitterDepth;
  final double brightnessSwingAmplitude;
  final bool stepVsBlend;
  final double blendSharpness;
  final int stepCount;
  final double spatialGrainFrequency;
  final double coverageThreshold;
  final double directionalBiasAngle;
  final double directionalBiasWeight;
  final double saturationMixCap;
  final double whitenMixCap;
  final int instanceSeed;
  final int pixelBlockSize;

  /// Fully random exploration params — no clamps or curated ranges.
  ///
  /// Draw order: stopCount, stopColors×4, phaseOffsetScale,
  /// periodJitterDepth, brightnessSwingAmplitude, stepVsBlend, blendSharpness,
  /// stepCount, spatialGrainFrequency, coverageThreshold, directionalBiasAngle,
  /// directionalBiasWeight, saturationMixCap, whitenMixCap, instanceSeed,
  /// pixelBlockSize drawn from [pixelBlockSizes] (default 1, 2, or 3).
  factory ShimmerAnimationParams.random(
    math.Random random, {
    Iterable<int>? pixelBlockSizes,
  }) {
    final stopCount = random.nextInt(1 << 31);
    final stopColors = List<int>.generate(
      shimmerStopSlotCount,
      (_) => random.nextInt(1 << 32),
    );
    final blockPool = resolveShimmerPixelBlockSizePool(pixelBlockSizes);
    final pixelBlockSize = blockPool[random.nextInt(blockPool.length)];
    return ShimmerAnimationParams(
      stopCount: stopCount,
      stopColors: stopColors,
      phaseOffsetScale: random.nextDouble(),
      periodJitterDepth: random.nextDouble(),
      brightnessSwingAmplitude: random.nextDouble(),
      stepVsBlend: random.nextBool(),
      blendSharpness: random.nextDouble(),
      stepCount: random.nextInt(1 << 31),
      spatialGrainFrequency: random.nextDouble(),
      coverageThreshold: random.nextDouble(),
      directionalBiasAngle: random.nextDouble(),
      directionalBiasWeight: random.nextDouble(),
      saturationMixCap: random.nextDouble(),
      whitenMixCap: random.nextDouble(),
      instanceSeed: random.nextInt(1 << 31),
      pixelBlockSize: pixelBlockSize,
    );
  }

  List<num> encodeWire() {
    return [
      stopCount,
      ...stopColors,
      phaseOffsetScale,
      periodJitterDepth,
      brightnessSwingAmplitude,
      stepVsBlend ? 1 : 0,
      blendSharpness,
      stepCount,
      spatialGrainFrequency,
      coverageThreshold,
      directionalBiasAngle,
      directionalBiasWeight,
      saturationMixCap,
      whitenMixCap,
      instanceSeed,
      normalizeShimmerPixelBlockSize(pixelBlockSize),
    ];
  }

  static ShimmerAnimationParams decodeWire(
    List<num> vector,
    int offset, {
    required int wireFieldCount,
  }) {
    final colors = <int>[
      for (var i = 0; i < shimmerStopSlotCount; i++)
        vector[offset + 1 + i].toInt(),
    ];
    final base = offset + 1 + shimmerStopSlotCount;
    final pixelBlockSize = wireFieldCount >= shimmerAnimationWireFieldCount
        ? normalizeShimmerPixelBlockSize(vector[base + 13].toInt())
        : shimmerPixelBlockSizeDefault;
    return ShimmerAnimationParams(
      stopCount: vector[offset].toInt(),
      stopColors: colors,
      phaseOffsetScale: vector[base].toDouble(),
      periodJitterDepth: vector[base + 1].toDouble(),
      brightnessSwingAmplitude: vector[base + 2].toDouble(),
      stepVsBlend: vector[base + 3].toInt() != 0,
      blendSharpness: vector[base + 4].toDouble(),
      stepCount: vector[base + 5].toInt(),
      spatialGrainFrequency: vector[base + 6].toDouble(),
      coverageThreshold: vector[base + 7].toDouble(),
      directionalBiasAngle: vector[base + 8].toDouble(),
      directionalBiasWeight: vector[base + 9].toDouble(),
      saturationMixCap: vector[base + 10].toDouble(),
      whitenMixCap: vector[base + 11].toDouble(),
      instanceSeed: vector[base + 12].toInt(),
      pixelBlockSize: pixelBlockSize,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is ShimmerAnimationParams &&
      other.stopCount == stopCount &&
      _listEq(other.stopColors, stopColors) &&
      other.phaseOffsetScale == phaseOffsetScale &&
      other.periodJitterDepth == periodJitterDepth &&
      other.brightnessSwingAmplitude == brightnessSwingAmplitude &&
      other.stepVsBlend == stepVsBlend &&
      other.blendSharpness == blendSharpness &&
      other.stepCount == stepCount &&
      other.spatialGrainFrequency == spatialGrainFrequency &&
      other.coverageThreshold == coverageThreshold &&
      other.directionalBiasAngle == directionalBiasAngle &&
      other.directionalBiasWeight == directionalBiasWeight &&
      other.saturationMixCap == saturationMixCap &&
      other.whitenMixCap == whitenMixCap &&
      other.instanceSeed == instanceSeed &&
      other.pixelBlockSize == pixelBlockSize;

  @override
  int get hashCode => Object.hashAll([
        stopCount,
        ...stopColors,
        phaseOffsetScale,
        periodJitterDepth,
        brightnessSwingAmplitude,
        stepVsBlend,
        blendSharpness,
        stepCount,
        spatialGrainFrequency,
        coverageThreshold,
        directionalBiasAngle,
        directionalBiasWeight,
        saturationMixCap,
        whitenMixCap,
        instanceSeed,
        pixelBlockSize,
      ]);
}

/// Wire codec and shader uniform: 1×1, 2×2, or 3×3.
int normalizeShimmerPixelBlockSize(int value) {
  if (value == 1) return 1;
  if (value == 2) return 2;
  return 3;
}

/// Alias used by the Flutter shader path.
int normalizeShimmerPixelBlockSizeForRender(int value) =>
    normalizeShimmerPixelBlockSize(value);

/// Enabled sizes for per-icon shimmer block randomization.
List<int> resolveShimmerPixelBlockSizePool([Iterable<int>? enabledSizes]) {
  if (enabledSizes == null) return List<int>.from(shimmerPixelBlockSizeOptions);
  final pool = <int>{
    for (final size in enabledSizes) normalizeShimmerPixelBlockSize(size),
  }.toList()
    ..sort();
  return pool.isEmpty
      ? List<int>.from(shimmerPixelBlockSizeOptions)
      : pool;
}

/// Inclusive bounds for profile shimmer duration override (ms).
const int shimmerDurationOverrideMsDefaultDisplay = 1200;

/// Picks materialized layer duration; [shimmerDurationMsOverride] fixes shimmer only.
/// One full R2 twinkle cycle (dim to black and back to warm base).
const int r2TwinklePeriodMs = 3000;

int materializeLayerDurationMs(
  IconLayerAnimationType type,
  math.Random random, {
  int? shimmerDurationMsOverride,
}) {
  if (type == IconLayerAnimationType.r2) return r2TwinklePeriodMs;
  final span =
      iconLayerAnimationDurationMsMax - iconLayerAnimationDurationMsMin + 1;
  if (type == IconLayerAnimationType.shimmer &&
      shimmerDurationMsOverride != null) {
    return shimmerDurationMsOverride.clamp(
      iconLayerAnimationDurationMsMin,
      iconLayerAnimationDurationMsMax,
    );
  }
  return iconLayerAnimationDurationMsMin + random.nextInt(span);
}

/// Applies live shimmer duration override without changing other descriptor fields.
IconLayerAnimationDescriptor layerAnimationForPaint(
  IconLayerAnimationDescriptor animation, {
  int? shimmerDurationMsOverride,
}) {
  if (shimmerDurationMsOverride == null ||
      animation.type != IconLayerAnimationType.shimmer) {
    return animation;
  }
  final ms = shimmerDurationMsOverride.clamp(
    iconLayerAnimationDurationMsMin,
    iconLayerAnimationDurationMsMax,
  );
  if (animation.durationMs == ms) return animation;
  return IconLayerAnimationDescriptor(
    type: animation.type,
    durationMs: ms,
    easing: animation.easing,
    shimmer: animation.shimmer,
    slideOffsetAngleRadians: animation.slideOffsetAngleRadians,
  );
}

bool _listEq(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// Shimmer fields on v4 snapshot vectors (no [ShimmerAnimationParams.pixelBlockSize]).
const int shimmerAnimationWireFieldCountV4 =
    1 + ShimmerAnimationParams.shimmerStopSlotCount + 13;

/// Shimmer fields appended per layer on v5+ vectors.
const int shimmerAnimationWireFieldCount = shimmerAnimationWireFieldCountV4 + 1;

/// Animation descriptor stored on each [IconShape].
class IconLayerAnimationDescriptor {
  const IconLayerAnimationDescriptor({
    this.type = IconLayerAnimationType.none,
    this.durationMs = 0,
    this.easing = IconLayerAnimationEasing.linear,
    this.shimmer = ShimmerAnimationParams.empty,
    this.slideOffsetAngleRadians = 0,
  });

  static const none = IconLayerAnimationDescriptor();

  final IconLayerAnimationType type;
  final int durationMs;
  final IconLayerAnimationEasing easing;
  final ShimmerAnimationParams shimmer;

  /// Oscillation axis for [IconLayerAnimationType.slide] (`cos`/`sin` at materialize).
  final double slideOffsetAngleRadians;

  bool get isAnimated => type != IconLayerAnimationType.none;

  @override
  bool operator ==(Object other) =>
      other is IconLayerAnimationDescriptor &&
      other.type == type &&
      other.durationMs == durationMs &&
      other.easing == easing &&
      other.shimmer == shimmer &&
      other.slideOffsetAngleRadians == slideOffsetAngleRadians;

  @override
  int get hashCode => Object.hash(
        type,
        durationMs,
        easing,
        shimmer,
        slideOffsetAngleRadians,
      );
}

/// Paint-only field count before animation fields on the wire (v1 layers).
const int iconShapePaintFieldCount = 7;

/// Animation fields appended per layer on v3+ vectors (type, duration, easing).
const int iconLayerAnimationWireFieldCount = 3;

/// Per-layer field count on v3 snapshot vectors (paint + animation, no shimmer).
const int iconLayerWireFieldCountV3 =
    iconShapePaintFieldCount + iconLayerAnimationWireFieldCount;

/// Per-layer field count on v4 snapshot vectors (paint + animation + shimmer).
const int iconLayerWireFieldCountV4 =
    iconLayerWireFieldCountV3 + shimmerAnimationWireFieldCountV4;

/// Slide angle field appended per layer on v6+ vectors (radians on wire).
const int iconLayerSlideOffsetAngleWireFieldCount = 1;

/// Per-layer field count on v5 snapshot vectors.
const int iconLayerWireFieldCountV5 =
    iconLayerWireFieldCountV3 + shimmerAnimationWireFieldCount;

/// Per-layer field count on v6+ snapshot vectors.
const int iconLayerWireFieldCount =
    iconLayerWireFieldCountV5 + iconLayerSlideOffsetAngleWireFieldCount;

/// Gallery-only: probability the animated layer is shimmer (play uses uniform
/// type pick in [applySingleRandomLayerAnimation]).
const double galleryShimmerAnimationProbability = 0.4;

/// Deprecated v2 trailer: animated layer index when no per-layer fields.
const int iconLayerAnimationLegacyNone = -1;

/// Inclusive lower bound for random materialized animation duration.
const int iconLayerAnimationDurationMsMin = 400;

/// Inclusive upper bound for random materialized animation duration.
const int iconLayerAnimationDurationMsMax = 2000;

/// Former shimmer v1 default layer; kept for migration notes and tests only.
@Deprecated('Shimmer uses a random layer like other animation types.')
const int shimmerReleaseAnimatedLayerIndex = 1;

/// Non-`none` animation types for random materialization.
List<IconLayerAnimationType> get animatedIconLayerAnimationTypes => [
      for (final type in IconLayerAnimationType.values)
        if (type != IconLayerAnimationType.none) type,
    ];

/// Human-readable label for admin/settings UI.
String iconLayerAnimationTypeLabel(IconLayerAnimationType type) {
  switch (type) {
    case IconLayerAnimationType.none:
      return 'None';
    case IconLayerAnimationType.pulse:
      return 'Pulse';
    case IconLayerAnimationType.rotate:
      return 'Rotate';
    case IconLayerAnimationType.fadeIn:
      return 'Fade in';
    case IconLayerAnimationType.fadeOut:
      return 'Fade out';
    case IconLayerAnimationType.scaleUp:
      return 'Scale up';
    case IconLayerAnimationType.scaleDown:
      return 'Scale down';
    case IconLayerAnimationType.slide:
      return 'Slide';
    case IconLayerAnimationType.wobble:
      return 'Wobble';
    case IconLayerAnimationType.flip:
      return 'Flip';
    case IconLayerAnimationType.colorCycle:
      return 'Color cycle';
    case IconLayerAnimationType.blurIn:
      return 'Blur in';
    case IconLayerAnimationType.drawOnStroke:
      return 'Draw on stroke';
    case IconLayerAnimationType.shimmer:
      return 'Shimmer';
    case IconLayerAnimationType.r2:
      return 'R2';
  }
}

/// True when paint must advance [Duration] each frame (ticker / repaint).
bool layerAnimationUsesElapsedTime(IconLayerAnimationType type) {
  return type != IconLayerAnimationType.none;
}

double _r2TwinkleFract(double v) => v - v.floorToDouble();

/// Unitless hash in [0, 1); shared by R2 twinkle phase (matches app faux shimmer).
double r2TwinkleHash21(double x, double y) {
  var p3x = _r2TwinkleFract(x * 0.1031);
  var p3y = _r2TwinkleFract(y * 0.1031);
  var p3z = _r2TwinkleFract(x * 0.1031);
  final dot = p3x * (p3y + 33.33) + p3y * (p3z + 33.33) + p3z * (p3x + 33.33);
  p3x += dot;
  p3y += dot;
  p3z += dot;
  return _r2TwinkleFract((p3x + p3y) * p3z);
}

/// Stable per-cell phase offset in [0, 1) for R2 twinkle.
///
/// [assemblyLayerSeed] is [iconAssemblyLayerSeed] for the icon and animated layer.
/// [cellX] / [cellY] are integer pixel coordinates in the layer shape bounds
/// (one logical pixel per grid cell at paint).
double r2TwinklePhaseOffset(
  int assemblyLayerSeed,
  int layerIndex,
  int cellX,
  int cellY,
) {
  final mix = assemblyLayerSeed +
      layerIndex * 131 +
      cellX * 977 +
      cellY * 7919;
  return r2TwinkleHash21(mix.toDouble(), (mix >> 3).toDouble());
}

/// Brightness in [0, 1]: 1 = full warm base, 0 = dimmest (black lerp endpoint).
double r2TwinkleBrightness(Duration elapsed, double phaseOffset) {
  final t = elapsed.inMilliseconds / r2TwinklePeriodMs;
  final wave = math.sin(2 * math.pi * (t + phaseOffset));
  return 0.5 + 0.5 * wave;
}

/// Dim warm ink toward black using one shared sine sample per cell.
int r2TwinkleArgb(int baseArgb, Duration elapsed, double phaseOffset) {
  final brightness = r2TwinkleBrightness(elapsed, phaseOffset);
  final a = (baseArgb >> 24) & 0xFF;
  final r = (((baseArgb >> 16) & 0xFF) * brightness).round().clamp(0, 255);
  final g = (((baseArgb >> 8) & 0xFF) * brightness).round().clamp(0, 255);
  final b = ((baseArgb & 0xFF) * brightness).round().clamp(0, 255);
  return (a << 24) | (r << 16) | (g << 8) | b;
}

/// Resolves which types [applySingleRandomLayerAnimation] may pick.
///
/// When [enabledTypes] is null, every non-`none` type is allowed. An empty
/// enabled set means no layer animation at materialize or paint.
List<IconLayerAnimationType> resolveMaterializeAnimationPool([
  Iterable<IconLayerAnimationType>? enabledTypes,
]) {
  if (enabledTypes == null) return animatedIconLayerAnimationTypes;
  return [
    for (final type in enabledTypes)
      if (type != IconLayerAnimationType.none) type,
  ];
}

/// True when the user left at least one layer animation type enabled.
///
/// Null [enabledPool] means no profile scope (widget tests): treat as enabled.
bool layerAnimationsEnabledForUser(
  Iterable<IconLayerAnimationType>? enabledPool,
) {
  if (enabledPool == null) return true;
  return enabledPool.isNotEmpty;
}

/// Whether [type] should animate at paint time given profile toggles.
///
/// When [enabledPool] is null, all types paint. An empty pool paints static.
bool layerAnimationEnabledForPaint(
  IconLayerAnimationType type,
  Iterable<IconLayerAnimationType>? enabledPool,
) {
  if (type == IconLayerAnimationType.none) return false;
  if (!layerAnimationsEnabledForUser(enabledPool)) return false;
  if (enabledPool == null) return true;
  return enabledPool.contains(type);
}