import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'workout.dart';

String _day(DateTime date) => date.toIso8601String().split('T').first;

class BodyWeightPage extends StatelessWidget {
  const BodyWeightPage(
    this.entries,
    this.unit,
    this.onUnit,
    this.update, {
    super.key,
  });
  final Map<String, int> entries;
  final BodyUnit unit;
  final ValueChanged<BodyUnit> onUnit;
  final void Function(String, int?) update;

  Future<void> edit(BuildContext context, [String? day]) async {
    final result = await showDialog<(String, int)>(
      context: context,
      builder: (_) => _WeighIn(entries, day, unit),
    );
    if (result != null && context.mounted) update(result.$1, result.$2);
  }

  Future<void> remove(BuildContext context, String day) async {
    final date = MaterialLocalizations.of(
      context,
    ).formatMediumDate(DateTime.parse(day));
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete weigh-in?'),
        content: Text('Remove ${unit.format(entries[day]!)} from $date?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (context.mounted && yes == true) update(day, null);
  }

  @override
  Widget build(BuildContext context) {
    final dates = entries.keys.toList()..sort();
    final values = [for (final date in dates) entries[date]!];
    final labels = MaterialLocalizations.of(context);
    String date(String day) => labels.formatShortDate(DateTime.parse(day));
    final change = values.isEmpty ? 0 : values.last - values.first;
    final theme = Theme.of(context);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Bodyweight',
              style: TextStyle(
                fontSize: 36,
                fontWeight: FontWeight.w800,
                letterSpacing: -1.5,
              ),
            ),
            const SizedBox(height: 8),
            SegmentedButton<BodyUnit>(
              segments: [
                for (final u in BodyUnit.values)
                  ButtonSegment(value: u, label: Text(u.label)),
              ],
              selected: {unit},
              onSelectionChanged: (selection) => onUnit(selection.single),
            ),
            const SizedBox(height: 12),
            if (dates.isEmpty)
              const Expanded(
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.monitor_weight_outlined, size: 56),
                      SizedBox(height: 16),
                      Text(
                        'Log your first weigh-in to start tracking your weight.',
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
              )
            else
              Expanded(
                child: ListView.builder(
                  itemCount: dates.length + 1,
                  itemBuilder: (context, i) {
                    if (i == 0) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Container(
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(18),
                            ),
                            padding: const EdgeInsets.all(18),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('Latest · ${date(dates.last)}'),
                                Text(
                                  unit.format(values.last),
                                  style: TextStyle(
                                    fontSize: 36,
                                    fontWeight: FontWeight.w800,
                                    color: theme.colorScheme.primary,
                                  ),
                                ),
                                if (dates.length == 1)
                                  const Text(
                                    'Add another day to see your trend.',
                                  )
                                else ...[
                                  Text(
                                    '${change > 0 ? "+" : ""}${unit.format(change)} since ${date(dates.first)}',
                                  ),
                                  const SizedBox(height: 16),
                                  _Trend(dates, values, unit),
                                  const SizedBox(height: 8),
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(date(dates.first)),
                                      Text(date(dates.last)),
                                    ],
                                  ),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(height: 20),
                          Text('Weigh-ins', style: theme.textTheme.titleLarge),
                        ],
                      );
                    }
                    final day = dates[dates.length - i];
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(date(day)),
                      subtitle: Text(
                        unit.format(entries[day]!),
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 18,
                        ),
                      ),
                      onTap: () => edit(context, day),
                      trailing: IconButton(
                        tooltip: 'Delete weigh-in',
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () => remove(context, day),
                      ),
                    );
                  },
                ),
              ),
            FilledButton.icon(
              onPressed: () => edit(context),
              icon: const Icon(Icons.add),
              label: const Text('Log weight'),
            ),
          ],
        ),
      ),
    );
  }
}

class _WeighIn extends StatefulWidget {
  const _WeighIn(this.entries, this.day, this.unit);
  final BodyUnit unit;
  final Map<String, int> entries;
  final String? day;
  @override
  State<_WeighIn> createState() => _WeighInState();
}

class _WeighInState extends State<_WeighIn> {
  late String day = widget.day ?? _day(DateTime.now());
  late final field = TextEditingController(
    text: widget.day == null ? '' : widget.unit.number(widget.entries[day]!),
  );
  String? error;
  @override
  void dispose() {
    field.dispose();
    super.dispose();
  }

  void save() {
    final text = field.text.trim().replaceAll(',', '.');
    final value = double.tryParse(text);
    final pattern = widget.unit == BodyUnit.pounds
        ? RegExp(r'^\d{1,4}(\.\d{1,2})?$')
        : RegExp(r'^\d{1,3}(\.\d{1,3})?$');
    if (!pattern.hasMatch(text) ||
        value == null ||
        value <= 0 ||
        value * widget.unit.grams >= 1000000) {
      setState(
        () => error =
            'Enter a positive weight in ${widget.unit.label}, e.g. 80.5',
      );
      return;
    }
    final original = widget.entries[day];
    final grams = original != null && widget.unit.number(original) == text
        ? original
        : (value * widget.unit.grams).round();
    Navigator.pop(context, (day, grams));
  }

  Future<void> chooseDate() async {
    final selected = await showDatePicker(
      context: context,
      initialDate: DateTime.parse(day),
      firstDate: DateTime(1900),
      lastDate: DateTime.now(),
    );
    if (mounted && selected != null) setState(() => day = _day(selected));
  }

  @override
  Widget build(BuildContext context) {
    final existing = widget.entries[day];
    final label = MaterialLocalizations.of(
      context,
    ).formatShortDate(DateTime.parse(day));
    return AlertDialog(
      title: Text(widget.day == null ? 'Log weight' : 'Edit weight'),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.day == null)
            TextButton.icon(
              onPressed: chooseDate,
              icon: const Icon(Icons.calendar_today_outlined),
              label: Text(label),
            )
          else
            Text(label),
          const SizedBox(height: 12),
          TextField(
            controller: field,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: 'Weight (${widget.unit.label})',
              errorText: error,
              errorMaxLines: 2,
            ),
            onSubmitted: (_) => save(),
          ),
          if (widget.day == null && existing != null)
            Text(
              'Saving will replace the ${widget.unit.format(existing)} entry for this date.',
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: save,
          child: Text(existing == null ? 'Save' : 'Update'),
        ),
      ],
    );
  }
}

class _Trend extends StatelessWidget {
  const _Trend(this.dates, this.values, this.unit);
  final BodyUnit unit;
  final List<String> dates;
  final List<int> values;
  @override
  Widget build(BuildContext context) {
    final low = values.reduce(math.min);
    final high = values.reduce(math.max);
    final bottom = (low + high - math.max(1000, high - low)) / 2;
    final range = math.max(1000, high - low);
    final days = dates
        .map((d) => DateTime.parse('${d}T00:00:00Z').millisecondsSinceEpoch)
        .toList();
    final points = [
      for (int i = 0; i < days.length; i++)
        Offset(
          (days[i] - days.first) / (days.last - days.first),
          1 - (values[i] - bottom) / range,
        ),
    ];
    return SizedBox(
      height: 110,
      child: Row(
        children: [
          Column(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(unit.number((bottom + range).round())),
              Text(unit.number(bottom.round())),
            ],
          ),
          const SizedBox(width: 10),
          Expanded(
            child: CustomPaint(
              size: Size.infinite,
              painter: _Line(points, Theme.of(context).colorScheme.primary),
            ),
          ),
        ],
      ),
    );
  }
}

class _Line extends CustomPainter {
  _Line(this.points, this.color);
  final List<Offset> points;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color.withValues(alpha: 0.15);
    for (final y in [10.0, size.height / 2, size.height - 10]) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
    paint
      ..color = color
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    Offset? previous;
    for (final point in points) {
      final pos = Offset(
        5 + point.dx * (size.width - 10),
        10 + point.dy * (size.height - 20),
      );
      if (previous != null) canvas.drawLine(previous, pos, paint);
      canvas.drawCircle(pos, 3.5, paint);
      previous = pos;
    }
  }

  @override
  bool shouldRepaint(_Line old) => old.points != points || old.color != color;
}
