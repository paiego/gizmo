import 'package:flutter/widgets.dart';
import 'package:gizmo_rules/gizmo_rules.dart';

import 'layer_animation_store.dart';

/// Supplies the animation types allowed when materializing icons without a
/// stored appearance (gallery previews and [IconView] fallbacks).
class LayerAnimationScope extends InheritedWidget {
  const LayerAnimationScope({
    super.key,
    required this.materializePool,
    required this.layerAnimations,
    required this.onMaterializePool,
    required this.shimmerDurationMsOverride,
    required this.shimmerPixelBlockSizePool,
    required this.onShimmerDurationMs,
    required this.onShimmerPixelBlockSizePool,
    required super.child,
  });

  final List<IconLayerAnimationType> materializePool;
  final LayerAnimationStore layerAnimations;

  /// When null, shimmer layers keep per-icon random [durationMs] at paint.
  final int? shimmerDurationMsOverride;

  /// Sizes eligible for per-icon random [ShimmerAnimationParams.pixelBlockSize].
  final List<int> shimmerPixelBlockSizePool;

  final ValueChanged<List<IconLayerAnimationType>> onMaterializePool;
  final ValueChanged<int> onShimmerDurationMs;
  final ValueChanged<List<int>> onShimmerPixelBlockSizePool;

  static LayerAnimationScope? maybeOf(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<LayerAnimationScope>();
  }

  static List<IconLayerAnimationType>? maybePool(BuildContext context) {
    return maybeOf(context)?.materializePool;
  }

  /// False when every layer animation type is toggled off in profile.
  static bool layerAnimationsEnabled(BuildContext context) {
    return layerAnimationsEnabledForUser(maybePool(context));
  }

  static int? maybeShimmerDurationMsOverride(BuildContext context) {
    return maybeOf(context)?.shimmerDurationMsOverride;
  }

  static List<int>? maybeShimmerPixelBlockSizePool(BuildContext context) {
    return maybeOf(context)?.shimmerPixelBlockSizePool;
  }

  @override
  bool updateShouldNotify(LayerAnimationScope oldWidget) =>
      !_listEq(materializePool, oldWidget.materializePool) ||
      shimmerDurationMsOverride != oldWidget.shimmerDurationMsOverride ||
      !_intListEq(shimmerPixelBlockSizePool, oldWidget.shimmerPixelBlockSizePool);

  static bool _listEq(
    List<IconLayerAnimationType> a,
    List<IconLayerAnimationType> b,
  ) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  static bool _intListEq(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}