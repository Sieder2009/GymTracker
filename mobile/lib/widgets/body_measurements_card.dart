import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:provider/provider.dart';

import '../analytics/body_measurement_analytics.dart';
import '../data/constants.dart';
import '../l10n/app_localizations.dart';
import '../models/body_measurement_entry.dart';
import '../state/athlete_settings_provider.dart';
import '../state/body_measurements_provider.dart';
import '../state/body_weight_provider.dart';
import '../state/toast_provider.dart';
import '../theme/app_colors.dart';
import '../theme/app_radii.dart';
import 'body_diagram.dart';
import 'body_measurement_sheet.dart';
import 'measurement_trend_chart.dart';
import 'value_entry_sheet.dart';

typedef _Series = Map<BodySlot, List<({DateTime day, double cm})>>;

/// Which history to open with, in the order of the diagram.
const List<BodyMeasurementField> _diagramOrder = [
  BodyMeasurementField.arm,
  BodyMeasurementField.thigh,
  BodyMeasurementField.calf,
  BodyMeasurementField.chest,
  BodyMeasurementField.waist,
  BodyMeasurementField.hips,
];

/// Body-circumference tracking on a picture of the body: every measured part
/// shows its latest value and the change since the first one, the figure is
/// as wide as height and weight make it, and tapping a part draws its history
/// -- left and right side as two lines.
class BodyMeasurementsCard extends StatefulWidget {
  const BodyMeasurementsCard({super.key});

  @override
  State<BodyMeasurementsCard> createState() => _BodyMeasurementsCardState();
}

class _BodyMeasurementsCardState extends State<BodyMeasurementsCard> {
  /// The part whose history is drawn; until one is tapped, the first that has
  /// a history to draw.
  BodyMeasurementField? _selected;

  Future<void> _log(_Series series, {required bool isMale, required double? bmi}) async {
    final values = await showBodyMeasurementSheet(
      context,
      last: {
        for (final MapEntry(key: slot, value: points) in series.entries)
          if (points.isNotEmpty) slot: points.last.cm,
      },
      isMale: isMale,
      bmi: bmi,
    );
    if (values == null || !mounted) return;
    context.read<BodyMeasurementsProvider>().addEntry(values);
  }

  Future<void> _editHeightAndWeight(double? height, double? weight) async {
    final t = AppLocalizations.of(context)!;
    final values = await showValueEntrySheet(
      context,
      title: t.titleBodyMeasurements,
      fields: [
        ValueEntryField(label: t.labelHeight, unit: 'cm', initial: height),
        ValueEntryField(label: t.labelBodyweightTitle, unit: 'kg', initial: weight),
      ],
    );
    if (values == null || !mounted) return;
    var [newHeight, newWeight] = values;
    if (newHeight != null && newHeight < 3) newHeight *= 100; // typed in metres
    final badHeight = newHeight != null && (newHeight < 100 || newHeight > 250);
    final badWeight = newWeight != null && (newWeight < 20 || newWeight > 400);
    if (badHeight || badWeight) {
      context.read<ToastProvider>().show(t.errorInvalidValue);
      return;
    }
    if (newHeight != null && newHeight != height) context.read<AthleteSettingsProvider>().setHeightCm(newHeight);
    if (newWeight != null && newWeight != weight) context.read<BodyWeightProvider>().addEntry(newWeight);
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context)!;
    final colors = Theme.of(context).extension<AppColors>()!;
    final entries = context.watch<BodyMeasurementsProvider>().entries;
    final athlete = context.watch<AthleteSettingsProvider>();
    final weights = context.watch<BodyWeightProvider>().entries;
    final weight = weights.isEmpty ? null : weights.last.weight;
    final height = athlete.heightCm;
    final bmi = bodyMassIndex(weightKg: weight, heightCm: height);
    final _Series series = {
      for (final field in BodyMeasurementField.values)
        for (final slot in field.slots) slot: measurementSeries(entries, slot),
    };
    int days(BodyMeasurementField f) => {for (final slot in f.slots) for (final p in series[slot]!) p.day}.length;
    final shown = _selected != null && days(_selected!) > 0
        ? _selected
        : _diagramOrder.where((f) => days(f) > 1).firstOrNull ?? _diagramOrder.where((f) => days(f) > 0).firstOrNull;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.straighten, size: 18, color: colors.accent),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(t.titleBodyMeasurements, style: Theme.of(context).textTheme.headlineMedium),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _BodyFact(
                    label: t.labelHeight,
                    value: height == null ? '–' : '${fmt(height)} cm',
                    onTap: () => _editHeightAndWeight(height, weight),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _BodyFact(
                    label: t.labelBodyweightTitle,
                    value: weight == null ? '–' : '${fmt(weight)} kg',
                    onTap: () => _editHeightAndWeight(height, weight),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            BodyDiagram(
              isMale: athlete.isMale,
              bmi: bmi,
              slotHeight: 48,
              slotBuilder: (slot) => _ValueSlot(
                label: bodySlotLabel(t, slot),
                points: series[slot]!,
                selected: slot.field == shown,
                onTap: () => setState(() => _selected = slot.field),
              ),
            ),
            if (bmi == null) ...[
              const SizedBox(height: 10),
              Text(
                t.hintBodyHeightWeight,
                textAlign: TextAlign.center,
                style: TextStyle(color: colors.mut, fontSize: 12),
              ),
            ] else ...[
              const SizedBox(height: 14),
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 240),
                  child: BmiScale(bmi: bmi),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                t.captionBodyShapeApprox,
                textAlign: TextAlign.center,
                style: TextStyle(color: colors.mut, fontSize: 11.5),
              ),
            ],
            if (shown != null) ...[
              const Divider(height: 28),
              _Trend(field: shown, series: series),
            ],
            const SizedBox(height: 14),
            OutlinedButton.icon(
              onPressed: () => _log(series, isMale: athlete.isMale, bmi: bmi),
              icon: const Icon(Icons.edit_outlined, size: 18),
              label: Text(t.actionLogMeasurements),
            ),
          ],
        ),
      ),
    );
  }
}

/// Height or weight, tapped to change them.
class _BodyFact extends StatelessWidget {
  const _BodyFact({required this.label, required this.value, required this.onTap});

  final String label;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<AppColors>()!;
    return Material(
      color: colors.card2,
      borderRadius: BorderRadius.circular(AppRadii.md),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: colors.mut, fontSize: 11.5, fontWeight: FontWeight.w600),
                    ),
                    Text(value, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                  ],
                ),
              ),
              Icon(Icons.edit_outlined, size: 16, color: colors.mut),
            ],
          ),
        ),
      ),
    );
  }
}

/// One part of the body on the card: its latest value and how much it changed
/// since the first.
class _ValueSlot extends StatelessWidget {
  const _ValueSlot({required this.label, required this.points, required this.selected, required this.onTap});

  final String label;
  final List<({DateTime day, double cm})> points;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<AppColors>()!;
    String? change;
    if (points.length > 1) {
      final delta = points.last.cm - points.first.cm;
      change = delta == 0 ? '±0' : '${delta > 0 ? '+' : '−'}${fmt(delta.abs())}';
    }
    return Material(
      color: selected ? colors.accent.withValues(alpha: 0.12) : colors.card2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadii.md),
        side: BorderSide(color: selected ? colors.accent : colors.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(label, style: TextStyle(color: colors.mut, fontSize: 11.5, fontWeight: FontWeight.w600)),
              ),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(points.isEmpty ? '–' : '${fmt(points.last.cm)} cm',
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                    if (change != null) ...[
                      const SizedBox(width: 4),
                      Text(change, style: TextStyle(color: colors.accent, fontSize: 11, fontWeight: FontWeight.w700)),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The history of the tapped part, or what is known so far while there is
/// only one day of it.
class _Trend extends StatelessWidget {
  const _Trend({required this.field, required this.series});

  final BodyMeasurementField field;
  final _Series series;

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context)!;
    final colors = Theme.of(context).extension<AppColors>()!;
    final locale = Localizations.localeOf(context).toString();
    final slots = field.slots;
    final lineColors = [colors.accent, colors.purple];
    final days = {for (final slot in slots) for (final p in series[slot]!) p.day};

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                bodyMeasurementFieldLabel(t, field),
                style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontSize: 15),
              ),
            ),
            if (field.isPaired)
              for (final (i, side) in [t.sideLeftShort, t.sideRightShort].indexed) ...[
                const SizedBox(width: 12),
                Icon(Icons.circle, size: 9, color: lineColors[i]),
                const SizedBox(width: 4),
                Text(side, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
              ],
          ],
        ),
        const SizedBox(height: 10),
        if (days.length > 1)
          MeasurementTrendChart(
            lines: [
              for (final (i, slot) in slots.indexed) (color: lineColors[i], points: series[slot]!),
            ],
          )
        else ...[
          Text(
            [
              for (final slot in slots)
                if (series[slot]!.isNotEmpty) '${bodySlotLabel(t, slot)} ${fmt(series[slot]!.last.cm)} cm',
              DateFormat.yMd(locale).format(days.first),
            ].join(' · '),
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          Text(t.hintTrendNeedsMore, style: TextStyle(color: colors.mut, fontSize: 12)),
        ],
      ],
    );
  }
}
