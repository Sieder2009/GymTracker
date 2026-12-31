import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ironpeak_mobile/l10n/app_localizations.dart';
import 'package:ironpeak_mobile/models/exercise.dart';
import 'package:ironpeak_mobile/models/exercise_log_mode.dart';
import 'package:ironpeak_mobile/models/exercise_set.dart';
import 'package:ironpeak_mobile/models/exercise_template.dart';
import 'package:ironpeak_mobile/services/exercise_database_service.dart';
import 'package:ironpeak_mobile/services/storage_service.dart';
import 'package:ironpeak_mobile/state/athlete_settings_provider.dart';
import 'package:ironpeak_mobile/state/custom_exercises_provider.dart';
import 'package:ironpeak_mobile/state/exercise_database_provider.dart';
import 'package:ironpeak_mobile/theme/app_colors.dart';
import 'package:ironpeak_mobile/widgets/detailed_body_diagram.dart';
import 'package:ironpeak_mobile/widgets/exercise_card.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

int _dbCounter = 0;

Future<StorageService> _freshStorage() async {
  final path = 'test_exercise_card_${_dbCounter++}.db';
  await databaseFactoryFfi.deleteDatabase(path);
  final db = await databaseFactoryFfi.openDatabase(
    path,
    options: OpenDatabaseOptions(
      version: 1,
      onCreate: (db, _) => db.execute(
        'CREATE TABLE kv(key TEXT PRIMARY KEY, value TEXT NOT NULL)',
      ),
    ),
  );
  return StorageService.create(database: db);
}

/// Never reaches the network, so the provider keeps the cached list.
class _OfflineDatabase extends ExerciseDatabaseService {
  @override
  Future<List<ExerciseTemplate>> fetchFromGitHub({Duration timeout = Duration.zero}) async =>
      throw Exception('offline');

  @override
  Future<List<ExerciseTemplate>> loadBundledExtra() async => const [];
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;
  dotenv.loadFromString(envString: '', isOptional: true);

  late StorageService storage;

  setUp(() async {
    storage = await _freshStorage();
    await storage.writeString(
      'ironpeak:exerciseDatabaseCache',
      jsonEncode([
        {'id': 'bench_press', 'name': 'Bankdrücken', 'category': 'chest'},
      ]),
    );
  });

  Widget host(Widget child) => MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => AthleteSettingsProvider(storage)),
          ChangeNotifierProvider(create: (_) => CustomExercisesProvider(storage)),
          ChangeNotifierProvider(
              create: (_) => ExerciseDatabaseProvider(storage, _OfflineDatabase())),
        ],
        child: MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          theme: ThemeData(extensions: const [AppColors.light]),
          home: Scaffold(body: child),
        ),
      );

  Exercise exercise(String name, {double weight = 0, ExerciseLogMode mode = ExerciseLogMode.reps}) =>
      Exercise.fresh(
        name,
        '',
        90,
        [ExerciseSet(w: weight, r: '8', targetDurationSec: 60, targetSpeedKmh: 10)],
        logMode: mode,
      );

  final menu = find.byType(PopupMenuButton<VoidCallback>);

  testWidgets('a known name gets its muscle picture, an unknown one an icon', (tester) async {
    await tester.pumpWidget(host(ExerciseCard(exercise: exercise('bench press'), onTapName: () {})));
    expect(find.byType(MuscleThumbnail), findsOneWidget);

    await tester.pumpWidget(host(ExerciseCard(exercise: exercise('My thing'), onTapName: () {})));
    expect(find.byType(MuscleThumbnail), findsNothing);
    expect(find.byIcon(Icons.fitness_center_rounded), findsOneWidget);
  });

  testWidgets('the sets line carries the load without repeating itself', (tester) async {
    Future<void> show(Exercise e) =>
        tester.pumpWidget(host(ExerciseCard(exercise: e, onTapName: () {})));

    await show(exercise('Bankdrücken', weight: 60));
    expect(find.text('1× 8 · 60,0 kg', findRichText: true), findsOneWidget);

    await show(exercise('Plank', mode: ExerciseLogMode.timed));
    expect(find.textContaining(' · ', findRichText: true), findsNothing);

    await show(exercise('Run', mode: ExerciseLogMode.cardio));
    expect(find.textContaining('km/h', findRichText: true), findsOneWidget);
  });

  testWidgets('no callbacks, no menu', (tester) async {
    await tester.pumpWidget(host(ExerciseCard(exercise: exercise('Dips'), onTapName: () {})));
    expect(menu, findsNothing);
  });

  testWidgets('the menu lists only the actions passed in', (tester) async {
    await tester.pumpWidget(host(
        ExerciseCard(exercise: exercise('Dips'), onTapName: () {}, onDelete: () {})));
    await tester.tap(menu);
    await tester.pumpAndSettle();
    expect(find.text('Delete'), findsOneWidget);
    expect(find.text('Move to another day'), findsNothing);
    expect(find.text('Superset with next exercise'), findsNothing);
  });

  testWidgets('each menu entry runs its own action', (tester) async {
    final ran = <String>[];
    await tester.pumpWidget(host(ExerciseCard(
      exercise: exercise('Dips'),
      onTapName: () => ran.add('open'),
      onToggleSuperset: () => ran.add('superset'),
      onMoveToDay: () => ran.add('move'),
      onDelete: () => ran.add('delete'),
    )));
    for (final label in ['Superset with next exercise', 'Move to another day', 'Delete']) {
      await tester.tap(menu);
      await tester.pumpAndSettle();
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }
    expect(ran, ['superset', 'move', 'delete']);
  });

  testWidgets('the desktop drag handle does not cover the menu', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    await tester.pumpWidget(host(ReorderableListView(
      onReorderItem: (_, __) {},
      children: [
        ExerciseCard(
          key: const ValueKey('card'),
          exercise: exercise('Dips'),
          onTapName: () {},
          onDelete: () {},
        ),
      ],
    )));
    final handle = tester.getRect(find.byIcon(Icons.drag_handle));
    final button = tester.getRect(menu);
    debugDefaultTargetPlatformOverride = null;
    expect(button.overlaps(handle), isFalse, reason: 'menu $button, handle $handle');
  });
}
