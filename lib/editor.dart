import 'package:flutter/material.dart';

import 'workout.dart';

const catalog = {
  'Barbell': [
    'Back Squat',
    'Bench Press',
    'Deadlift',
    'Overhead Press',
    'Bent-Over Row',
    'Front Squat',
    'Romanian Deadlift',
    'Hip Thrust',
  ],
  'Dumbbell': [
    'Bench Press',
    'Shoulder Press',
    'Goblet Squat',
    'Single-Arm Row',
    'Biceps Curl',
    'Lateral Raise',
    'Reverse Lunge',
    'Romanian Deadlift',
  ],
  'EZ-bar': ['Biceps Curl', 'Reverse Curl', 'Skull Crusher'],
  'Trap-bar': ['Deadlift', 'Shrug', 'Squat'],
  'Bodyweight': [
    'Pull-Up',
    'Push-Up',
    'Chin-Up',
    'Dip',
    'Squat',
    'Inverted Row',
    'Hanging Leg Raise',
  ],
};

class Library extends StatefulWidget {
  const Library({super.key});
  @override
  State<Library> createState() => _LibraryState();
}

class _LibraryState extends State<Library> {
  String query = '';
  @override
  Widget build(BuildContext context) {
    String normalize(String s) =>
        s.toLowerCase().replaceAll(RegExp('[^a-z0-9]'), '');
    final matches = [
      for (final group in catalog.entries)
        for (final name in group.value)
          if (query
              .split(' ')
              .every(
                (word) =>
                    normalize('${group.key} $name').contains(normalize(word)),
              ))
            (name, group.key),
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('Add exercise')),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: TextField(
                onChanged: (s) => setState(() => query = s),
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search),
                  hintText: 'Search exercises or equipment',
                ),
              ),
            ),
            if (matches.isEmpty) const Text('No exercises found'),
            Expanded(
              child: ListView.builder(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                itemCount: matches.length,
                itemBuilder: (context, i) {
                  final (name, gear) = matches[i];
                  final body = gear == 'Bodyweight';
                  return ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                    title: Text(name),
                    subtitle: Text(gear),
                    trailing: const Icon(Icons.add_circle_outline),
                    onTap: () async {
                      final result = await editLift(
                        context,
                        Lift(
                          name,
                          gear,
                          grams: body
                              ? 0
                              : gear == 'Dumbbell'
                              ? 10000
                              : 20000,
                        ),
                        adding: true,
                      );
                      if (context.mounted && result != null) {
                        Navigator.pop(context, result);
                      }
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Future<Lift?> editLift(
  BuildContext context,
  Lift lift, {
  bool adding = false,
}) => Navigator.push<Lift>(
  context,
  MaterialPageRoute(builder: (_) => Editor(lift, adding)),
);

class Editor extends StatefulWidget {
  const Editor(this.lift, this.adding, {super.key});
  final Lift lift;
  final bool adding;
  @override
  State<Editor> createState() => _EditorState();
}

class _EditorState extends State<Editor> {
  late final l = widget.lift;
  late var mode = l.mode;
  late final fields = [
    l.actual.length,
    l.minimum,
    l.maximum,
    kg(l.grams),
    kg(l.increment),
  ].map((v) => TextEditingController(text: '$v')).toList();
  String? error;
  @override
  void dispose() {
    for (final c in fields) {
      c.dispose();
    }
    super.dispose();
  }

  void submit() {
    final values = fields
        .map((c) => c.text.trim().replaceAll(',', '.'))
        .toList();
    int count(int i) => int.tryParse(values[i]) ?? 0;
    int grams(int i) =>
        RegExp(r'^(?:\d+\.?\d{0,3}|\.\d{1,3})$').hasMatch(values[i]) &&
            values[i].length <= 10
        ? (double.parse(values[i]) * 1000).round()
        : -1;
    final sets = count(0), min = count(1), max = count(2);
    String? issue;
    if (sets < 1 || sets > 100) {
      issue = 'Choose between 1 and 100 sets.';
    } else if (min < 1 || max < min) {
      issue = 'Minimum reps must be positive and no greater than maximum reps.';
    } else if (grams(3) < 0 || grams(4) < (mode == Progression.reps ? 0 : 1)) {
      issue = 'Use a nonnegative weight and a positive increment for weight increases. Enter up to 3 decimal places.';
    }
    if (issue != null) {
      setState(() => error = issue);
      return;
    }
    Navigator.pop(
      context,
      Lift(
        l.name,
        l.equipment,
        mode: mode,
        reps: widget.adding ? null : l.reps.clamp(min, max),
        minimum: min,
        maximum: max,
        grams: grams(3),
        increment: grams(4),
        actual: List.generate(
          sets,
          (i) => i < l.actual.length ? l.actual[i] : null,
        ),
      ),
    );
  }

  Widget field(int i, String label) => Expanded(
    child: TextField(
      controller: fields[i],
      keyboardType: TextInputType.numberWithOptions(decimal: i >= 3),
      onTap: () => fields[i].selection = TextSelection(
        baseOffset: 0,
        extentOffset: fields[i].text.length,
      ),
      decoration: InputDecoration(labelText: label),
    ),
  );
  Widget pair(int i, String a, String b) => Padding(
    padding: const EdgeInsets.only(bottom: 20),
    child: Row(
      children: [field(i, a), const SizedBox(width: 14), field(i + 1, b)],
    ),
  );
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(l.equipment)),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(l.name, style: Theme.of(context).textTheme.headlineMedium),
          const SizedBox(height: 28),
          Row(children: [field(0, 'Sets')]),
          const SizedBox(height: 20),
          pair(1, 'Minimum reps', 'Maximum reps'),
          pair(
            3,
            widget.adding ? 'Starting kg' : 'Weight (kg)',
            'Increment (kg)',
          ),
          DropdownButtonFormField(
            isExpanded: true,
            initialValue: mode,
            decoration: const InputDecoration(labelText: 'Progression'),
            items: [
              for (final m in Progression.values)
                DropdownMenuItem(value: m, child: Text(m.label)),
            ],
            onChanged: (v) => setState(() => mode = v!),
          ),
          const SizedBox(height: 14),
          Text(switch (mode) {
            Progression.reps => 'Add one rep per set up to the maximum.',
            Progression.weight =>
              'Add the weight increment and keep reps fixed.',
            Progression.doubleProgression => 'Add one rep per set. After completing the maximum, increase weight and return to the minimum.',
          }),
          if (error != null)
            Text(
              error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: submit,
            child: Text(widget.adding ? 'Add to workout' : 'Save changes'),
          ),
        ],
      ),
    ),
  );
}
