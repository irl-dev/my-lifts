import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

String restTime(int seconds) =>
    '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';

class RestTimer extends ValueNotifier<int> {
  RestTimer() : super(0);
  static const channel = MethodChannel('my_lifts/rest');
  Timer? _ticker;
  void Function(String)? onWarning;

  void keepAwake(bool enabled) => unawaited(_signal('keepAwake', enabled));
  void openSettings() => unawaited(_signal('settings'));

  void start(int seconds, String prompt) {
    _ticker?.cancel();
    value = seconds;
    final end = clock.now().add(Duration(seconds: seconds));
    unawaited(
      _signal('start', {'end': end.millisecondsSinceEpoch, 'prompt': prompt}),
    );
    _ticker = Timer.periodic(const Duration(milliseconds: 250), (timer) {
      final remaining = end.difference(clock.now()).inMilliseconds;
      if (remaining <= 0) {
        timer.cancel();
        value = 0;
        unawaited(_signal('chime'));
      } else {
        value = (remaining + 999) ~/ 1000;
      }
    });
  }

  Future<void> _signal(String method, [Object? argument]) async {
    try {
      final warning = await channel.invokeMethod<String>(method, argument);
      if (warning != null && value > 0) onWarning?.call(warning);
    } on MissingPluginException {
      if (method == 'chime') await SystemSound.play(SystemSoundType.alert);
    } on PlatformException catch (error) {
      debugPrint('Rest alert: $error');
    }
  }

  void stop() {
    if (value == 0) return;
    _ticker?.cancel();
    value = 0;
    unawaited(_signal('stop'));
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }
}

class RestControls extends StatelessWidget {
  const RestControls(this.timer, this.seconds, this.adjust, {super.key});
  final RestTimer timer;
  final int seconds;
  final VoidCallback adjust;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
    valueListenable: timer,
    builder: (_, left, _) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        TextButton.icon(
          onPressed: adjust,
          icon: const Icon(Icons.timer_outlined, size: 20),
          label: Text(
            'Rest ${restTime(left > 0 ? left : seconds)}',
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
          ),
        ),
        if (left > 0)
          IconButton(
            tooltip: 'Skip rest',
            onPressed: timer.stop,
            icon: const Icon(Icons.skip_next_rounded),
          ),
      ],
    ),
  );
}

Future<(int, bool)?> pickRest(
  BuildContext context,
  int seconds,
  bool awake,
) => showDialog<(int, bool)>(
  context: context,
  builder: (context) => StatefulBuilder(
    builder: (context, update) => AlertDialog(
      scrollable: true,
      title: const Text('Rest between sets'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            restTime(seconds),
            style: Theme.of(context).textTheme.headlineMedium,
          ),
          Slider(
            min: 15,
            max: 300,
            divisions: 19,
            value: seconds.toDouble(),
            onChanged: (n) => update(() => seconds = n.round()),
          ),
          const Text(
            'Rest starts after each set. Changing the length restarts the timer.',
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Keep screen awake'),
            subtitle: const Text('While a workout is active in My Lifts'),
            value: awake,
            onChanged: (v) => update(() => awake = v),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, (seconds, awake)),
          child: const Text('Save'),
        ),
      ],
    ),
  ),
);
