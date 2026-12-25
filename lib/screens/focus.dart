import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../model.dart';
import '../native.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';

bool _finishing = false;

/// Ends the running timer, logs it and says what was logged.
Future<void> finishFocusAndSay(State state, Store s) async {
  final f = s.focus;
  if (f == null || _finishing) return;
  _finishing = true;
  try {
    final h = s.habit(f.habitId);
    await Native.focusStop();
    final minutes = await s.finishFocus();
    if (!state.mounted) return;
    HapticFeedback.mediumImpact();
    state.context.say(minutes == 0
        ? 'Stopped before the first minute, so nothing was logged.'
        : h == null
            ? '${minutesText(minutes)} of phone-free time.'
            : '${minutesText(minutes)} of ${h.name.toLowerCase()} logged.');
  } finally {
    _finishing = false;
  }
}

class FocusScreen extends StatefulWidget {
  const FocusScreen({super.key, required this.visible});
  final bool visible;
  @override
  State<FocusScreen> createState() => _FocusScreenState();
}

class _FocusScreenState extends State<FocusScreen> {
  int? _habitId;
  int _minutes = 25;
  Timer? _tick;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final running = context.store.focus != null;
    if (!running) {
      _tick?.cancel();
      _tick = null;
    } else {
      final s = context.store;
      _tick ??= Timer.periodic(const Duration(seconds: 1), (_) {
        final f = s.focus;
        if (f != null && !s.now().isBefore(f.end)) {
          finishFocusAndSay(this, s);
        } else if (widget.visible) {
          setState(() {});
        }
      });
    }
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  Future<void> _start() async {
    final s = context.store;
    // Without this there is no sound at the end, but the timer still works.
    if (!await Native.notifyAllowed() && s.settings['askedNotify'] != '1') {
      await s.set('askedNotify', '1');
      await Native.askNotify();
    }
    await s.startFocus(_habitId, _minutes);
    await Native.focusStart(s.focus!.end, s.habit(_habitId)?.name ?? 'Phone-free time');
  }

  @override
  Widget build(BuildContext context) {
    final f = context.store.focus;
    return SafeArea(child: f == null ? _setup() : _running(f.start, f.end, context.store.habit(f.habitId)));
  }

  Widget _setup() {
    final s = context.store;
    final habits = s.current(Kind.slow);
    if (_habitId != null && !habits.any((h) => h.id == _habitId)) _habitId = null;
    final week = s.sessions.where((x) => dayOf(x.at) > s.today - 7).fold(0, (a, x) => a + x.minutes);
    return ListView(padding: const EdgeInsets.fromLTRB(20, 20, 20, 24), children: [
      Text('Time for something slow', style: context.text.headlineMedium),
      const SizedBox(height: 6),
      Text('Start the timer, put the phone face down, and it is logged for you.', style: context.text.bodyLarge),
      const Heading('What will you do?'),
      Wrap(spacing: 8, runSpacing: 8, children: [
        ChoiceChip(
          label: const Text('Just phone-free time'),
          selected: _habitId == null,
          onSelected: (_) => setState(() => _habitId = null),
        ),
        for (final h in habits)
          ChoiceChip(
            label: Text(h.name),
            selected: _habitId == h.id,
            onSelected: (_) => setState(() => _habitId = h.id),
          ),
      ]),
      const Heading('For how long?'),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final m in const [10, 15, 25, 45, 60, 90, 120])
          ChoiceChip(label: Text(minutesText(m)), selected: _minutes == m, onSelected: (_) => setState(() => _minutes = m)),
      ]),
      const SizedBox(height: 28),
      FilledButton.icon(
        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
        onPressed: _start,
        icon: const Icon(Icons.play_arrow_rounded),
        label: Text('Start ${minutesText(_minutes)}'),
      ),
      const SizedBox(height: 24),
      if (week > 0) Text('${minutesText(week)} in the last 7 days.', style: context.text.bodyMedium),
    ]);
  }

  Widget _running(DateTime start, DateTime end, Habit? h) {
    final left = max(0, (end.difference(context.store.now()).inMilliseconds / 1000).ceil());
    final all = max(1, end.difference(start).inSeconds);
    final clock = left >= 3600
        ? '${left ~/ 3600}:${(left % 3600 ~/ 60).toString().padLeft(2, '0')}:${(left % 60).toString().padLeft(2, '0')}'
        : '${left ~/ 60}:${(left % 60).toString().padLeft(2, '0')}';
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(children: [
          Text(h?.name ?? 'Phone-free time', textAlign: TextAlign.center, style: context.text.headlineMedium),
          const SizedBox(height: 32),
          SizedBox(
            width: 260,
            height: 260,
            child: Stack(alignment: Alignment.center, children: [
              SizedBox.expand(
                child: CircularProgressIndicator(
                  value: 1 - left / all,
                  strokeWidth: 14,
                  strokeCap: StrokeCap.round,
                  color: context.tones.slow,
                  backgroundColor: context.tones.line,
                ),
              ),
              Text(clock, style: context.text.displayLarge?.copyWith(fontFeatures: const [FontFeature.tabularFigures()])),
            ]),
          ),
          const SizedBox(height: 32),
          Text('You can lock the phone. The timer keeps going.', textAlign: TextAlign.center, style: context.text.bodyLarge),
          const SizedBox(height: 16),
          OutlinedButton(
            onPressed: () => finishFocusAndSay(this, context.store),
            child: const Text('Finish early'),
          ),
        ]),
      ),
    );
  }
}
