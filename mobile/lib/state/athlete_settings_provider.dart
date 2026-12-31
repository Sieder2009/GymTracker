import 'package:flutter/foundation.dart';

import '../services/storage_service.dart';

const String _kIsMaleKey = 'ironpeak:athleteIsMale';
const String _kHeightKey = 'ironpeak:athleteHeightCm';

/// What the app knows about the athlete: the sex, which picks the DOTS
/// coefficient table (data/dots_score.dart) and the body figure, and the
/// height, which the body measurements card compares the weight with.
class AthleteSettingsProvider extends ChangeNotifier {
  AthleteSettingsProvider(this._storage)
      : _isMale = _storage.readString(_kIsMaleKey) != 'false',
        _heightCm = double.tryParse(_storage.readString(_kHeightKey) ?? '');

  final StorageService _storage;
  bool _isMale;
  double? _heightCm;

  bool get isMale => _isMale;

  /// Null until entered.
  double? get heightCm => _heightCm;

  void setIsMale(bool value) {
    _isMale = value;
    _storage.writeString(_kIsMaleKey, value.toString());
    notifyListeners();
  }

  void setHeightCm(double value) {
    _heightCm = value;
    _storage.writeString(_kHeightKey, value.toString());
    notifyListeners();
  }
}
