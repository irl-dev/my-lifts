import 'bodyweight.dart';

import 'package:clock/clock.dart';

import 'rest.dart';

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import 'editor.dart';
import 'history.dart';
import 'routines.dart';
import 'workout.dart';

const ink = Color(0xff132342),
    royalBlue = Color(0xff204eb4),
    paper = Color(0xfff3f6fc),
    gold = Color(0xffffcf60);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    final dir = await getApplicationSupportDirectory();
    runApp(MyApp(Workout(File('${dir.path}/workout.json'))..load()));
  } catch (_) {
    runApp(
      const MaterialApp(
        home: Scaffold(
          body: Center(
            child: Text('Could not open workout data. Please restart the app.'),
          ),
        ),
      ),
    );
  }
}

class MyApp extends StatelessWidget {
  const MyApp(this.workout, {super.key});
  final Workout workout;
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'My Lifts',
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(seedColor: royalBlue)
          .copyWith(primary: royalBlue, surface: paper, onSurface: ink),
      scaffoldBackgroundColor: paper,
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 54),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          textStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        border: UnderlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
      ),
    ),
    home: WorkoutPage(workout),
  );
}

class WorkoutPage extends StatefulWidget {
  const WorkoutPage(this.workout, {super.key});
  final Workout workout;
  @override
  State<WorkoutPage> createState() => _WorkoutPageState();
}

class _WorkoutPageState extends State<WorkoutPage> {
  final rest = RestTimer();
  (Lift, int)? lastSet;

  bool awake = false;
  String? lastWarning;

  void syncScreen() {
    final enabled = workout.keepAwake && workout.started != null;
    if (enabled == awake) return;
    awake = enabled;
    rest.keepAwake(enabled);
  }

  @override
  void initState() {
    super.initState();
    syncScreen();
    rest.onWarning = (message) {
      if (!mounted || lastWarning == message) return;
      lastWarning = message;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(message),
          action: SnackBarAction(
            label: 'Settings',
            onPressed: rest.openSettings,
          ),
        ),
      );
    };
  }

  @override
  void dispose() {
    if (awake) rest.keepAwake(false);
    rest.dispose();
    super.dispose();
  }

  void startRest() =>
      rest.start(workout.restSeconds, workout.nextSetPrompt(lastSet?.$1));

  Future<void> adjustRest() async {
    final settings = await pickRest(
      context,
      workout.restSeconds,
      workout.keepAwake,
    );
    if (!mounted || settings == null) return;
    final (seconds, enabled) = settings;
    final restart = seconds != workout.restSeconds && rest.value > 0;
    change(() {
      workout.restSeconds = seconds;
      workout.keepAwake = enabled;
    });
    if (restart) startRest();
  }

  int tab = 0;
  Workout get workout => widget.workout;
  List<Lift> get lifts => workout.lifts;
  void change(VoidCallback action, [String? message]) {
    setState(action);
    syncScreen();
    try {
      workout.save();
    } on FileSystemException {
      message = 'Could not save. Check device storage.';
    }
    if (message != null) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<void> editRoutine(Routine? original) async {
    final result = await Navigator.push<Routine>(
      context,
      MaterialPageRoute(builder: (_) => RoutineEditor(workout, original)),
    );
    if (!mounted || result == null) return;
    rest.stop();
    change(() {
      if (original == null) {
        workout.routines.add(result);
      } else {
        workout.routines[workout.routines.indexOf(original)] = result;
      }
      workout.selected = workout.routines.indexOf(result);
      tab = 0;
    });
  }

  Future<void> record(Lift lift, int index) async {
    final result = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => RepPicker(lift, index),
    );
    if (mounted && result != null) {
      if (result < 0 && lastSet == (lift, index)) rest.stop();
      change(() => lift.actual[index] = result < 0 ? null : result);
    }
  }

  Future<void> finish() async {
    final ended = clock.now().toUtc();
    final empty = !workout.current.hasSets;
    final missing = lifts.any((l) => l.actual.contains(null));
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(empty ? 'Discard empty workout?' : 'Finish workout?'),
        content: Text(
          empty
              ? 'No sets logged. Stop the timer without saving a workout?'
              : missing
              ? 'Exercises with unlogged sets will repeat their targets.'
              : 'Save your sets and calculate the next targets?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(empty ? 'Discard' : 'Finish'),
          ),
        ],
      ),
    );
    if (mounted && yes == true) {
      rest.stop();
      if (empty) {
        change(() => workout.current.started = null);
        return;
      }
      change(
        () => workout.finish(at: ended),
        'Workout saved. Next targets are ready.',
      );
    }
  }

  void scrollToNextSet() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || tab != 0) return;
      final next = lifts
          .where((lift) => lift.actual.contains(null))
          .firstOrNull;
      if (next == null) return;
      final target = GlobalObjectKey(next).currentContext;
      if (target != null) {
        Scrollable.ensureVisible(
          target,
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Widget card(int i) {
    final l = lifts[i];
    Future<void> edit() async {
      final result = await editLift(context, l);
      if (mounted && result != null) change(() => lifts[i] = result);
    }

    return Container(
      key: GlobalObjectKey(l),
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(16, 4, 8, 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: InkWell(
                  onTap: edit,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l.equipment.toUpperCase(),
                        style: const TextStyle(
                          color: royalBlue,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 1.3,
                        ),
                      ),
                      Text(
                        l.name,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 20,
                          letterSpacing: -.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Edit exercise',
                onPressed: edit,
                icon: const Icon(Icons.edit_outlined, size: 20),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(
              '${kg(l.grams)} kg · ${l.actual.length} × ${l.reps} reps',
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
            ),
          ),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final (index, n) in l.actual.indexed)
                Tooltip(
                  message: 'Set ${index + 1}: ${n ?? "unlogged"}',
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(64, 60),
                      textStyle: const TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w800,
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      backgroundColor: n == null
                          ? paper
                          : n >= l.reps
                          ? gold
                          : const Color(0xfffce0df),
                      foregroundColor: const Color(0xff08152e),
                    ),
                    onPressed: () {
                      if (n == null) {
                        change(() => workout.logSet(l, index, l.reps));
                        lastSet = (l, index);
                        startRest();
                        if (!l.actual.contains(null)) scrollToNextSet();
                      } else {
                        record(l, index);
                      }
                    },
                    child: Text('${n ?? l.reps}'),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final total = lifts.expand((l) => l.actual);
    final logged = total.whereType<int>().length;
    final routineItems = [
      for (final (i, routine) in workout.routines.indexed)
        DropdownMenuItem(
          value: i,
          child: Text(routine.name, overflow: TextOverflow.ellipsis),
        ),
    ];
    void selectRoutine(int? i) {
      if (i != null && i != workout.selected) {
        rest.stop();
        change(() => workout.selected = i);
      }
    }

    return Scaffold(
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (value) => setState(() => tab = value),
        backgroundColor: Colors.white,
        indicatorColor: gold,
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.fitness_center),
            label: 'Workout',
          ),
          NavigationDestination(
            icon: Icon(Icons.view_list_outlined),
            label: 'Routines',
          ),
          NavigationDestination(icon: Icon(Icons.history), label: 'History'),
          NavigationDestination(
            icon: Icon(Icons.monitor_weight_outlined),
            label: 'Weight',
          ),
        ],
      ),
      body: tab == 1
          ? RoutinesPage(workout.routines, editRoutine)
          : tab == 2
          ? History(
              workout.sessions,
              onDelete: (session) =>
                  change(() => workout.sessions.remove(session)),
              onClear: () => change(workout.sessions.clear),
            )
          : tab == 3
          ? BodyWeightPage(
              workout.bodyWeights,
              workout.bodyUnit,
              (unit) => change(() => workout.bodyUnit = unit),
              (date, grams) {
                change(() {
                  if (grams == null) {
                    workout.bodyWeights.remove(date);
                  } else {
                    workout.bodyWeights[date] = grams;
                  }
                });
              },
            )
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 2, 20, 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const Expanded(
                          child: FittedBox(
                            alignment: Alignment.centerLeft,
                            fit: BoxFit.scaleDown,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.fitness_center,
                                  color: royalBlue,
                                  size: 22,
                                ),
                                SizedBox(width: 8),
                                Text(
                                  'My Lifts',
                                  style: TextStyle(
                                    color: ink,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 20,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        if (lifts.isNotEmpty)
                          RestControls(rest, workout.restSeconds, adjustRest),
                      ],
                    ),
                    const SizedBox(height: 2),
                    if (lifts.isEmpty) ...[
                      const Spacer(),
                      const Center(
                        child: CircleAvatar(
                          radius: 46,
                          backgroundColor: gold,
                          child: Icon(
                            Icons.fitness_center,
                            size: 42,
                            color: royalBlue,
                          ),
                        ),
                      ),
                      const SizedBox(height: 24),
                      const Text(
                        'Build your workout',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                          letterSpacing: -.7,
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Create a named workout and choose your exercises.',
                        textAlign: TextAlign.center,
                      ),
                      const Spacer(),
                      FilledButton.icon(
                        onPressed: () => editRoutine(null),
                        icon: const Icon(Icons.add),
                        label: const Text('Create workout'),
                      ),
                    ] else ...[
                      if (workout.started != null && routineItems.length > 1)
                        DropdownButtonHideUnderline(
                          child: DropdownButton<int>(
                            isDense: true,
                            isExpanded: true,
                            value: workout.selected,
                            items: routineItems,
                            onChanged: selectRoutine,
                            style: const TextStyle(
                              color: ink,
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        )
                      else if (workout.started != null)
                        Text(
                          workout.current.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        )
                      else
                        DropdownButtonFormField<int>(
                          key: ObjectKey(workout.current),
                          initialValue: workout.selected,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            contentPadding: EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                          ),
                          style: const TextStyle(
                            color: ink,
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                          ),
                          items: routineItems,
                          onChanged: selectRoutine,
                        ),
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Row(
                          children: [
                            Expanded(
                              child: LinearProgressIndicator(
                                value: logged / total.length,
                                borderRadius: BorderRadius.circular(8),
                                backgroundColor: const Color(0xffdce5f6),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Text(
                              '$logged/${total.length} sets',
                              semanticsLabel:
                                  '$logged of ${total.length} sets logged',
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        // Keep every scroll target available, including offscreen cards.
                        child: SingleChildScrollView(
                          key: ObjectKey(workout.current),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: List.generate(lifts.length, card),
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      if (workout.started == null && logged == 0)
                        FilledButton(
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(0, 48),
                          ),
                          onPressed: () => change(workout.start),
                          child: const Text('Start Workout'),
                        )
                      else
                        FilledButton(
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(0, 48),
                          ),
                          onPressed: finish,
                          child: Wrap(
                            alignment: WrapAlignment.center,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 12,
                            children: [
                              const Text('Finish Workout'),
                              if (workout.started case final start?)
                                WorkoutElapsed(start),
                            ],
                          ),
                        ),
                    ],
                  ],
                ),
              ),
            ),
    );
  }
}

class RepPicker extends StatelessWidget {
  const RepPicker(this.lift, this.index, {super.key});
  final Lift lift;
  final int index;
  @override
  Widget build(BuildContext context) {
    final target = lift.reps;
    int? custom;
    final options = {
      for (int i = 0; i <= 12; i++) i,
      target - 1,
      target,
      target + 1,
    }.toList()..sort();
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          20,
          0,
          20,
          20 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '${lift.name}  ·  Set ${index + 1}',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            Text('Actual reps  ·  Target $target'),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final n in options)
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: n == target ? royalBlue : Colors.white,
                      foregroundColor: n == target ? Colors.white : ink,
                      minimumSize: const Size(54, 48),
                      padding: const EdgeInsets.all(8),
                    ),
                    onPressed: () => Navigator.pop(context, n),
                    child: Text('$n'),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            TextField(
              keyboardType: TextInputType.number,
              onChanged: (s) => custom = int.tryParse(s),
              decoration: InputDecoration(
                hintText: 'Other rep count',
                suffixIcon: IconButton(
                  tooltip: 'Log reps',
                  icon: const Icon(Icons.check),
                  onPressed: () {
                    if (custom != null && custom! >= 0) {
                      Navigator.pop(context, custom);
                    }
                  },
                ),
              ),
              onSubmitted: (s) {
                final n = int.tryParse(s);
                if (n != null && n >= 0) Navigator.pop(context, n);
              },
            ),
            if (lift.actual[index] != null)
              TextButton(
                onPressed: () => Navigator.pop(context, -1),
                child: const Text('Clear set'),
              ),
          ],
        ),
      ),
    );
  }
}

class WorkoutElapsed extends StatelessWidget {
  const WorkoutElapsed(this.start, {super.key});
  final DateTime start;

  @override
  Widget build(BuildContext context) => StreamBuilder<int>(
    stream: Stream.periodic(const Duration(seconds: 1), (tick) => tick),
    builder: (_, _) {
      final elapsed = clock.now().toUtc().difference(start);
      final seconds = elapsed.isNegative ? 0 : elapsed.inSeconds;
      final hours = seconds ~/ 3600;
      final minutes = (seconds ~/ 60 % 60).toString().padLeft(2, '0');
      final remainder = (seconds % 60).toString().padLeft(2, '0');
      return Text(
        '${hours > 0 ? "$hours:" : ""}$minutes:$remainder',
        style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
      );
    },
  );
}
