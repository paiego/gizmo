import 'package:gizmo_rules/gizmo_rules.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Device prefs for which layer animation types may be assigned at materialize.
class LayerAnimationStore {
  static String storageKeyFor(IconLayerAnimationType type) =>
      'layer_animation_enabled_${type.name}';

  static const String storageKeyShimmerDurationMs =
      'layer_animation_shimmer_duration_ms';

  static String storageKeyShimmerBlockSizeEnabled(int blockSize) =>
      'layer_animation_shimmer_block_${blockSize}_enabled';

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

  /// Absent key means per-icon random shimmer duration at materialize.
  Future<int?> readShimmerDurationMsOverride() async {
    final prefs = await SharedPreferences.getInstance();
    if (!prefs.containsKey(storageKeyShimmerDurationMs)) return null;
    return prefs.getInt(storageKeyShimmerDurationMs);
  }

  Future<void> setShimmerDurationMsOverride(int ms) async {
    final prefs = await SharedPreferences.getInstance();
    final clamped = ms.clamp(
      iconLayerAnimationDurationMsMin,
      iconLayerAnimationDurationMsMax,
    );
    await prefs.setInt(storageKeyShimmerDurationMs, clamped);
  }

  /// Which block sizes may be chosen per icon at materialize (default all on).
  Future<Map<int, bool>> readShimmerBlockSizeEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return {
      for (final size in shimmerPixelBlockSizeOptions)
        size: prefs.getBool(storageKeyShimmerBlockSizeEnabled(size)) ?? true,
    };
  }

  Future<List<int>> shimmerPixelBlockSizePool() async {
    final enabled = await readShimmerBlockSizeEnabled();
    return resolveShimmerPixelBlockSizePool([
      for (final entry in enabled.entries)
        if (entry.value) entry.key,
    ]);
  }

  Future<void> setShimmerBlockSizeEnabled(int blockSize, bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(
      storageKeyShimmerBlockSizeEnabled(
        normalizeShimmerPixelBlockSize(blockSize),
      ),
      enabled,
    );
  }
}