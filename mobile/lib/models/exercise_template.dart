import 'muscle_group.dart';

/// One entry from the shared exercise database (`assets/exercises.json`,
/// normally fetched fresh from GitHub — see `services/exercise_database_service.dart`).
/// Purely a picker convenience: choosing one just fills in a name, nothing
/// links a plan's [Exercise] back to its [id] afterwards.
class ExerciseTemplate {
  const ExerciseTemplate({required this.id, required this.name, required this.category, this.muscles});

  final String id;
  final String name;
  final String category;

  /// Muscle activation (0-100) the entry brings with it, as the openGym
  /// entries do; for the others `muscleActivationForExercise` knows it by id.
  final Map<MuscleGroup, double>? muscles;

  factory ExerciseTemplate.fromJson(Map<String, dynamic> json) => ExerciseTemplate(
        id: json['id'] as String,
        name: json['name'] as String,
        category: json['category'] as String,
        muscles: _parseMuscles(json['muscles']),
      );

  static final Map<String, MuscleGroup> _muscleNames = MuscleGroup.values.asNameMap();

  /// Unknown muscle names are dropped; null when nothing is left.
  static Map<MuscleGroup, double>? _parseMuscles(Object? json) {
    if (json is! Map) return null;
    final muscles = {
      for (final MapEntry(:key, :value) in json.entries)
        if (_muscleNames[key] case final muscle?) muscle: (value as num).toDouble(),
    };
    return muscles.isEmpty ? null : muscles;
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'category': category,
        if (muscles case final muscles?)
          'muscles': {for (final e in muscles.entries) e.key.name: e.value},
      };
}
