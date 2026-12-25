import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../model.dart';
import '../native.dart';
import '../theme.dart';
import '../widgets.dart';
import 'day.dart';
import 'habit_editor.dart';
import 'today.dart';

class ProgressScreen extends StatefulWidget {
  const ProgressScreen({super.key});
  @override
  State<ProgressScreen> createState() => _ProgressScreenState();
}

class _ProgressScreenState extends State<ProgressScreen> {
  int _range = 7;
  int? _picked;

  @override
  Widget build(BuildContext context) {
    final s = context.store, today = s.today;
    final from = today - _range + 1;
    final now = s.averageScore(from, today);
    final before = s.averageScore(from - _range, from - 1);
    final days = s.loggedDays(from, today);
    final insights = s.insights;
    final past = [for (final c in s.challenges) if (c.lastDay < today) c].reversed.take(3);
    final picked = _picked != null && _picked! >= from ? _picked : null;

    return SafeArea(
      child: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 24), children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 14),
          child: Text('Progress', style: context.text.headlineMedium),
        ),
        SegmentedButton<int>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: 7, label: Fit('7 days')),
            ButtonSegment(value: 30, label: Fit('30 days')),
            ButtonSegment(value: 90, label: Fit('90 days')),
          ],
          selected: {_range},
          onSelectionChanged: (v) => setState(() {
            _range = v.first;
            _picked = null;
          }),
        ),
        const SizedBox(height: 14),
        Panel(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(picked == null ? 'Average balance' : dayLabel(picked, today), style: context.text.bodyMedium),
            Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text(picked == null ? '${now ?? '–'}' : (s.logged(picked) ? '${s.score(picked)}' : '–'),
                  style: context.text.displayLarge?.copyWith(fontSize: 44)),
              const SizedBox(width: 12),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 9),
                  child: picked != null
                      ? Align(
                          alignment: Alignment.centerRight,
                          child: InkWell(
                            onTap: () => openDay(context, picked),
                            child: Padding(
                              padding: const EdgeInsets.all(8),
                              child: Text('Open this day', style: context.text.labelLarge),
                            ),
                          ),
                        )
                      : Text(
                          now == null
                              ? 'Log something to see it here'
                              : before == null
                                  ? 'over ${days.length} recorded ${days.length == 1 ? 'day' : 'days'}'
                                  : now == before
                                      ? 'same as the $_range days before'
                                      : '${(now - before).abs()} ${now > before ? 'higher' : 'lower'} than the $_range days before',
                          style: context.text.bodyMedium),
                ),
              ),
            ]),
            const SizedBox(height: 12),
            ScoreChart(from: from, to: today, picked: picked, onPick: (d) => setState(() => _picked = d == _picked ? null : d)),
          ]),
        ),
        if (s.minutesWonBack > 0)
          Panel(
            child: Row(children: [
              Icon(Icons.hourglass_top_rounded, size: 30, color: context.tones.slow),
              const SizedBox(width: 16),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${minutesText(s.minutesWonBack)} won back', style: context.text.titleLarge),
                  Text('Compared with your usual days, on days you recorded.', style: context.text.bodyMedium),
                ]),
              ),
            ]),
          ),
        const ScreenTimeCard(),
        if (insights.isNotEmpty) const Heading('What your diary shows'),
        for (final i in insights)
          Panel(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(i.title, style: context.text.titleMedium),
              const SizedBox(height: 4),
              Text(i.body, style: context.text.bodyMedium),
            ]),
          ),
        const Heading('Habit by habit'),
        if (days.isEmpty) Panel(child: Text('No recorded days yet.', style: context.text.bodyMedium)),
        if (days.isNotEmpty)
          Panel(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 6),
            child: Column(children: [
              for (final kind in Kind.values)
                for (final h in s.current(kind)) _HabitRate(h, days),
            ]),
          ),
        _Urges(from),
        Heading('Challenges',
            trailing: TextButton(onPressed: () => _newChallenge(context), child: const Text('Start one'))),
        if (s.challenges.isEmpty)
          Panel(child: Text('Pick one quick hit and stay within its limit for a few days.', style: context.text.bodyMedium)),
        for (final c in s.runningChallenges) ChallengeCard(c),
        for (final c in past) ChallengeCard(c),
        const Heading('Milestones'),
        Panel(
          child: Column(children: [
            for (final m in s.milestones)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 7),
                child: Row(children: [
                  SizedBox(
                    width: 34,
                    height: 34,
                    child: m.progress >= 1
                        ? Icon(Icons.check_circle_rounded, size: 34, color: context.tones.slow)
                        : Padding(
                            padding: const EdgeInsets.all(3),
                            child: CircularProgressIndicator(
                                value: m.progress, strokeWidth: 4, color: context.tones.slow, backgroundColor: context.tones.line),
                          ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(m.name, style: context.text.titleMedium),
                      Text(m.detail, style: context.text.bodyMedium),
                    ]),
                  ),
                ]),
              ),
          ]),
        ),
      ]),
    );
  }
}

/// One bar per day. Days without a record show only a dot on the baseline.
class ScoreChart extends StatelessWidget {
  const ScoreChart({super.key, required this.from, required this.to, required this.picked, required this.onPick});
  final int from, to;
  final int? picked;
  final ValueChanged<int> onPick;

  @override
  Widget build(BuildContext context) {
    final s = context.store, n = to - from + 1;
    final scores = [for (var d = from; d <= to; d++) s.logged(d) ? s.score(d) : null];
    return Semantics(
      label: 'Balance for each day. ${[
        for (var i = 0; i < n; i++) if (scores[i] != null) '${shortDate(from + i)}: ${scores[i]}'
      ].reversed.take(14).join(', ')}',
      child: LayoutBuilder(
        builder: (context, box) => GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: (e) {
            final x = (e.localPosition.dx - _ChartPainter.left) / (box.maxWidth - _ChartPainter.left) * n;
            onPick(from + x.floor().clamp(0, n - 1));
          },
          child: CustomPaint(
            size: Size(box.maxWidth, 170),
            painter: _ChartPainter(scores, from, picked, context.tones, context.text.bodySmall!, MediaQuery.textScalerOf(context)),
          ),
        ),
      ),
    );
  }
}

class _ChartPainter extends CustomPainter {
  _ChartPainter(this.scores, this.from, this.picked, this.t, this.style, this.scaler);
  static const left = 30.0;
  final List<int?> scores;
  final int from;
  final int? picked;
  final Tones t;
  final TextStyle style;
  final TextScaler scaler;

  void _text(Canvas canvas, String s, Offset at, {bool center = false}) {
    final p = TextPainter(
      text: TextSpan(text: s, style: style.copyWith(fontSize: 12, height: 1)),
      textDirection: TextDirection.ltr,
      textScaler: scaler.clamp(maxScaleFactor: 1.2),
    )..layout();
    p.paint(canvas, at - Offset(center ? p.width / 2 : 0, p.height / 2));
  }

  @override
  void paint(Canvas canvas, Size size) {
    final bottom = size.height - 24, n = scores.length, slot = (size.width - left) / n;
    double y(num v) => bottom - (bottom - 8) * v / 100;
    for (final v in const [0, 50, 100]) {
      canvas.drawLine(Offset(left, y(v)), Offset(size.width, y(v)), Paint()..color = t.line);
      _text(canvas, '$v', Offset(0, y(v)));
    }
    final width = min(26.0, max(1.5, slot - 2));
    for (var i = 0; i < n; i++) {
      final x = left + slot * (i + .5), v = scores[i];
      final faded = picked != null && picked != from + i;
      if (v == null) {
        canvas.drawCircle(Offset(x, bottom), min(2, width / 2), Paint()..color = t.soft);
      } else {
        canvas.drawRRect(
          RRect.fromLTRBAndCorners(x - width / 2, min(y(v), bottom - 2), x + width / 2, bottom,
              topLeft: Radius.circular(min(4, width / 2)), topRight: Radius.circular(min(4, width / 2))),
          Paint()..color = t.slow.withValues(alpha: faded ? .35 : 1),
        );
      }
      final label = n <= 7
          ? weekdayNames[dateOf(from + i).weekday - 1].substring(0, 3)
          : (i % (n ~/ 3) == n ~/ 6 ? shortDate(from + i) : null);
      if (label != null) _text(canvas, label, Offset(x, size.height - 8), center: true);
    }
  }

  @override
  bool shouldRepaint(_ChartPainter o) => true;
}

class _HabitRate extends StatelessWidget {
  const _HabitRate(this.h, this.days);
  final Habit h;
  final List<int> days;

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    // Today is still open, so an unfinished goal is not a miss.
    final counted = days.where((d) => h.activeOn(d) && (d != s.today || s.kept(h, d))).toList();
    final kept = counted.where((d) => s.kept(h, d)).length;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(children: [
        HabitIcon(h.iconData, quick: h.isQuick, size: 36),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text(h.name, style: context.text.titleMedium, overflow: TextOverflow.ellipsis)),
              Text(counted.isEmpty ? 'No days yet' : '$kept of ${counted.length} ${counted.length == 1 ? 'day' : 'days'}',
                  style: context.text.bodyMedium),
            ]),
            const SizedBox(height: 6),
            ExcludeSemantics(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                    value: counted.isEmpty ? 0 : kept / counted.length,
                    minHeight: 6,
                    color: context.tones.of(h.isQuick),
                    backgroundColor: context.tones.line),
              ),
            ),
          ]),
        ),
      ]),
    );
  }
}

class _Urges extends StatelessWidget {
  const _Urges(this.from);
  final int from;

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final urges = [for (final u in s.urges) if (dayOf(u.at) >= from) u];
    if (urges.isEmpty) return const SizedBox.shrink();
    final counts = {for (final t in triggers) t: urges.where((u) => u.trigger == t).length}.entries.where((e) => e.value > 0).toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Heading('Urges'),
      Panel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${urges.where((u) => u.passed).length} of ${urges.length} urges passed', style: context.text.titleLarge),
          const SizedBox(height: 2),
          Text('What set them off', style: context.text.bodyMedium),
          const SizedBox(height: 12),
          for (final c in counts)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(children: [
                SizedBox(width: 128, child: Text(c.key, style: context.text.bodyMedium)),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: FractionallySizedBox(
                      widthFactor: c.value / counts.first.value,
                      child: Container(
                        height: 12,
                        decoration: BoxDecoration(
                          color: context.tones.quick,
                          borderRadius: const BorderRadius.horizontal(right: Radius.circular(4)),
                        ),
                      ),
                    ),
                  ),
                ),
                SizedBox(width: 32, child: Text('${c.value}', textAlign: TextAlign.right, style: context.text.labelLarge)),
              ]),
            ),
        ]),
      ),
    ]);
  }
}

/// Today's most used apps, or an invitation to switch screen time on.
class ScreenTimeCard extends StatefulWidget {
  const ScreenTimeCard({super.key});
  @override
  State<ScreenTimeCard> createState() => _ScreenTimeCardState();
}

class _ScreenTimeCardState extends State<ScreenTimeCard> with WidgetsBindingObserver {
  bool? _allowed;
  List<AppUse> _uses = [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _load();
  }

  Future<void> _load() async {
    if (!mounted) return;
    final s = context.store;
    try {
      final allowed = await Native.usageAllowed();
      final uses = allowed ? await Native.usage(localStart(s.today), s.now()) : <AppUse>[];
      if (mounted) {
        setState(() {
          _allowed = allowed;
          _uses = uses;
        });
      }
    } on PlatformException {
      // Leave the card as it was.
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_allowed == null) return const SizedBox.shrink();
    if (!_allowed!) {
      return Panel(
        onTap: () => askUsageAccess(context),
        child: Row(children: [
          Icon(Icons.phone_android_rounded, size: 28, color: context.tones.ink),
          const SizedBox(width: 16),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('See your real screen time', style: context.text.titleMedium),
              Text('Let the diary count app minutes so you do not have to.', style: context.text.bodyMedium),
            ]),
          ),
          const Icon(Icons.chevron_right_rounded),
        ]),
      );
    }
    final total = _uses.fold(0, (a, u) => a + u.minutes);
    return Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Screen time today', style: context.text.bodyMedium),
        Text(minutesText(total), style: context.text.titleLarge),
        const SizedBox(height: 8),
        for (final u in _uses.take(5))
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(children: [
              Expanded(child: Text(u.name, style: context.text.bodyLarge, overflow: TextOverflow.ellipsis)),
              Text(minutesText(u.minutes), style: context.text.labelLarge),
            ]),
          ),
      ]),
    );
  }
}

void _newChallenge(BuildContext context) {
  final s = StoreScope.of(context);
  final busy = {for (final c in s.runningChallenges) c.habitId};
  final free = [for (final h in s.current(Kind.quick)) if (!busy.contains(h.id)) h];
  if (free.isEmpty) {
    context.say(busy.isEmpty ? 'Add a quick hit first.' : 'All your quick hits already have a challenge.');
    return;
  }
  var habit = free.first;
  var length = 7;
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    builder: (context) => StatefulBuilder(
      builder: (context, update) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text('Stay within your limit', style: context.text.titleLarge),
            const SizedBox(height: 14),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final h in free)
                ChoiceChip(label: Text(h.name), selected: habit.id == h.id, onSelected: (_) => update(() => habit = h)),
            ]),
            const SizedBox(height: 18),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final n in const [1, 3, 7, 14, 30])
                ChoiceChip(
                    label: Text(n == 1 ? 'Just today' : '$n days'), selected: length == n, onSelected: (_) => update(() => length = n)),
            ]),
            const SizedBox(height: 20),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
              onPressed: () {
                s.startChallenge(habit.id, length);
                Navigator.pop(context);
              },
              child: const Text('Start today'),
            ),
          ]),
        ),
      ),
    ),
  );
}
