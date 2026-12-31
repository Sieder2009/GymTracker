import 'dart:collection';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../data/exercise_gif_lookup.dart' show normalizeExerciseName;
import '../models/exercise_template.dart';
import '../services/exercise_database_service.dart';
import '../services/storage_service.dart';

const String _kCacheKey = 'ironpeak:exerciseDatabaseCache';

/// Every exercise the app offers, in two parts.
///
/// The shared list ([coreExercises]) loads with whatever was cached from the
/// last successful GitHub fetch (instant, synchronous, like every other
/// provider's startup), then kicks off a fresh [refresh] in the background --
/// so the picker is never empty while waiting on the network, but still gets
/// the repo's current list almost immediately on a normal launch.
///
/// The openGym entries ([extraExercises]) ship inside the app and are read
/// once from there; they are neither fetched nor cached.
class ExerciseDatabaseProvider extends ChangeNotifier {
  ExerciseDatabaseProvider(this._storage, this._service) : _core = _initialFromCache(_storage) {
    refresh();
    _loadExtra();
  }

  final StorageService _storage;
  final ExerciseDatabaseService _service;
  List<ExerciseTemplate> _core;
  List<ExerciseTemplate> _extra = const [];
  bool _loading = false;
  bool _disposed = false;

  // Both built on first use and dropped whenever either part changes.
  List<ExerciseTemplate>? _all;
  Map<String, ExerciseTemplate>? _byName;

  /// The shared list first, then the openGym entries.
  List<ExerciseTemplate> get exercises => UnmodifiableListView(_all ??= [..._core, ..._extra]);

  List<ExerciseTemplate> get coreExercises => UnmodifiableListView(_core);
  List<ExerciseTemplate> get extraExercises => UnmodifiableListView(_extra);
  bool get isLoading => _loading;

  /// The entry a plan exercise is named after -- the two are linked by name
  /// only (see [ExerciseTemplate]). A real name wins over an id read as words
  /// ("bench_press" -> "bench press"), the same rule the demo animations
  /// match by.
  ExerciseTemplate? byName(String name) =>
      (_byName ??= _index(exercises))[normalizeExerciseName(name)];

  static Map<String, ExerciseTemplate> _index(List<ExerciseTemplate> templates) {
    final index = <String, ExerciseTemplate>{};
    for (final t in templates) {
      index.putIfAbsent(normalizeExerciseName(t.name), () => t);
    }
    for (final t in templates) {
      index.putIfAbsent(normalizeExerciseName(t.id.replaceAll('_', ' ')), () => t);
    }
    return index;
  }

  void _changed() {
    if (_disposed) return;
    _all = null;
    _byName = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  static List<ExerciseTemplate> _initialFromCache(StorageService storage) {
    final raw = storage.readString(_kCacheKey);
    if (raw == null) return [];
    try {
      final decoded = jsonDecode(raw) as List;
      return decoded.map((e) => ExerciseTemplate.fromJson(e as Map<String, dynamic>)).toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> _loadExtra() async {
    try {
      _extra = await _service.loadBundledExtra();
    } catch (_) {
      return; // the shared list alone still works
    }
    _changed();
  }

  Future<void> refresh() async {
    _loading = true;
    _changed();
    try {
      final fromGitHub = await _service.fetchFromGitHub();
      _core = fromGitHub;
      await _storage.writeString(
        _kCacheKey,
        jsonEncode(fromGitHub.map((e) => e.toJson()).toList()),
      );
    } catch (_) {
      // Fail-soft: GitHub unreachable, offline, rate-limited, whatever —
      // keep whatever we already had cached. Only fall further back to the
      // bundled copy if there was truly nothing cached yet at all.
      if (_core.isEmpty) {
        try {
          _core = await _service.loadBundled();
        } catch (_) {
          // no bundled asset either — picker just stays empty, callers
          // already handle that as a normal empty state.
        }
      }
    }
    _loading = false;
    _changed();
  }
}
