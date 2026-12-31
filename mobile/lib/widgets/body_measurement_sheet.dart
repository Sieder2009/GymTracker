import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/constants.dart';
import '../l10n/app_localizations.dart';
import '../models/body_measurement_entry.dart';
import '../theme/app_colors.dart';
import 'body_diagram.dart';
import 'value_entry_sheet.dart' show parseEntryValue;

/// Anything above is a typo (a waist typed in millimetres, say).
const double _kMaxCm = 300;

/// Measuring in one go: a text field beside each part of the body. Everything
/// is optional, but arm, thigh and calf are saved with both sides or not at
/// all. Returns the entered values, or null when dismissed.
Future<Map<BodySlot, double>?> showBodyMeasurementSheet(
  BuildContext context, {
  required Map<BodySlot, double> last,
  required bool isMale,
  required double? bmi,
}) {
  return showModalBottomSheet<Map<BodySlot, double>>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => _BodyMeasurementSheet(last: last, isMale: isMale, bmi: bmi),
  );
}

class _BodyMeasurementSheet extends StatefulWidget {
  const _BodyMeasurementSheet({required this.last, required this.isMale, required this.bmi});

  /// The latest value of each slot, shown as the field's hint.
  final Map<BodySlot, double> last;
  final bool isMale;
  final double? bmi;

  @override
  State<_BodyMeasurementSheet> createState() => _BodyMeasurementSheetState();
}

class _BodyMeasurementSheetState extends State<_BodyMeasurementSheet> {
  final Map<BodySlot, TextEditingController> _controllers = {
    for (final field in BodyMeasurementField.values)
      for (final slot in field.slots) slot: TextEditingController(),
  };

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  /// Null for an empty field, NaN for one that holds no usable number.
  double? _value(BodySlot slot) {
    final value = parseEntryValue(_controllers[slot]!.text);
    return value != null && value > _kMaxCm ? double.nan : value;
  }

  Map<BodySlot, double> get _values => {
        for (final slot in _controllers.keys)
          if (_value(slot) case final value? when !value.isNaN) slot: value,
      };

  /// The paired fields with only one side filled in.
  List<BodyMeasurementField> get _oneSided => [
        for (final field in BodyMeasurementField.values)
          if (field.isPaired && (_value(field.slots.first) == null) != (_value(field.slots.last) == null)) field,
      ];

  bool get _canSave =>
      _values.isNotEmpty && _oneSided.isEmpty && !_controllers.keys.any((slot) => _value(slot)?.isNaN ?? false);

  void _save() {
    if (_canSave) Navigator.of(context).pop(_values);
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context)!;
    final colors = Theme.of(context).extension<AppColors>()!;
    final oneSided = _oneSided;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(t.actionLogMeasurements, style: Theme.of(context).textTheme.headlineMedium),
            const SizedBox(height: 4),
            Text(t.infoMeasureBothSides, style: TextStyle(color: colors.mut, fontSize: 12.5)),
            const SizedBox(height: 14),
            BodyDiagram(
              isMale: widget.isMale,
              bmi: widget.bmi,
              slotHeight: 60,
              slotBuilder: (slot) => _field(t, colors, slot),
            ),
            const SizedBox(height: 14),
            if (oneSided.isNotEmpty) ...[
              Text(
                '${t.errorMeasureBothSides}: ${[for (final f in oneSided) bodyMeasurementFieldLabel(t, f)].join(', ')}',
                textAlign: TextAlign.center,
                style: TextStyle(color: Theme.of(context).colorScheme.error, fontSize: 12.5),
              ),
              const SizedBox(height: 8),
            ],
            ElevatedButton(onPressed: _canSave ? _save : null, child: Text(t.actionSave)),
          ],
        ),
      ),
    );
  }

  Widget _field(AppLocalizations t, AppColors colors, BodySlot slot) {
    final value = _value(slot);
    final previous = widget.last[slot];
    final isLast = slot == (field: BodyMeasurementField.hips, side: null);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            bodySlotLabel(t, slot),
            style: TextStyle(color: colors.mut, fontSize: 12, fontWeight: FontWeight.w600),
          ),
        ),
        const SizedBox(height: 4),
        TextField(
          key: ValueKey(slot),
          controller: _controllers[slot],
          textAlign: TextAlign.center,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
          textInputAction: isLast ? TextInputAction.done : TextInputAction.next,
          onChanged: (_) => setState(() {}),
          onSubmitted: isLast ? (_) => _save() : null,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          decoration: InputDecoration(
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
            hintText: previous == null ? null : fmt(previous),
            errorText: value != null && value.isNaN ? t.errorInvalidValue : null,
            errorMaxLines: 2,
          ),
        ),
      ],
    );
  }
}
