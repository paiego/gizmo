import 'dart:math' as math;
import 'dart:ui' as ui;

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

/// Upper bound on idle [ui.FragmentShader] instances kept after gallery scroll.
const int _maxPooledShimmerShaders = 64;

/// Hands out one shimmer [ui.FragmentShader] per [IconView] and returns it only
/// after Impeller's raster thread is done with the last frame that recorded it.
class _ShimmerShaderPool {
  static final List<ui.FragmentShader> _idle = [];

  static ui.FragmentShader? acquire(ui.FragmentProgram? program) {
    if (program == null) return null;
    if (_idle.isNotEmpty) return _idle.removeLast();
    return program.fragmentShader();
  }

  static void release(ui.FragmentShader shader) {
    _deferAfterRaster(() {
      if (_idle.length < _maxPooledShimmerShaders) {
        _idle.add(shader);
      } else {
        shader.dispose();
      }
    });
  }

  @visibleForTesting
  static void clearForTest() {
    for (final shader in _idle) {
      shader.dispose();
    }
    _idle.clear();
  }
}

/// Waits two frames so work queued on `io.flutter.*.raster` can finish using a
/// recorded runtime effect before its [ui.FragmentShader] is disposed or reused.
void _deferAfterRaster(VoidCallback callback) {
  SchedulerBinding.instance.addPostFrameCallback((_) {
    SchedulerBinding.instance.addPostFrameCallback((_) {
      callback();
    });
  });
}

/// One icon. The layer whose animation is not [IconLayerAnimationType.none]
/// plays that motion. The other two layers stay still.
class IconView extends StatefulWidget {
  const IconView({
    super.key,
    required this.assembly,
    required this.size,
    this.appearance,
    this.palette,
    this.animate = true,
  });

  final Assembly assembly;
  final IconSnapshot? appearance;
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
  ui.FragmentShader? _shimmerShader;

  bool get _shouldAnimate => playIconLayerAnimation && widget.animate;

  @override
  void initState() {
    super.initState();
    IconPainter.preloadShimmerShader().then((_) {
      final shader = _ShimmerShaderPool.acquire(IconPainter.shimmerProgram);
      if (!mounted) {
        if (shader != null) _ShimmerShaderPool.release(shader);
        return;
      }
      _shimmerShader ??= shader;
      setState(() {});
    });
    if (!_shouldAnimate) return;
    _ticker = createTicker((elapsed) {
      setState(() => _elapsed = elapsed);
    })..start();
  }

  @override
  void didUpdateWidget(IconView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.animate == widget.animate) return;
    if (_shouldAnimate) {
      _ticker ??= createTicker((elapsed) {
        setState(() => _elapsed = elapsed);
      })..start();
    } else {
      _ticker?.dispose();
      _ticker = null;
      _elapsed = Duration.zero;
    }
  }

  @override
  void dispose() {
    _ticker?.dispose();
    final shader = _shimmerShader;
    _shimmerShader = null;
    if (shader != null) {
      _ShimmerShaderPool.release(shader);
    }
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
          elapsed: _elapsed,
          animationPool: LayerAnimationScope.maybePool(context),
          shimmerDurationMsOverride:
              LayerAnimationScope.maybeShimmerDurationMsOverride(context),
          shimmerPixelBlockSizePool:
              LayerAnimationScope.maybeShimmerPixelBlockSizePool(context),
          shimmerShader: _shimmerShader,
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
    this.elapsed = Duration.zero,
    this.animationPool,
    this.shimmerDurationMsOverride,
    this.shimmerPixelBlockSizePool,
    this.shimmerShader,
  });

  final Assembly assembly;
  final IconSnapshot? appearance;
  final IconPalette palette;

  /// Time since this icon started playing its animated layer.
  final Duration elapsed;
  final List<IconLayerAnimationType>? animationPool;
  final int? shimmerDurationMsOverride;
  final List<int>? shimmerPixelBlockSizePool;
  final ui.FragmentShader? shimmerShader;

  @visibleForTesting
  static int paintCount = 0;

  static ui.FragmentProgram? _shimmerProgram;
  static Future<void>? _shimmerLoad;

  @visibleForTesting
  static ui.FragmentProgram? get shimmerProgram => _shimmerProgram;

  /// Loads [shimmer.frag] once; safe to call from tests before pumping frames.
  static Future<void> preloadShimmerShader() {
    _shimmerLoad ??= ui.FragmentProgram.fromAsset('shaders/shimmer.frag')
        .then((program) => _shimmerProgram = program)
        .catchError((Object _, StackTrace __) {});
    return _shimmerLoad!;
  }

  @visibleForTesting
  static void clearShimmerShaderPoolForTest() =>
      _ShimmerShaderPool.clearForTest();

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
    final ink = snapshotInkRadius(snapshot);
    final scale = reach <= 0 ? side / 100 : reach / ink;
    canvas.save();
    canvas.translate(side / 2, side / 2);
    canvas.scale(scale);
    canvas.translate(-iconCenter.dx, -iconCenter.dy);
    final shadowShift = Offset(_shadowOffset.dx / scale, _shadowOffset.dy / scale);
    for (final shape in snapshot.layers) {
      _drawLayer(canvas, shape, scale, shadowShift, shadow: true);
    }
    for (final shape in snapshot.layers) {
      _drawLayer(canvas, shape, scale, shadowShift, shadow: false);
    }
    canvas.restore();
  }

  void _drawLayer(
    Canvas canvas,
    IconShape shape,
    double scale,
    Offset shadowShift, {
    required bool shadow,
  }) {
    final isShimmer = shape.animation.type == IconLayerAnimationType.shimmer;
    final animation = layerAnimationForPaint(
      shape.animation,
      shimmerDurationMsOverride: shimmerDurationMsOverride,
    );
    final motion =
        isShimmer ? LayerMotion.still : layerMotion(animation, elapsed);
    final useShimmer = !shadow && isShimmer && shimmerShader != null;
    canvas.save();
    if (!isShimmer) {
      canvas.translate(motion.slide.dx, motion.slide.dy);
      canvas.rotate(motion.turns * 2 * math.pi);
      canvas.scale(motion.scaleX, motion.scaleY);
    }
    final path = motion.drawFraction == null
        ? shapePath(shape)
        : _drawnPath(shapePath(shape), motion.drawFraction!);
    final paint = shadow
        ? _shadowPaint(shape, scale, motion)
        : useShimmer
            ? _shimmerPaint(shape, scale, animation)
            : _paint(shape, scale, motion);
    canvas.drawPath(shadow ? path.shift(shadowShift) : path, paint);
    canvas.restore();
  }

  Color _ink(IconShape shape, LayerMotion motion) {
    final base = Color(palette.values[shape.color]!);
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

  Paint _shimmerPaint(
    IconShape shape,
    double scale,
    IconLayerAnimationDescriptor animation,
  ) {
    final bounds = shapePath(shape).getBounds();
    final shader = shimmerShader!;
    final p = shape.animation.shimmer;
    final cycleT = _easedCycle(animation, elapsed);
    final time = cycleT * 2 * math.pi;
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
  bool shouldRepaint(IconPainter oldDelegate) =>
      oldDelegate.assembly != assembly ||
      oldDelegate.appearance != appearance ||
      oldDelegate.palette != palette ||
      oldDelegate.elapsed != elapsed ||
      oldDelegate.shimmerDurationMsOverride != shimmerDurationMsOverride ||
      !_intListEq(
        oldDelegate.shimmerPixelBlockSizePool,
        shimmerPixelBlockSizePool,
      );

  static bool _intListEq(List<int>? a, List<int>? b) {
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
