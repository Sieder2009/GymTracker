import 'dart:convert';
import 'dart:io';

import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ironpeak_mobile/data/exercise_archetype.dart';
import 'package:ironpeak_mobile/data/exercise_categories.dart';
import 'package:ironpeak_mobile/data/exercise_muscle_map.dart';
import 'package:ironpeak_mobile/models/exercise_template.dart';
import 'package:ironpeak_mobile/models/muscle_group.dart';
import 'package:ironpeak_mobile/services/exercise_database_service.dart';
import 'package:ironpeak_mobile/services/storage_service.dart';
import 'package:ironpeak_mobile/state/exercise_database_provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

List<Map<String, dynamic>> _read(String path) =>
    ((jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>)['exercises'] as List)
        .cast<Map<String, dynamic>>();

class _TwoLists extends ExerciseDatabaseService {
  @override
  Future<List<ExerciseTemplate>> fetchFromGitHub({Duration timeout = Duration.zero}) async =>
      const [ExerciseTemplate(id: 'bench_press', name: 'Bankdrücken', category: 'chest')];

  @override
  Future<List<ExerciseTemplate>> loadBundledExtra() async =>
      const [ExerciseTemplate(id: 'opengym_1', name: 'Neu', category: 'arms')];
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;
  dotenv.loadFromString(envString: '', isOptional: true);

  final core = _read('assets/exercises.json');
  final openGym = _read('assets/exercises_opengym.json');

  test('ids and names are unique across both lists', () {
    for (final key in [
      (Map<String, dynamic> e) => e['id'] as String,
      // Plans find their exercise by name alone, the AI import even ignoring
      // punctuation.
      (Map<String, dynamic> e) => (e['name'] as String)
          .toLowerCase()
          .replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), ' ')
          .trim(),
    ]) {
      // Kilo's own list may repeat a name loosely; the openGym one adds none.
      final seen = {for (final e in core) key(e)};
      expect([
        for (final e in openGym)
          if (!seen.add(key(e))) key(e),
      ], isEmpty);
    }
  });

  test('every openGym entry has a known category and known muscles', () {
    final muscles = MuscleGroup.values.asNameMap().keys.toSet();
    final wrong = <String>[
      for (final e in openGym)
        if (!kExerciseCategories.contains(e['category']) ||
            !(e['muscles'] as Map? ?? const {})
                .entries
                .every((m) => muscles.contains(m.key) && (m.value as int) > 0 && m.value <= 100))
          e['id'] as String,
    ];
    expect(wrong, isEmpty);
  });

  test('the bundled openGym file is registered as an asset and loads whole', () async {
    final loaded = await ExerciseDatabaseService().loadBundledExtra();
    expect(loaded.length, openGym.length);
    expect(loaded.length, greaterThan(5000));
  });

  test('an entry draws the muscles it brings with it', () {
    final entry = ExerciseTemplate.fromJson(const {
      'id': 'opengym_x',
      'name': 'X',
      'category': 'arms',
      'muscles': {'lats': 100, 'nonsense': 5},
    });
    expect(muscleActivationForExercise(entry), {MuscleGroup.lats: 100});
    expect(ExerciseTemplate.fromJson(entry.toJson()).muscles, entry.muscles);
  });

  test('openGym entries get no form tips, rather than ones for another movement', () {
    const fly = ExerciseTemplate(id: 'opengym_1', name: 'Reverse Fly', category: 'shoulders');
    const own = ExerciseTemplate(id: 'overhead_press', name: 'Schulterdrücken', category: 'shoulders');
    expect(archetypeForExercise(fly), isNull);
    expect(archetypeForExercise(own), ExerciseArchetype.verticalPush);
  });

  test('the provider lists both parts and finds either by name', () async {
    final db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath);
    await db.execute('CREATE TABLE IF NOT EXISTS kv(key TEXT PRIMARY KEY, value TEXT NOT NULL)');
    final storage = await StorageService.create(database: db);

    final provider = ExerciseDatabaseProvider(storage, _TwoLists());
    await pumpEventQueue();

    expect(provider.coreExercises.map((e) => e.id), ['bench_press']);
    expect(provider.exercises.map((e) => e.id), ['bench_press', 'opengym_1']);
    expect(provider.byName('  BANKDRÜCKEN ')?.id, 'bench_press');
    expect(provider.byName('bench press')?.id, 'bench_press');
    expect(provider.byName('neu')?.id, 'opengym_1');
    expect(provider.byName('nothing'), isNull);
    // only the downloaded list is cached
    expect(storage.readString('ironpeak:exerciseDatabaseCache'), isNot(contains('opengym_')));
  });
}
