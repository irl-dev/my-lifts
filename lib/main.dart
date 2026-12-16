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
  int tab = 0;
  Workout get workout => widget.workout;
  List<Lift> get lifts => workout.lifts;
  void change(VoidCallback action, [String? message]) {
    setState(action);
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
      MaterialPageRoute(
        builder: (_) => RoutineEditor(workout.routines, original),
      ),
    );
    if (!mounted || result == null) return;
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
      change(() => lift.actual[index] = result < 0 ? null : result);
    }
  }

  Future<void> finish() async {
    final missing = lifts.any((l) => l.actual.contains(null));
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Finish workout?'),
        content: Text(
          missing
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
            child: const Text('Finish'),
          ),
        ],
      ),
    );
    if (mounted && yes == true) {
      change(workout.finish, 'Workout saved. Next targets are ready.');
    }
  }

  Widget card(int i) {
    final l = lifts[i];
    Future<void> edit() async {
      final result = await editLift(context, l);
      if (mounted && result != null) change(() => lifts[i] = result);
    }

    return Container(
      key: ObjectKey(l),
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 16),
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
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(
              '${kg(l.grams)} kg   ·   ${l.actual.length} × ${l.reps} reps',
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
                      minimumSize: const Size(53, 50),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      backgroundColor: n == null
                          ? paper
                          : n >= l.reps
                          ? gold
                          : const Color(0xfffce0df),
                      foregroundColor: ink,
                    ),
                    onPressed: () {
                      if (n == null) {
                        change(() => workout.logSet(l, index, l.reps));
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
            label: 'Workouts',
          ),
          NavigationDestination(icon: Icon(Icons.history), label: 'History'),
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
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.fitness_center, color: royalBlue, size: 18),
                        SizedBox(width: 8),
                        Text(
                          'MY LIFTS',
                          style: TextStyle(
                            color: royalBlue,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 2,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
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
                      DropdownButtonFormField<int>(
                        key: ObjectKey(workout.current),
                        initialValue: workout.selected,
                        isExpanded: true,
                        decoration: const InputDecoration(labelText: 'Workout'),
                        style: const TextStyle(
                          color: ink,
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                        items: [
                          for (final (i, routine) in workout.routines.indexed)
                            DropdownMenuItem(
                              value: i,
                              child: Text(
                                routine.name,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                        onChanged: (i) {
                          if (i != null) change(() => workout.selected = i);
                        },
                      ),
                      const SizedBox(height: 14),
                      Text(
                        '$logged of ${total.length} sets logged',
                        textAlign: TextAlign.center,
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        child: LinearProgressIndicator(
                          value: logged / total.length,
                          borderRadius: BorderRadius.circular(8),
                          backgroundColor: const Color(0xffdce5f6),
                        ),
                      ),
                      Expanded(
                        child: ListView.builder(
                          key: ObjectKey(workout.current),
                          itemCount: lifts.length,
                          itemBuilder: (_, i) => card(i),
                        ),
                      ),
                      FilledButton(
                        onPressed: logged == 0 ? null : finish,
                        child: const Text('Finish Workout'),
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
