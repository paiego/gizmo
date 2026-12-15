import 'dart:math';

import 'grammar.dart';
import 'icon_animation.dart';
import 'icon_shapes.dart';

/// How many choices a round shows. [level] starts at 1.
///
/// Levels 1–3 show 3 choices, 4–6 show 4, 7–10 show 5, 11–14 show 6,
/// 15–18 show 7, and 19 or more show 8 (seven decoys).
int choiceCountForLevel(int level) {
  if (level < 1) {
    throw ArgumentError.value(level, 'level', 'Level starts at 1.');
  }
  if (level <= 3) return 3;
  if (level <= 6) return 4;
  if (level <= 10) return 5;
  if (level <= 14) return 6;
  if (level <= 18) return 7;
  return 8;
}

/// Body, top, side, hole, and pulse weights inside [decoyDistance].
const double bodyDecoyWeight = 8;
const double topDecoyWeight = 3;
const double sideDecoyWeight = 3;
const double holeDecoyWeight = 2;
const double pulseDecoyWeight = 2;

/// RGB distance is divided by this before it is added to [decoyDistance].
const double colorDecoyScale = 25;

/// How many catalog fields a decoy changes at [level].
///
/// Used only when [buildRound] is called with `levelBasedProximity: true`.
/// Each decoy is the original with exactly this many fields replaced.
/// The count steps down on the same bands as [choiceCountForLevel], so a
/// higher level is a closer copy.
///
/// * Levels 1–3: 4 fields.
/// * Levels 4–6: 3 fields.
/// * Levels 7–10: 2 fields.
/// * Levels 11 and up: 1 field.
int decoyVariationCount(int level) {
  if (level < 1) {
    throw ArgumentError.value(level, 'level', 'Level starts at 1.');
  }
  if (level <= 3) return 4;
  if (level <= 6) return 3;
  if (level <= 10) return 2;
  return 1;
}

/// Largest RGB distance allowed when a level-based mutation changes color.
///
/// Used only when [buildRound] is called with `levelBasedProximity: true`.
/// Levels 1–6 may use any other catalog color. Later levels pull that
/// color toward the original, down to about 60 RGB from level 19.
double maxMutationColorDistance(int level) {
  if (level < 1) {
    throw ArgumentError.value(level, 'level', 'Level starts at 1.');
  }
  if (level <= 6) return double.infinity;
  if (level <= 10) return 220;
  if (level <= 14) return 160;
  if (level <= 18) return 110;
  return 60;
}

/// How many catalog fields [decoySimilarity] changes. Level is not an input.
///
/// [decoySimilarity] is clamped to 0..1. 0 is the wide baseline (4 fields).
/// 1 changes a single field. The steps are 4, 3, 2, and 1 at 0, 0.25, 0.5,
/// and 0.75.
int decoyVariationCountForSimilarity(double decoySimilarity) {
  final similarity = _clampSimilarity(decoySimilarity);
  if (similarity >= 0.75) return 1;
  if (similarity >= 0.5) return 2;
  if (similarity >= 0.25) return 3;
  return 4;
}

/// Largest RGB distance when a similarity mutation changes color.
///
/// 0 allows any other catalog color. Near 1, color-only decoys use
/// [separatedDecoyColors]; the cap still limits other catalog color picks to
/// about 60 RGB. In between, the cap falls linearly from 320 to 60.
double maxMutationColorDistanceForSimilarity(double decoySimilarity) {
  final similarity = _clampSimilarity(decoySimilarity);
  if (similarity <= 0) return double.infinity;
  return 60 + (1 - similarity) * 260;
}

double _clampSimilarity(double decoySimilarity) {
  if (decoySimilarity.isNaN) return 0;
  return decoySimilarity.clamp(0.0, 1.0);
}

/// Highest level the ramp targets before it stays at [endSimilarity].
const int decoySimilarityRampMaxLevel = 19;

/// Default decoy counts for advanced (level-based proximity) rounds.
const int advancedDecoysMinDefault = 2;
const int advancedDecoysMaxDefault = 7;
const int advancedDecoysSliderMin = 1;
const int advancedDecoysSliderMax = 12;
const double advancedDecoysRampSlopeDefault = 0.5;

int _clampAdvancedDecoyCount(int count) {
  return count.clamp(advancedDecoysSliderMin, advancedDecoysSliderMax);
}

/// Default icon layer counts for advanced (level-based proximity) rounds.
const int advancedIconLayersMinDefault = 1;
const int advancedIconLayersMaxDefault = 3;
const int advancedIconLayersSliderMin = 1;
const int advancedIconLayersSliderMax = 3;
const double advancedIconLayersRampSlopeDefault = 0.5;

int _clampAdvancedIconLayerCount(int count) {
  return count.clamp(advancedIconLayersSliderMin, advancedIconLayersSliderMax);
}

(int, int) _normalizedAdvancedIconLayerBounds(int minLayers, int maxLayers) {
  final a = _clampAdvancedIconLayerCount(minLayers);
  final b = _clampAdvancedIconLayerCount(maxLayers);
  if (a <= b) return (a, b);
  return (b, a);
}

/// Painted layer count at [level] for advanced rounds.
///
/// Slider [rampSlope] is `s` in 0..1. With growth `g = s / (1 - s)` and
/// `raw = (level - 1) * g`, `extra = min(floor(raw), max - min)` layers.
int iconLayerCountForAdvancedLevel({
  required int level,
  required int minLayers,
  required int maxLayers,
  required double rampSlope,
  int maxLevel = decoySimilarityRampMaxLevel,
}) {
  if (level < 1) {
    throw ArgumentError.value(level, 'level', 'Level starts at 1.');
  }
  final (lo, hi) = _normalizedAdvancedIconLayerBounds(minLayers, maxLayers);
  if (_isInstantRampSlope(rampSlope)) return hi;
  if (_clampRampSlope(rampSlope) <= 0) return lo;
  final raw = _linearRampRaw(level: level, rampSlope: rampSlope);
  final extra = min(raw.floor(), hi - lo);
  return lo + extra;
}

/// Layers painted per icon: always [iconMaterializedLayerCount] in basic play;
/// ramped between min and max when [levelBasedProximity] is true.
int resolveIconLayerCountForLevel({
  required int level,
  required bool levelBasedProximity,
  int minLayers = advancedIconLayersMinDefault,
  int maxLayers = advancedIconLayersMaxDefault,
  double iconLayerCountRampSlope = advancedIconLayersRampSlopeDefault,
  int maxLevel = decoySimilarityRampMaxLevel,
}) {
  if (!levelBasedProximity) return iconMaterializedLayerCount;
  return iconLayerCountForAdvancedLevel(
    level: level,
    minLayers: minLayers,
    maxLayers: maxLayers,
    rampSlope: iconLayerCountRampSlope,
    maxLevel: maxLevel,
  );
}

(int, int) _normalizedAdvancedDecoyBounds(int minDecoys, int maxDecoys) {
  final a = _clampAdvancedDecoyCount(minDecoys);
  final b = _clampAdvancedDecoyCount(maxDecoys);
  if (a <= b) return (a, b);
  return (b, a);
}

/// Decoy count at [level] for advanced rounds (original not included).
///
/// Slider [rampSlope] is `s` in 0..1. With growth `g = s / (1 - s)` and
/// `raw = (level - 1) * g`, `extra = min(floor(raw), max - min)` decoys.
int decoyCountForAdvancedLevel({
  required int level,
  required int minDecoys,
  required int maxDecoys,
  required double rampSlope,
  int maxLevel = decoySimilarityRampMaxLevel,
}) {
  if (level < 1) {
    throw ArgumentError.value(level, 'level', 'Level starts at 1.');
  }
  final (lo, hi) = _normalizedAdvancedDecoyBounds(minDecoys, maxDecoys);
  if (_isInstantRampSlope(rampSlope)) return hi;
  if (_clampRampSlope(rampSlope) <= 0) return lo;
  final raw = _linearRampRaw(level: level, rampSlope: rampSlope);
  final extra = min(raw.floor(), hi - lo);
  return lo + extra;
}

/// Board choice count: stepped [choiceCountForLevel] in basic play; ramped decoys
/// when [levelBasedProximity] is true.
int resolveChoiceCountForLevel({
  required int level,
  required bool levelBasedProximity,
  int minDecoys = advancedDecoysMinDefault,
  int maxDecoys = advancedDecoysMaxDefault,
  double decoyCountRampSlope = advancedDecoysRampSlopeDefault,
  int maxLevel = decoySimilarityRampMaxLevel,
}) {
  if (!levelBasedProximity) return choiceCountForLevel(level);
  return decoyCountForAdvancedLevel(
        level: level,
        minDecoys: minDecoys,
        maxDecoys: maxDecoys,
        rampSlope: decoyCountRampSlope,
        maxLevel: maxLevel,
      ) +
      1;
}

/// Level at which basic look duration reaches one quarter of [fullMs].
const int basicLookDurationFloorLevel = 19;

/// Look duration at level 1 in basic play (milliseconds).
const int basicLookDurationFullMs = 3000;

/// Advanced look-duration slider range (milliseconds).
const int advancedLookDurationMinMsDefault = 750;
const int advancedLookDurationMaxMsDefault = 3000;
const int advancedLookDurationSliderMinMs = 500;
const int advancedLookDurationSliderMaxMs = 8000;
const double advancedLookDurationRampSlopeDefault = 0.5;

int _clampLookDurationMs(int milliseconds) {
  return milliseconds.clamp(
    advancedLookDurationSliderMinMs,
    advancedLookDurationSliderMaxMs,
  );
}

(int, int) _normalizedLookDurationBounds(int minMs, int maxMs) {
  final a = _clampLookDurationMs(minMs);
  final b = _clampLookDurationMs(maxMs);
  if (a <= b) return (a, b);
  return (b, a);
}

/// How long the original stays visible in basic play (decreases toward level
/// [floorLevel], then holds at one quarter of [fullMs]).
int basicLookDurationMs(
  int level, {
  int fullMs = basicLookDurationFullMs,
  int floorLevel = basicLookDurationFloorLevel,
}) {
  if (level < 1) {
    throw ArgumentError.value(level, 'level', 'Level starts at 1.');
  }
  final steps = (level - 1).clamp(0, floorLevel - 1);
  final drop = fullMs * 3 ~/ 4;
  final span = floorLevel - 1;
  if (span <= 0) return fullMs;
  return fullMs - drop * steps ~/ span;
}

/// Look duration (ms) at [level] for advanced rounds; ramps min → max by level.
///
/// Same linear slope model as decoy count; span is `max - min` milliseconds.
int lookDurationMsForAdvancedLevel({
  required int level,
  required int minMs,
  required int maxMs,
  required double rampSlope,
  int maxLevel = decoySimilarityRampMaxLevel,
}) {
  if (level < 1) {
    throw ArgumentError.value(level, 'level', 'Level starts at 1.');
  }
  final (lo, hi) = _normalizedLookDurationBounds(minMs, maxMs);
  final progress = decoySimilarityRampProgress(
    level: level,
    rampSlope: rampSlope,
    span: (hi - lo).toDouble(),
    maxLevel: maxLevel,
  );
  return (lo + (hi - lo) * progress).round();
}

/// Look phase duration in milliseconds for the current round.
int resolveLookDurationMs({
  required int level,
  required bool levelBasedProximity,
  int minMs = advancedLookDurationMinMsDefault,
  int maxMs = advancedLookDurationMaxMsDefault,
  double rampSlope = advancedLookDurationRampSlopeDefault,
  int maxLevel = decoySimilarityRampMaxLevel,
}) {
  if (!levelBasedProximity) return basicLookDurationMs(level);
  return lookDurationMsForAdvancedLevel(
    level: level,
    minMs: minMs,
    maxMs: maxMs,
    rampSlope: rampSlope,
    maxLevel: maxLevel,
  );
}

/// Slider values at 1 mean instant max (full span from level 1).
const double _instantRampSlopeThreshold = 0.999;

/// Do not evaluate `s / (1 - s)` when `1 - s` is at or below this.
const double _rampDenominatorEpsilon = 1e-12;

double _clampRampSlope(double rampSlope) {
  if (rampSlope.isNaN) return 0;
  return rampSlope.clamp(0.0, 1.0);
}

bool _isInstantRampSlope(double rampSlope) {
  final s = _clampRampSlope(rampSlope);
  if (s >= _instantRampSlopeThreshold) return true;
  return (1 - s) <= _rampDenominatorEpsilon;
}

/// Raw ramp offset at [level]: `(level - 1) * g` with `g = s / (1 - s)`.
double _linearRampRaw({
  required int level,
  required double rampSlope,
}) {
  if (level < 1) {
    throw ArgumentError.value(level, 'level', 'Level starts at 1.');
  }
  final s = _clampRampSlope(rampSlope);
  if (s <= 0 || level <= 1) return 0;
  if (_isInstantRampSlope(s)) return double.infinity;
  final oneMinusS = 1 - s;
  if (oneMinusS <= _rampDenominatorEpsilon) return double.infinity;
  final g = s / oneMinusS;
  return (level - 1) * g;
}

/// Fraction of a start→max span applied at [level] when ramping (0..1).
///
/// Slider [rampSlope] is `s` in 0..1: `s = 0` stays at start, `s = 1` is
/// instant max, and `s = 0.5` adds one [span] unit per level via
/// `progress = min(1, raw / span)`.
double decoySimilarityRampProgress({
  required int level,
  required double rampSlope,
  double span = 1,
  int maxLevel = decoySimilarityRampMaxLevel,
}) {
  if (level < 1) {
    throw ArgumentError.value(level, 'level', 'Level starts at 1.');
  }
  if (maxLevel < 1) {
    throw ArgumentError.value(maxLevel, 'maxLevel', 'maxLevel starts at 1.');
  }
  final s = _clampRampSlope(rampSlope);
  if (_isInstantRampSlope(s)) return 1;
  if (s <= 0) return 0;
  if (span <= 0) return 0;
  final raw = _linearRampRaw(level: level, rampSlope: s);
  return min(1.0, raw / span);
}

/// Active decoy similarity for a round at [level].
///
/// When [levelBasedProximity] is false, returns [startSimilarity] only. When
/// true, interpolates from [startSimilarity] to [endSimilarity] using
/// [rampSlope] and [maxLevel].
double activeDecoySimilarityForLevel({
  required int level,
  required double startSimilarity,
  required double endSimilarity,
  required double rampSlope,
  required bool levelBasedProximity,
  int maxLevel = decoySimilarityRampMaxLevel,
}) {
  final start = _clampSimilarity(startSimilarity);
  if (!levelBasedProximity) return start;
  final end = _clampSimilarity(endSimilarity);
  final progress = decoySimilarityRampProgress(
    level: level,
    rampSlope: rampSlope,
    maxLevel: maxLevel,
  );
  return start + (end - start) * progress;
}

/// Slider values near 1.0 may sit slightly below one because of floats.
const double _maxSimilarityThreshold = 0.999;

/// When similarity is high, decoys should differ in rendered properties, not
/// raw catalog field counts.
bool _useVisualProximity(
  double decoySimilarity,
  bool levelBasedProximity,
) {
  return !levelBasedProximity && _clampSimilarity(decoySimilarity) >= 0.75;
}

/// Target [visualPropertyDelta] for a decoy at [decoySimilarity].
int decoyVisualVariationCountForSimilarity(double decoySimilarity) {
  final similarity = _clampSimilarity(decoySimilarity);
  if (similarity >= _maxSimilarityThreshold) return 1;
  if (similarity >= 0.75) return 1;
  if (similarity >= 0.5) return 3;
  if (similarity >= 0.25) return 6;
  return 10;
}

/// How far [decoy] sits from [original].
///
/// A changed body adds [bodyDecoyWeight], top [topDecoyWeight], side
/// [sideDecoyWeight], hole [holeDecoyWeight], and pulse [pulseDecoyWeight].
/// A changed color adds [colorDistance] / [colorDecoyScale]. Zero is the
/// same icon.
double decoyDistance(Assembly original, Assembly decoy) {
  var distance = 0.0;
  if (original.body != decoy.body) distance += bodyDecoyWeight;
  if (original.top != decoy.top) distance += topDecoyWeight;
  if (original.side != decoy.side) distance += sideDecoyWeight;
  if (original.hole != decoy.hole) distance += holeDecoyWeight;
  if (original.pulse != decoy.pulse) distance += pulseDecoyWeight;
  if (original.color != decoy.color) {
    distance += colorDistance(original.color, decoy.color) / colorDecoyScale;
  }
  return distance;
}

/// How many catalog fields differ. Color counts as one field.
int decoyFieldChanges(Assembly original, Assembly decoy) {
  var count = 0;
  if (original.body != decoy.body) count += 1;
  if (original.top != decoy.top) count += 1;
  if (original.side != decoy.side) count += 1;
  if (original.hole != decoy.hole) count += 1;
  if (original.color != decoy.color) count += 1;
  if (original.pulse != decoy.pulse) count += 1;
  return count;
}

/// One board choice: catalog [assembly] plus frozen paint [appearance].
class RoundChoice {
  const RoundChoice({
    required this.assembly,
    required this.appearance,
    this.singleDiffKind,
  });

  final Assembly assembly;
  final IconSnapshot appearance;

  /// Which single property differs from the round baseline, if any.
  final SingleVisualDiffKind? singleDiffKind;
}

/// The original icon and the shuffled choices, which include the original.
class BuiltRound {
  const BuiltRound({
    required this.original,
    required this.baseline,
    required this.choices,
    required this.visibleLayerCount,
  });

  final Assembly original;
  final IconSnapshot baseline;
  final List<RoundChoice> choices;

  /// How many back-to-front layers are painted for this round (1..3).
  final int visibleLayerCount;

  int get choiceCount => choices.length;

  int indexOfOriginal() {
    for (var i = 0; i < choices.length; i++) {
      if (snapshotsVisibleLayersEqual(
        choices[i].appearance,
        baseline,
        visibleLayerCount,
      )) {
        return i;
      }
    }
    return -1;
  }
}

/// Draws a round for [level].
///
/// The original is one of [BuiltRound.choices]. Choice count still follows
/// [level]. Closeness follows [activeDecoySimilarityForLevel] from profile
/// settings unless [levelBasedProximity] is false, in which case only
/// [decoySimilarity] applies.
///
/// Below 0.75 active similarity, [decoyVariationCountForSimilarity] catalog-field
/// mutations apply. From 0.75 up, decoys use a fixed [visualPropertyDelta]
/// from the original (1 at 0.75 and 1.0).
///
/// With level-based proximity on, [decoySimilarity] is the start value,
/// [decoySimilarityMax] the end value, and [decoySimilarityRampSlope] the ramp
/// (0 flat, 1 instant max). Those produce the active similarity at [level].
BuiltRound buildRound({
  required int level,
  Random? random,
  double decoySimilarity = 0,
  double decoySimilarityMax = 1,
  double decoySimilarityRampSlope = 0.5,
  bool levelBasedProximity = false,
  int advancedDecoysMin = advancedDecoysMinDefault,
  int advancedDecoysMax = advancedDecoysMaxDefault,
  double advancedDecoysRampSlope = advancedDecoysRampSlopeDefault,
  int advancedIconLayersMin = advancedIconLayersMinDefault,
  int advancedIconLayersMax = advancedIconLayersMaxDefault,
  double advancedIconLayersRampSlope = advancedIconLayersRampSlopeDefault,
  Iterable<IconLayerAnimationType>? animationPool,
}) {
  final rng = random ?? Random();
  const maxAttempts = 24;
  for (var attempt = 0; attempt < maxAttempts; attempt++) {
  try {
    return _buildRoundOnce(
      level: level,
      rng: rng,
      decoySimilarity: decoySimilarity,
      decoySimilarityMax: decoySimilarityMax,
      decoySimilarityRampSlope: decoySimilarityRampSlope,
      levelBasedProximity: levelBasedProximity,
      advancedDecoysMin: advancedDecoysMin,
      advancedDecoysMax: advancedDecoysMax,
      advancedDecoysRampSlope: advancedDecoysRampSlope,
      advancedIconLayersMin: advancedIconLayersMin,
      advancedIconLayersMax: advancedIconLayersMax,
      advancedIconLayersRampSlope: advancedIconLayersRampSlope,
      animationPool: animationPool,
    );
  } on StateError catch (error) {
    if (attempt == maxAttempts - 1) rethrow;
    final message = error.toString();
    if (!message.contains('snapshot decoy') &&
        !message.contains('Decoy appearance') &&
        !message.contains('Repeated decoy appearance') &&
        !message.contains('separated polygon colors')) {
      rethrow;
    }
  }
  }
  throw StateError('Could not build a round for level $level.');
}

BuiltRound _buildRoundOnce({
  required int level,
  required Random rng,
  required double decoySimilarity,
  required double decoySimilarityMax,
  required double decoySimilarityRampSlope,
  required bool levelBasedProximity,
  required int advancedDecoysMin,
  required int advancedDecoysMax,
  required double advancedDecoysRampSlope,
  required int advancedIconLayersMin,
  required int advancedIconLayersMax,
  required double advancedIconLayersRampSlope,
  Iterable<IconLayerAnimationType>? animationPool,
}) {
  final visibleLayerCount = resolveIconLayerCountForLevel(
    level: level,
    levelBasedProximity: levelBasedProximity,
    minLayers: advancedIconLayersMin,
    maxLayers: advancedIconLayersMax,
    iconLayerCountRampSlope: advancedIconLayersRampSlope,
  );
  final choiceCount = resolveChoiceCountForLevel(
    level: level,
    levelBasedProximity: levelBasedProximity,
    minDecoys: advancedDecoysMin,
    maxDecoys: advancedDecoysMax,
    decoyCountRampSlope: advancedDecoysRampSlope,
  );
  final original = _randomOriginal(rng);
  final effectiveSimilarity = activeDecoySimilarityForLevel(
    level: level,
    startSimilarity: decoySimilarity,
    endSimilarity: decoySimilarityMax,
    rampSlope: decoySimilarityRampSlope,
    levelBasedProximity: levelBasedProximity,
  );
  final baseline = alignIconSnapshotToVisibleLayerCount(
    materializeIcon(original, animationPool: animationPool),
    visibleLayerCount,
  );
  final changes = decoyVariationCountForSimilarity(effectiveSimilarity);
  final colorCap = maxMutationColorDistanceForSimilarity(effectiveSimilarity);

  final List<RoundChoice> decoyChoices;
  if (_clampSimilarity(effectiveSimilarity) >= 0.75) {
    decoyChoices = _buildSnapshotDecoys(
      original: original,
      baseline: baseline,
      decoyCount: choiceCount - 1,
      level: level,
      rng: rng,
      visibleLayerCount: visibleLayerCount,
    );
  } else {
    final assemblies = _mutateOriginal(
      original,
      choiceCount - 1,
      level,
      rng,
      changes,
      colorCap,
      decoySimilarity: effectiveSimilarity,
      levelBasedProximity: levelBasedProximity,
    );
    decoyChoices = [
      for (final assembly in assemblies)
        RoundChoice(
          assembly: assembly,
          appearance: alignIconSnapshotToVisibleLayerCount(
            materializeIcon(assembly, animationPool: animationPool),
            visibleLayerCount,
          ),
        ),
    ];
  }

  if (decoyChoices.length + 1 != choiceCount) {
    throw StateError(
      'Built ${decoyChoices.length + 1} choices, expected $choiceCount.',
    );
  }
  _requireAppearancesDiffer(
    baseline,
    decoyChoices,
    visibleLayerCount: visibleLayerCount,
  );
  final choices = <RoundChoice>[
    RoundChoice(assembly: original, appearance: baseline),
    ...decoyChoices,
  ]..shuffle(rng);
  return BuiltRound(
    original: original,
    baseline: baseline,
    choices: List.unmodifiable(choices),
    visibleLayerCount: visibleLayerCount,
  );
}

void _requireAppearancesDiffer(
  IconSnapshot baseline,
  List<RoundChoice> decoys, {
  required int visibleLayerCount,
}) {
  final seen = <IconSnapshot>[baseline];
  for (final decoy in decoys) {
    final appearance = decoy.appearance;
    if (snapshotsVisibleLayersEqual(appearance, baseline, visibleLayerCount)) {
      throw StateError('Decoy appearance equals the baseline.');
    }
    for (final prior in seen) {
      if (snapshotsVisibleLayersEqual(
        appearance,
        prior,
        visibleLayerCount,
      )) {
        throw StateError('Repeated decoy appearance.');
      }
    }
    seen.add(appearance);
  }
}

List<RoundChoice> _buildSnapshotDecoys({
  required Assembly original,
  required IconSnapshot baseline,
  required int decoyCount,
  required int level,
  required Random rng,
  required int visibleLayerCount,
}) {
  final count = decoyCount;
  final kinds = [
    for (final kind in singleVisualDiffKinds)
      if (singleVisualDiffKindAffectsVisibleLayers(kind, visibleLayerCount))
        kind,
  ]..shuffle(rng);
  if (kinds.isEmpty) {
    throw StateError('No visible snapshot diff kinds for $visibleLayerCount layers.');
  }
  final layer0Colors = separatedDecoyColors(original.color);
  final picked = <RoundChoice>[];
  final used = <IconSnapshot>{baseline};
  final usedKinds = <SingleVisualDiffKind>{};
  for (var slot = 0; slot < count; slot++) {
    final preferred = kinds[slot % kinds.length];
    final tryKinds = <SingleVisualDiffKind>[
      if (!usedKinds.contains(preferred)) preferred,
      for (final kind in kinds)
        if (kind != preferred && !usedKinds.contains(kind)) kind,
      for (final kind in kinds)
        if (usedKinds.contains(kind)) kind,
    ];
    RoundChoice? choice;
    final attemptsPerKind = 96;
    final maxAttempts = attemptsPerKind * tryKinds.length;
    for (var attempt = 0; attempt < maxAttempts && choice == null; attempt++) {
      final kind = tryKinds[
          attempt < tryKinds.length ? attempt : rng.nextInt(tryKinds.length)];
      final next = trySingleVisualDiff(
        baseline,
        kind,
        rng,
        layer0ColorOptions: kind == SingleVisualDiffKind.layer0Color
            ? layer0Colors
            : null,
        visibleLayerCount: visibleLayerCount,
      );
      if (next == null) continue;
      if (!used.add(next)) continue;
      final applied = classifySingleVisualDiff(baseline, next);
      if (applied == null) {
        used.remove(next);
        continue;
      }
      final assembly = applied == SingleVisualDiffKind.layer0Color
          ? original.copyWith(color: next.layers[0].color)
          : original;
      usedKinds.add(applied);
      choice = RoundChoice(
        assembly: assembly,
        appearance: next,
        singleDiffKind: applied,
      );
    }
    if (choice == null) {
      throw StateError(
        'No snapshot decoy for slot $slot of $original at level $level.',
      );
    }
    picked.add(choice);
  }
  return picked;
}

Assembly _randomOriginal(Random rng) {
  final pairs = <(TopId, SideId)>[
    for (final top in TopId.values)
      for (final side in SideId.values)
        if (top != TopId.none || side != SideId.none) (top, side),
  ];
  final pair = pairs[rng.nextInt(pairs.length)];
  return Assembly(
    body: BodyId.values[rng.nextInt(BodyId.values.length)],
    top: pair.$1,
    side: pair.$2,
    hole: HoleId.values[rng.nextInt(HoleId.values.length)],
    color: ColorId.values[rng.nextInt(ColorId.values.length)],
    pulse: PulseId.values[rng.nextInt(PulseId.values.length)],
  );
}

enum _Field { body, top, side, hole, color, pulse }

/// Legal mutations of [original] that change exactly [changes] fields.
///
/// [level] chooses how many decoys to keep. It does not choose [changes]
/// or [colorCap]; the caller does.
List<Assembly> _mutateOriginal(
  Assembly original,
  int decoyCount,
  int level,
  Random rng,
  int changes,
  double colorCap, {
  double decoySimilarity = 0,
  bool levelBasedProximity = false,
}) {
  final pool = _mutations(
    original,
    changes,
    colorCap,
  );
  if (!levelBasedProximity &&
      _clampSimilarity(decoySimilarity) >= 0.75) {
    _sortMutationsByProximity(original, pool, rng);
  } else {
    pool.shuffle(rng);
  }
  final count = decoyCount;
  final picked = <Assembly>[];
  final used = <Assembly>{original};
  for (final candidate in pool) {
    if (!used.add(candidate)) continue;
    picked.add(candidate);
    if (picked.length == count) return picked;
  }
  throw StateError(
    'Only ${picked.length} mutations of $changes fields within color '
    '$colorCap for $original at level $level.',
  );
}

void _sortMutationsByProximity(
  Assembly original,
  List<Assembly> pool,
  Random rng,
) {
  pool.shuffle(rng);
  pool.sort(
    (a, b) => decoyDistance(original, a).compareTo(decoyDistance(original, b)),
  );
}

List<Assembly> _mutations(
  Assembly original,
  int changes,
  double colorCap,
) {
  final found = <Assembly>[];
  for (final combo in _combinations(changes)) {
    final options = [
      for (final field in combo)
        _alternatives(original, field, colorCap),
    ];
    if (options.any((values) => values.isEmpty)) continue;
    void walk(int index, Map<_Field, Object> picked) {
      if (index == combo.length) {
        final candidate = _assemble(original, picked);
        if (candidate.isLegal && candidate != original) found.add(candidate);
        return;
      }
      for (final value in options[index]) {
        picked[combo[index]] = value;
        walk(index + 1, picked);
      }
      picked.remove(combo[index]);
    }

    walk(0, {});
  }
  return found;
}

List<List<_Field>> _combinations(int count) {
  final fields = _Field.values;
  final out = <List<_Field>>[];
  void walk(int start, List<_Field> picked) {
    if (picked.length == count) {
      out.add(List.of(picked));
      return;
    }
    for (var i = start; i < fields.length; i++) {
      picked.add(fields[i]);
      walk(i + 1, picked);
      picked.removeLast();
    }
  }

  walk(0, []);
  return out;
}

List<Object> _alternatives(
  Assembly original,
  _Field field,
  double colorCap,
) {
  switch (field) {
    case _Field.body:
      return [
        for (final value in BodyId.values)
          if (value != original.body) value
      ];
    case _Field.top:
      return [
        for (final value in TopId.values)
          if (value != original.top) value
      ];
    case _Field.side:
      return [
        for (final value in SideId.values)
          if (value != original.side) value
      ];
    case _Field.hole:
      return [
        for (final value in HoleId.values)
          if (value != original.hole) value
      ];
    case _Field.pulse:
      return [
        for (final value in PulseId.values)
          if (value != original.pulse) value
      ];
    case _Field.color:
      return [
        for (final value in separatedDecoyColors(original.color))
          if (colorDistance(original.color, value) <= colorCap) value,
      ];
  }
}

Assembly _assemble(Assembly original, Map<_Field, Object> changes) {
  return Assembly(
    body: changes[_Field.body] as BodyId? ?? original.body,
    top: changes[_Field.top] as TopId? ?? original.top,
    side: changes[_Field.side] as SideId? ?? original.side,
    hole: changes[_Field.hole] as HoleId? ?? original.hole,
    color: changes[_Field.color] as ColorId? ?? original.color,
    pulse: changes[_Field.pulse] as PulseId? ?? original.pulse,
  );
}
