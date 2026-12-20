import 'package:flutter/material.dart';

import 'workout.dart';

String durationText(Duration? d) {
  if (d == null) return 'Duration unavailable';
  if (d.inHours > 0) return '${d.inHours} h ${d.inMinutes % 60} min';
  if (d.inMinutes > 0) return '${d.inMinutes} min ${d.inSeconds % 60} sec';
  return '${d.inSeconds} sec';
}

class History extends StatelessWidget {
  const History(
    this.sessions, {
    required this.onDelete,
    required this.onClear,
    super.key,
  });
  final List<Session> sessions;
  final ValueChanged<Session> onDelete;
  final VoidCallback onClear;

  Future<void> confirmDeletion(BuildContext context, [Session? session]) async {
    final all = session == null;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(all ? 'Clear workout history?' : 'Delete this workout?'),
        content: Text(
          all
              ? 'All completed workouts will be permanently deleted. Your current workout and progression will stay the same.'
              : 'This workout will be permanently removed from history. Your current workout and progression will stay the same.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(ctx).colorScheme.error,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(all ? 'Delete all' : 'Delete'),
          ),
        ],
      ),
    );
    if (!context.mounted || confirmed != true) return;
    if (session == null) {
      onClear();
    } else {
      onDelete(session);
    }
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'History',
                  style: TextStyle(
                    fontSize: 36,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -1.5,
                  ),
                ),
              ),
              if (sessions.isNotEmpty)
                PopupMenuButton<String>(
                  tooltip: 'History options',
                  icon: const Icon(Icons.more_horiz),
                  onSelected: (_) => confirmDeletion(context),
                  itemBuilder: (context) => [
                    PopupMenuItem(
                      value: 'clear',
                      child: Text(
                        'Clear workout history',
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                  ],
                ),
            ],
          ),
          const SizedBox(height: 18),
          Expanded(
            child: sessions.isEmpty
                ? const Center(
                    child: Text('Finished workouts will appear here.'),
                  )
                : ListView.separated(
                    itemCount: sessions.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 12),
                    itemBuilder: (context, index) {
                      final session = sessions[sessions.length - 1 - index];
                      return Material(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(18),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => SessionDetails(session),
                            ),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(18),
                            child: Row(
                              children: [
                                Expanded(child: Summary(session)),
                                IconButton(
                                  tooltip: 'Delete workout',
                                  icon: const Icon(Icons.delete_outline),
                                  onPressed: () =>
                                      confirmDeletion(context, session),
                                ),
                                const Icon(Icons.chevron_right),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    ),
  );
}

class Summary extends StatelessWidget {
  const Summary(this.session, {super.key});
  final Session session;
  @override
  Widget build(BuildContext context) {
    final start = session.started?.toLocal();
    final end = session.finished?.toLocal();
    final date = start ?? end;
    String time(DateTime d) => TimeOfDay.fromDateTime(d).format(context);
    final count = session.lifts.expand((l) => l.actual).whereType<int>().length;
    final length = session.lifts.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (session.name != null)
          Text(
            session.name!,
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: Theme.of(context).colorScheme.primary,
            ),
          ),
        Text(
          date == null
              ? 'Earlier workout'
              : MaterialLocalizations.of(context).formatFullDate(date),
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 6),
        Text(
          end == null
              ? 'Date and time unavailable'
              : start == null
              ? 'Finished at ${time(end)}'
              : '${time(start)} – ${time(end)}',
          style: TextStyle(
            color: Theme.of(context).colorScheme.primary,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            const Icon(Icons.timer_outlined, size: 17),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                session.duration == null
                    ? 'Duration unavailable'
                    : 'Total time: ${durationText(session.duration)}',
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          '$length ${length == 1 ? "exercise" : "exercises"}  ·  $count ${count == 1 ? "set" : "sets"} logged',
        ),
      ],
    );
  }
}

class SessionDetails extends StatelessWidget {
  const SessionDetails(this.session, {super.key});
  final Session session;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Workout details')),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Summary(session),
          const SizedBox(height: 20),
          for (final lift in session.lifts)
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    lift.equipment,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                  Text(
                    lift.name,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 20,
                    ),
                  ),
                  Text(
                    '${kg(lift.grams)} kg  ·  ${lift.actual.length} × ${lift.reps} reps planned',
                  ),
                  const Divider(height: 24),
                  for (final (i, n) in lift.actual.indexed)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('Set ${i + 1}'),
                          Text(
                            n == null
                                ? 'Unlogged'
                                : '$n ${n == 1 ? "rep" : "reps"}',
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    ),
  );
}
