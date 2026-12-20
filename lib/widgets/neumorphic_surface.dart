import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Lighting parameters for [NeumorphicSurface].
///
/// Every layer is independently configurable so the surface can be tuned
/// against a reference image without touching the painter.
@immutable
class NeumorphicLighting {
  /// Base colour of the surface. Must match the parent background exactly —
  /// neumorphism has no visible card edge, only shading.
  final Color surface;

  final double radius;

  /// Adds a ±1–2 level grain to the surface. Real neumorphic renders (and the
  /// reference image) are never a perfectly flat fill — compression and
  /// dithering leave faint per-pixel variation.
  final bool grain;

  // 1. Ambient occlusion — the faint contact shadow under everything.
  final Color ambientColor;
  final Offset ambientOffset;
  final double ambientSigma;

  // 2. Directional cast shadow — depth towards the lower-right.
  final Color castColor;
  final Offset castOffset;
  final double castSigma;

  // 3. Outer light highlight — the lit rim on the upper-left.
  final Color outerLightColor;
  final Offset outerLightOffset;
  final double outerLightSigma;

  // 5. Inner bevel highlight — inset light along the upper/left inner edge.
  final Color innerLightColor;
  final Offset innerLightOffset;
  final double innerLightSigma;

  // 6. Inner bevel shading — inset dark along the lower/right inner edge.
  final Color innerDarkColor;
  final Offset innerDarkOffset;
  final double innerDarkSigma;

  const NeumorphicLighting({
    this.surface = const Color(0xFFF2F2F2),
    this.radius = 16,
    this.grain = true,
    // 1. ambient occlusion — black 5%
    this.ambientColor = const Color(0x07000000),
    this.ambientOffset = const Offset(0, 3),
    this.ambientSigma = 6.5,
    // 2. directional cast — black 16%
    this.castColor = const Color(0x1B000000),
    this.castOffset = const Offset(4, 4),
    this.castSigma = 3.9,
    // 3. outer light — white 65%
    this.outerLightColor = const Color(0x57FFFFFF),
    this.outerLightOffset = const Offset(-2, -2),
    this.outerLightSigma = 3.9,
    // 5. inner bevel highlight — white 85%
    this.innerLightColor = const Color(0x79FFFFFF),
    this.innerLightOffset = const Offset(3.0, 3.0),
    this.innerLightSigma = 1.95,
    // 6. inner bevel shading — black 3%
    this.innerDarkColor = const Color(0x04000000),
    this.innerDarkOffset = const Offset(-1.5, -1.5),
    this.innerDarkSigma = 3.25,
  });

  /// Preset for the app's light surface (#F2F2F2).
  static const NeumorphicLighting appLight = NeumorphicLighting();

  /// Preset for the app's dark surface.
  static const NeumorphicLighting appDark = NeumorphicLighting(
    surface: Color(0xFF1C1C1E),
    ambientColor: Color(0x14000000),
    castColor: Color(0x66000000),
    outerLightColor: Color(0x14FFFFFF),
    innerLightColor: Color(0x1AFFFFFF),
    innerDarkColor: Color(0x33000000),
  );

  NeumorphicLighting copyWith({
    Color? surface,
    double? radius,
    bool? grain,
    Color? ambientColor,
    Offset? ambientOffset,
    double? ambientSigma,
    Color? castColor,
    Offset? castOffset,
    double? castSigma,
    Color? outerLightColor,
    Offset? outerLightOffset,
    double? outerLightSigma,
    Color? innerLightColor,
    Offset? innerLightOffset,
    double? innerLightSigma,
    Color? innerDarkColor,
    Offset? innerDarkOffset,
    double? innerDarkSigma,
  }) {
    return NeumorphicLighting(
      surface: surface ?? this.surface,
      radius: radius ?? this.radius,
      grain: grain ?? this.grain,
      ambientColor: ambientColor ?? this.ambientColor,
      ambientOffset: ambientOffset ?? this.ambientOffset,
      ambientSigma: ambientSigma ?? this.ambientSigma,
      castColor: castColor ?? this.castColor,
      castOffset: castOffset ?? this.castOffset,
      castSigma: castSigma ?? this.castSigma,
      outerLightColor: outerLightColor ?? this.outerLightColor,
      outerLightOffset: outerLightOffset ?? this.outerLightOffset,
      outerLightSigma: outerLightSigma ?? this.outerLightSigma,
      innerLightColor: innerLightColor ?? this.innerLightColor,
      innerLightOffset: innerLightOffset ?? this.innerLightOffset,
      innerLightSigma: innerLightSigma ?? this.innerLightSigma,
      innerDarkColor: innerDarkColor ?? this.innerDarkColor,
      innerDarkOffset: innerDarkOffset ?? this.innerDarkOffset,
      innerDarkSigma: innerDarkSigma ?? this.innerDarkSigma,
    );
  }
}

/// A neumorphic surface painted with six independent lighting layers.
///
/// The card and its parent share one base colour; all depth comes from
/// shading, including luminance variation *inside* the card boundary.
class NeumorphicSurface extends StatelessWidget {
  final Widget? child;
  final NeumorphicLighting lighting;
  final EdgeInsetsGeometry padding;

  /// Performance mode (default on): paints with a single capped blur shadow
  /// and unblurred inset strokes instead of 3 outer + 2 inner blur passes and
  /// the grain shader. This is by far the hottest path on low-end devices —
  /// there can be a dozen of these on screen at once (dashboard tiles).
  /// Set to false only for hero surfaces where the full painter is wanted.
  final bool lite;

  const NeumorphicSurface({
    super.key,
    this.child,
    this.lighting = const NeumorphicLighting(),
    this.padding = EdgeInsets.zero,
    this.lite = true,
  });

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: CustomPaint(
        painter: _NeumorphicPainter(
          lighting,
          MediaQuery.maybeDevicePixelRatioOf(context) ?? 1.0,
          lite: lite,
        ),
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

class _NeumorphicPainter extends CustomPainter {
  final NeumorphicLighting l;
  final double dpr;
  final bool lite;

  _NeumorphicPainter(this.l, this.dpr, {this.lite = true});

  /// 32×32 grain tile, built once. Black/white pixels at ~1.2% alpha give the
  /// ±1–2 level variation seen in the reference without looking like noise.
  static ui.Image? _grainTile;

  static ui.Image _buildGrainTile() {
    const size = 32;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final rnd = Random(20261213);
    final paint = Paint();
    for (var y = 0; y < size; y++) {
      for (var x = 0; x < size; x++) {
        // Sparse: ~1/6 dark, ~1/6 light, rest untouched. Alphas are chosen so
        // the result lands on 240 / 241 / 242 — a ±1 spread, like the reference.
        final v = rnd.nextInt(6);
        if (v > 1) continue;
        paint.color = v == 0
            ? const Color(0x01000000) // 241 -> 240
            : const Color(0x12FFFFFF); // 241 -> 242
        canvas.drawRect(
            Rect.fromLTWH(x.toDouble(), y.toDouble(), 1, 1), paint);
      }
    }
    return recorder.endRecording().toImageSync(size, size);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final rrect = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(l.radius),
    );

    if (lite) {
      _paintLite(canvas, rrect);
      return;
    }

    // ── External layers (never clipped) ────────────────────────────────────
    _outerShadow(canvas, rrect, l.ambientColor, l.ambientOffset, l.ambientSigma);
    _outerShadow(canvas, rrect, l.castColor, l.castOffset, l.castSigma);
    _outerShadow(
        canvas, rrect, l.outerLightColor, l.outerLightOffset, l.outerLightSigma);

    // ── 4. Base surface ────────────────────────────────────────────────────
    canvas.drawRRect(rrect, Paint()..color = l.surface);

    // ── Inner layers (clipped to the card geometry) ────────────────────────
    canvas.save();
    canvas.clipRRect(rrect);

    // 4b. Grain — per-physical-pixel variation, clipped to the card.
    if (l.grain) {
      _grainTile ??= _buildGrainTile();
      final scale = 1 / (dpr <= 0 ? 1 : dpr);
      canvas.drawRRect(
        rrect,
        Paint()
          ..shader = ImageShader(
            _grainTile!,
            TileMode.repeated,
            TileMode.repeated,
            (Matrix4.diagonal3Values(scale, scale, 1)).storage,
          ),
      );
    }

    _innerShadow(
        canvas, rrect, l.innerLightColor, l.innerLightOffset, l.innerLightSigma);
    _innerShadow(
        canvas, rrect, l.innerDarkColor, l.innerDarkOffset, l.innerDarkSigma);
    canvas.restore();
  }

  /// A blurred copy of the card shape, offset — the classic drop shadow.
  void _outerShadow(
    Canvas canvas,
    RRect rrect,
    Color color,
    Offset offset,
    double sigma,
  ) {
    if (color.a == 0) return;
    final paint = Paint()
      ..color = color
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, sigma);
    canvas.drawRRect(rrect.shift(offset), paint);
  }

  /// Inset shading: the area *outside* a shifted copy of the card, blurred and
  /// clipped to the card. Shifting the cutout down-right leaves a lit band on
  /// the top/left; shifting it up-left leaves a dark band on the bottom/right.
  void _innerShadow(
    Canvas canvas,
    RRect rrect,
    Color color,
    Offset offset,
    double sigma,
  ) {
    if (color.a == 0) return;

    // Generous outer bounds so the blurred band is never cut short.
    final outer = Path()
      ..addRect(rrect.outerRect.inflate(sigma * 4 + offset.distance + 8));
    final cutout = Path()..addRRect(rrect.shift(offset));
    final band = Path.combine(PathOperation.difference, outer, cutout);

    final paint = Paint()
      ..color = color
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, sigma);
    canvas.drawPath(band, paint);
  }

  /// Cheap painter: one capped blur shadow + two unblurred inset strokes.
  /// No grain shader, no path-difference bands — visually close, ~5x fewer
  /// GPU blur passes than the full painter.
  void _paintLite(Canvas canvas, RRect rrect) {
    final sigma = l.castSigma.clamp(1.5, 4.0);
    final shadowPaint = Paint()
      ..color = l.castColor
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, sigma);
    canvas.drawRRect(rrect.shift(l.castOffset), shadowPaint);

    // Light spill on the opposite side, also a single cheap blur.
    final lightPaint = Paint()
      ..color = l.outerLightColor
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, sigma);
    canvas.drawRRect(rrect.shift(l.outerLightOffset), lightPaint);

    canvas.drawRRect(rrect, Paint()..color = l.surface);

    canvas.save();
    canvas.clipRRect(rrect);
    // Inset highlights via shifted strokes (clipped) — zero blur cost.
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    canvas.drawRRect(
      rrect.shift(const Offset(1.5, 1.5)),
      stroke..color = l.innerLightColor,
    );
    canvas.drawRRect(
      rrect.shift(const Offset(-1.5, -1.5)),
      stroke..color = l.innerDarkColor,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_NeumorphicPainter old) =>
      old.l != l || old.dpr != dpr || old.lite != lite;
}
