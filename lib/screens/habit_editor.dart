import 'package:flutter/material.dart';

import '../main.dart';
import '../model.dart';
import '../native.dart';
import '../theme.dart';
import '../widgets.dart';

class HabitEditor extends StatefulWidget {
  const HabitEditor({super.key, required this.kind, this.habit});
  final Kind kind;

  /// Null when adding a new one.
  final Habit? habit;

  @override
  State<HabitEditor> createState() => _HabitEditorState();
}

class _HabitEditorState extends State<HabitEditor> {
  late final _old = widget.habit;
  late final _name = TextEditingController(text: _old?.name);
  late final _plan = TextEditingController(text: _old?.plan);
  late String _icon = _old?.icon ?? (_quick ? 'phone' : 'star');
  late Unit _unit = _old?.unit ?? Unit.minutes;
  int? _goal;
  late int _usual = _old?.usual ?? 0;
  late int _weekdays = _old?.weekdays ?? 127;
  late List<String> _apps = [...?_old?.apps];
  Map<String, String> _appNames = {};
  String? _error;

  bool get _quick => widget.kind == Kind.quick;

  @override
  void initState() {
    super.initState();
    if (_apps.isNotEmpty) Native.apps().then((a) => mounted ? setState(() => _appNames = a) : null);
  }

  @override
  void dispose() {
    _name.dispose();
    _plan.dispose();
    super.dispose();
  }

  void _use(Preset p) => setState(() {
        _name.text = p.name;
        _plan.text = p.plan;
        _icon = p.icon;
        _unit = p.unit;
        _goal = p.goal;
        _error = null;
      });

  Future<void> _save(int goal) async {
    final s = context.store, name = _name.text.trim();
    if (name.isEmpty || s.nameTaken(name, widget.kind, except: _old?.id)) {
      setState(() => _error = name.isEmpty ? 'Give it a name.' : 'You already have this one.');
      return;
    }
    final auto = _quick && _unit == Unit.minutes;
    final plan = _plan.text.trim().replaceFirst(RegExp(r'\.+$'), '');
    Navigator.pop(context);
    if (_old == null) {
      await s.addHabit(Preset(name, _icon, widget.kind, _unit, goal, plan),
          usual: auto ? _usual : 0, weekdays: _weekdays, apps: auto ? _apps : const []);
    } else {
      await s.saveHabit(
        s.habit(_old.id)!.copyWith(
            name: name, icon: _icon, usual: auto ? _usual : 0, weekdays: _weekdays, plan: plan, apps: auto ? _apps : const []),
        goal: goal,
      );
    }
    await syncScreenTime(s);
  }

  Future<void> _pickApps() async {
    if (!await askUsageAccess(context) || !mounted) return;
    final names = await Native.apps();
    if (!mounted) return;
    final s = context.store;
    final used = await Native.usage(localStart(s.today - 1), s.now());
    if (!mounted) return;
    final picked = await Navigator.push<List<String>>(
      context,
      MaterialPageRoute(builder: (_) => _AppPicker(names: names, used: used, chosen: _apps)),
    );
    if (picked != null) {
      setState(() {
        _apps = picked;
        _appNames = names;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final goal = _goal ?? _old?.goalOn(s.today) ?? (_unit == Unit.minutes ? 30 : 1);
    final ideas = [for (final p in presets) if (p.kind == widget.kind && !s.nameTaken(p.name, p.kind)) p];
    return Scaffold(
      appBar: AppBar(
        title: Text(_old != null ? 'Edit' : (_quick ? 'New quick hit' : 'New slow reward')),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: FilledButton(onPressed: () => _save(goal), child: const Text('Save')),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 32), children: [
          if (_old == null && ideas.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 8),
              child: Text('Start from an idea, or write your own.', style: context.text.bodyMedium),
            ),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final p in ideas) ActionChip(label: Text(p.name), onPressed: () => _use(p)),
            ]),
            const SizedBox(height: 16),
          ],
          Panel(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              TextField(
                controller: _name,
                maxLength: 40,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(labelText: 'Name', errorText: _error, counterText: ''),
                onChanged: (_) => _error == null ? null : setState(() => _error = null),
              ),
              const SizedBox(height: 14),
              SizedBox(
                height: 48,
                child: ListView(scrollDirection: Axis.horizontal, children: [
                  for (final e in habitIcons.entries)
                    IconButton(
                      tooltip: 'Icon: ${e.key}',
                      isSelected: _icon == e.key,
                      style: IconButton.styleFrom(backgroundColor: _icon == e.key ? context.tones.hero : null),
                      onPressed: () => setState(() => _icon = e.key),
                      icon: Icon(e.value, color: _icon == e.key ? context.tones.ink : context.tones.soft),
                    ),
                ]),
              ),
            ]),
          ),
          Panel(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              // Changing how something is counted would make its past unreadable.
              if (_old == null) ...[
                SegmentedButton<Unit>(
                  segments: const [
                    ButtonSegment(value: Unit.minutes, label: Fit('Count minutes')),
                    ButtonSegment(value: Unit.times, label: Fit('Count times')),
                  ],
                  selected: {_unit},
                  showSelectedIcon: false,
                  onSelectionChanged: (u) => setState(() {
                    _unit = u.first;
                    _goal = null;
                  }),
                ),
                const SizedBox(height: 16),
              ],
              Stepper2(
                label: _quick ? 'Daily limit' : 'Goal',
                unit: _unit,
                value: goal,
                min: _quick ? 0 : (_unit == Unit.minutes ? 5 : 1),
                zeroText: 'None',
                onChanged: (v) => setState(() => _goal = v),
              ),
              if (_quick && _unit == Unit.minutes) ...[
                const SizedBox(height: 8),
                Stepper2(
                  label: 'Usual day before',
                  unit: _unit,
                  value: _usual,
                  zeroText: 'Not set',
                  onChanged: (v) => setState(() => _usual = v),
                ),
                const SizedBox(height: 6),
                Text('Used to work out the time you win back.', style: context.text.bodySmall),
              ],
              if (!_quick) ...[
                const SizedBox(height: 16),
                Row(children: [
                  for (var i = 0; i < 7; i++)
                    Expanded(
                      child: Semantics(
                        button: true,
                        selected: _weekdays & (1 << i) != 0,
                        label: weekdayNames[i],
                        excludeSemantics: true,
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap: () {
                            final next = _weekdays ^ (1 << i);
                            if (next != 0) setState(() => _weekdays = next);
                          },
                          child: Container(
                            height: 44,
                            margin: const EdgeInsets.symmetric(horizontal: 2),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: _weekdays & (1 << i) != 0 ? context.tones.ink : context.tones.page,
                            ),
                            child: Text(weekdayNames[i][0],
                                style: context.text.labelLarge?.copyWith(
                                    color: _weekdays & (1 << i) != 0 ? context.tones.page : context.tones.soft)),
                          ),
                        ),
                      ),
                    ),
                ]),
                const SizedBox(height: 8),
                Text('Rest days never hurt your balance.', style: context.text.bodySmall),
              ],
            ]),
          ),
          if (_quick)
            Panel(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('When I want this, I will…', style: context.text.titleMedium),
                const SizedBox(height: 10),
                TextField(
                  controller: _plan,
                  maxLength: 100,
                  decoration: const InputDecoration(hintText: 'drink some water and stand up', counterText: ''),
                ),
                const SizedBox(height: 8),
                Text('You will see this when you tap “I feel an urge”.', style: context.text.bodySmall),
              ]),
            ),
          if (_quick && _unit == Unit.minutes)
            Panel(
              onTap: _pickApps,
              child: Row(children: [
                Icon(Icons.sync_rounded, color: context.tones.ink),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Count it for me', style: context.text.titleMedium),
                    Text(
                        _apps.isEmpty
                            ? 'Choose apps, and their screen time is added by itself.'
                            : _apps.map((a) => _appNames[a] ?? a).join(', '),
                        style: context.text.bodyMedium),
                  ]),
                ),
                const Icon(Icons.chevron_right_rounded),
              ]),
            ),
          if (_old != null)
            TextButton.icon(
              onPressed: () async {
                final old = s.habit(_old.id)!;
                context.say('${old.name} removed. Its history is kept.', action: 'Undo', onAction: () => s.restoreHabit(old));
                Navigator.pop(context);
                await s.endHabit(old.id);
              },
              icon: const Icon(Icons.delete_outline_rounded),
              label: const Text('Remove from my list'),
            ),
        ]),
      ),
    );
  }
}

/// Explains screen time access and opens the right Android page. Returns true
/// once access is on.
Future<bool> askUsageAccess(BuildContext context) async {
  if (await Native.usageAllowed()) return true;
  if (!context.mounted) return false;
  final go = await confirm(
    context,
    'Let the diary read screen time?',
    'Android will show a settings page. Find Detox Diary there and switch on “Permit usage access”, then come back.\n\n'
        'The diary only reads how long each app was open. It cannot see what you do in them, and nothing leaves this phone.',
    'Open settings',
  );
  if (go) await Native.openUsageSettings();
  return false;
}

class _AppPicker extends StatefulWidget {
  const _AppPicker({required this.names, required this.used, required this.chosen});
  final Map<String, String> names;
  final List<AppUse> used;
  final List<String> chosen;

  @override
  State<_AppPicker> createState() => _AppPickerState();
}

class _AppPickerState extends State<_AppPicker> {
  late final _chosen = {...widget.chosen};
  String _find = '';

  @override
  Widget build(BuildContext context) {
    final minutes = {for (final u in widget.used) u.id: u.minutes};
    final ids = [
      for (final e in widget.names.entries)
        if (e.value.toLowerCase().contains(_find.toLowerCase())) e.key
    ]..sort((a, b) {
        final byUse = (minutes[b] ?? 0).compareTo(minutes[a] ?? 0);
        return byUse != 0 ? byUse : widget.names[a]!.toLowerCase().compareTo(widget.names[b]!.toLowerCase());
      });
    return Scaffold(
      appBar: AppBar(title: const Text('Which apps?'), actions: [
        Padding(
          padding: const EdgeInsets.only(right: 12),
          child: FilledButton(onPressed: () => Navigator.pop(context, _chosen.toList()), child: const Text('Done')),
        ),
      ]),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: TextField(
            decoration: InputDecoration(
                hintText: 'Search', prefixIcon: const Icon(Icons.search_rounded), fillColor: context.tones.card),
            onChanged: (v) => setState(() => _find = v),
          ),
        ),
        Expanded(
          child: ListView.builder(
            itemCount: ids.length,
            itemBuilder: (context, i) => CheckboxListTile(
              value: _chosen.contains(ids[i]),
              onChanged: (on) => setState(() => on! ? _chosen.add(ids[i]) : _chosen.remove(ids[i])),
              title: Text(widget.names[ids[i]]!),
              subtitle: minutes.containsKey(ids[i]) ? Text('${minutesText(minutes[ids[i]]!)} since yesterday') : null,
            ),
          ),
        ),
      ]),
    );
  }
}
