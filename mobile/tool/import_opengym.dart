// Developer script: rebuilds assets/exercises_opengym.json from a checkout of
// openGym (https://github.com/DuarteSantos8/openGym) -- the catalogue's text
// only, never its pictures or animations. Run from mobile/:
//
//   dart run tool/import_opengym.dart <openGym checkout> <its commit>
//
// Leaves out openGym's female-figure duplicates and every exercise
// assets/exercises.json already has. Licence of the result:
// assets/exercises_opengym.LICENSE.md.
//
// ignore_for_file: avoid_print
import 'dart:convert';
import 'dart:io';

/// openGym's body parts -> Kilo's categories. "neck" and "full body" have
/// none of their own, so the target muscle decides (see [_byTarget]).
const _byBodyPart = {
  'chest': 'chest',
  'back': 'back',
  'shoulders': 'shoulders',
  'upper arms': 'arms',
  'lower arms': 'arms',
  'upper legs': 'legs',
  'lower legs': 'legs',
  'waist': 'core',
  'cardio': 'cardio',
};

const _byTarget = {
  'abs': 'core',
  'obliques': 'core',
  'hip flexors': 'core',
  'pectorals': 'chest',
  'serratus anterior': 'chest',
  'lats': 'back',
  'upper back': 'back',
  'traps': 'back',
  'spine': 'back',
  'levator scapulae': 'back',
  'front delts': 'shoulders',
  'side delts': 'shoulders',
  'rear delts': 'shoulders',
  'biceps': 'arms',
  'triceps': 'arms',
  'forearms': 'arms',
  'quads': 'legs',
  'hamstrings': 'legs',
  'glutes': 'legs',
  'calves': 'legs',
  'adductors': 'legs',
  'abductors': 'legs',
  'shins': 'legs',
  'cardiovascular system': 'cardio',
};

/// openGym's muscle words (targets, secondaries and muscle-map keys) -> the
/// `MuscleGroup` name and the share of the intensity it gets. Words missing
/// here (ankles, feet, "cardiovascular system") draw nothing.
const _muscles = <String, (String, double)>{
  'abs': ('abs', 1),
  'abdominals': ('abs', 1),
  'lower abs': ('abs', 1),
  // Listed as a secondary on a third of all exercises: kept faint, below the
  // muscle filter's threshold.
  'core': ('abs', 0.5),
  'obliques': ('obliques', 1),
  'pectorals': ('chest', 1),
  'chest': ('chest', 1),
  'upper chest': ('chest', 1),
  'serratus': ('chest', 0.6),
  'serratus anterior': ('chest', 0.6),
  'front delts': ('frontDelts', 1),
  'front-delts': ('frontDelts', 1),
  'side delts': ('sideDelts', 1),
  'rear delts': ('rearDelts', 1),
  'rear-delts': ('rearDelts', 1),
  'rotator cuff': ('rearDelts', 0.6),
  'biceps': ('biceps', 1),
  'brachialis': ('biceps', 1),
  'triceps': ('triceps', 1),
  'forearm': ('forearms', 1),
  'forearms': ('forearms', 1),
  'wrist extensors': ('forearms', 1),
  'wrist flexors': ('forearms', 1),
  'grip muscles': ('forearms', 1),
  'wrists': ('forearms', 0.5),
  'hands': ('forearms', 0.5),
  'quads': ('quads', 1),
  'quadriceps': ('quads', 1),
  // Kilo has no adductors or hip flexors; its own exercises put them on quads.
  'adductors': ('quads', 0.6),
  'inner thighs': ('quads', 0.6),
  'groin': ('quads', 0.6),
  'hip flexors': ('quads', 0.5),
  'hip-flexors': ('quads', 0.5),
  'hamstring': ('hamstrings', 1),
  'hamstrings': ('hamstrings', 1),
  'glutes': ('glutes', 1),
  'gluteal': ('glutes', 1),
  'abductors': ('glutes', 0.8),
  'calves': ('calves', 1),
  'soleus': ('calves', 1),
  'shins': ('calves', 1),
  'upper back': ('upperBack', 1),
  'upper-back': ('upperBack', 1),
  'rhomboids': ('upperBack', 1),
  'back': ('upperBack', 1),
  'lower back': ('lowerBack', 1),
  'lower-back': ('lowerBack', 1),
  'spine': ('lowerBack', 1),
  'lats': ('lats', 1),
  'latissimus dorsi': ('lats', 1),
  'traps': ('traps', 1),
  'trapezius': ('traps', 1),
  'levator scapulae': ('traps', 1),
  'sternocleidomastoid': ('traps', 1),
};

/// German equipment words, to tell apart exercises that share a name.
const _equipment = {
  'assisted': 'unterstützt',
  'band': 'Band',
  'barbell': 'Langhantel',
  'body weight': 'Körpergewicht',
  'bosu ball': 'Bosu',
  'cable': 'Kabelzug',
  'dumbbell': 'Kurzhantel',
  'elliptical machine': 'Crosstrainer',
  'ez barbell': 'SZ-Stange',
  'hammer': 'Hammer',
  'kettlebell': 'Kettlebell',
  'landmine': 'Landmine',
  'leverage machine': 'Maschine',
  'macebell': 'Macebell',
  'massage ball': 'Massageball',
  'medicine ball': 'Medizinball',
  'olympic barbell': 'Olympiastange',
  'resistance band': 'Widerstandsband',
  'roller': 'Rolle',
  'rope': 'Seil',
  'sandbag': 'Sandsack',
  'skierg machine': 'SkiErg',
  'sled machine': 'Schlitten',
  'smith machine': 'Multipresse',
  'stability ball': 'Gymnastikball',
  'stationary bike': 'Fahrradergometer',
  'stepmill machine': 'Stepper',
  'suspension trainer': 'Schlingentrainer',
  'tire': 'Reifen',
  'trap bar': 'Trap Bar',
  'upper body ergometer': 'Oberkörperergometer',
  'weight plate': 'Hantelscheibe',
  'weighted': 'Zusatzgewicht',
  'wheel roller': 'Bauchrad',
};

/// openGym entries one of Kilo's exercises only borrows its animation from:
/// they are exercises of their own and stay.
const _borrowed = {'left hook. boxing'};

/// Which figure the drawing shows is no part of an exercise's name.
final _gender = RegExp(r'\s*\(?\b(männlich|weiblich|male|female)\b\)?', caseSensitive: false);

/// Letters and digits only, as loosely as lib/services/ai_plan_import.dart
/// matches: names that differ in punctuation alone count as one.
String _key(String name) =>
    name.toLowerCase().replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), ' ').trim();

String _clean(String name) =>
    name.replaceAll(_gender, '').replaceAll(RegExp(r'\s+'), ' ').trim();

String _capitalized(String name) =>
    name.split(' ').map((w) => w.isEmpty ? w : w[0].toUpperCase() + w.substring(1)).join(' ');

Map<String, dynamic> _readJson(String path) =>
    jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>;

Map<String, int> _activation(Map<String, dynamic> entry) {
  final activation = <String, int>{};
  void add(Object? word, num intensity) {
    final muscle = _muscles[word];
    if (muscle == null) return;
    final value = (intensity * muscle.$2).round();
    if (value > (activation[muscle.$1] ?? 0)) activation[muscle.$1] = value;
  }

  final weights = (entry['muscleMap'] as Map?)?['weights'] as Map?;
  if (weights != null && weights.isNotEmpty) {
    weights.forEach((word, weight) => add(word, (weight as num) * 100));
  } else {
    add(entry['target'], 100);
    for (final word in entry['secondaryMuscles'] as List? ?? const []) {
      add(word, 40);
    }
  }
  return activation;
}

void main(List<String> args) {
  if (args.length != 2) {
    print('usage: dart run tool/import_opengym.dart <openGym checkout> <its commit>');
    exitCode = 64;
    return;
  }
  final [root, commit] = args;
  final german = _readJson('$root/catalogue/i18n/de.json');
  final entries = <String, Map<String, dynamic>>{};
  for (final file in Directory('$root/catalogue/exercises').listSync().whereType<File>()) {
    if (!file.path.endsWith('.json')) continue;
    final entry = _readJson(file.path);
    entries[entry['id'] as String] = entry;
  }

  final core = (_readJson('assets/exercises.json')['exercises'] as List).cast<Map<String, dynamic>>();
  final coreNames = <String>{
    for (final e in core) ...[
      _key(e['name'] as String),
      _key(e['id'] as String),
    ],
  };
  // The animations Kilo's own exercises use are numbered like openGym's
  // entries, which tells which of those Kilo already has under another name.
  final covered = <String>{};
  final gifs = File('lib/data/exercise_gifs.dart').readAsStringSync();
  for (final match in RegExp(r"^  '[^']+': '(\d{4})-", multiLine: true).allMatches(gifs)) {
    final entry = entries[match[1]];
    if (entry != null) covered.add((entry['variantOf'] ?? entry['id']) as String);
  }

  final taken = {...coreNames};
  final lines = <String>[];
  var variants = 0, known = 0, renamed = 0;
  for (final id in entries.keys.toList()..sort()) {
    final entry = entries[id]!;
    if (entry['variantOf'] != null) {
      variants++;
      continue;
    }
    final english = entry['name'] as String;
    final localized = (german[id] as Map<String, dynamic>?)?['name'] as String?;
    final base = _clean(localized ?? _capitalized(english));
    if ((covered.contains(id) && !_borrowed.contains(english)) ||
        coreNames.contains(_key(english)) ||
        coreNames.contains(_key(base))) {
      known++;
      continue;
    }

    // Plans find their exercise by name alone, so no two may share one.
    var name = base;
    if (taken.contains(_key(name))) {
      final equipment = _equipment[entry['equipment']] ?? entry['equipment'];
      name = '$base ($equipment)';
      for (var i = 2; taken.contains(_key(name)); i++) {
        name = '$base ($equipment $i)';
      }
      renamed++;
    }
    taken.add(_key(name));

    final muscles = _activation(entry);
    lines.add(jsonEncode({
      'id': 'opengym_$id',
      'name': name,
      'category': _byBodyPart[entry['bodyPart']] ?? _byTarget[entry['target']]!,
      if (muscles.isNotEmpty) 'muscles': muscles,
    }));
  }

  File('assets/exercises_opengym.json').writeAsStringSync('{"version":1,\n'
      '"source":"openGym, https://github.com/DuarteSantos8/openGym",\n'
      '"commit":${jsonEncode(commit)},\n'
      '"license":"AGPL-3.0, parts MIT -- see exercises_opengym.LICENSE.md",\n'
      '"exercises":[\n${lines.join(',\n')}\n]}\n');
  print('${lines.length} exercises written ($renamed renamed to stay unique); '
      'left out $variants figure variants and $known Kilo already has.');
}
