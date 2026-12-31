import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ironpeak_mobile/analytics/body_measurement_analytics.dart';
import 'package:ironpeak_mobile/l10n/app_localizations.dart';
import 'package:ironpeak_mobile/models/body_measurement_entry.dart';
import 'package:ironpeak_mobile/services/storage_service.dart';
import 'package:ironpeak_mobile/state/athlete_settings_provider.dart';
import 'package:ironpeak_mobile/state/body_measurements_provider.dart';
import 'package:ironpeak_mobile/state/body_weight_provider.dart';
import 'package:ironpeak_mobile/state/toast_provider.dart';
import 'package:ironpeak_mobile/theme/app_colors.dart';
import 'package:ironpeak_mobile/widgets/body_diagram.dart';
import 'package:ironpeak_mobile/widgets/body_measurements_card.dart';
import 'package:ironpeak_mobile/widgets/measurement_trend_chart.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<Database> _database() async {
  final db = await databaseFactoryFfi.openDatabase(
    inMemoryDatabasePath,
    options: OpenDatabaseOptions(singleInstance: false),
  );
  await db.execute('CREATE TABLE kv(key TEXT PRIMARY KEY, value TEXT NOT NULL)');
  return db;
}

Future<StorageService> _storage() async => StorageService.create(database: await _database());

/// Keeps everything in memory: a real database write never completes in a
/// widget test's simulated time.
Future<StorageService> _memoryStorage() async {
  final db = await _database();
  await db.close();
  return StorageService.create(database: db);
}

const BodySlot _armLeft = (field: BodyMeasurementField.arm, side: BodySide.left);
const BodySlot _armRight = (field: BodyMeasurementField.arm, side: BodySide.right);
const BodySlot _waist = (field: BodyMeasurementField.waist, side: null);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  group('stored', () {
    test('an older install gets the side columns and keeps everything it had', () async {
      final db = await _database();
      await db.execute('CREATE TABLE body_measurement_entries(id INTEGER PRIMARY KEY AUTOINCREMENT, '
          'date TEXT NOT NULL, chestCm REAL, waistCm REAL, hipsCm REAL, armCm REAL, thighCm REAL, calfCm REAL)');
      await db.insert('body_measurement_entries', {'date': '2026-01-05', 'armCm': 35.0});
      await db.insert('kv', {'key': 'ironpeak:athleteIsMale', 'value': 'false'});

      var storage = await StorageService.create(database: db);
      BodyMeasurementsProvider(storage).addEntry({_armLeft: 36, _armRight: 35.5});
      await pumpEventQueue();

      // the second launch on the same database
      storage = await StorageService.create(database: db);
      final entries = BodyMeasurementsProvider(storage).entries;
      expect(entries, hasLength(2));
      expect(entries.first.armCm, 35);
      expect(entries.last.armLeftCm, 36);
      expect(entries.last.armRightCm, 35.5);
      expect(AthleteSettingsProvider(storage).isMale, isFalse);
    });

    test('a backup keeps both sides, and an older one with a single arm value still restores', () async {
      final first = await _storage();
      BodyMeasurementsProvider(first).addEntry({_armLeft: 36, _armRight: 35.5, _waist: 82});
      AthleteSettingsProvider(first).setHeightCm(180);

      final second = await _storage();
      await second.importAll(first.exportAll());
      final restored = BodyMeasurementsProvider(second).entries.single;
      expect((restored.armLeftCm, restored.armRightCm, restored.waistCm), (36, 35.5, 82));
      expect(AthleteSettingsProvider(second).heightCm, 180);

      await second.importAll({
        'ironpeak:bodyMeasurements': jsonEncode([
          {'date': '2026-01-05', 'armCm': 35, 'chestCm': 100},
        ]),
      });
      final old = BodyMeasurementsProvider(second).entries;
      expect(measurementSeries(old, _armRight).single.cm, 35);
      expect(measurementSeries(old, _armLeft).single.cm, 35);
    });
  });

  test('a series has one point per day, the last entry of a day winning', () {
    final series = measurementSeries([
      BodyMeasurementEntry(date: '2026-10-01', armCm: 35),
      BodyMeasurementEntry(date: '2026-10-20', armLeftCm: 370),
      BodyMeasurementEntry(date: '2026-10-20', armLeftCm: 37),
      BodyMeasurementEntry(date: '2026-10-28', waistCm: 80),
    ], _armLeft);
    expect([for (final p in series) p.cm], [35, 37]);
    expect(series.last.day.difference(series.first.day).inDays, 19);
  });

  group('figure', () {
    test('body mass index needs both height and weight', () {
      expect(bodyMassIndex(weightKg: 81, heightCm: 180), 25);
      expect(bodyMassIndex(weightKg: null, heightCm: 180), isNull);
      expect(bodyMassIndex(weightKg: 81, heightCm: null), isNull);
    });

    test('widens with the index, within limits', () {
      expect(figureWidening(22), 0);
      expect(figureWidening(30), greaterThan(figureWidening(26)));
      expect(figureWidening(18), lessThan(0));
      expect(figureWidening(90), figureWidening(40));
    });

    test('the belly widens, head and feet do not, the arms only move aside', () {
      double moved(double x, double y) => warpFigureX(x, y, centre: 100, reach: 30, widening: 0.2) - x;
      expect(moved(100, 0.4), 0);
      expect(moved(120, 0.4), closeTo(4, 0.001));
      expect(moved(180, 0.4), moved(130, 0.4));
      expect(moved(120, 0.05), 0);
      expect(moved(120, 1), 0);
    });
  });

  group('card', () {
    late StorageService storage;
    final t = lookupAppLocalizations(const Locale('de'));

    Future<void> pumpCard(WidgetTester tester, {double width = 411, double textScale = 1}) async {
      tester.view.physicalSize = Size(width * 2, 900 * 2);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => ToastProvider()),
          ChangeNotifierProvider(create: (_) => AthleteSettingsProvider(storage)),
          ChangeNotifierProvider(create: (_) => BodyWeightProvider(storage)),
          ChangeNotifierProvider(create: (_) => BodyMeasurementsProvider(storage)),
        ],
        child: MaterialApp(
          locale: const Locale('de'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          theme: ThemeData(extensions: const [AppColors.light]),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          home: const Scaffold(
            body: SingleChildScrollView(padding: EdgeInsets.all(16), child: BodyMeasurementsCard()),
          ),
        ),
      ));
    }

    Finder field(BodySlot slot) => find.byKey(ValueKey<BodySlot>(slot));
    final save = find.widgetWithText(ElevatedButton, t.actionSave);

    Future<void> tapVisible(WidgetTester tester, Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    setUp(() async => storage = await _memoryStorage());

    testWidgets('arm, thigh and calf are saved with both sides or not at all', (tester) async {
      await pumpCard(tester);
      await tapVisible(tester, find.text(t.actionLogMeasurements));

      await tester.enterText(field(_armLeft), '36,5');
      await tester.pump();
      expect(tester.widget<ElevatedButton>(save).onPressed, isNull);
      expect(find.textContaining(t.errorMeasureBothSides), findsOneWidget);

      await tester.enterText(field(_armRight), '36');
      await tester.enterText(field(_waist), '82');
      await tester.pump();
      expect(find.textContaining(t.errorMeasureBothSides), findsNothing);
      await tapVisible(tester, save);

      final entry = storage.bodyMeasurementEntries.single;
      expect((entry['armLeftCm'], entry['armRightCm'], entry['waistCm']), (36.5, 36, 82));
      expect(find.text('36,5 cm'), findsOneWidget);
    });

    testWidgets('height and weight draw the scale; metres are understood', (tester) async {
      await pumpCard(tester);
      expect(find.byType(BmiScale), findsNothing);
      expect(find.text(t.hintBodyHeightWeight), findsOneWidget);

      await tapVisible(tester, find.text(t.labelHeight));
      final inputs = find.byType(TextField);
      await tester.enterText(inputs.at(0), '1,80');
      await tester.enterText(inputs.at(1), '95');
      await tester.pump();
      await tapVisible(tester, save);

      expect(AthleteSettingsProvider(storage).heightCm, 180);
      expect(storage.bodyWeightEntries.single['weight'], 95);
      expect(find.byType(BmiScale), findsOneWidget);
      // seen, not written: no number and no verdict
      expect(find.textContaining('29,3'), findsNothing);
      expect(find.textContaining('BMI'), findsNothing);
    });

    testWidgets('two days of a part draw its left and right lines', (tester) async {
      storage.insertBodyMeasurementEntry({'date': '2026-09-01', 'armLeftCm': 35.0, 'armRightCm': 35.5});
      storage.insertBodyMeasurementEntry({'date': '2026-10-01', 'waistCm': 82.0});
      await pumpCard(tester);
      expect(find.byType(MeasurementTrendChart), findsNothing);
      expect(find.text(t.hintTrendNeedsMore), findsOneWidget);

      storage.insertBodyMeasurementEntry({'date': '2026-10-01', 'armLeftCm': 36.0, 'armRightCm': 36.0});
      await tester.pumpWidget(const SizedBox());
      await pumpCard(tester);
      final chart = tester.widget<MeasurementTrendChart>(find.byType(MeasurementTrendChart));
      expect([for (final line in chart.lines) line.points.length], [2, 2]);
      expect(find.text('+1'), findsOneWidget);
    });

    testWidgets('fits a narrow phone with large German text', (tester) async {
      AthleteSettingsProvider(storage).setHeightCm(180);
      BodyWeightProvider(storage).addEntry(112.5);
      for (final date in ['2026-09-01', '2026-10-01']) {
        storage.insertBodyMeasurementEntry({
          'date': date,
          'chestCm': 118.5,
          'waistCm': 112.5,
          'hipsCm': 114.5,
          'armLeftCm': 41.5,
          'armRightCm': 41.5,
          'thighLeftCm': 68.5,
          'thighRightCm': 68.5,
          'calfLeftCm': 43.5,
          'calfRightCm': 43.5,
        });
      }
      await pumpCard(tester, width: 320, textScale: 1.6);
      expect(tester.takeException(), isNull);

      await tapVisible(tester, find.text(t.actionLogMeasurements));
      expect(tester.takeException(), isNull);
    });
  });
}
