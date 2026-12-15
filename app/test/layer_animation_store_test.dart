import 'package:flutter_test/flutter_test.dart';
import 'package:gizmo/layer_animation_store.dart';
import 'package:gizmo_rules/gizmo_rules.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('layer animation prefs default to all enabled', () async {
    SharedPreferences.setMockInitialValues({});
    final store = LayerAnimationStore();
    final enabled = await store.readEnabledByType();
    expect(enabled.values.every((on) => on), isTrue);
    expect(
      await store.materializePool(),
      animatedIconLayerAnimationTypes,
    );
  });

  test('all disabled types yield empty materialize pool', () async {
    SharedPreferences.setMockInitialValues({
      for (final type in animatedIconLayerAnimationTypes)
        LayerAnimationStore.storageKeyFor(type): false,
    });
    final store = LayerAnimationStore();
    expect(await store.materializePool(), isEmpty);
  });

  test('disabled types drop out of the materialize pool', () async {
    SharedPreferences.setMockInitialValues({
      LayerAnimationStore.storageKeyFor(IconLayerAnimationType.shimmer): false,
      LayerAnimationStore.storageKeyFor(IconLayerAnimationType.slide): false,
    });
    final store = LayerAnimationStore();
    final pool = await store.materializePool();
    expect(pool, isNot(contains(IconLayerAnimationType.shimmer)));
    expect(pool, isNot(contains(IconLayerAnimationType.slide)));
    expect(pool, contains(IconLayerAnimationType.pulse));
  });

  test('shimmer duration override round-trips', () async {
    SharedPreferences.setMockInitialValues({});
    final store = LayerAnimationStore();
    expect(await store.readShimmerDurationMsOverride(), isNull);
    await store.setShimmerDurationMsOverride(900);
    expect(await store.readShimmerDurationMsOverride(), 900);
  });

  test('shimmer block size pool respects toggles', () async {
    SharedPreferences.setMockInitialValues({
      LayerAnimationStore.storageKeyShimmerBlockSizeEnabled(1): false,
    });
    final store = LayerAnimationStore();
    expect(await store.shimmerPixelBlockSizePool(), [2, 3]);
  });
}