import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:gizmo_rules/gizmo_rules.dart' hide iconCenter;

import '../layer_animation_scope.dart';
import '../palette_scope.dart';
import 'icon_shapes.dart';

/// Layout cell size as a fraction of roomy/packed estimate (7.5% above prior 0.75).
const double iconPaintScale = 0.80625;

/// Paints one assembly as three shapes, one pixel inside the cell.
///
/// When [appearance] is set, those frozen layers paint instead of materializing
/// [assembly] from the catalog seed.
///
/// [palette] wins when set. Otherwise the surrounding [PaletteScope] is used,
/// and a missing scope paints [warmPalette].
///
/// How much of the cell radius outer ink may use. Uniform per assembly via
/// [snapshotInkRadius]; kept below 1 so icons do not max-fill the widget.
const double inkReachFactor = 0.75;

/// Drop shadow restored from pre–shape icons ([8af3bfa], [93f4842]).
const Color _shadowColor = Color(0x33000000);
const Offset _shadowOffset = Offset(2, 4);
const MaskFilter _shadowBlur = MaskFilter.blur(BlurStyle.normal, 6);

/// When false, icons stay on the first frame and do not schedule a ticker.
/// The running app leaves this on. Layout tests turn it off so
/// [WidgetTester.pumpAndSettle] can finish.
@visibleForTesting
bool playIconLayerAnimation = true;

/// One icon. The layer whose animation is not [IconLayerAnimationType.none]
/// plays that motion. The other two layers stay still.
class IconView extends StatefulWidget {
  const IconView({
    super.key,
    required this.assembly,
    required this.size,
    this.appearance,
    this.visibleLayerCount = iconMaterializedLayerCount,
    this.palette,
    this.animate = true,
  });

  final Assembly assembly;
  final IconSnapshot? appearance;
  final int visibleLayerCount;
  final double size;
  final IconPalette? palette;

  /// When false, paints the first animation frame and does not tick.
  final bool animate;

  @override
  State<IconView> createState() => _IconViewState();
}

class _IconViewState extends State<IconView>
    with SingleTickerProviderStateMixin {
  Ticker? _ticker;
  Duration _elapsed = Duration.zero;
  var _tickerRunning = false;

  bool _wantsTicker(BuildContext context) {
    if (!playIconLayerAnimation || !widget.animate) return false;
    if (!LayerAnimationScope.layerAnimationsEnabled(context)) return false;
    final pool = LayerAnimationScope.maybePool(context);
    final snapshot = widget.appearance ??
        materializeIcon(
          widget.assembly,
          animationPool: pool,
          shimmerDurationMsOverride:
              LayerAnimationScope.maybeShimmerDurationMsOverride(context),
          shimmerPixelBlockSizePool:
              LayerAnimationScope.maybeShimmerPixelBlockSizePool(context),
        );
    return iconSnapshotHasPaintAnimation(
      snapshot,
      enabledPool: pool,
      visibleLayerCount: widget.visibleLayerCount,
    );
  }

  void _syncTicker() {
    final wants = _wantsTicker(context);
    if (wants == _tickerRunning) return;
    _tickerRunning = wants;
    if (wants) {
      _ticker ??= createTicker((elapsed) {
        setState(() => _elapsed = elapsed);
      })..start();
    } else {
      _ticker?.dispose();
      _ticker = null;
      if (_elapsed != Duration.zero) {
        setState(() => _elapsed = Duration.zero);
      }
    }
  }

  @override
  void initState() {
    super.initState();
    IconPainter.preloadShimmerShader();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncTicker();
  }

  @override
  void didUpdateWidget(IconView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.animate == widget.animate &&
        oldWidget.appearance == widget.appearance &&
        oldWidget.assembly == widget.assembly &&
        oldWidget.visibleLayerCount == widget.visibleLayerCount) {
      return;
    }
    _syncTicker();
  }

  @override
  void dispose() {
    _ticker?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = widget.palette ?? PaletteScope.maybeOf(context) ?? warmPalette;
    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: CustomPaint(
        painter: IconPainter(
          widget.assembly,
          colors,
          appearance: widget.appearance,
          visibleLayerCount: widget.visibleLayerCount,
          elapsed: _elapsed,
          animationPool: LayerAnimationScope.maybePool(context),
          shimmerDurationMsOverride:
              LayerAnimationScope.maybeShimmerDurationMsOverride(context),
          shimmerPixelBlockSizePool:
              LayerAnimationScope.maybeShimmerPixelBlockSizePool(context),
        ),
        size: Size.square(widget.size),
      ),
    );
  }
}

class IconPainter extends CustomPainter {
  const IconPainter(
    this.assembly,
    this.palette, {
    this.appearance,
    this.visibleLayerCount = iconMaterializedLayerCount,
    this.elapsed = Duration.zero,
    this.animationPool,
    this.shimmerDurationMsOverride,
    this.shimmerPixelBlockSizePool,
  });

  final Assembly assembly;
  final IconSnapshot? appearance;
  final int visibleLayerCount;
  final IconPalette palette;

  /// Time since this icon started playing its animated layer.
  final Duration elapsed;
  final List<IconLayerAnimationType>? animationPool;
  final int? shimmerDurationMsOverride;
  final List<int>? shimmerPixelBlockSizePool;

  @visibleForTesting
  static int paintCount = 0;

  /// Last [paint] call's clamped [visibleLayerCount] (widget tests).
  @visibleForTesting
  static int? lastPaintedVisibleLayerCount;

  /// Last [paint] call's back-to-front layer indices (widget tests).
  @visibleForTesting
  static List<int>? lastPaintedLayerIndices;

  static ui.FragmentProgram? _shimmerProgram;
  static ui.FragmentShader? _shimmerShader;
  static Future<void>? _shimmerLoad;

  @visibleForTesting
  static ui.FragmentProgram? get shimmerProgram => _shimmerProgram;

  @visibleForTesting
  static ui.FragmentShader? get shimmerShader => _shimmerShader;

  /// Impeller on iOS (simulator and device) can SIGSEGV when many paints share
  /// one [ui.FragmentShader] whose uniforms mutate on the UI thread while the
  /// raster thread builds pipeline hashes for runtime effects.
  static bool get useRuntimeShimmerShader =>
      !kIsWeb && defaultTargetPlatform != TargetPlatform.iOS;

  /// Loads [shimmer.frag] and a single app-wide [ui.FragmentShader] once.
  /// The shader is never disposed while the app runs so Impeller's raster
  /// thread cannot use a released runtime effect (iOS simulator segfault).
  static Future<void> preloadShimmerShader() {
    if (!useRuntimeShimmerShader) return Future<void>.value();
    _shimmerLoad ??= ui.FragmentProgram.fromAsset('shaders/shimmer.frag')
        .then((program) {
          _shimmerProgram = program;
          _shimmerShader ??= program.fragmentShader();
        })
        .catchError((Object _, StackTrace __) {});
    return _shimmerLoad!;
  }

  @visibleForTesting
  static void clearShimmerShaderForTest() {
    _shimmerShader?.dispose();
    _shimmerShader = null;
    _shimmerProgram = null;
    _shimmerLoad = null;
  }

  @override
  void paint(Canvas canvas, Size size) {
    paintCount += 1;
    final side = size.shortestSide;
    final reach = (side / 2 - 1) * inkReachFactor;
    final pool = animationPool;
    final snapshot = appearance ??
        materializeIcon(
          assembly,
          animationPool: pool,
          shimmerDurationMsOverride: shimmerDurationMsOverride,
          shimmerPixelBlockSizePool: shimmerPixelBlockSizePool,
        );
    final layerCount = clampVisibleIconLayerCount(visibleLayerCount);
    final layerIndices = iconVisibleLayerIndices(layerCount);
    lastPaintedVisibleLayerCount = layerCount;
    lastPaintedLayerIndices = layerIndices;
    final ink = snapshotInkRadius(snapshot, visibleLayerCount: layerCount);
    final scale = reach <= 0 ? side / 100 : reach / ink;
    canvas.save();
    canvas.translate(side / 2, side / 2);
    canvas.scale(scale);
    canvas.translate(-iconCenter.dx, -iconCenter.dy);
    final shadowShift = Offset(_shadowOffset.dx / scale, _shadowOffset.dy / scale);
    for (final i in layerIndices) {
      _drawLayer(
        canvas,
        snapshot.layers[i],
        scale,
        shadowShift,
        layerIndex: i,
        snapshotLayers: snapshot.layers,
        layerIndices: layerIndices,
        shadow: true,
      );
    }
    for (final i in layerIndices) {
      _drawLayer(
        canvas,
        snapshot.layers[i],
        scale,
        shadowShift,
        layerIndex: i,
        snapshotLayers: snapshot.layers,
        layerIndices: layerIndices,
        shadow: false,
      );
    }
    canvas.restore();
  }

  void _drawLayer(
    Canvas canvas,
    IconShape shape,
    double scale,
    Offset shadowShift, {
    required int layerIndex,
    required List<IconShape> snapshotLayers,
    required List<int> layerIndices,
    required bool shadow,
  }) {
    final animEnabled = layerAnimationEnabledForPaint(
      shape.animation.type,
      animationPool,
    );
    final isShimmer =
        animEnabled && shape.animation.type == IconLayerAnimationType.shimmer;
    final isR2 = animEnabled && shape.animation.type == IconLayerAnimationType.r2;
    final animation = animEnabled
        ? layerAnimationForPaint(
            shape.animation,
            shimmerDurationMsOverride: shimmerDurationMsOverride,
          )
        : IconLayerAnimationDescriptor.none;
    final motion = isShimmer
        ? LayerMotion.still
        : animEnabled
            ? layerMotion(animation, elapsed)
            : LayerMotion.still;
    final useFragmentShimmer =
        useRuntimeShimmerShader && !shadow && isShimmer && _shimmerShader != null;
    final useFauxShimmer = !useRuntimeShimmerShader && !shadow && isShimmer;
    canvas.save();
    if (animEnabled && !isShimmer && !isR2) {
      canvas.translate(motion.slide.dx, motion.slide.dy);
      canvas.rotate(motion.turns * 2 * math.pi);
      canvas.scale(motion.scaleX, motion.scaleY);
    }
    final path = motion.drawFraction == null
        ? shapePath(shape)
        : _drawnPath(shapePath(shape), motion.drawFraction!);
    final drawPath = shadow ? path.shift(shadowShift) : path;
    final frontFillOccluders = [
      for (final j in layerIndices)
        if (j > layerIndex) snapshotLayers[j],
    ];
    final shimmerInkMaskPath = shadow
        ? drawPath
        : _shimmerInkMaskPath(shape, drawPath, frontFillOccluders);
    if (shadow) {
      canvas.drawPath(drawPath, _shadowPaint(shape, scale, motion));
    } else if (useFragmentShimmer) {
      canvas.drawPath(drawPath, _paint(shape, scale, LayerMotion.still));
      canvas.drawPath(
        shimmerInkMaskPath,
        _shimmerPaint(shape, scale, animation),
      );
    } else if (useFauxShimmer) {
      canvas.drawPath(drawPath, _paint(shape, scale, LayerMotion.still));
      _drawFauxShimmerGrid(
        canvas,
        shimmerInkMaskPath,
        shape,
        scale,
        animation,
        overlayOnBase: true,
      );
    } else if (isR2) {
      _drawR2TwinkleGrid(
        canvas,
        shimmerInkMaskPath,
        shape,
        scale,
        layerIndex: layerIndex,
      );
    } else {
      canvas.drawPath(drawPath, _paint(shape, scale, motion));
    }
    canvas.restore();
  }

  Path _shimmerInkMaskPath(
    IconShape shape,
    Path drawPath,
    List<IconShape> frontFillLayers,
  ) {
    if (shape.paint != IconPaint.fill ||
        LayerMotion.still.drawFraction != null) {
      return drawPath;
    }
    final holes = [
      for (final front in frontFillLayers)
        if (front.paint == IconPaint.fill) front,
    ];
    if (holes.isEmpty) return drawPath;
    return iconLayerVisibleFillPath(shape, holes);
  }

  Color _ink(IconShape shape, LayerMotion motion) {
    final useWarmR2 = shape.animation.type == IconLayerAnimationType.r2 &&
        layerAnimationEnabledForPaint(IconLayerAnimationType.r2, animationPool);
    final inkPalette = useWarmR2 ? warmPalette : palette;
    final base = Color(inkPalette.values[shape.color]!);
    final cycled = Color.lerp(base, const Color(0xFFFFFFFF), motion.whiten)!;
    return cycled.withValues(alpha: cycled.a * motion.opacity);
  }

  Paint _shadowPaint(IconShape shape, double scale, LayerMotion motion) {
    final paint = Paint()
      ..isAntiAlias = true
      ..color = _shadowColor.withValues(alpha: _shadowColor.a * motion.opacity)
      ..maskFilter = motion.blurSigma > 0
          ? MaskFilter.blur(BlurStyle.normal, motion.blurSigma)
          : _shadowBlur;
    if (shape.paint == IconPaint.fill && motion.drawFraction == null) {
      paint.style = PaintingStyle.fill;
      return paint;
    }
    return paint
      ..style = PaintingStyle.stroke
      ..strokeWidth = _strokeWidth(shape, scale)
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
  }

  /// Per-pixel R2 twinkle: warm base dimmed by a shared 3s sine per cell phase.
  ///
  /// Outer-edge and stroke-band cells use partial alpha (no static underpaint).
  void _drawR2TwinkleGrid(
    Canvas canvas,
    Path inkMaskPath,
    IconShape shape,
    double scale, {
    required int layerIndex,
  }) {
    final outerPath = shapePath(shape);
    final bounds = outerPath.getBounds();
    final base = _ink(shape, LayerMotion.still);
    final baseArgb = base.toARGB32();
    final w = bounds.width <= 0 ? 100.0 : bounds.width;
    final h = bounds.height <= 0 ? 100.0 : bounds.height;
    const block = 1.0;
    final cols = (w / block).ceil();
    final rows = (h / block).ceil();
    final cellPaint = Paint();
    final left = bounds.left;
    final top = bounds.top;
    final seed = iconAssemblyLayerSeed(assembly, layerIndex);
    final fillMask =
        shape.paint == IconPaint.fill && LayerMotion.still.drawFraction == null;
    final strokeHalf = fillMask ? 0.0 : _strokeWidth(shape, scale) / 2;
    for (var row = 0; row < rows; row++) {
      for (var col = 0; col < cols; col++) {
        final lx = col * block;
        final ly = row * block;
        final rw = math.min(block, w - lx);
        final rh = math.min(block, h - ly);
        if (rw <= 0 || rh <= 0) continue;
        final rect = Rect.fromLTWH(left + lx, top + ly, rw, rh);
        final coverage = r2TwinkleCellCoverage(
          inkMaskPath: inkMaskPath,
          outerPath: outerPath,
          rect: rect,
          fillMask: fillMask,
          strokeHalf: strokeHalf,
        );
        if (coverage <= 0) continue;
        final phase = r2TwinklePhaseOffset(seed, layerIndex, col, row);
        final twinkle = Color(r2TwinkleArgb(baseArgb, elapsed, phase));
        cellPaint.isAntiAlias = coverage < 1.0;
        cellPaint.color = twinkle.withValues(alpha: twinkle.a * coverage);
        canvas.drawRect(rect, cellPaint);
      }
    }
  }

  /// Impeller-safe shimmer: block grid sampled like [shimmer.frag] (no [FragmentShader]).
  void _drawFauxShimmerGrid(
    Canvas canvas,
    Path inkMaskPath,
    IconShape shape,
    double scale,
    IconLayerAnimationDescriptor animation, {
    bool overlayOnBase = false,
  }) {
    // Wave UVs use the painted layer's outer contour (matches [shimmer.frag]).
    final bounds = shapePath(shape).getBounds();
    final p = shape.animation.shimmer;
    final base = _ink(shape, LayerMotion.still);
    final w = bounds.width <= 0 ? 100.0 : bounds.width;
    final h = bounds.height <= 0 ? 100.0 : bounds.height;
    final time = _shimmerTime(animation);
    final block = math.max(
      normalizeShimmerPixelBlockSizeForRender(p.pixelBlockSize).toDouble(),
      1.0,
    );
    final cols = (w / block).ceil();
    final rows = (h / block).ceil();
    final cellPaint = Paint()..isAntiAlias = true;
    final left = bounds.left;
    final top = bounds.top;
    final fillMask =
        shape.paint == IconPaint.fill && LayerMotion.still.drawFraction == null;
    final strokeHalf = fillMask ? 0.0 : _strokeWidth(shape, scale) / 2;
    for (var row = 0; row < rows; row++) {
      for (var col = 0; col < cols; col++) {
        final lx = col * block;
        final ly = row * block;
        final rw = math.min(block, w - lx);
        final rh = math.min(block, h - ly);
        if (rw <= 0 || rh <= 0) continue;
        final rect = Rect.fromLTWH(left + lx, top + ly, rw, rh);
        if (!fauxShimmerCellReceivesInk(
          inkMaskPath: inkMaskPath,
          rect: rect,
          fillMask: fillMask,
          strokeHalf: strokeHalf,
        )) {
          continue;
        }
        final color = fauxShimmerColorAt(
          params: p,
          base: base,
          localX: lx + rw / 2,
          localY: ly + rh / 2,
          width: w,
          height: h,
          timeRadians: time,
        );
        if (overlayOnBase && color.a <= 0) continue;
        cellPaint.color = color;
        canvas.drawRect(rect, cellPaint);
      }
    }
  }

  double _shimmerTime(IconLayerAnimationDescriptor animation) =>
      _easedCycle(animation, elapsed) * 2 * math.pi;

  Paint _shimmerPaint(
    IconShape shape,
    double scale,
    IconLayerAnimationDescriptor animation,
  ) {
    final bounds = shapePath(shape).getBounds();
    final shader = _shimmerShader!;
    final p = shape.animation.shimmer;
    final time = _shimmerTime(animation);
    _setShimmerUniforms(
      shader,
      bounds: bounds,
      base: _ink(shape, LayerMotion.still),
      time: time,
      params: p,
    );
    final paint = Paint()
      ..isAntiAlias = true
      ..shader = shader;
    if (shape.paint == IconPaint.fill && LayerMotion.still.drawFraction == null) {
      paint.style = PaintingStyle.fill;
      return paint;
    }
    return paint
      ..style = PaintingStyle.stroke
      ..strokeWidth = _strokeWidth(shape, scale)
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
  }

  void _setShimmerUniforms(
    ui.FragmentShader shader, {
    required Rect bounds,
    required Color base,
    required double time,
    required ShimmerAnimationParams params,
  }) {
    final w = bounds.width <= 0 ? 100.0 : bounds.width;
    final h = bounds.height <= 0 ? 100.0 : bounds.height;
    var i = 0;
    shader.setFloat(i++, w);
    shader.setFloat(i++, h);
    shader.setFloat(i++, time);
    shader.setFloat(i++, base.r);
    shader.setFloat(i++, base.g);
    shader.setFloat(i++, base.b);
    shader.setFloat(i++, base.a);
    shader.setFloat(i++, params.stopCount.toDouble());
    for (var c = 0; c < ShimmerAnimationParams.shimmerStopSlotCount; c++) {
      final color = Color(params.stopColors[c] & 0xFFFFFFFF);
      shader.setFloat(i++, color.r);
      shader.setFloat(i++, color.g);
      shader.setFloat(i++, color.b);
      shader.setFloat(i++, color.a);
    }
    shader.setFloat(i++, params.phaseOffsetScale);
    shader.setFloat(i++, params.periodJitterDepth);
    shader.setFloat(i++, params.brightnessSwingAmplitude);
    shader.setFloat(i++, params.stepVsBlend ? 1 : 0);
    shader.setFloat(i++, params.blendSharpness);
    shader.setFloat(i++, params.stepCount.toDouble());
    shader.setFloat(i++, params.spatialGrainFrequency);
    shader.setFloat(i++, params.coverageThreshold);
    shader.setFloat(i++, params.directionalBiasAngle);
    shader.setFloat(i++, params.directionalBiasWeight);
    shader.setFloat(i++, params.saturationMixCap);
    shader.setFloat(i++, params.whitenMixCap);
    shader.setFloat(i++, params.instanceSeed.toDouble());
    shader.setFloat(
      i++,
      normalizeShimmerPixelBlockSizeForRender(params.pixelBlockSize).toDouble(),
    );
  }

  Paint _paint(IconShape shape, double scale, LayerMotion motion) {
    final paint = Paint()
      ..isAntiAlias = true
      ..color = _ink(shape, motion);
    if (motion.blurSigma > 0) {
      paint.maskFilter = MaskFilter.blur(BlurStyle.normal, motion.blurSigma);
    }
    if (shape.paint == IconPaint.fill && motion.drawFraction == null) {
      paint.style = PaintingStyle.fill;
      return paint;
    }
    return paint
      ..style = PaintingStyle.stroke
      ..strokeWidth = _strokeWidth(shape, scale)
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
  }

  double _strokeWidth(IconShape shape, double scale) {
    final thickness = shape.paint == IconPaint.stroke ? shape.thickness : 2.4;
    return thickness * scale;
  }

  @override
  bool shouldRepaint(IconPainter oldDelegate) {
    final changed = oldDelegate.assembly != assembly ||
        oldDelegate.appearance != appearance ||
        oldDelegate.visibleLayerCount != visibleLayerCount ||
        oldDelegate.palette != palette ||
        oldDelegate.shimmerDurationMsOverride != shimmerDurationMsOverride ||
        !_typeListEq(oldDelegate.animationPool, animationPool) ||
        !_intListEq(
          oldDelegate.shimmerPixelBlockSizePool,
          shimmerPixelBlockSizePool,
        );
    if (changed) return true;
    if (!paintsWithElapsedMotion(this)) return false;
    return oldDelegate.elapsed != elapsed;
  }

  @visibleForTesting
  static bool paintsWithElapsedMotion(IconPainter delegate) {
    if (!layerAnimationsEnabledForUser(delegate.animationPool)) return false;
    final snapshot = delegate.appearance ??
        materializeIcon(
          delegate.assembly,
          animationPool: delegate.animationPool,
          shimmerDurationMsOverride: delegate.shimmerDurationMsOverride,
          shimmerPixelBlockSizePool: delegate.shimmerPixelBlockSizePool,
        );
    return iconSnapshotHasPaintAnimation(
      snapshot,
      enabledPool: delegate.animationPool,
      visibleLayerCount: delegate.visibleLayerCount,
    );
  }

  static bool _intListEq(List<int>? a, List<int>? b) {
    if (identical(a, b)) return true;
    if (a == null || b == null) return a == b;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  static bool _typeListEq(
    List<IconLayerAnimationType>? a,
    List<IconLayerAnimationType>? b,
  ) {
    if (identical(a, b)) return true;
    if (a == null || b == null) return a == b;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

/// How far [animation] has moved at [elapsed]. A still layer is the identity.
LayerMotion layerMotion(IconLayerAnimationDescriptor animation, Duration elapsed) {
  if (!animation.isAnimated) return LayerMotion.still;
  final t = _easedCycle(animation, elapsed);
  final wave = math.sin(t * 2 * math.pi);
  switch (animation.type) {
    case IconLayerAnimationType.none:
      return LayerMotion.still;
    case IconLayerAnimationType.pulse:
      final scale = 0.78 + 0.34 * (0.5 + 0.5 * wave);
      return LayerMotion.still.copyWith(scaleX: scale, scaleY: scale);
    case IconLayerAnimationType.rotate:
      return LayerMotion.still.copyWith(turns: t);
    case IconLayerAnimationType.fadeIn:
      return LayerMotion.still.copyWith(opacity: t);
    case IconLayerAnimationType.fadeOut:
      return LayerMotion.still.copyWith(opacity: 1 - t);
    case IconLayerAnimationType.scaleUp:
      final scale = 0.35 + 0.65 * t;
      return LayerMotion.still.copyWith(scaleX: scale, scaleY: scale);
    case IconLayerAnimationType.scaleDown:
      final scale = 1 - 0.65 * t;
      return LayerMotion.still.copyWith(scaleX: scale, scaleY: scale);
    case IconLayerAnimationType.slide:
      final magnitude = 14 * wave;
      final angle = animation.slideOffsetAngleRadians;
      return LayerMotion.still.copyWith(
        slide: Offset(
          magnitude * math.cos(angle),
          magnitude * math.sin(angle),
        ),
      );
    case IconLayerAnimationType.wobble:
      return LayerMotion.still.copyWith(turns: 0.08 * wave);
    case IconLayerAnimationType.flip:
      return LayerMotion.still.copyWith(scaleX: math.cos(t * 2 * math.pi));
    case IconLayerAnimationType.colorCycle:
      return LayerMotion.still.copyWith(whiten: 0.55 * (0.5 + 0.5 * wave));
    case IconLayerAnimationType.blurIn:
      return LayerMotion.still.copyWith(blurSigma: 10 * (1 - t));
    case IconLayerAnimationType.drawOnStroke:
      return LayerMotion.still.copyWith(drawFraction: t);
    case IconLayerAnimationType.shimmer:
    case IconLayerAnimationType.r2:
      return LayerMotion.still;
  }
}

double _easedCycle(IconLayerAnimationDescriptor animation, Duration elapsed) {
  final durationMs = animation.durationMs <= 0 ? 800 : animation.durationMs;
  final raw = (elapsed.inMilliseconds % durationMs) / durationMs;
  switch (animation.easing) {
    case IconLayerAnimationEasing.linear:
      return raw;
    case IconLayerAnimationEasing.easeIn:
      return Curves.easeIn.transform(raw);
    case IconLayerAnimationEasing.easeOut:
      return Curves.easeOut.transform(raw);
    case IconLayerAnimationEasing.easeInOut:
      return Curves.easeInOut.transform(raw);
  }
}

Path _drawnPath(Path source, double fraction) {
  final t = fraction.clamp(0.0, 1.0);
  final out = Path();
  for (final metric in source.computeMetrics()) {
    final end = metric.length * t;
    if (end <= 0) continue;
    out.addPath(metric.extractPath(0, end), Offset.zero);
  }
  return out;
}

class LayerMotion {
  const LayerMotion({
    this.opacity = 1,
    this.scaleX = 1,
    this.scaleY = 1,
    this.turns = 0,
    this.slide = Offset.zero,
    this.whiten = 0,
    this.blurSigma = 0,
    this.drawFraction,
  });

  static const still = LayerMotion();

  final double opacity;
  final double scaleX;
  final double scaleY;
  final double turns;
  final Offset slide;
  final double whiten;
  final double blurSigma;
  final double? drawFraction;

  bool get moves =>
      opacity != 1 ||
      scaleX != 1 ||
      scaleY != 1 ||
      turns != 0 ||
      slide != Offset.zero ||
      whiten != 0 ||
      blurSigma != 0 ||
      drawFraction != null;

  LayerMotion copyWith({
    double? opacity,
    double? scaleX,
    double? scaleY,
    double? turns,
    Offset? slide,
    double? whiten,
    double? blurSigma,
    double? drawFraction,
  }) {
    return LayerMotion(
      opacity: opacity ?? this.opacity,
      scaleX: scaleX ?? this.scaleX,
      scaleY: scaleY ?? this.scaleY,
      turns: turns ?? this.turns,
      slide: slide ?? this.slide,
      whiten: whiten ?? this.whiten,
      blurSigma: blurSigma ?? this.blurSigma,
      drawFraction: drawFraction ?? this.drawFraction,
    );
  }
}

double _shimmerHash21(double x, double y) {
  var p3x = _shimmerFract(x * 0.1031);
  var p3y = _shimmerFract(y * 0.1031);
  var p3z = _shimmerFract(x * 0.1031);
  final dot = p3x * (p3y + 33.33) + p3y * (p3z + 33.33) + p3z * (p3x + 33.33);
  p3x += dot;
  p3y += dot;
  p3z += dot;
  return _shimmerFract((p3x + p3y) * p3z);
}

double _shimmerFract(double v) => v - v.floorToDouble();

const List<Offset> _fauxShimmerCellSampleOffsets = [
  Offset(0.5, 0.5),
  Offset(0, 0),
  Offset(1, 0),
  Offset(0, 1),
  Offset(1, 1),
];

/// Ink coverage for one R2 twinkle cell in [0, 1] (0 = skip).
///
/// Fill: full interior (5/5 ink samples). Sloped outer edges use partial ink
/// sample coverage when a corner lies outside [outerPath]. Inner hole straddle
/// cells (all samples inside [outerPath] but not all in ink) stay 0.
@visibleForTesting
double r2TwinkleCellCoverage({
  required Path inkMaskPath,
  required Path outerPath,
  required Rect rect,
  required bool fillMask,
  required double strokeHalf,
}) {
  if (fillMask) {
    var inkInside = 0;
    var anyOutsideOuter = false;
    for (final frac in _fauxShimmerCellSampleOffsets) {
      final point = Offset(
        rect.left + rect.width * frac.dx,
        rect.top + rect.height * frac.dy,
      );
      if (!outerPath.contains(point)) anyOutsideOuter = true;
      if (inkMaskPath.contains(point)) inkInside++;
    }
    if (inkInside == 0) return 0;
    if (inkInside == _fauxShimmerCellSampleOffsets.length) return 1;
    if (!anyOutsideOuter) return 0;
    return inkInside / _fauxShimmerCellSampleOffsets.length;
  }
  return r2TwinkleStrokeCellCoverage(inkMaskPath, rect, strokeHalf);
}

@visibleForTesting
double r2TwinkleStrokeCellCoverage(
  Path path,
  Rect rect,
  double strokeHalf,
) {
  if (strokeHalf <= 0) return 0;
  var best = 0.0;
  for (final point in [
    rect.center,
    rect.topLeft,
    rect.topRight,
    rect.bottomLeft,
    rect.bottomRight,
  ]) {
    final distance = _distanceToPath(path, point);
    if (distance <= strokeHalf) {
      final coverage = 1.0 - distance / strokeHalf;
      if (coverage > best) best = coverage;
    }
  }
  return best;
}

/// True when [rect] should receive faux shimmer where base ink for the layer
/// would paint (respects even-odd holes and stroke distance).
@visibleForTesting
bool fauxShimmerCellReceivesInk({
  required Path inkMaskPath,
  required Rect rect,
  required bool fillMask,
  required double strokeHalf,
}) {
  if (fillMask) {
    // Every sample must lie inside ink (even-odd holes, no bbox-corner bleed).
    for (final frac in _fauxShimmerCellSampleOffsets) {
      final point = Offset(
        rect.left + rect.width * frac.dx,
        rect.top + rect.height * frac.dy,
      );
      if (!inkMaskPath.contains(point)) return false;
    }
    return true;
  }
  return fauxShimmerCellTouchesStroke(inkMaskPath, rect, strokeHalf);
}

/// True when [rect] should receive faux shimmer on a stroked layer.
@visibleForTesting
bool fauxShimmerCellTouchesStroke(Path path, Rect rect, double strokeHalf) {
  if (strokeHalf <= 0) return false;
  for (final point in [
    rect.center,
    rect.topLeft,
    rect.topRight,
    rect.bottomLeft,
    rect.bottomRight,
  ]) {
    if (_distanceToPath(path, point) <= strokeHalf) return true;
  }
  return false;
}

double _distanceToPath(Path path, Offset point) {
  var minDistance = double.infinity;
  for (final metric in path.computeMetrics()) {
    final length = metric.length;
    if (length <= 0) continue;
    const step = 2.0;
    for (var d = 0.0; d <= length; d += step) {
      final tangent = metric.getTangentForOffset(d);
      if (tangent == null) continue;
      final distance = (tangent.position - point).distance;
      if (distance < minDistance) minDistance = distance;
    }
  }
  return minDistance;
}

/// iOS faux path and tests — matches [shimmer.frag] block sampling and [uTime].
@visibleForTesting
Color fauxShimmerColorAt({
  required ShimmerAnimationParams params,
  required Color base,
  required double localX,
  required double localY,
  required double width,
  required double height,
  required double timeRadians,
}) {
  final block = math.max(
    normalizeShimmerPixelBlockSizeForRender(params.pixelBlockSize).toDouble(),
    1.0,
  );
  final double sampleX;
  final double sampleY;
  if (block <= 1.0) {
    sampleX = localX;
    sampleY = localY;
  } else {
    sampleX = (localX / block).floorToDouble() * block + block * 0.5;
    sampleY = (localY / block).floorToDouble() * block + block * 0.5;
  }
  final w = math.max(width, 1.0);
  final h = math.max(height, 1.0);
  final uvX = sampleX / w;
  final uvY = sampleY / h;
  final centeredX = (uvX - 0.5) * 2.0;
  final centeredY = (uvY - 0.5) * 2.0;
  final ang = params.directionalBiasAngle * 2 * math.pi;
  final bx = math.cos(ang) * params.directionalBiasWeight;
  final by = math.sin(ang) * params.directionalBiasWeight + 1.0;
  final invLen = 1.0 / math.sqrt(bx * bx + by * by);
  final along = centeredX * (bx * invLen) + centeredY * (by * invLen);
  final grainFreq = params.spatialGrainFrequency * 120.0 + 1.0;
  final grain = _shimmerHash21(
    uvX * grainFreq + params.instanceSeed * 0.001,
    uvY * grainFreq + timeRadians * 0.1,
  );
  final jitter = params.periodJitterDepth * (grain - 0.5);
  final phase =
      timeRadians + params.phaseOffsetScale * 2 * math.pi + jitter;
  final wave = math.sin(along * (params.stepCount + 2) + phase);
  final band = 0.5 + 0.5 * wave;
  final cover =
      (band + grain * 0.5) >= params.coverageThreshold ? 1.0 : 0.0;
  return _fauxShimmerColorFromBand(base, params, band, cover: cover);
}

Color _fauxShimmerColorFromBand(
  Color base,
  ShimmerAnimationParams params,
  double band, {
  required double cover,
}) {
  final n = (params.stopCount.abs() + 1).toDouble().clamp(1.0, 4.0);
  final idx = band.clamp(0.0, 1.0) * n;
  var i0 =
      idx.floor().clamp(0, ShimmerAnimationParams.shimmerStopSlotCount - 1);
  var i1 = (i0 + 1).clamp(0, ShimmerAnimationParams.shimmerStopSlotCount - 1);
  var f = idx - i0;
  if (params.stepVsBlend) {
    f = f >= 0.5 ? 1.0 : 0.0;
  } else {
    f = math.pow(f, 1.0 / math.max(params.blendSharpness, 0.0001)).toDouble();
  }
  final c0 = Color(params.stopColors[i0] & 0xFFFFFFFF);
  final c1 = Color(params.stopColors[i1] & 0xFFFFFFFF);
  final stopMix = Color.lerp(c0, c1, f)!;
  final lum = stopMix.r * 0.299 + stopMix.g * 0.587 + stopMix.b * 0.114;
  final gray = Color.fromARGB(
    255,
    (lum * 255).round(),
    (lum * 255).round(),
    (lum * 255).round(),
  );
  var tinted =
      Color.lerp(base, gray, params.saturationMixCap.clamp(0.0, 1.0))!;
  var lit = Color.lerp(
    tinted,
    const Color(0xFFFFFFFF),
    (params.whitenMixCap * band).clamp(0.0, 1.0),
  )!;
  final bright = 1.0 + params.brightnessSwingAmplitude * (band - 0.5);
  lit = lit.withValues(
    alpha: lit.a,
    red: (lit.r * bright).clamp(0.0, 1.0),
    green: (lit.g * bright).clamp(0.0, 1.0),
    blue: (lit.b * bright).clamp(0.0, 1.0),
  );
  return lit.withValues(alpha: base.a * cover);
}
