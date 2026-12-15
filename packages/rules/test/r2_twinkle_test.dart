import 'package:gizmo_rules/gizmo_rules.dart';
import 'package:test/test.dart';

void main() {
  const assembly = Assembly(
    body: BodyId.disc,
    top: TopId.knob,
    side: SideId.tab,
    hole: HoleId.round,
    color: ColorId.blue,
    pulse: PulseId.none,
  );

  test('r2 materialize uses 3s twinkle period', () {
    final snapshot = materializeIcon(
      assembly,
      animationPool: [IconLayerAnimationType.r2],
    );
    final r2 = snapshot.layers
        .firstWhere((l) => l.animation.type == IconLayerAnimationType.r2);
    expect(r2.animation.durationMs, r2TwinklePeriodMs);
  });

  test('r2 twinkle phase is stable and varies by cell', () {
    final seed = iconAssemblyLayerSeed(assembly, 1);
    final a = r2TwinklePhaseOffset(seed, 1, 0, 0);
    final b = r2TwinklePhaseOffset(seed, 1, 0, 0);
    final c = r2TwinklePhaseOffset(seed, 1, 3, 7);
    expect(a, b);
    expect(c, isNot(a));
    expect(a, inInclusiveRange(0.0, 1.0));
  });

  test('r2 brightness cycles over 3 seconds', () {
    const phase = 0.0;
    final peak = r2TwinkleBrightness(const Duration(milliseconds: 750), phase);
    final trough =
        r2TwinkleBrightness(const Duration(milliseconds: 2250), phase);
    expect(peak, closeTo(1.0, 0.001));
    expect(trough, closeTo(0.0, 0.001));
    final again = r2TwinkleBrightness(
      const Duration(milliseconds: 750 + r2TwinklePeriodMs),
      phase,
    );
    expect(again, closeTo(peak, 0.001));
  });

  test('r2 twinkle argb lerps toward black at trough', () {
    const base = 0xFFFF8040;
    const bright = Duration(milliseconds: 750);
    const dim = Duration(milliseconds: 2250);
    const phase = 0.25;
    final hi = r2TwinkleArgb(base, bright, phase);
    final lo = r2TwinkleArgb(base, dim, phase);
    expect(hi & 0xFFFFFF, greaterThan(lo & 0xFFFFFF));
  });
}