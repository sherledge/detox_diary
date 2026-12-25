import 'dart:math';

import 'package:flutter/material.dart';

import '../model.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';
import 'day.dart';
import 'habit_editor.dart';
import 'settings.dart';
import 'urge.dart';

class TodayScreen extends StatelessWidget {
  const TodayScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.store, day = s.today;
    final tip = s.limitTip;
    final running = s.runningChallenges;
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: context.tones.ink,
        foregroundColor: context.tones.page,
        onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const UrgeScreen())),
        icon: const Icon(Icons.waves_rounded),
        label: const Text('I feel an urge'),
      ),
      body: SafeArea(
        bottom: false,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 96), children: [
          Row(children: [
            const SizedBox(width: 4),
            Expanded(child: Fit(MediaQuery.textScalerOf(context).scale(10) > 11.5 ? shortDate(day) : longDate(day), align: Alignment.centerLeft, style: context.text.titleLarge)),
            TextButton(
              onPressed: () => openDay(context, day - 1),
              child: const Text('Yesterday'),
            ),
            IconButton(
              tooltip: 'Settings',
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsScreen())),
              icon: const Icon(Icons.settings_rounded),
            ),
          ]),
          const SizedBox(height: 8),
          BalanceHero(day: day),
          HabitList(day: day, kind: Kind.quick),
          if (tip != null) _TipCard(tip),
          HabitList(day: day, kind: Kind.slow),
          for (final c in running) ChallengeCard(c),
          const Heading('How does today feel?'),
          Panel(child: DiaryEditor(key: ValueKey(day), day: day)),
        ]),
      ),
    );
  }
}

class BalanceHero extends StatelessWidget {
  const BalanceHero({super.key, required this.day});
  final int day;

  @override
  Widget build(BuildContext context) {
    final s = context.store, score = s.score(day);
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 18),
      decoration: BoxDecoration(color: context.tones.hero, borderRadius: BorderRadius.circular(28)),
      child: Column(children: [
        BalanceScale.forDay(s, day),
        const SizedBox(height: 4),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text('Quick hits', style: context.text.labelMedium),
          Text('Slow rewards', style: context.text.labelMedium),
        ]),
        ExcludeSemantics(child: Text('$score', style: context.text.displayLarge?.copyWith(height: 1.1))),
        Text(scoreWord(score), style: context.text.titleMedium),
        const SizedBox(height: 4),
        Text(_line(s), textAlign: TextAlign.center, style: context.text.bodyMedium),
      ]),
    );
  }

  String _line(Store s) {
    final over = [for (final h in s.on(day, Kind.quick)) if (!s.kept(h, day)) h];
    final open = [for (final h in s.on(day, Kind.slow)) if (!s.kept(h, day)) h];
    if (day != s.today) return s.logged(day) ? 'How this day ended.' : 'Nothing was recorded on this day.';
    if (over.isNotEmpty && open.isNotEmpty) return 'Over on ${over.first.name.toLowerCase()}. ${open.first.name} would bring you back.';
    if (over.isNotEmpty) return 'A bit over on ${over.first.name.toLowerCase()}. Tomorrow is a new day.';
    if (open.isEmpty) return 'All done. Enjoy the rest of your day away from the screen.';
    final h = open.first;
    return '${h.name} next: ${h.amountText(h.goalOn(day) - s.total(day, h.id))} to go.';
  }
}

class HabitList extends StatelessWidget {
  const HabitList({super.key, required this.day, required this.kind});
  final int day;
  final Kind kind;

  @override
  Widget build(BuildContext context) {
    final s = context.store, quick = kind == Kind.quick;
    final habits = s.on(day, kind);
    final isToday = day == s.today;
    final resting = isToday && !quick ? s.current(kind).length - habits.length : 0;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Heading(
        quick ? 'Quick hits' : 'Slow rewards',
        dot: context.tones.of(quick),
        trailing: isToday
            ? IconButton(
                tooltip: quick ? 'Add a quick hit' : 'Add a slow reward',
                onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => HabitEditor(kind: kind))),
                icon: const Icon(Icons.add_rounded),
              )
            : null,
      ),
      if (habits.isEmpty && resting == 0)
        Panel(
          child: Text(
            !isToday
                ? 'None on this day.'
                : quick
                    ? 'Nothing here yet. Add something you want less of.'
                    : 'Nothing here yet. Add something you want more of.',
            style: context.text.bodyMedium,
          ),
        ),
      for (final h in habits)
        HabitRow(
          key: ValueKey(h.id),
          habit: h,
          day: day,
          onTap: () => showLog(context, h, day),
          onAdd: () {
            if (h.unit == Unit.minutes) return showLog(context, h, day);
            s.add(day, h.id, 1);
            context.say('${h.name}: 1 added', action: 'Undo', onAction: () => s.add(day, h.id, -1));
          },
        ),
      if (resting > 0)
        Padding(
          padding: const EdgeInsets.fromLTRB(6, 0, 6, 8),
          child: InkWell(
            onTap: () => showRestingHabits(context, day),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text('$resting resting today. Tap to see.', style: context.text.bodyMedium),
            ),
          ),
        ),
    ]);
  }
}

/// Habits that are not planned today can still be opened and changed.
void showRestingHabits(BuildContext context, int day) => showModalBottomSheet(
      context: context,
      builder: (sheet) {
        final s = sheet.store;
        return SafeArea(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            for (final h in s.current(Kind.slow).where((h) => !h.activeOn(day)))
              ListTile(
                leading: HabitIcon(h.iconData, quick: false, size: 36),
                title: Text(h.name),
                subtitle: const Text('Not planned today'),
                onTap: () {
                  Navigator.pop(sheet);
                  Navigator.push(context, MaterialPageRoute(builder: (_) => HabitEditor(kind: h.kind, habit: h)));
                },
              ),
            const SizedBox(height: 12),
          ]),
        );
      },
    );

void showLog(BuildContext context, Habit habit, int day) => showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (sheet) {
        final s = sheet.store;
        final h = s.habit(habit.id)!;
        final e = s.entry(day, h.id);
        final steps = h.unit == Unit.minutes ? const [5, 15, 30] : const [1];
        final streak = s.streak(h);
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Row(children: [
                HabitIcon(h.iconData, quick: h.isQuick),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(h.name, style: sheet.text.titleLarge),
                    Text(
                        h.isQuick
                            ? (h.goalOn(day) == 0 ? 'Aiming for none' : 'Limit ${h.amountText(h.goalOn(day))} a day')
                            : 'Goal ${h.amountText(h.goalOn(day))}',
                        style: sheet.text.bodyMedium),
                  ]),
                ),
              ]),
              const SizedBox(height: 18),
              Text(h.unit == Unit.minutes ? minutesText(e.total) : '${e.total}',
                  style: sheet.text.displayLarge?.copyWith(fontSize: 44)),
              if (e.auto > 0)
                Text('${minutesText(e.auto)} from screen time, ${minutesText(e.manual)} added by you',
                    textAlign: TextAlign.center, style: sheet.text.bodyMedium),
              const SizedBox(height: 14),
              Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 8, children: [
                OutlinedButton(
                  onPressed: e.manual == 0 ? null : () => s.add(day, h.id, -steps.first),
                  child: Text('−${steps.first}'),
                ),
                for (final n in steps) FilledButton(onPressed: () => s.add(day, h.id, n), child: Text('+$n')),
              ]),
              const SizedBox(height: 18),
              if (streak > 1)
                Text(h.isQuick ? 'Within your limit for $streak recorded days in a row.' : 'Done $streak times in a row.',
                    textAlign: TextAlign.center,
                    style: sheet.text.bodyMedium),
              if (h.isQuick && h.plan.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text('Your plan: ${h.plan}.', textAlign: TextAlign.center, style: sheet.text.bodyMedium),
                ),
              if (h.ended == null)
                TextButton.icon(
                  onPressed: () {
                    Navigator.pop(sheet);
                    Navigator.push(context, MaterialPageRoute(builder: (_) => HabitEditor(kind: h.kind, habit: h)));
                  },
                  icon: const Icon(Icons.tune_rounded),
                  label: Text(h.isQuick ? 'Change limit and details' : 'Change goal and details'),
                ),
            ]),
          ),
        );
      },
    );

class _TipCard extends StatelessWidget {
  const _TipCard(this.tip);
  final LimitTip tip;

  @override
  Widget build(BuildContext context) {
    final s = context.store, h = tip.habit;
    return Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(tip.goal == 0 ? '${h.name}: try none at all' : '${h.name}: try ${h.amountText(tip.goal)} a day', style: context.text.titleMedium),
        const SizedBox(height: 4),
        Text(tip.reason, style: context.text.bodyMedium),
        const SizedBox(height: 10),
        Wrap(spacing: 8, children: [
          FilledButton(
            onPressed: () {
              s.saveHabit(h, goal: tip.goal);
              context.say('New limit for ${h.name.toLowerCase()} from today.');
            },
            child: const Text('Use this limit'),
          ),
          TextButton(onPressed: () => s.dismissTip(tip), child: const Text('Keep mine')),
        ]),
      ]),
    );
  }
}

class ChallengeCard extends StatelessWidget {
  const ChallengeCard(this.challenge, {super.key});
  final Challenge challenge;

  @override
  Widget build(BuildContext context) {
    final s = context.store, t = context.tones, c = challenge;
    final h = s.habit(c.habitId);
    if (h == null) return const SizedBox.shrink();
    final over = c.lastDay < s.today;
    final number = min(c.length, s.today - c.start + 1);
    final wins = s.challengeWins(c);
    return Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text('${c.length} ${c.length == 1 ? 'day' : 'days'} within limit: ${h.name}', style: context.text.titleMedium)),
          if (!over)
            IconButton(
              tooltip: 'Stop this challenge',
              onPressed: () async {
                if (await confirm(context, 'Stop this challenge?', 'Your daily records stay. Only the challenge goes away.', 'Stop it')) {
                  await s.dropChallenge(c.id);
                }
              },
              icon: const Icon(Icons.close_rounded, size: 20),
            ),
        ]),
        Text(over ? 'Finished with $wins of ${c.length} days won.' : 'Day $number of ${c.length}. A missed day does not end it.',
            style: context.text.bodyMedium),
        const SizedBox(height: 12),
        Semantics(
          label: '$wins days won so far',
          child: Wrap(spacing: 6, runSpacing: 6, children: [
            for (var d = c.start; d <= c.lastDay; d++)
              switch (s.challengeDay(c, d)) {
                ChallengeDay.won => Icon(Icons.check_circle_rounded, size: 22, color: t.slow),
                ChallengeDay.missed => Icon(Icons.cancel_outlined, size: 22, color: t.quick),
                ChallengeDay.today => Icon(Icons.radio_button_checked_rounded, size: 22, color: t.ink),
                ChallengeDay.unknown => Icon(Icons.help_outline_rounded, size: 22, color: t.soft),
                ChallengeDay.ahead => Icon(Icons.circle_outlined, size: 22, color: t.soft),
              },
          ]),
        ),
      ]),
    );
  }
}
