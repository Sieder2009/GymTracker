import '../l10n/app_localizations.dart';

/// The trackable circumference points. Arm, thigh and calf are measured on
/// each side ([isPaired]).
enum BodyMeasurementField {
  chest,
  waist,
  hips,
  arm,
  thigh,
  calf;

  bool get isPaired => this == arm || this == thigh || this == calf;

  /// Left then right for a paired field, else the one slot.
  List<BodySlot> get slots => isPaired
      ? [(field: this, side: BodySide.left), (field: this, side: BodySide.right)]
      : [(field: this, side: null)];
}

enum BodySide { left, right }

/// One number on the body: a field, and its side where there are two.
typedef BodySlot = ({BodyMeasurementField field, BodySide? side});

/// The value [e] holds for [slot]. An entry from before the sides were told
/// apart counts for both of them.
double? bodyMeasurementValue(BodyMeasurementEntry e, BodySlot slot) {
  final left = slot.side == BodySide.left;
  return switch (slot.field) {
    BodyMeasurementField.chest => e.chestCm,
    BodyMeasurementField.waist => e.waistCm,
    BodyMeasurementField.hips => e.hipsCm,
    BodyMeasurementField.arm => (left ? e.armLeftCm : e.armRightCm) ?? e.armCm,
    BodyMeasurementField.thigh => (left ? e.thighLeftCm : e.thighRightCm) ?? e.thighCm,
    BodyMeasurementField.calf => (left ? e.calfLeftCm : e.calfRightCm) ?? e.calfCm,
  };
}

String bodyMeasurementFieldLabel(AppLocalizations t, BodyMeasurementField f) {
  switch (f) {
    case BodyMeasurementField.chest:
      return t.labelChest;
    case BodyMeasurementField.waist:
      return t.labelWaist;
    case BodyMeasurementField.hips:
      return t.labelHips;
    case BodyMeasurementField.arm:
      return t.labelArm;
    case BodyMeasurementField.thigh:
      return t.labelThigh;
    case BodyMeasurementField.calf:
      return t.labelCalf;
  }
}

/// "Arm L", "Waist".
String bodySlotLabel(AppLocalizations t, BodySlot slot) {
  final name = bodyMeasurementFieldLabel(t, slot.field);
  return switch (slot.side) {
    null => name,
    BodySide.left => '$name ${t.sideLeftShort}',
    BodySide.right => '$name ${t.sideRightShort}',
  };
}

/// One body-measurement logging pass. Every value is independently nullable
/// -- unlike [BodyWeightEntry]'s single required weight, a user typically
/// measures whichever subset of these they have a tape measure handy for on a
/// given day.
class BodyMeasurementEntry {
  BodyMeasurementEntry({
    required this.date,
    this.chestCm,
    this.waistCm,
    this.hipsCm,
    this.armLeftCm,
    this.armRightCm,
    this.thighLeftCm,
    this.thighRightCm,
    this.calfLeftCm,
    this.calfRightCm,
    this.armCm,
    this.thighCm,
    this.calfCm,
  });

  factory BodyMeasurementEntry.ofSlots(String date, Map<BodySlot, double> values) {
    double? at(BodyMeasurementField field, [BodySide? side]) => values[(field: field, side: side)];
    return BodyMeasurementEntry(
      date: date,
      chestCm: at(BodyMeasurementField.chest),
      waistCm: at(BodyMeasurementField.waist),
      hipsCm: at(BodyMeasurementField.hips),
      armLeftCm: at(BodyMeasurementField.arm, BodySide.left),
      armRightCm: at(BodyMeasurementField.arm, BodySide.right),
      thighLeftCm: at(BodyMeasurementField.thigh, BodySide.left),
      thighRightCm: at(BodyMeasurementField.thigh, BodySide.right),
      calfLeftCm: at(BodyMeasurementField.calf, BodySide.left),
      calfRightCm: at(BodyMeasurementField.calf, BodySide.right),
    );
  }

  final String date; // 'YYYY-MM-DD'
  final double? chestCm;
  final double? waistCm;
  final double? hipsCm;
  final double? armLeftCm;
  final double? armRightCm;
  final double? thighLeftCm;
  final double? thighRightCm;
  final double? calfLeftCm;
  final double? calfRightCm;

  // Logged before the sides were told apart; only read, never written anew.
  final double? armCm;
  final double? thighCm;
  final double? calfCm;

  Map<String, dynamic> toJson() => {
        'date': date,
        'chestCm': chestCm,
        'waistCm': waistCm,
        'hipsCm': hipsCm,
        'armLeftCm': armLeftCm,
        'armRightCm': armRightCm,
        'thighLeftCm': thighLeftCm,
        'thighRightCm': thighRightCm,
        'calfLeftCm': calfLeftCm,
        'calfRightCm': calfRightCm,
        'armCm': armCm,
        'thighCm': thighCm,
        'calfCm': calfCm,
      };

  factory BodyMeasurementEntry.fromJson(Map<String, dynamic> json) {
    double? value(String key) => (json[key] as num?)?.toDouble();
    return BodyMeasurementEntry(
      date: json['date'] as String,
      chestCm: value('chestCm'),
      waistCm: value('waistCm'),
      hipsCm: value('hipsCm'),
      armLeftCm: value('armLeftCm'),
      armRightCm: value('armRightCm'),
      thighLeftCm: value('thighLeftCm'),
      thighRightCm: value('thighRightCm'),
      calfLeftCm: value('calfLeftCm'),
      calfRightCm: value('calfRightCm'),
      armCm: value('armCm'),
      thighCm: value('thighCm'),
      calfCm: value('calfCm'),
    );
  }
}
