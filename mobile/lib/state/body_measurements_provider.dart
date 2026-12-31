import 'package:flutter/foundation.dart';

import '../data/constants.dart';
import '../models/body_measurement_entry.dart';
import '../services/storage_service.dart';

/// Body-circumference log (see [BodyMeasurementField]) — independent from
/// [BodyWeightProvider], shown as its own card on the Strength tab. Same "own
/// table, not a growing JSON blob" storage shape as body weight (see
/// `body_measurement_entries` in [StorageService]).
class BodyMeasurementsProvider extends ChangeNotifier {
  BodyMeasurementsProvider(this._storage) : _entries = _initial(_storage);

  final StorageService _storage;
  List<BodyMeasurementEntry> _entries;

  List<BodyMeasurementEntry> get entries => List.unmodifiable(_entries);

  static List<BodyMeasurementEntry> _initial(StorageService storage) =>
      storage.bodyMeasurementEntries.map(BodyMeasurementEntry.fromJson).toList();

  /// Logs today's [values]; nothing entered, nothing logged.
  void addEntry(Map<BodySlot, double> values) {
    if (values.isEmpty) return;
    final entry = BodyMeasurementEntry.ofSlots(todayIso(), values);
    _entries = [..._entries, entry];
    _storage.insertBodyMeasurementEntry(entry.toJson());
    notifyListeners();
  }
}
