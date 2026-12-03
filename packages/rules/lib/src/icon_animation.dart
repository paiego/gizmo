/// Per-layer animation fields on [IconShape] (codec / future playback).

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
}

/// Timing curve for one animation cycle on a layer.
enum IconLayerAnimationEasing {
  linear,
  easeIn,
  easeOut,
  easeInOut,
}

/// Animation descriptor stored on each [IconShape] (indices +7..+9 in the wire).
class IconLayerAnimationDescriptor {
  const IconLayerAnimationDescriptor({
    this.type = IconLayerAnimationType.none,
    this.durationMs = 0,
    this.easing = IconLayerAnimationEasing.linear,
  });

  static const none = IconLayerAnimationDescriptor();

  final IconLayerAnimationType type;
  final int durationMs;
  final IconLayerAnimationEasing easing;

  bool get isAnimated => type != IconLayerAnimationType.none;

  @override
  bool operator ==(Object other) =>
      other is IconLayerAnimationDescriptor &&
      other.type == type &&
      other.durationMs == durationMs &&
      other.easing == easing;

  @override
  int get hashCode => Object.hash(type, durationMs, easing);
}

/// Paint-only field count before animation fields on the wire (v1 layers).
const int iconShapePaintFieldCount = 7;

/// Animation fields appended per layer on v3+ vectors.
const int iconLayerAnimationWireFieldCount = 3;

/// Total per-layer field count on v3+ snapshot vectors.
const int iconLayerWireFieldCount =
    iconShapePaintFieldCount + iconLayerAnimationWireFieldCount;

/// Deprecated v2 trailer: animated layer index when no per-layer fields.
const int iconLayerAnimationLegacyNone = -1;

/// Inclusive lower bound for random materialized animation duration.
const int iconLayerAnimationDurationMsMin = 400;

/// Inclusive upper bound for random materialized animation duration.
const int iconLayerAnimationDurationMsMax = 2000;

/// Non-`none` animation types for random materialization.
List<IconLayerAnimationType> get animatedIconLayerAnimationTypes => [
      for (final type in IconLayerAnimationType.values)
        if (type != IconLayerAnimationType.none) type,
    ];