import 'grammar.dart';
import 'icon_animation.dart';
import 'icon_shapes.dart';

/// Wire format version for [encodeAssembly], [encodeIconSnapshot], etc.
const int iconCodecVersion = 6;

/// Oldest snapshot/assembly vectors this decoder accepts.
const int iconCodecMinVersion = 1;

const int _assemblyFieldCount = 6;
const int _snapshotLayerCount = 3;
const int _legacyV2TrailerFieldCount = 4;

int get _iconSnapshotV1Length =>
    1 + _snapshotLayerCount * iconShapePaintFieldCount;

int get _iconSnapshotV2Length =>
    _iconSnapshotV1Length + _legacyV2TrailerFieldCount;

int get _iconSnapshotV3Length =>
    1 + _snapshotLayerCount * iconLayerWireFieldCountV3;

int get _iconSnapshotV4Length =>
    1 + _snapshotLayerCount * iconLayerWireFieldCountV4;

int get _iconSnapshotV5Length =>
    1 + _snapshotLayerCount * iconLayerWireFieldCountV5;

int get _iconSnapshotV6Length =>
    1 + _snapshotLayerCount * iconLayerWireFieldCount;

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

List<num> _encodeAnimationFields(IconLayerAnimationDescriptor animation) {
  return [
    animation.type.index,
    animation.durationMs,
    animation.easing.index,
    animation.slideOffsetAngleRadians,
    ...animation.shimmer.encodeWire(),
  ];
}

IconLayerAnimationDescriptor _decodeAnimationFields(
  List<num> vector,
  int offset, {
  required int layerFieldCount,
  required bool includeShimmer,
}) {
  final typeIndex = vector[offset].toInt();
  final durationMs = vector[offset + 1].toInt();
  final easingIndex = vector[offset + 2].toInt();
  if (typeIndex < 0 || typeIndex >= IconLayerAnimationType.values.length) {
    throw FormatException('Invalid animation type index $typeIndex.');
  }
  if (durationMs < 0) {
    throw FormatException('Animation duration must be non-negative.');
  }
  if (easingIndex < 0 ||
      easingIndex >= IconLayerAnimationEasing.values.length) {
    throw FormatException('Invalid animation easing index $easingIndex.');
  }
  final includeSlideAngle = layerFieldCount >= iconLayerWireFieldCount;
  final shimmerOffset = offset +
      iconLayerAnimationWireFieldCount +
      (includeSlideAngle ? iconLayerSlideOffsetAngleWireFieldCount : 0);
  final animationTailFieldCount = iconLayerAnimationWireFieldCount +
      (includeSlideAngle ? iconLayerSlideOffsetAngleWireFieldCount : 0);
  final shimmerWireFieldCount = includeShimmer
      ? layerFieldCount - iconShapePaintFieldCount - animationTailFieldCount
      : 0;
  final slideOffsetAngleRadians = includeSlideAngle
      ? vector[offset + iconLayerAnimationWireFieldCount].toDouble()
      : 0.0;
  final shimmer = includeShimmer
      ? ShimmerAnimationParams.decodeWire(
          vector,
          shimmerOffset,
          wireFieldCount: shimmerWireFieldCount,
        )
      : ShimmerAnimationParams.empty;
  return IconLayerAnimationDescriptor(
    type: IconLayerAnimationType.values[typeIndex],
    durationMs: durationMs,
    easing: IconLayerAnimationEasing.values[easingIndex],
    shimmer: shimmer,
    slideOffsetAngleRadians: slideOffsetAngleRadians,
  );
}

/// One layer on the wire (v4): paint + animation + shimmer params.
List<num> encodeIconLayer(IconShape shape) {
  return [
    shape.kind.index,
    shape.radius,
    shape.rotation,
    shape.color.index,
    shape.paint.index,
    shape.thickness,
    shape.points,
    ..._encodeAnimationFields(shape.animation),
  ];
}

/// Back-compat alias for payloads that only serialize paint (v1 layers).
List<num> encodeIconShape(IconShape shape) =>
    encodeIconLayer(shape).take(iconShapePaintFieldCount).toList();

IconShape decodeIconLayer(
  List<num> vector, {
  required int offset,
  required int layerFieldCount,
}) {
  if (vector.length < offset + layerFieldCount) {
    throw FormatException(
      'Icon layer needs $layerFieldCount values at offset $offset.',
    );
  }
  final includeShimmer = layerFieldCount >= iconLayerWireFieldCountV4;
  final shape = IconShape(
    kind: IconShapeKind.values[vector[offset].toInt()],
    radius: vector[offset + 1].toDouble(),
    rotation: vector[offset + 2].toDouble(),
    color: ColorId.values[vector[offset + 3].toInt()],
    paint: IconPaint.values[vector[offset + 4].toInt()],
    thickness: vector[offset + 5].toDouble(),
    points: vector[offset + 6].toInt(),
    animation: layerFieldCount >= iconLayerWireFieldCountV3
        ? _decodeAnimationFields(
            vector,
            offset + iconShapePaintFieldCount,
            layerFieldCount: layerFieldCount,
            includeShimmer: includeShimmer,
          )
        : IconLayerAnimationDescriptor.none,
  );
  return shape;
}

IconShape decodeIconShape(List<num> vector, {int offset = 0}) {
  return decodeIconLayer(
    vector,
    offset: offset,
    layerFieldCount: iconShapePaintFieldCount,
  );
}

List<IconShape> _decodeLegacyV2Trailer(List<IconShape> layers, List<num> vector) {
  final trailerOffset = 1 + _snapshotLayerCount * iconShapePaintFieldCount;
  final layerIndex = vector[trailerOffset].toInt();
  if (layerIndex == iconLayerAnimationLegacyNone) {
    return layers;
  }
  if (layerIndex < 0 || layerIndex > 2) {
    throw FormatException(
      'Legacy v2 animated layer index must be -1 or 0..2, got $layerIndex.',
    );
  }
  // Legacy v2 used pulse/rotate only (no none in type index).
  final legacyTypeIndex = vector[trailerOffset + 1].toInt();
  final durationMs = vector[trailerOffset + 2].toInt();
  final easingIndex = vector[trailerOffset + 3].toInt();
  final legacyType = legacyTypeIndex == 0
      ? IconLayerAnimationType.pulse
      : IconLayerAnimationType.rotate;
  final easing = easingIndex >= 0 &&
          easingIndex < IconLayerAnimationEasing.values.length
      ? IconLayerAnimationEasing.values[easingIndex]
      : IconLayerAnimationEasing.linear;
  final copy = List<IconShape>.from(layers);
  copy[layerIndex] = copy[layerIndex].copyWith(
    animation: IconLayerAnimationDescriptor(
      type: legacyType,
      durationMs: durationMs,
      easing: easing,
    ),
  );
  return copy;
}

/// Frozen paint for three layers (starts with [iconCodecVersion]).
///
/// v6: each layer is [iconLayerWireFieldCount] fields (paint + animation +
/// shimmer + slide angle).
/// v5: each layer is [iconLayerWireFieldCountV5] fields (paint + animation +
/// shimmer, including pixel block size).
/// v4: each layer is [iconLayerWireFieldCountV4] fields (shimmer without block size).
/// v3: 10 fields per layer (paint + animation), shimmer absent on decode.
/// v1: 7 paint fields per layer, all animations `none`.
/// v2 (legacy branch): v1 layers + 4-field snapshot trailer → one animated layer.
List<num> encodeIconSnapshot(IconSnapshot snapshot) {
  final out = <num>[iconCodecVersion];
  for (final layer in snapshot.layers) {
    out.addAll(encodeIconLayer(layer));
  }
  return out;
}

IconSnapshot decodeIconSnapshot(List<num> vector) {
  final version = _readVersion(vector);
  if (vector.length < _iconSnapshotV1Length) {
    throw FormatException(
      'IconSnapshot vector needs at least $_iconSnapshotV1Length values, got ${vector.length}.',
    );
  }

  if (version >= 6) {
    if (vector.length != _iconSnapshotV6Length) {
      throw FormatException(
        'IconSnapshot v6 vector needs $_iconSnapshotV6Length values, got ${vector.length}.',
      );
    }
    final layers = <IconShape>[
      for (var layer = 0; layer < _snapshotLayerCount; layer++)
        decodeIconLayer(
          vector,
          offset: 1 + layer * iconLayerWireFieldCount,
          layerFieldCount: iconLayerWireFieldCount,
        ),
    ];
    return IconSnapshot(layers);
  }

  if (version >= 5) {
    if (vector.length != _iconSnapshotV5Length) {
      throw FormatException(
        'IconSnapshot v5 vector needs $_iconSnapshotV5Length values, got ${vector.length}.',
      );
    }
    final layers = <IconShape>[
      for (var layer = 0; layer < _snapshotLayerCount; layer++)
        decodeIconLayer(
          vector,
          offset: 1 + layer * iconLayerWireFieldCountV5,
          layerFieldCount: iconLayerWireFieldCountV5,
        ),
    ];
    return IconSnapshot(layers);
  }

  if (version >= 4) {
    if (vector.length != _iconSnapshotV4Length) {
      throw FormatException(
        'IconSnapshot v4 vector needs $_iconSnapshotV4Length values, got ${vector.length}.',
      );
    }
    final layers = <IconShape>[
      for (var layer = 0; layer < _snapshotLayerCount; layer++)
        decodeIconLayer(
          vector,
          offset: 1 + layer * iconLayerWireFieldCountV4,
          layerFieldCount: iconLayerWireFieldCountV4,
        ),
    ];
    return IconSnapshot(layers);
  }

  if (version >= 3) {
    if (vector.length != _iconSnapshotV3Length) {
      throw FormatException(
        'IconSnapshot v3 vector needs $_iconSnapshotV3Length values, got ${vector.length}.',
      );
    }
    final layers = <IconShape>[
      for (var layer = 0; layer < _snapshotLayerCount; layer++)
        decodeIconLayer(
          vector,
          offset: 1 + layer * iconLayerWireFieldCountV3,
          layerFieldCount: iconLayerWireFieldCountV3,
        ),
    ];
    return IconSnapshot(layers);
  }

  final layers = <IconShape>[
    for (var layer = 0; layer < _snapshotLayerCount; layer++)
      decodeIconLayer(
        vector,
        offset: 1 + layer * iconShapePaintFieldCount,
        layerFieldCount: iconShapePaintFieldCount,
      ),
  ];

  if (version == 2) {
    if (vector.length != _iconSnapshotV2Length) {
      throw FormatException(
        'IconSnapshot v2 vector needs $_iconSnapshotV2Length values, got ${vector.length}.',
      );
    }
    return IconSnapshot(_decodeLegacyV2Trailer(layers, vector));
  }

  if (vector.length != _iconSnapshotV1Length) {
    throw FormatException(
      'IconSnapshot v1 vector must be exactly $_iconSnapshotV1Length values, got ${vector.length}.',
    );
  }
  return IconSnapshot(layers);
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

String describeIconLayerAnimation(IconLayerAnimationDescriptor animation) {
  if (!animation.isAnimated) return '';
  if (animation.type == IconLayerAnimationType.shimmer) {
    return 'anim shimmer ${animation.durationMs}ms '
        '${animation.easing.name} stops=${animation.shimmer.stopCount} '
        'seed=${animation.shimmer.instanceSeed}';
  }
  return 'anim ${animation.type.name} ${animation.durationMs}ms '
      '${animation.easing.name}';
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
  final anim = describeIconLayerAnimation(shape.animation);
  final animSuffix = anim.isEmpty ? '' : ', $anim';
  return 'L$layer $kind r=${shape.radius.toStringAsFixed(3)} '
      '${shape.color.name} $paint$rot$thick$pts$animSuffix';
}

String describeIconSnapshot(IconSnapshot snapshot) {
  final parts = <String>[
    for (var i = 0; i < snapshot.layers.length; i++)
      describeIconShape(snapshot.layers[i], layer: i),
  ];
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