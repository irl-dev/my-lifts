import 'dart:convert';
import 'dart:io';

import 'package:clock/clock.dart';

enum Progression {
  reps('Reps'),
  weight('Weight'),
  doubleProgression('Double Progression');

  const Progression(this.label);
  final String label;
}

String kg(int grams) =>
    (grams / 1000).toString().replaceFirst(RegExp(r'\.0$'), '');

enum BodyUnit {
  kilograms('kg', 1000),
  pounds('lb', 453.59237);

  const BodyUnit(this.label, this.grams);
  final String label;
  final double grams;

  String number(int weight) => this == kilograms
      ? kg(weight)
      : (weight / grams).toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');

  String format(int weight) => '${number(weight)} $label';
}

class Lift {
  Lift(
    this.name,
    this.equipment, {
    int? reps,
    this.minimum = 5,
    this.maximum = 8,
    this.grams = 20000,
    this.increment = 2500,
    this.mode = Progression.reps,
    int sets = 3,
    List<int?>? actual,
  }) : reps = reps ?? minimum,
       actual = actual ?? List.filled(sets, null);
  final String name, equipment;
  final int reps, minimum, maximum, grams, increment;
  final Progression mode;
  final List<int?> actual;

  Lift next() {
    var target = reps, load = grams;
    if (actual.isNotEmpty &&
        actual.every((count) => count != null && count >= reps)) {
      if (mode == Progression.weight) {
        load += increment;
      } else if (reps < maximum) {
        target++;
      } else if (mode == Progression.doubleProgression) {
        load += increment;
        target = minimum;
      }
    }
    return Lift(
      name,
      equipment,
      reps: target,
      minimum: minimum,
      maximum: maximum,
      grams: load,
      increment: increment,
      mode: mode,
      sets: actual.length,
    );
  }

  Map<String, dynamic> toJson() => {
    'name': name,
    'equipment': equipment,
    'reps': reps,
    'minimum': minimum,
    'maximum': maximum,
    'grams': grams,
    'increment': increment,
    'mode': mode.name,
    'actual': actual,
  };
  factory Lift.fromJson(Map<String, dynamic> j) => Lift(
    j['name'],
    j['equipment'],
    reps: j['reps'],
    minimum: j['minimum'],
    maximum: j['maximum'],
    grams: j['grams'],
    increment: j['increment'],
    mode: Progression.values.byName(j['mode']),
    actual: List<int?>.from(j['actual']),
  );
}

class Session {
  Session(this.lifts, this.started, this.finished, {this.name});
  final String? name;
  final List<Lift> lifts;
  final DateTime? started, finished;
  Duration? get duration {
    if (started == null || finished == null || finished!.isBefore(started!)) {
      return null;
    }
    return finished!.difference(started!);
  }

  factory Session.fromJson(dynamic data) {
    // Earlier versions saved only an array of exercises.
    final items = data is List ? data : data['lifts'];
    return Session(
      [for (final item in items) Lift.fromJson(item)],
      data is List ? null : readTime(data['started']),
      data is List ? null : readTime(data['finished']),
      name: data is List ? null : data['name'],
    );
  }
  Map<String, dynamic> toJson() => {
    'lifts': lifts,
    'started': started?.toIso8601String(),
    'finished': finished?.toIso8601String(),
    'name': name,
  };
}

DateTime? readTime(String? value) =>
    value == null ? null : DateTime.parse(value).toUtc();

class Routine {
  Routine(this.name, this.lifts, {this.started});
  final String name;
  List<Lift> lifts;
  DateTime? started;
  bool get hasSets => lifts.any((lift) => lift.actual.any((n) => n != null));
  factory Routine.fromJson(Map<String, dynamic> data) => Routine(
    data['name'] ?? 'My workout',
    [for (final item in data['lifts']) Lift.fromJson(item)],
    started: readTime(data['started']),
  );
  Map<String, dynamic> toJson() => {
    'name': name,
    'lifts': lifts,
    'started': started?.toIso8601String(),
  };
}

class Workout {
  Workout(this.file);
  final File file;
  List<Routine> routines = [];
  int selected = 0;
  int restSeconds = 90;
  bool keepAwake = false;

  String nextSetPrompt(Lift? last) {
    for (final lift in [
      if (last != null && lifts.contains(last)) last,
      ...lifts,
    ]) {
      final index = lift.actual.indexOf(null);
      if (index >= 0) {
        return '${lift.name} · Set ${index + 1} of ${lift.actual.length} · ${lift.reps} reps';
      }
    }
    return 'All sets logged. Finish your workout to save it.';
  }

  BodyUnit bodyUnit = BodyUnit.kilograms;
  // Local calendar date (YYYY-MM-DD) to grams.
  Map<String, int> bodyWeights = {};
  final customExercises = <(String, String)>[];

  void addExercise((String, String) exercise) {
    customExercises.add(exercise);
    try {
      save();
    } on FileSystemException {
      customExercises.removeLast();
      rethrow;
    }
  }

  Routine get current => routines[selected];
  List<Lift> get lifts => routines.isEmpty ? const [] : current.lifts;
  DateTime? get started => routines.isEmpty ? null : current.started;
  List<Session> sessions = [];
  void start() {
    current.started ??= clock.now().toUtc();
  }

  void logSet(Lift lift, int index, int reps) {
    start();
    lift.actual[index] = reps;
  }

  void load() {
    if (!file.existsSync()) return;
    final data = jsonDecode(file.readAsStringSync());
    bodyUnit = data['bodyUnit'] == 'lb' ? BodyUnit.pounds : BodyUnit.kilograms;
    bodyWeights = Map<String, int>.from(data['bodyWeights'] ?? {});
    customExercises.clear();
    for (final item in data['customExercises'] ?? []) {
      customExercises.add((
        item['name'] as String,
        item['equipment'] as String,
      ));
    }
    keepAwake = data['keepAwake'] ?? false;
    restSeconds = data['restSeconds'] ?? 90;
    if (data['routines'] != null) {
      routines = [for (final item in data['routines']) Routine.fromJson(item)];
      selected = data['selected'];
    } else {
      routines = [if (data['lifts'].isNotEmpty) Routine.fromJson(data)];
      selected = 0;
    }
    sessions = [for (final item in data['sessions']) Session.fromJson(item)];
  }

  void finish({DateTime? at}) {
    sessions.add(
      Session(lifts, started, at ?? clock.now().toUtc(), name: current.name),
    );
    current.started = null;
    current.lifts = [for (final lift in lifts) lift.next()];
  }

  void save() {
    final temp = File('${file.path}.tmp');
    temp.writeAsStringSync(
      jsonEncode({
        'routines': routines,
        'selected': selected,
        'restSeconds': restSeconds,
        'keepAwake': keepAwake,
        'bodyUnit': bodyUnit.label,
        'bodyWeights': bodyWeights,
        'customExercises': [
          for (final (name, equipment) in customExercises)
            {'name': name, 'equipment': equipment},
        ],
        'sessions': sessions,
      }),
      flush: true,
    );
    temp.renameSync(file.path);
  }
}
