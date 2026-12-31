import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../analytics/body_measurement_analytics.dart';
import '../data/body_atlas.dart';
import '../data/constants.dart';
import '../models/body_measurement_entry.dart';
import '../theme/app_colors.dart';
import 'detailed_body_diagram.dart' show kSilhouetteBase, kSilhouetteOutline;

/// The body with a slot next to each measured part: arms, thighs and calves
/// at the sides -- as in a mirror, the left one on the left -- and chest,
/// waist and hips in a row underneath. The card puts values into the slots,
/// the entry sheet text fields.
///
/// With a [bmi] the figure is as wide as that body would be, and a green line
/// shows the shape at a healthy weight for the same height.
class BodyDiagram extends StatelessWidget {
  const BodyDiagram({super.key, required this.isMale, required this.slotHeight, required this.slotBuilder, this.bmi});

  final bool isMale;
  final double? bmi;

  /// About how tall [slotBuilder]'s slots are, to line them up with the body.
  final double slotHeight;
  final Widget Function(BodySlot slot) slotBuilder;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<AppColors>()!;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = math.min(170.0, constraints.maxWidth * 0.42);
        // a little wider than the drawing, for a heavier figure's sides
        final height = width / (kBodyDiagramAspect * 1.12);

        Widget side(BodySide s) {
          BodySlot slot(BodyMeasurementField field) => (field: field, side: s);
          // The spacers put each slot level with its body part (upper arm,
          // thigh and calf, as shares of the drawing's height); they shrink to
          // a minimum when a small figure or large text leaves no room.
          double between(double share) => math.max(6, height * share - slotHeight);
          return Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(height: math.max(0, height * 0.30 - slotHeight / 2)),
                slotBuilder(slot(BodyMeasurementField.arm)),
                SizedBox(height: between(0.26)),
                slotBuilder(slot(BodyMeasurementField.thigh)),
                SizedBox(height: between(0.22)),
                slotBuilder(slot(BodyMeasurementField.calf)),
              ],
            ),
          );
        }

        return Column(
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                side(BodySide.left),
                ExcludeSemantics(
                  child: CustomPaint(
                    size: Size(width, height),
                    painter: BodyFigurePainter(
                      gender: isMale ? BodyGender.male : BodyGender.female,
                      bmi: bmi,
                      reference: colors.green,
                    ),
                  ),
                ),
                side(BodySide.right),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final field in const [
                  BodyMeasurementField.chest,
                  BodyMeasurementField.waist,
                  BodyMeasurementField.hips,
                ]) ...[
                  if (field != BodyMeasurementField.chest) const SizedBox(width: 8),
                  Expanded(child: slotBuilder((field: field, side: null))),
                ],
              ],
            ),
          ],
        );
      },
    );
  }
}

/// The front of the body from the muscle diagrams' drawing, widened for
/// [bmi], with the outline of the healthy shape in [reference] on top.
class BodyFigurePainter extends CustomPainter {
  BodyFigurePainter({required this.gender, required this.bmi, required this.reference});

  final BodyGender gender;
  final double? bmi;
  final Color reference;

  // Warping walks every path of the drawing, so the few shapes a screen
  // needs are kept.
  static final Map<(BodyGender, Size, double), List<Path>> _warped = {};

  @override
  void paint(Canvas canvas, Size size) {
    final figure = Size(size.height * kBodyDiagramAspect, size.height);
    canvas.translate((size.width - figure.width) / 2, 0);

    final bmi = this.bmi;
    final body = bmi == null ? ParsedBodyAtlas.get(gender, true, figure).silhouette : _shape(figure, bmi);
    final fill = Paint()..color = kSilhouetteBase;
    final outline = Paint()
      ..color = kSilhouetteOutline
      ..style = PaintingStyle.stroke
      ..strokeWidth = figure.width * 0.005;
    for (final part in body) {
      canvas.drawPath(part, fill);
      canvas.drawPath(part, outline);
    }
    if (bmi == null) return;

    // Only the outline around the whole body: stroke every part, then rub out
    // the parts themselves (and the small gaps between them) again.
    final healthy = _shape(figure, bmi.clamp(kHealthyBmiMin, kHealthyBmiMax).toDouble());
    canvas.saveLayer((Offset.zero & figure).inflate(24), Paint());
    final line = Paint()
      ..color = reference
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = 6;
    for (final part in healthy) {
      canvas.drawPath(part, line);
    }
    final erase = Paint()..blendMode = BlendMode.dstOut;
    final eraseEdge = Paint()
      ..blendMode = BlendMode.dstOut
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5;
    for (final part in healthy) {
      canvas.drawPath(part, erase);
      canvas.drawPath(part, eraseEdge);
    }
    canvas.restore();
  }

  List<Path> _shape(Size figure, double bmi) {
    final widening = figureWidening(bmi);
    if (_warped.length >= 16) _warped.clear();
    return _warped.putIfAbsent(
      (gender, figure, widening),
      () => [for (final part in ParsedBodyAtlas.get(gender, true, figure).silhouette) _warp(part, figure, widening)],
    );
  }

  static Path _warp(Path path, Size figure, double widening) {
    final out = Path()..fillType = path.fillType;
    for (final metric in path.computeMetrics()) {
      final steps = math.max(2, (metric.length / 1.5).ceil());
      for (var i = 0; i <= steps; i++) {
        final point = metric.getTangentForOffset(metric.length * i / steps)!.position;
        final x = warpFigureX(point.dx, point.dy / figure.height,
            centre: figure.width / 2, reach: figure.width * 0.17, widening: widening);
        i == 0 ? out.moveTo(x, point.dy) : out.lineTo(x, point.dy);
      }
      if (metric.isClosed) out.close();
    }
    return out;
  }

  @override
  bool shouldRepaint(covariant BodyFigurePainter old) =>
      old.gender != gender || old.bmi != bmi || old.reference != reference;
}

/// Where a body mass index sits between too light and far too heavy, by
/// colour and position alone -- no number, no verdict in words.
class BmiScale extends StatelessWidget {
  const BmiScale({super.key, required this.bmi});

  final double bmi;

  static const double min = 15;
  static const double max = 40;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<AppColors>()!;
    return Semantics(
      // for screen readers only, which the colours tell nothing
      label: 'BMI ${fmt1(bmi)}',
      child: CustomPaint(
        size: const Size(double.infinity, 18),
        painter: _BmiScalePainter(
          bmi: bmi,
          zones: [
            (kHealthyBmiMin, const Color(0xFF4FA3E0)),
            (kHealthyBmiMax, colors.green),
            (30, colors.yellow),
            (max, Colors.red),
          ],
          marker: colors.txt,
          gap: colors.card,
        ),
      ),
    );
  }
}

class _BmiScalePainter extends CustomPainter {
  _BmiScalePainter({required this.bmi, required this.zones, required this.marker, required this.gap});

  final double bmi;

  /// Upper end and colour of each zone, lightest first.
  final List<(double, Color)> zones;
  final Color marker;
  final Color gap;

  @override
  void paint(Canvas canvas, Size size) {
    double x(double value) => (value - BmiScale.min) / (BmiScale.max - BmiScale.min) * size.width;
    final bar = Rect.fromLTWH(0, size.height / 2 - 4, size.width, 8);
    canvas.save();
    canvas.clipRRect(RRect.fromRectAndRadius(bar, const Radius.circular(4)));
    var from = BmiScale.min;
    for (final (to, color) in zones) {
      canvas.drawRect(Rect.fromLTRB(x(from), bar.top, x(to), bar.bottom), Paint()..color = color);
      from = to;
    }
    canvas.restore();

    final at = x(bmi.clamp(BmiScale.min, BmiScale.max).toDouble()).clamp(3.0, size.width - 3);
    final pill = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset(at, size.height / 2), width: 6, height: size.height),
      const Radius.circular(3),
    );
    canvas.drawRRect(pill.inflate(2), Paint()..color = gap);
    canvas.drawRRect(pill, Paint()..color = marker);
  }

  @override
  bool shouldRepaint(covariant _BmiScalePainter old) => old.bmi != bmi || old.marker != marker || old.gap != gap;
}
