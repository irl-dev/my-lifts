import 'package:clock/clock.dart';
import 'package:my_lifts/rest.dart';

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:my_lifts/main.dart';
import 'package:my_lifts/workout.dart';

void main() {
  testWidgets('privacy policy is available offline before setup', (t) async {
    await t.pumpWidget(MyApp(Workout(File('unused.json'))));
    await t.tap(find.text('Routines'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Privacy policy'));
    await t.pumpAndSettle();
    expect(find.textContaining('irldev@outlook.com'), findsOneWidget);
    await t.tap(find.text('Close'));
    await t.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('compact workout fits three cards and advances on completion', (
    t,
  ) async {
    // 390 x 844 phone excluding the top and bottom safe areas.
    await t.binding.setSurfaceSize(const Size(390, 763));
    addTearDown(() => t.binding.setSurfaceSize(null));
    final dir = Directory.systemTemp.createTempSync();
    addTearDown(() => dir.deleteSync(recursive: true));
    final lifts = List.generate(
      7,
      (i) => Lift('Bench Press', 'Barbell', sets: 3),
    );
    final workout = Workout(File('${dir.path}/workout.json'))
      ..routines.add(Routine('Push', lifts));
    await t.pumpWidget(MyApp(workout));
    final list = find.byType(SingleChildScrollView).first;
    Finder card(int i) => find.byKey(GlobalObjectKey(lifts[i]));
    expect(
      t.getBottomLeft(card(2)).dy,
      lessThanOrEqualTo(t.getBottomLeft(list).dy),
    );
    await t.tap(find.text('Start Workout'));
    await t.pumpAndSettle();
    expect(find.byType(DropdownButtonFormField<int>), findsNothing);
    expect(find.text('Push'), findsOneWidget);
    for (var i = 1; i <= 3; i++) {
      await t.tap(find.byTooltip('Set $i: unlogged').first);
      await t.pumpAndSettle();
      expect(
        t.getTopLeft(card(i == 3 ? 1 : 0)).dy,
        closeTo(t.getTopLeft(list).dy, 1),
      );
    }
    expect(find.text('3/21 sets'), findsOneWidget);
    expect(find.text('Finish Workout').hitTestable(), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('screen stays awake only during workout and alerts follow sets', (
    t,
  ) async {
    final dir = Directory.systemTemp.createTempSync();
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/awake.json');
    final workout = Workout(file)
      ..routines.add(Routine('Push', [Lift('Bench', 'Barbell', sets: 2)]));
    final awake = <bool>[];
    final prompts = <String>[];
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      RestTimer.channel,
      (call) async {
        if (call.method == 'keepAwake') awake.add(call.arguments as bool);
        if (call.method == 'start') {
          prompts.add(call.arguments['prompt'] as String);
        }
        return null;
      },
    );
    await t.pumpWidget(MyApp(workout));
    Future<void> tap(String label) async {
      await t.tap(find.text(label).last);
      await t.pumpAndSettle();
    }

    await tap('Rest 1:30');
    await tap('Keep screen awake');
    await tap('Save');
    expect((Workout(file)..load()).keepAwake, isTrue);
    expect(awake, isEmpty);
    await tap('Start Workout');
    expect(awake, [true]);
    await t.tap(find.text('5').first);
    await t.pumpAndSettle();
    expect(prompts.single, 'Bench · Set 2 of 2 · 5 reps');
    await tap('5');
    expect(prompts.last, contains('All sets logged'));
    await tap('Finish Workout');
    await tap('Finish');
    expect(awake, [true, false]);
  });

  testWidgets('bodyweight units persist without changing workout loads', (
    t,
  ) async {
    final dir = Directory.systemTemp.createTempSync();
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/units.json');
    final workout = Workout(file)
      ..routines.add(Routine('Pull', [Lift('Row', 'Barbell')]));
    workout.bodyWeights['1999-01-01'] = 80000;
    await t.pumpWidget(MyApp(workout));
    Future<void> tap(String label) async {
      await t.tap(find.text(label).last);
      await t.pumpAndSettle();
    }

    await tap('Weight');
    await tap('lb');
    expect(find.text('176.37 lb'), findsNWidgets(2));
    await tap('Log weight');
    expect(find.text('Weight (lb)'), findsOneWidget);
    await t.enterText(find.byType(TextField), '180');
    await tap('Save');
    final saved = Workout(file)..load();
    expect(saved.bodyUnit, BodyUnit.pounds);
    expect(saved.bodyWeights.values, [80000, 81647]);
    expect(saved.lifts.single.grams, 20000);
    await tap('kg');
    await t.drag(find.byType(ListView), const Offset(0, -160));
    await t.pumpAndSettle();
    expect(find.text('81.647 kg'), findsNWidgets(2));
    expect((Workout(file)..load()).bodyWeights, saved.bodyWeights);
  });

  testWidgets('weigh-ins persist, update, chart and delete independently', (
    t,
  ) async {
    final dir = Directory.systemTemp.createTempSync();
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/weights.json');
    final workout = Workout(file)..sessions.add(Session([], null, null));
    workout.bodyWeights['1999-01-01'] = 81000;
    await t.pumpWidget(MyApp(workout));
    Future<void> tap(String label) async {
      await t.tap(find.text(label).last);
      await t.pumpAndSettle();
    }

    await tap('Weight');
    await tap('Log weight');
    await t.enterText(find.byType(TextField), '0');
    await tap('Save');
    expect(find.textContaining('positive weight'), findsOneWidget);
    await t.enterText(find.byType(TextField), '80,5');
    await tap('Save');
    expect(find.textContaining('-0.5 kg since'), findsOneWidget);
    expect((Workout(file)..load()).bodyWeights.values, [81000, 80500]);
    await tap('Log weight');
    expect(find.textContaining('replace the 80.5 kg'), findsOneWidget);
    await t.enterText(find.byType(TextField), '81');
    await tap('Update');
    expect(find.textContaining('0 kg since'), findsOneWidget);
    expect((Workout(file)..load()).bodyWeights.length, 2);
    await t.drag(find.byType(ListView), const Offset(0, -160));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Delete weigh-in').first);
    await t.pumpAndSettle();
    await tap('Delete');
    final saved = Workout(file)..load();
    expect(saved.bodyWeights, {'1999-01-01': 81000});
    expect(saved.sessions.length, 1);
  });

  testWidgets(
    'create custom exercise and reuse it while editing after reload',
    (t) async {
      final dir = Directory.systemTemp.createTempSync();
      addTearDown(() => dir.deleteSync(recursive: true));
      final file = File('${dir.path}/library.json');
      await t.pumpWidget(MyApp(Workout(file)));
      Future<void> tap(String label) async {
        final target = find.text(label).last;
        await t.ensureVisible(target);
        await t.tap(target);
        await t.pumpAndSettle();
      }

      await tap('Create workout');
      await t.enterText(find.byType(TextField), 'Pull');
      await tap('Add exercise');
      await t.enterText(find.byType(TextField), 'Face Pull');
      await t.pumpAndSettle();
      await tap('Create custom exercise');
      final fields = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      );
      await tap('Save exercise');
      expect(
        find.text('Enter an exercise name and equipment.'),
        findsOneWidget,
      );
      await t.enterText(fields.last, ' Cable ');
      await tap('Save exercise');
      await tap('Add to workout');
      await tap('Save workout');
      final restored = Workout(file)..load();
      expect(restored.customExercises, [('Face Pull', 'Cable')]);
      expect(restored.lifts.single.name, 'Face Pull');
      await t.pumpWidget(MyApp(restored));
      await tap('Routines');
      await tap('Pull');
      await tap('Add exercise');
      await t.enterText(find.byType(TextField), 'cable face');
      await t.pumpAndSettle();
      expect(find.text('Face Pull'), findsOneWidget);
      await tap('Create custom exercise');
      await t.enterText(fields.first, 'face pull');
      await t.enterText(fields.last, 'cable');
      await tap('Save exercise');
      expect(
        find.text('Face Pull already exists under Cable.'),
        findsOneWidget,
      );
      await tap('Cancel');
      await tap('Face Pull');
      await tap('Add to workout');
      await tap('Save workout');
      expect((Workout(file)..load()).lifts.length, 2);
    },
  );

  testWidgets(
    'manual timing survives reload and counts time before first set',
    (t) async {
      final dir = Directory.systemTemp.createTempSync();
      addTearDown(() => dir.deleteSync(recursive: true));
      final file = File('${dir.path}/timing.json');
      final workout = Workout(file)
        ..routines.add(Routine('A', [Lift('Bench', 'Barbell', sets: 1)]));
      await t.pumpWidget(MyApp(workout));
      Future<void> tap(String label) async {
        await t.tap(find.text(label));
        await t.pumpAndSettle();
      }

      await tap('Start Workout');
      await tap('Finish Workout');
      await tap('Discard');
      expect(workout.sessions, isEmpty);
      await tap('Start Workout');
      final resumed = Workout(file)..load();
      expect(resumed.started, workout.started);
      await t.pumpWidget(MyApp(resumed));
      await t.pump(const Duration(seconds: 65));
      expect(find.text('01:05'), findsOneWidget);
      await tap('5');
      expect(resumed.started, workout.started);
      final elapsed = clock.now().toUtc().difference(resumed.started!);
      await tap('Finish Workout');
      await t.pump(const Duration(seconds: 8));
      await tap('Finish');
      expect((Workout(file)..load()).sessions.single.duration, elapsed);
      expect(find.text('Start Workout'), findsOneWidget);
      await tap('History');
      final total = 'Total time: 1 min ${elapsed.inSeconds % 60} sec';
      await tap(total);
      expect(find.text(total), findsOneWidget);
    },
  );

  testWidgets('rest duration persists, restarts, chimes once and skips', (
    t,
  ) async {
    final dir = Directory.systemTemp.createTempSync();
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/rest.json');
    final workout = Workout(file)
      ..routines.add(Routine('A', [Lift('Bench', 'Barbell', sets: 3)]));
    final calls = <String>[];
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      RestTimer.channel,
      (call) async {
        calls.add(call.method);
        return null;
      },
    );
    await t.pumpWidget(MyApp(workout));
    final rep = find.widgetWithText(FilledButton, '5').first;
    final size = t.getSize(rep);
    expect(size.width, greaterThanOrEqualTo(64));
    expect(size.height, greaterThanOrEqualTo(60));
    final style = DefaultTextStyle.of(t.element(find.text('5').first)).style;
    expect(style.fontSize, 24);
    expect(style.fontWeight, FontWeight.w800);
    await t.tap(find.text('Rest 1:30'));
    await t.pumpAndSettle();
    t.widget<Slider>(find.byType(Slider)).onChanged!(30);
    await t.pump();
    await t.tap(find.text('Save'));
    await t.pumpAndSettle();
    expect((Workout(file)..load()).restSeconds, 30);
    await t.tap(find.text('5').first);
    await t.pump(const Duration(seconds: 10));
    expect(find.text('Rest 0:20'), findsOneWidget);
    await t.tap(find.text('5').at(1));
    await t.pump(const Duration(seconds: 21));
    expect(calls, ['start', 'start']);
    await t.pump(const Duration(seconds: 9));
    expect(find.byTooltip('Skip rest'), findsNothing);
    await t.tap(find.text('5').last);
    await t.pump();
    await t.tap(find.byTooltip('Skip rest'));
    await t.pump(const Duration(seconds: 35));
    expect(calls, ['start', 'start', 'chime', 'start', 'stop']);
  });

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
    expect(find.text('Clear workout history'), findsNothing);
    await tap(find.byTooltip('History options'));
    await tap(find.text('Clear workout history'));
    await tap(find.text('Cancel'));
    expect(workout.sessions.length, 2);
    await tap(find.byTooltip('History options'));
    await tap(find.text('Clear workout history'));
    await tap(find.text('Delete all'));
    expect(find.byTooltip('History options'), findsNothing);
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
    await t.tap(find.byTooltip('Choose equipment'));
    await t.pumpAndSettle();
    await t.tap(find.text('Barbell').last);
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('Save changes'));
    await t.tap(find.text('Save changes'));
    await t.pumpAndSettle();
    final saved = Workout(file)..load();
    expect(saved.lifts.single.reps, 7);
    expect(saved.lifts.single.equipment, 'Barbell');
    expect(saved.sessions.single.lifts.single.equipment, 'Dumbbell');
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

    await tap('Routines');
    await tap('Create workout');
    await t.enterText(find.byType(TextField), 'Legs');
    await tap('Add exercise');
    await t.enterText(find.byType(TextField), 'trap bar dead');
    await t.pumpAndSettle();
    await tap('Deadlift');
    final field = find.byType(DropdownButtonFormField<Progression>);
    await t.ensureVisible(field);
    await t.pumpAndSettle();
    final bounds = t.getRect(field);
    await t.tap(field);
    await t.pumpAndSettle();
    final menu = find.ancestor(
      of: find.text('Double Progression').last,
      matching: find.byType(ListView),
    );
    expect(t.getRect(menu).left, bounds.left);
    expect(t.getRect(menu).right, bounds.right);
    await t.tap(find.text('Reps').last);
    await t.pumpAndSettle();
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
