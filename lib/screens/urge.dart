import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../model.dart';
import '../theme.dart';
import '../widgets.dart';
import 'today.dart';

/// Riding out an urge: name it, breathe through it, note how it went.
class UrgeScreen extends StatefulWidget {
  const UrgeScreen({super.key});
  @override
  State<UrgeScreen> createState() => _UrgeScreenState();
}

enum _Step { name, breathe, passed, gaveIn }

class _UrgeScreenState extends State<UrgeScreen> with SingleTickerProviderStateMixin {
  static const _length = 90;
  _Step _step = _Step.name;
  int? _habitId;
  bool _other = false;
  String? _trigger;
  int _left = _length;
  Timer? _timer;

  // One slow breath: four seconds in, six seconds out.
  late final _breath = AnimationController(vsync: this, duration: const Duration(seconds: 10));

  @override
  void dispose() {
    _timer?.cancel();
    _breath.dispose();
    super.dispose();
  }

  void _start() {
    setState(() => _step = _Step.breathe);
    _breath.repeat();
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      setState(() => _left--);
      if (_left <= 0) {
        t.cancel();
        _breath.stop();
        HapticFeedback.mediumImpact();
      }
    });
  }

  Future<void> _end(bool passed) async {
    _timer?.cancel();
    _breath.stop();
    final s = context.store;
    setState(() => _step = passed ? _Step.passed : _Step.gaveIn);
    await s.addUrge(Urge(at: s.now(), habitId: _habitId, trigger: _trigger!, passed: passed));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: context.tones.hero,
        appBar: AppBar(backgroundColor: context.tones.hero, leading: const CloseButton()),
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, box) => SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: box.maxHeight - 24),
                child: switch (_step) {
                  _Step.name => _name(),
                  _Step.breathe => _breathe(),
                  _Step.passed => _after(true),
                  _Step.gaveIn => _after(false),
                },
              ),
            ),
          ),
        ),
      );

  Widget _name() {
    final habits = context.store.current(Kind.quick);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('What is pulling you?', style: context.text.headlineMedium),
      const SizedBox(height: 14),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final h in habits)
          ChoiceChip(
            label: Text(h.name),
            selected: _habitId == h.id,
            onSelected: (_) => setState(() {
              _habitId = h.id;
              _other = false;
            }),
          ),
        ChoiceChip(
          label: const Text('Something else'),
          selected: _other,
          onSelected: (_) => setState(() {
            _habitId = null;
            _other = true;
          }),
        ),
      ]),
      const SizedBox(height: 32),
      Text('What set it off?', style: context.text.headlineMedium),
      const SizedBox(height: 14),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final t in triggers)
          ChoiceChip(label: Text(t), selected: _trigger == t, onSelected: (_) => setState(() => _trigger = t)),
      ]),
      const SizedBox(height: 36),
      SizedBox(
        width: double.infinity,
        child: FilledButton(
          onPressed: _trigger != null && (_habitId != null || _other) ? _start : null,
          child: const Text('Breathe with me'),
        ),
      ),
      const SizedBox(height: 12),
      Text('90 seconds. An urge rises, peaks and fades. You do not have to fight it, only wait.',
          style: context.text.bodyMedium),
    ]);
  }

  Widget _breathe() {
    final plan = context.store.habit(_habitId)?.plan ?? '';
    final still = MediaQuery.of(context).disableAnimations;
    final finished = _left <= 0;
    final room = min(140.0, MediaQuery.sizeOf(context).width - 48 - 130);
    return Column(mainAxisAlignment: MainAxisAlignment.center, children: [
      SizedBox(
        height: 280,
        child: AnimatedBuilder(
          animation: _breath,
          builder: (context, _) {
            final t = _breath.value, inhale = t < .4;
            final size = still || finished
                ? .8
                : inhale
                    ? Curves.easeInOut.transform(t / .4)
                    : 1 - Curves.easeInOut.transform((t - .4) / .6);
            return Center(
              child: Container(
                width: 130 + room * size,
                height: 130 + room * size,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: context.tones.card, shape: BoxShape.circle),
                child: Text(finished ? 'Well done' : (inhale ? 'Breathe in' : 'Breathe out'), style: context.text.titleLarge),
              ),
            );
          },
        ),
      ),
      const SizedBox(height: 12),
      Text(finished ? 'How is it now?' : '${max(0, _left)} seconds', style: context.text.titleMedium),
      const SizedBox(height: 20),
      if (plan.isNotEmpty)
        Panel(
          child: Column(children: [
            Text('Your plan', style: context.text.bodyMedium),
            const SizedBox(height: 4),
            Text(plan[0].toUpperCase() + plan.substring(1), textAlign: TextAlign.center, style: context.text.titleMedium),
          ]),
        ),
      const SizedBox(height: 8),
      Row(children: [
        Expanded(child: OutlinedButton(onPressed: () => _end(false), child: const Fit('I gave in'))),
        const SizedBox(width: 12),
        Expanded(child: FilledButton(onPressed: () => _end(true), child: const Fit('It passed'))),
      ]),
    ]);
  }

  Widget _after(bool passed) {
    final s = context.store;
    final h = s.habit(_habitId);
    final won = s.urges.where((u) => u.passed).length;
    final next = [for (final x in s.on(s.today, Kind.slow)) if (!s.kept(x, s.today)) x].firstOrNull;
    return Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(passed ? 'You let it pass.' : 'It happens.', style: context.text.headlineMedium?.copyWith(fontSize: 34)),
      const SizedBox(height: 10),
      Text(
        passed
            ? (won == 1 ? 'That is your first one. They do get easier.' : 'That makes $won urges you did not act on.')
            : 'You noticed it, and that already counts. Knowing what set it off helps with the next one.',
        style: context.text.bodyLarge,
      ),
      const SizedBox(height: 28),
      if (passed && next != null)
        Panel(
          child: Row(children: [
            HabitIcon(next.iconData, quick: false),
            const SizedBox(width: 14),
            Expanded(child: Text('Good moment for: ${next.name.toLowerCase()}', style: context.text.titleMedium)),
          ]),
        ),
      if (!passed && h != null)
        SizedBox(
          width: double.infinity,
          child: OutlinedButton(onPressed: () => showLog(context, h, s.today), child: Text('Log ${h.name.toLowerCase()}')),
        ),
      const SizedBox(height: 10),
      SizedBox(
        width: double.infinity,
        child: FilledButton(
          onPressed: () {
            Navigator.pop(context);
            if (passed) SystemNavigator.pop();
          },
          child: Text(passed ? 'Close the app and get on with it' : 'Back to today', textAlign: TextAlign.center),
        ),
      ),
      if (passed)
        Center(child: TextButton(onPressed: () => Navigator.pop(context), child: const Text('Back to today'))),
    ]);
  }
}
