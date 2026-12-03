import 'grammar.dart';
import 'icon_animation.dart';
import 'icon_shapes.dart';

/// Wire format version for [encodeAssembly], [encodeIconSnapshot], etc.
const int iconCodecVersion = 2;

/// Oldest snapshot/assembly vectors this decoder accepts.
const int iconCodecMinVersion = 1;

const int _assemblyFieldCount = 6;
const int _shapeFieldCount = 7;
const int _snapshotLayerCount = 3;
const int _animationFieldCount = 4;

/// Layer index + type + duration + easing trailing an [IconSnapshot] on v2+.
const int iconSnapshotLayerFieldCount = _shapeFieldCount;

int get _snapshotLayersPayloadLength =>
    _snapshotLayerCount * _shapeFieldCount;

int get _iconSnapshotV1Length => 1 + _snapshotLayersPayloadLength;

int get _iconSnapshotV2Length =>
    _iconSnapshotV1Length + _animationFieldCount;

/// Ordered numeric fields for [assembly] (starts with [iconCodecVersion]).
List<num> encodeAssembly(Assembly assembly) {
  return [
    iconCodecVersion,
    assembly.body.index,
    assembly.top.index,
    assembly.side.index,
    assembly.hole.index,
    assembly.color.index,
    assembly.pulse.index,
  ];
}

Assembly decodeAssembly(List<num> vector) {
  _expectVersion(vector);
  if (vector.length < 1 + _assemblyFieldCount) {
    throw FormatException(
      'Assembly vector needs ${1 + _assemblyFieldCount} values, got ${vector.length}.',
    );
  }
  return Assembly(
    body: BodyId.values[vector[1].toInt()],
    top: TopId.values[vector[2].toInt()],
    side: SideId.values[vector[3].toInt()],
    hole: HoleId.values[vector[4].toInt()],
    color: ColorId.values[vector[5].toInt()],
    pulse: PulseId.values[vector[6].toInt()],
  );
}

/// One layer's paint geometry (no leading version).
List<num> encodeIconShape(IconShape shape) {
  return [
    shape.kind.index,
    shape.radius,
    shape.rotation,
    shape.color.index,
    shape.paint.index,
    shape.thickness,
    shape.points,
  ];
}

IconShape decodeIconShape(List<num> vector, {int offset = 0}) {
  if (vector.length < offset + _shapeFieldCount) {
    throw FormatException(
      'IconShape needs $_shapeFieldCount values at offset $offset.',
    );
  }
  return IconShape(
    kind: IconShapeKind.values[vector[offset].toInt()],
    radius: vector[offset + 1].toDouble(),
    rotation: vector[offset + 2].toDouble(),
    color: ColorId.values[vector[offset + 3].toInt()],
    paint: IconPaint.values[vector[offset + 4].toInt()],
    thickness: vector[offset + 5].toDouble(),
    points: vector[offset + 6].toInt(),
  );
}

List<num> _encodeAnimationTrailer(IconLayerAnimation? animation) {
  if (animation == null) {
    return [
      iconLayerAnimationNone,
      0,
      0,
      IconLayerAnimationEasing.linear.index,
    ];
  }
  return [
    animation.layerIndex,
    animation.type.index,
    animation.durationMs,
    animation.easing.index,
  ];
}

IconLayerAnimation? _decodeAnimationTrailer(List<num> vector, int offset) {
  if (vector.length < offset + _animationFieldCount) {
    return null;
  }
  final layerIndex = vector[offset].toInt();
  if (layerIndex == iconLayerAnimationNone) {
    return null;
  }
  if (layerIndex < 0 || layerIndex > 2) {
    throw FormatException(
      'Animated layer index must be -1 or 0..2, got $layerIndex.',
    );
  }
  final typeIndex = vector[offset + 1].toInt();
  final durationMs = vector[offset + 2].toInt();
  final easingIndex = vector[offset + 3].toInt();
  if (typeIndex < 0 ||
      typeIndex >= IconLayerAnimationType.values.length) {
    throw FormatException('Invalid animation type index $typeIndex.');
  }
  if (durationMs < 0) {
    throw FormatException('Animation duration must be non-negative.');
  }
  if (easingIndex < 0 ||
      easingIndex >= IconLayerAnimationEasing.values.length) {
    throw FormatException('Invalid animation easing index $easingIndex.');
  }
  return IconLayerAnimation(
    layerIndex: layerIndex,
    type: IconLayerAnimationType.values[typeIndex],
    durationMs: durationMs,
    easing: IconLayerAnimationEasing.values[easingIndex],
  );
}

/// Frozen paint for three layers (starts with [iconCodecVersion]).
///
/// v2 vectors append four animation fields after the three layers:
/// animated layer index (`-1` = none, else `0` back / `1` mid / `2` front),
/// [IconLayerAnimationType] index, duration ms, [IconLayerAnimationEasing] index.
List<num> encodeIconSnapshot(IconSnapshot snapshot) {
  final out = <num>[iconCodecVersion];
  for (final layer in snapshot.layers) {
    out.addAll(encodeIconShape(layer));
  }
  out.addAll(_encodeAnimationTrailer(snapshot.layerAnimation));
  return out;
}

IconSnapshot decodeIconSnapshot(List<num> vector) {
  final version = _readVersion(vector);
  final v1Needed = _iconSnapshotV1Length;
  if (vector.length < v1Needed) {
    throw FormatException(
      'IconSnapshot vector needs at least $v1Needed values, got ${vector.length}.',
    );
  }
  final layers = <IconShape>[
    for (var layer = 0; layer < _snapshotLayerCount; layer++)
      decodeIconShape(
        vector,
        offset: 1 + layer * _shapeFieldCount,
      ),
  ];
  IconLayerAnimation? layerAnimation;
  if (version >= 2) {
    if (vector.length < _iconSnapshotV2Length) {
      throw FormatException(
        'IconSnapshot v2 vector needs $_iconSnapshotV2Length values, got ${vector.length}.',
      );
    }
    layerAnimation = _decodeAnimationTrailer(
      vector,
      1 + _snapshotLayersPayloadLength,
    );
  } else if (vector.length > v1Needed) {
    throw FormatException(
      'IconSnapshot v1 vector must be exactly $v1Needed values, got ${vector.length}.',
    );
  }
  return IconSnapshot(layers, layerAnimation: layerAnimation);
}

/// Assembly + appearance + optional single-diff tag for admin logs.
List<num> encodeRoundChoicePayload({
  required Assembly assembly,
  required IconSnapshot appearance,
  SingleVisualDiffKind? singleDiffKind,
}) {
  final diffIndex = singleDiffKind == null
      ? -1
      : singleVisualDiffKinds.indexOf(singleDiffKind);
  return [
    iconCodecVersion,
    ...encodeAssembly(assembly).skip(1),
    ...encodeIconSnapshot(appearance).skip(1),
    diffIndex,
  ];
}

/// `false` when re-materializing [assembly] does not match [appearance].
bool assemblyMaterializesToSnapshot(Assembly assembly, IconSnapshot appearance) {
  return materializeIcon(assembly) == appearance;
}

void _expectVersion(List<num> vector) {
  _readVersion(vector);
}

int _readVersion(List<num> vector) {
  if (vector.isEmpty) {
    throw const FormatException('Icon codec vector is empty.');
  }
  final version = vector.first.toInt();
  if (version < iconCodecMinVersion || version > iconCodecVersion) {
    throw FormatException(
      'Unsupported icon codec version $version (expected '
      '$iconCodecMinVersion..$iconCodecVersion).',
    );
  }
  return version;
}

String describeAssembly(Assembly assembly) {
  return '${assembly.body.name} · ${assembly.top.name} · ${assembly.side.name} · '
      '${assembly.hole.name} · ${assembly.color.name} · ${assembly.pulse.name}';
}

String describeIconLayerAnimation(IconLayerAnimation animation) {
  return 'anim L${animation.layerIndex} ${animation.type.name} '
      '${animation.durationMs}ms ${animation.easing.name}';
}

String describeIconShape(IconShape shape, {required int layer}) {
  final paint = shape.paint == IconPaint.fill ? 'fill' : 'stroke';
  final kind = shape.kind.name;
  final rot = shape.rotation == 0
      ? ''
      : ', rot ${shape.rotation.toStringAsFixed(4)}';
  final thick = shape.paint == IconPaint.stroke
      ? ', thick ${shape.thickness.toStringAsFixed(3)}'
      : '';
  final pts = shape.kind == IconShapeKind.star ? ', pts ${shape.points}' : '';
  return 'L$layer $kind r=${shape.radius.toStringAsFixed(3)} '
      '${shape.color.name} $paint$rot$thick$pts';
}

String describeIconSnapshot(IconSnapshot snapshot) {
  final parts = <String>[
    for (var i = 0; i < snapshot.layers.length; i++)
      describeIconShape(snapshot.layers[i], layer: i),
  ];
  final anim = snapshot.layerAnimation;
  if (anim != null) {
    parts.add(describeIconLayerAnimation(anim));
  }
  return parts.join(' | ');
}

String describeSingleDiffKind(SingleVisualDiffKind? kind) {
  if (kind == null) return '—';
  switch (kind) {
    case SingleVisualDiffKind.layer0Color:
      return 'layer0 color';
    case SingleVisualDiffKind.layer1Color:
      return 'layer1 color';
    case SingleVisualDiffKind.layer1Kind:
      return 'layer1 kind';
    case SingleVisualDiffKind.layer2Color:
      return 'layer2 color';
    case SingleVisualDiffKind.layer2Kind:
      return 'layer2 kind';
  }
}

String formatCodecVector(List<num> vector) {
  return vector
      .map((n) => n is int || n == n.roundToDouble() ? '${n.toInt()}' : '$n')
      .join(', ');
}