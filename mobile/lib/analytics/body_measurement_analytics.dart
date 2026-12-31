import '../models/body_measurement_entry.dart';

/// One slot's history: one point per day (the day's last entry wins, so a
/// typo is fixed by logging again), oldest first. [entries] is in logging
/// order, as BodyMeasurementsProvider keeps it.
List<({DateTime day, double cm})> measurementSeries(List<BodyMeasurementEntry> entries, BodySlot slot) {
  final byDay = <String, double>{};
  for (final entry in entries) {
    final value = bodyMeasurementValue(entry, slot);
    if (value != null) byDay[entry.date] = value;
  }
  return [
    for (final iso in byDay.keys.toList()..sort())
      // UTC, so that days stay 24 h apart across a clock change.
      if (DateTime.tryParse('${iso}T00:00:00Z') case final day?) (day: day, cm: byDay[iso]!),
  ];
}

/// The usual healthy band of the body mass index.
const double kHealthyBmiMin = 18.5;
const double kHealthyBmiMax = 25;

/// Weight over height squared; null until both are known.
double? bodyMassIndex({required double? weightKg, required double? heightCm}) {
  if (weightKg == null || heightCm == null || heightCm <= 0) return null;
  final metres = heightCm / 100;
  return weightKg / (metres * metres);
}

/// How much wider (below zero: narrower) than the figure drawing, which
/// stands for a BMI of 22, a body of [bmi] is where it shows the most. In
/// proportion, about as a waist grows -- the true frontal width would change by
/// too little to be seen on a small drawing.
double figureWidening(double bmi) => bmi.clamp(15, 36) / 22 - 1;

/// How strongly that widening applies [y] down the figure (0 the top of the
/// head, 1 the soles): not at all at head and feet, fully at the belly.
double wideningGain(double y) {
  const knots = <(double, double)>[
    (0, 0),
    (0.13, 0),
    (0.18, 0.35),
    (0.28, 0.7),
    (0.40, 1),
    (0.50, 0.85),
    (0.62, 0.65),
    (0.72, 0.35),
    (0.80, 0.4),
    (0.92, 0.1),
    (1, 0),
  ];
  for (var i = 1; i < knots.length; i++) {
    final (y1, g1) = knots[i];
    if (y > y1) continue;
    final (y0, g0) = knots[i - 1];
    return g0 + (g1 - g0) * ((y - y0) / (y1 - y0)).clamp(0, 1);
  }
  return 0;
}

/// Where the figure point ([x], [y] as in [wideningGain]) lands in a body
/// [widening] wider: the trunk and legs scale about the line [centre], what
/// is further out than [reach] (the arms) only moves aside, so nothing tears.
double warpFigureX(double x, double y, {required double centre, required double reach, required double widening}) =>
    x + wideningGain(y) * widening * (x - centre).clamp(-reach, reach);
