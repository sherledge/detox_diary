import 'package:flutter/material.dart';

import '../model.dart';
import '../native.dart';
import '../theme.dart';
import '../widgets.dart';

class Onboarding extends StatefulWidget {
  const Onboarding({super.key});
  @override
  State<Onboarding> createState() => _OnboardingState();
}

class _OnboardingState extends State<Onboarding> {
  int _page = 0;
  bool _saving = false;
  final _quick = <String>{};
  final _slow = <String>{};
  final _limits = <String, int>{};
  final _usual = <String, int>{};
  TimeOfDay _time = const TimeOfDay(hour: 21, minute: 0);

  List<Preset> get _chosenQuick => [for (final p in presets) if (_quick.contains(p.name)) p];

  Future<void> _finish({required bool remind}) async {
    if (_saving) return;
    setState(() => _saving = true);
    final s = context.store;
    for (final p in presets) {
      if (_quick.contains(p.name)) {
        await s.addHabit(p, goal: _limits[p.name], usual: _usual[p.name] ?? 0);
      } else if (_slow.contains(p.name)) {
        await s.addHabit(p);
      }
    }
    if (remind && await Native.askNotify()) {
      final minute = _time.hour * 60 + _time.minute;
      await s.set('remind', '$minute');
      await Native.setReminder(minute);
    }
    await s.set('ready', '1');
  }

  @override
  Widget build(BuildContext context) {
    final ready = switch (_page) { 1 => _quick.isNotEmpty, 2 => _slow.isNotEmpty, _ => true };
    return PopScope(
      canPop: _page == 0,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) setState(() => _page--);
      },
      child: Scaffold(
        body: SafeArea(
          child: Column(children: [
            Expanded(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 250),
                child: ListView(
                  key: ValueKey(_page),
                  padding: const EdgeInsets.fromLTRB(24, 32, 24, 16),
                  children: switch (_page) {
                    0 => _welcome(),
                    1 => _pick('What pulls you in?', 'Quick hits feel good for a moment. Pick the ones you want less of. Two or three is plenty.',
                        Kind.quick, _quick),
                    2 => _pick('What fills you up?', 'Slow rewards take some effort and leave you better off. Pick a few you would like more of.',
                        Kind.slow, _slow),
                    3 => _setLimits(),
                    _ => _reminder(),
                  },
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
              child: Column(children: [
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: !ready || _saving
                        ? null
                        : _page == 4
                            ? () => _finish(remind: true)
                            : () => setState(() => _page++),
                    child: Text(switch (_page) { 0 => 'Set up my balance', 4 => 'Remind me each evening', _ => 'Continue' }, textAlign: TextAlign.center),
                  ),
                ),
                if (_page == 4)
                  TextButton(onPressed: _saving ? null : () => _finish(remind: false), child: const Text('Skip reminders'))
                else if (_page > 0)
                  TextButton(onPressed: () => setState(() => _page--), child: const Text('Back')),
              ]),
            ),
          ]),
        ),
      ),
    );
  }

  List<Widget> _welcome() => [
        Container(
          padding: const EdgeInsets.fromLTRB(16, 36, 16, 20),
          decoration: BoxDecoration(color: context.tones.hero, borderRadius: BorderRadius.circular(28)),
          child: const BalanceScale(score: 78, quick: [.3, .6], slow: [1, .8, .5], height: 190),
        ),
        const SizedBox(height: 28),
        Text('Detox Diary', style: context.text.headlineMedium?.copyWith(fontSize: 34)),
        const SizedBox(height: 10),
        Text('Scrolling, snacks and games pay you now. Reading, moving and making things pay you later. '
            'This diary shows which side your day is on, and helps you tip it.', style: context.text.bodyLarge),
        const SizedBox(height: 20),
        _point(Icons.lock_rounded, 'Everything stays on this phone. No account and no internet access.'),
        _point(Icons.hourglass_bottom_rounded, 'Made to take about a minute a day, then be put away.'),
      ];

  Widget _point(IconData icon, String text) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, size: 20, color: context.tones.soft),
          const SizedBox(width: 12),
          Expanded(child: Text(text, style: context.text.bodyMedium?.copyWith(fontSize: 15))),
        ]),
      );

  List<Widget> _title(String title, String body) => [
        Text(title, style: context.text.headlineMedium),
        const SizedBox(height: 8),
        Text(body, style: context.text.bodyLarge),
        const SizedBox(height: 20),
      ];

  List<Widget> _pick(String title, String body, Kind kind, Set<String> chosen) => [
        ..._title(title, body),
        Wrap(spacing: 10, runSpacing: 10, children: [
          for (final p in presets.where((p) => p.kind == kind))
            FilterChip(
              avatar: Icon(habitIcons[p.icon],
                  size: 20, color: chosen.contains(p.name) ? context.tones.page : context.tones.of(kind == Kind.quick)),
              label: Text(p.name),
              selected: chosen.contains(p.name),
              onSelected: (on) => setState(() => on ? chosen.add(p.name) : chosen.remove(p.name)),
            ),
        ]),
        const SizedBox(height: 16),
        Text('You can add your own and change everything later.', style: context.text.bodyMedium),
      ];

  List<Widget> _setLimits() => [
        ..._title('Set limits you can keep', 'Start gentle. The app will suggest a lower limit once this one feels easy.'),
        for (final p in _chosenQuick)
          Panel(
            child: Column(children: [
              Row(children: [
                HabitIcon(habitIcons[p.icon]!, quick: true, size: 36),
                const SizedBox(width: 12),
                Expanded(child: Text(p.name, style: context.text.titleMedium)),
              ]),
              const SizedBox(height: 12),
              if (p.unit == Unit.minutes) ...[
                Stepper2(
                  label: 'Usual day',
                  unit: p.unit,
                  value: _usual[p.name] ?? 0,
                  zeroText: 'Not sure',
                  onChanged: (v) => setState(() => _usual[p.name] = v),
                ),
                const SizedBox(height: 8),
              ],
              Stepper2(
                label: 'Daily limit',
                unit: p.unit,
                value: _limits[p.name] ?? p.goal,
                zeroText: 'None',
                onChanged: (v) => setState(() => _limits[p.name] = v),
              ),
            ]),
          ),
      ];

  List<Widget> _reminder() => [
        ..._title('One minute each evening', 'A short check-in keeps the diary honest. Choose a time when you are winding down.'),
        Panel(
          onTap: () async {
            final t = await showTimePicker(context: context, initialTime: _time);
            if (t != null) setState(() => _time = t);
          },
          child: Row(children: [
            Icon(Icons.notifications_rounded, color: context.tones.ink),
            const SizedBox(width: 14),
            Expanded(child: Text(_time.format(context), style: context.text.titleLarge)),
            Text('Change', style: context.text.labelLarge),
          ]),
        ),
      ];
}
