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
    required super.child,
  });

  final List<IconLayerAnimationType> materializePool;
  final LayerAnimationStore layerAnimations;
  final ValueChanged<List<IconLayerAnimationType>> onMaterializePool;

  static LayerAnimationScope? maybeOf(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<LayerAnimationScope>();
  }

  static List<IconLayerAnimationType>? maybePool(BuildContext context) {
    return maybeOf(context)?.materializePool;
  }

  @override
  bool updateShouldNotify(LayerAnimationScope oldWidget) =>
      !_listEq(materializePool, oldWidget.materializePool);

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
}