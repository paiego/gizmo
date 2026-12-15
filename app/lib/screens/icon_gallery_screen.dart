import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:gizmo_rules/gizmo_rules.dart';

import '../layer_animation_scope.dart';
import '../theme.dart';
import '../widgets/icon_shapes.dart';
import '../widgets/icon_view.dart';

/// How many distinct icons the gallery shows.
const int galleryCount = 1000;

/// Two columns, with about three and a half rows on screen.
const int galleryColumns = 2;
const double galleryVisibleRows = 3.5;
const double galleryGap = 12;
const double galleryPadding = 16;

/// One thousand legal icons that do not paint as the same picture.
final List<Assembly> galleryAssemblies = _pickGallery();

/// Materialized gallery icons, keyed by index. Cleared when pool inputs change.
final Map<int, IconSnapshot> _galleryAppearanceCache = {};

void clearGalleryAppearanceCache() => _galleryAppearanceCache.clear();

IconSnapshot _galleryAppearance(
  int index, {
  Iterable<IconLayerAnimationType>? animationPool,
  int? shimmerDurationMsOverride,
  Iterable<int>? shimmerPixelBlockSizePool,
}) {
  return _galleryAppearanceCache.putIfAbsent(index, () {
    return materializeIconForGallery(
      galleryAssemblies[index],
      animationPool: animationPool,
      shimmerDurationMsOverride: shimmerDurationMsOverride,
      shimmerPixelBlockSizePool: shimmerPixelBlockSizePool,
    );
  });
}

/// Row height that fits [galleryVisibleRows] in [viewportHeight].
double galleryRowExtent(double viewportHeight) {
  final inner = viewportHeight - galleryPadding - galleryGap * 3;
  if (inner <= 0) return 48;
  return inner / galleryVisibleRows;
}

class IconGalleryScreen extends StatefulWidget {
  const IconGalleryScreen({
    super.key,
    this.levelBasedProximity = false,
    this.advancedIconLayersMin = advancedIconLayersMinDefault,
    this.advancedIconLayersMax = advancedIconLayersMaxDefault,
    this.advancedIconLayersRampSlope = advancedIconLayersRampSlopeDefault,
    this.initialPreviewLevel = 1,
  });

  final bool levelBasedProximity;
  final int advancedIconLayersMin;
  final int advancedIconLayersMax;
  final double advancedIconLayersRampSlope;

  /// Preview level for [resolveIconLayerCountForLevel] (play starts at 1).
  final int initialPreviewLevel;

  @override
  State<IconGalleryScreen> createState() => _IconGalleryScreenState();
}

class _IconGalleryScreenState extends State<IconGalleryScreen> {
  late int _previewLevel;

  int get _visibleLayerCount => resolveIconLayerCountForLevel(
        level: _previewLevel,
        levelBasedProximity: widget.levelBasedProximity,
        minLayers: widget.advancedIconLayersMin,
        maxLayers: widget.advancedIconLayersMax,
        iconLayerCountRampSlope: widget.advancedIconLayersRampSlope,
      );

  @override
  void initState() {
    super.initState();
    _previewLevel = widget.initialPreviewLevel.clamp(1, decoySimilarityRampMaxLevel);
    clearGalleryAppearanceCache();
  }

  @override
  Widget build(BuildContext context) {
    final look = GizmoLook.of(context);
    final proximity = widget.levelBasedProximity;
    return Scaffold(
      backgroundColor: look.board,
      appBar: AppBar(
        backgroundColor: look.board,
        foregroundColor: look.ink,
        elevation: 0,
        title: const Text('Icons'),
        bottom: proximity
            ? PreferredSize(
                preferredSize: const Size.fromHeight(56),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Preview level $_previewLevel · $_visibleLayerCount painted layers',
                        style: TextStyle(fontSize: 13, color: look.muted),
                      ),
                      Slider(
                        key: const ValueKey('gallery-preview-level'),
                        value: _previewLevel.toDouble(),
                        min: 1,
                        max: decoySimilarityRampMaxLevel.toDouble(),
                        divisions: decoySimilarityRampMaxLevel - 1,
                        label: '$_previewLevel',
                        activeColor: look.ink,
                        onChanged: (value) {
                          setState(() => _previewLevel = value.round());
                        },
                      ),
                    ],
                  ),
                ),
              )
            : null,
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final extent = galleryRowExtent(constraints.maxHeight);
          final cellWidth = (constraints.maxWidth -
                  galleryPadding * 2 -
                  galleryGap * (galleryColumns - 1)) /
              galleryColumns;
          final iconSize = math.max(24.0, math.min(cellWidth, extent) - 20);
          final pool = LayerAnimationScope.maybePool(context);
          final shimmerDurationMsOverride =
              LayerAnimationScope.maybeShimmerDurationMsOverride(context);
          final shimmerPixelBlockSizePool =
              LayerAnimationScope.maybeShimmerPixelBlockSizePool(context);
          return GridView.builder(
            key: const ValueKey('icon-gallery'),
            padding: const EdgeInsets.all(galleryPadding),
            addAutomaticKeepAlives: false,
            addRepaintBoundaries: true,
            cacheExtent: extent * galleryVisibleRows,
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: galleryColumns,
              mainAxisSpacing: galleryGap,
              crossAxisSpacing: galleryGap,
              mainAxisExtent: extent,
            ),
            itemCount: galleryAssemblies.length,
            itemBuilder: (context, index) {
              final appearance = _galleryAppearance(
                index,
                animationPool: pool,
                shimmerDurationMsOverride: shimmerDurationMsOverride,
                shimmerPixelBlockSizePool: shimmerPixelBlockSizePool,
              );
              return DecoratedBox(
                decoration: BoxDecoration(
                  color: look.paper,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: look.line),
                ),
                child: Center(
                  child: IconView(
                    key: ValueKey('gallery-icon-$index'),
                    assembly: galleryAssemblies[index],
                    appearance: appearance,
                    size: iconSize,
                    palette: look.icons,
                    visibleLayerCount: _visibleLayerCount,
                    animate: true,
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

List<Assembly> _pickGallery() {
  final picked = <Assembly>[];
  for (final assembly in _legalAssemblies()) {
    final distinct = picked.every((other) => !samePicture(other, assembly));
    if (!distinct) continue;
    picked.add(assembly);
    if (picked.length == galleryCount) break;
  }
  return picked;
}

Iterable<Assembly> _legalAssemblies() sync* {
  for (final body in BodyId.values) {
    for (final top in TopId.values) {
      for (final side in SideId.values) {
        if (top == TopId.none && side == SideId.none) continue;
        for (final hole in HoleId.values) {
          for (final color in ColorId.values) {
            for (final pulse in PulseId.values) {
              yield Assembly(
                body: body,
                top: top,
                side: side,
                hole: hole,
                color: color,
                pulse: pulse,
              );
            }
          }
        }
      }
    }
  }
}
