import 'package:flutter/material.dart';

import 'editor.dart';
import 'workout.dart';

class RoutinesPage extends StatelessWidget {
  const RoutinesPage(this.routines, this.edit, {super.key});
  final List<Routine> routines;
  final void Function(Routine?) edit;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Routines',
                  style: TextStyle(
                    fontSize: 36,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -1.5,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Privacy policy',
                icon: const Icon(Icons.privacy_tip_outlined),
                onPressed: () async {
                  final policy = await DefaultAssetBundle.of(context)
                      .loadString('assets/privacy.txt');
                  if (!context.mounted) return;
                  showDialog<void>(
                    context: context,
                    builder: (context) => AlertDialog(
                      scrollable: true,
                      content: SelectableText(policy),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(context),
                          child: const Text('Close'),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ],
          ),
          const SizedBox(height: 18),
          Expanded(
            child: routines.isEmpty
                ? const Center(child: Text('Create a workout to get started.'))
                : ListView.separated(
                    itemCount: routines.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 12),
                    itemBuilder: (context, i) {
                      final routine = routines[i];
                      return Material(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(18),
                        clipBehavior: Clip.antiAlias,
                        child: ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 18,
                            vertical: 8,
                          ),
                          title: Text(
                            routine.name,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 20,
                            ),
                          ),
                          subtitle: Text(
                            routine.lifts.map((l) => l.name).join(' • '),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: const Icon(Icons.edit_outlined),
                          onTap: () => edit(routine),
                        ),
                      );
                    },
                  ),
          ),
          FilledButton.icon(
            onPressed: () => edit(null),
            icon: const Icon(Icons.add),
            label: const Text('Create workout'),
          ),
        ],
      ),
    ),
  );
}

class RoutineEditor extends StatefulWidget {
  const RoutineEditor(this.workout, this.original, {super.key});
  final Workout workout;
  final Routine? original;
  @override
  State<RoutineEditor> createState() => _RoutineEditorState();
}

class _RoutineEditorState extends State<RoutineEditor> {
  late final name = TextEditingController(text: widget.original?.name);
  late final lifts = <Lift>[...?widget.original?.lifts];
  String? error;
  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  void save() {
    final title = name.text.trim();
    if (title.isEmpty ||
        widget.workout.routines.any(
          (r) =>
              r != widget.original &&
              r.name.toLowerCase() == title.toLowerCase(),
        )) {
      setState(
        () => error = title.isEmpty
            ? 'Enter a workout name'
            : 'Choose a different name',
      );
      return;
    }
    final routine = Routine(title, lifts);
    routine.started = widget.original?.started;
    Navigator.pop(context, routine);
  }

  Future<void> add() async {
    FocusScope.of(context).unfocus();
    final lift = await Navigator.push<Lift>(
      context,
      MaterialPageRoute(builder: (_) => Library(widget.workout)),
    );
    if (mounted && lift != null) setState(() => lifts.add(lift));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.original == null ? 'New workout' : 'Edit workout'),
    ),
    body: SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: name,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: 'Workout name',
                hintText: 'Upper body',
                errorText: error,
              ),
            ),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                const Text(
                  'Exercises',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                TextButton.icon(
                  onPressed: add,
                  icon: const Icon(Icons.add),
                  label: const Text('Add exercise'),
                ),
              ],
            ),
            Expanded(
              child: ReorderableListView.builder(
                buildDefaultDragHandles: false,
                itemCount: lifts.length,
                onReorderItem: (from, to) =>
                    setState(() => lifts.insert(to, lifts.removeAt(from))),
                itemBuilder: (context, i) {
                  final l = lifts[i];
                  return Card(
                    key: ObjectKey(l),
                    color: Colors.white,
                    elevation: 0,
                    child: ListTile(
                      contentPadding: const EdgeInsets.only(left: 10),
                      leading: ReorderableDragStartListener(
                        index: i,
                        child: const Padding(
                          padding: EdgeInsets.symmetric(vertical: 10),
                          child: Icon(Icons.drag_indicator),
                        ),
                      ),
                      title: Text(
                        l.name,
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      subtitle: Text(
                        '${l.equipment}\n${l.actual.length} × ${l.reps} reps  ·  ${kg(l.grams)} kg',
                      ),
                      onTap: () async {
                        final result = await editLift(context, l);
                        if (mounted && result != null) {
                          setState(() => lifts[i] = result);
                        }
                      },
                      trailing: IconButton(
                        tooltip: 'Remove exercise',
                        onPressed: () => setState(() => lifts.removeAt(i)),
                        icon: const Icon(Icons.remove_circle_outline),
                      ),
                    ),
                  );
                },
              ),
            ),
            FilledButton(
              onPressed: lifts.isEmpty ? null : save,
              child: const Text('Save workout'),
            ),
          ],
        ),
      ),
    ),
  );
}
