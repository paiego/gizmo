/// Layer animation descriptor for [IconSnapshot] (codec / future playback).
///
/// Exactly one layer (0 back, 1 mid, 2 front) may be animated per snapshot.

/// How an animated layer moves over time.
enum IconLayerAnimationType {
  pulse,
  rotate,
}

/// Timing curve for a layer animation cycle.
enum IconLayerAnimationEasing {
  linear,
  easeIn,
  easeOut,
  easeInOut,
}

/// Sentinel for [IconLayerAnimation.layerIndex] in wire vectors when absent.
const int iconLayerAnimationNone = -1;

/// Animation on a single icon layer (index 0, 1, or 2 only).
class IconLayerAnimation {
  const IconLayerAnimation({
    required this.layerIndex,
    required this.type,
    required this.durationMs,
    required this.easing,
  }) : assert(layerIndex >= 0 && layerIndex <= 2);

  /// Back (0), mid (1), or front (2).
  final int layerIndex;
  final IconLayerAnimationType type;

  /// One animation cycle length in milliseconds.
  final int durationMs;
  final IconLayerAnimationEasing easing;

  @override
  bool operator ==(Object other) =>
      other is IconLayerAnimation &&
      other.layerIndex == layerIndex &&
      other.type == type &&
      other.durationMs == durationMs &&
      other.easing == easing;

  @override
  int get hashCode => Object.hash(layerIndex, type, durationMs, easing);
}