import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:my_lifts/main.dart';
import 'package:my_lifts/workout.dart';

void main() {
  testWidgets(
    'switching routines preserves separate sets, selection and progression',
    (t) async {
      final dir = Directory.systemTemp.createTempSync();
      addTearDown(() => dir.deleteSync(recursive: true));
      final file = File('${dir.path}/routines.json');
      final workout = Workout(file);
      for (final name in ['Upper A', 'Upper B']) {
        workout.routines.add(
          Routine(name, [Lift('Bench Press', 'Barbell', sets: 1)]),
        );
      }
      await t.pumpWidget(MyApp(workout));
      Future<void> tap(String label) async {
        await t.tap(find.text(label).last);
        await t.pumpAndSettle();
      }

      await tap('5');
      final firstStart = workout.started;
      await tap('Upper A');
      await tap('Upper B');
      expect(workout.current.name, 'Upper B');
      expect(workout.lifts.single.actual, [null]);
      await tap('5');
      await tap('Finish Workout');
      await tap('Finish');
      final restored = Workout(file)..load();
      expect(restored.current.name, 'Upper B');
      expect(restored.lifts.single.reps, 6);
      expect(restored.sessions.single.name, 'Upper B');
      expect(restored.routines.first.started, firstStart);
      expect(restored.routines.first.lifts.single.actual, [5]);
      await tap('Upper B');
      await tap('Upper A');
      expect(workout.lifts.single.reps, 5);
      expect(workout.lifts.single.actual, [5]);
    },
  );

  testWidgets('delete one or all sessions without changing current progress', (
    t,
  ) async {
    final dir = Directory.systemTemp.createTempSync();
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/history.json');
    final workout = Workout(file)
      ..routines.add(Routine('Arms', [Lift('Curl', 'Dumbbell', sets: 1)]));
    for (var i = 5; i <= 7; i++) {
      workout.logSet(workout.lifts.single, 0, i);
      workout.finish();
    }
    workout.logSet(workout.lifts.single, 0, 8);
    workout.save();
    await t.pumpWidget(MyApp(workout));
    Future<void> tap(Finder f) async {
      await t.tap(f);
      await t.pumpAndSettle();
    }

    await tap(find.text('History'));
    await tap(find.byTooltip('Delete workout').first);
    await tap(find.text('Cancel'));
    expect(workout.sessions.length, 3);
    await tap(find.byTooltip('Delete workout').first);
    await tap(find.text('Delete'));
    expect((Workout(file)..load()).sessions.map((s) => s.lifts.single.reps), [
      5,
      6,
    ]);
    await tap(find.text('Clear all'));
    await tap(find.text('Cancel'));
    expect(workout.sessions.length, 2);
    await tap(find.text('Clear all'));
    await tap(find.text('Delete all'));
    expect(find.text('Finished workouts will appear here.'), findsOneWidget);
    final restored = Workout(file)..load();
    expect(restored.sessions, isEmpty);
    expect(restored.lifts.single.reps, 8);
    expect(restored.lifts.single.actual, [8]);
    expect(restored.started, workout.started);
  });

  test('legacy workouts and in-progress start time survive reload', () {
    final dir = Directory.systemTemp.createTempSync();
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/sessions.json');
    final lift = Lift('Curl', 'Dumbbell');
    file.writeAsStringSync(
      jsonEncode({
        'lifts': [lift],
        'sessions': [
          [lift],
        ],
      }),
    );
    final workout = Workout(file)..load();
    workout.logSet(workout.lifts.single, 0, 5);
    workout.save();
    final resumed = Workout(file)..load();
    expect(resumed.started, isNotNull);
    expect(resumed.started, workout.started);
    resumed.finish();
    expect(resumed.sessions.first.duration, isNull);
    expect(resumed.sessions.first.lifts.single.name, 'Curl');
    expect(resumed.sessions.last.started, workout.started);
    expect(
      resumed.sessions.last.duration,
      resumed.sessions.last.finished!.difference(workout.started!),
    );
  });

  Lift sample(
    Progression mode, {
    int reps = 6,
    List<int?> actual = const [7, 6, 6],
  }) => Lift(
    'Squat',
    'Barbell',
    mode: mode,
    reps: reps,
    maximum: 7,
    actual: actual,
  );
  test('reps advance one and cap', () {
    expect(sample(Progression.reps).next().reps, 7);
    final capped = sample(Progression.reps, reps: 7, actual: [7, 7, 7]).next();
    expect((capped.reps, capped.grams), (7, 20000));
  });
  test('weight keeps reps fixed', () {
    final next = sample(Progression.weight).next();
    expect((next.reps, next.grams), (6, 22500));
    expect(next.actual, [null, null, null]);
  });
  test('double progression reaches max before increasing load', () {
    final next = sample(Progression.doubleProgression).next();
    expect((next.reps, next.grams), (7, 20000));
    next.actual.fillRange(0, 3, 7);
    final reset = next.next();
    expect((reset.reps, reset.grams), (5, 22500));
  });
  for (final mode in Progression.values) {
    test('$mode repeats after short or missing set', () {
      for (final n in [5, 0, null]) {
        final next = sample(mode, actual: [6, n, 8]).next();
        expect((next.reps, next.grams), (6, 20000));
      }
    });
  }
  testWidgets('editing a restored exercise keeps earned reps', (t) async {
    final dir = Directory.systemTemp.createTempSync();
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/progress.json');
    Workout(file)
      ..routines.add(
        Routine('Arms', [
          Lift(
            'Curl',
            'Dumbbell',
            minimum: 6,
            mode: Progression.reps,
            actual: [6, 6],
          ),
        ]),
      )
      ..finish()
      ..save();
    await t.pumpWidget(MyApp(Workout(file)..load()));
    await t.tap(find.byTooltip('Edit exercise'));
    await t.pumpAndSettle();
    expect(find.text('Target reps'), findsNothing);
    await t.ensureVisible(find.text('Save changes'));
    await t.tap(find.text('Save changes'));
    await t.pumpAndSettle();
    expect((Workout(file)..load()).lifts.single.reps, 7);
    expect(find.text('7'), findsNWidgets(2));
  });
  testWidgets('create, record, reload and finish', (t) async {
    await t.binding.setSurfaceSize(const Size(360, 740));
    addTearDown(() => t.binding.setSurfaceSize(null));
    final dir = Directory.systemTemp.createTempSync();
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/test.json');
    final workout = Workout(file);
    await t.pumpWidget(MyApp(workout));
    Future<void> tap(String label) async {
      final finder = find.text(label);
      await t.ensureVisible(finder);
      await t.tap(finder);
      await t.pumpAndSettle();
    }

    await tap('Workouts');
    await tap('Create workout');
    await t.enterText(find.byType(TextField), 'Legs');
    await tap('Add exercise');
    await t.enterText(find.byType(TextField), 'trap bar dead');
    await t.pumpAndSettle();
    await tap('Deadlift');
    for (final label in [
      'Sets',
      'Minimum reps',
      'Maximum reps',
      'Starting kg',
      'Increment (kg)',
      'Progression',
    ]) {
      final text = find.text(label);
      final box = find.ancestor(
        of: text,
        matching: find.byType(InputDecorator),
      );
      expect(
        t.getTopLeft(text).dy,
        greaterThan(t.getTopLeft(box).dy),
        reason: label,
      );
    }
    expect(find.text('Starting reps'), findsNothing);
    await t.enterText(find.byType(TextField).at(1), '4');
    await tap('Add to workout');
    await tap('Save workout');
    expect(find.text('4'), findsNWidgets(3));
    expect(workout.lifts.single.actual, [null, null, null]);
    for (int i = 0; i < 3; i++) {
      await t.tap(find.text('4').at(i));
      await t.pumpAndSettle();
      expect(find.byType(RepPicker), findsNothing);
      expect((Workout(file)..load()).lifts.single.actual[i], 4);
    }
    await t.tap(find.text('4').first);
    await t.pumpAndSettle();
    await t.tap(
      find.descendant(of: find.byType(RepPicker), matching: find.text('6')),
    );
    await t.pumpAndSettle();
    expect((Workout(file)..load()).lifts.single.actual, [6, 4, 4]);
    await tap('Finish Workout');
    await tap('Finish');
    await t.pump(const Duration(seconds: 5));
    await t.pumpAndSettle();
    await tap('History');
    await tap('1 exercise  ·  3 sets logged');
    expect(find.text('Workout details'), findsOneWidget);
    expect(find.text('6 reps'), findsOneWidget);
    await t.pageBack();
    await t.pumpAndSettle();
    await t.tap(find.byIcon(Icons.fitness_center).last);
    await t.pumpAndSettle();
    expect(find.text('5'), findsNWidgets(3));
    final restored = Workout(file)..load();
    expect(restored.started, isNull);
    expect(restored.sessions.single.name, "Legs");
    expect(restored.sessions.single.duration, isNotNull);
    expect(restored.lifts.single.mode, Progression.reps);
    expect(restored.lifts.single.grams, 20000);
    expect(restored.lifts.single.reps, 5);
    expect(restored.sessions.single.lifts.single.actual, [6, 4, 4]);
  });
}
