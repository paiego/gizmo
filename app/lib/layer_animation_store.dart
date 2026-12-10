import 'package:gizmo_rules/gizmo_rules.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Device prefs for which layer animation types may be assigned at materialize.
class LayerAnimationStore {
  static String storageKeyFor(IconLayerAnimationType type) =>
      'layer_animation_enabled_${type.name}';

  /// Reads enabled flags. Missing keys default to enabled.
  Future<Map<IconLayerAnimationType, bool>> readEnabledByType() async {
    final prefs = await SharedPreferences.getInstance();
    return {
      for (final type in animatedIconLayerAnimationTypes)
        type: prefs.getBool(storageKeyFor(type)) ?? true,
    };
  }

  Future<List<IconLayerAnimationType>> materializePool() async {
    final enabled = await readEnabledByType();
    final pool = [
      for (final entry in enabled.entries)
        if (entry.value) entry.key,
    ];
    return resolveMaterializeAnimationPool(pool);
  }

  Future<void> setEnabled(IconLayerAnimationType type, bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(storageKeyFor(type), enabled);
  }
}