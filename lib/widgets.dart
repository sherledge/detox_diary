import 'dart:math';

import 'package:flutter/material.dart';

import 'model.dart';
import 'store.dart';
import 'theme.dart';

/// Hands the store to every screen and redraws them when it changes.
class StoreScope extends InheritedNotifier<Store> {
  const StoreScope({super.key, required Store store, required super.child}) : super(notifier: store);
  static Store of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<StoreScope>()!.notifier!;
}

extension StoreContext on BuildContext {
  Store get store => StoreScope.of(this);

  void say(String message, {String? action, VoidCallback? onAction}) {
    final bar = ScaffoldMessenger.of(this);
    bar.clearSnackBars();
    bar.showSnackBar(SnackBar(
      content: Text(message),
      duration: const Duration(seconds: 4),
      action: action == null ? null : SnackBarAction(label: action, onPressed: onAction!),
    ));
  }
}

String scoreWord(int score) => switch (score) {
      < 35 => 'Tipped over',
      < 50 => 'Leaning quick',
      < 65 => 'Even',
      < 85 => 'Leaning slow',
      _ => 'Well balanced',
    };

class Panel extends StatelessWidget {
  const Panel({super.key, required this.child, this.padding = const EdgeInsets.all(18), this.onTap});
  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Material(
          color: context.tones.card,
          borderRadius: BorderRadius.circular(22),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(padding: padding, child: SizedBox(width: double.infinity, child: child)),
          ),
        ),
      );
}

class Heading extends StatelessWidget {
  const Heading(this.title, {super.key, this.trailing, this.dot});
  final String title;
  final Widget? trailing;
  final Color? dot;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 14, 0, 8),
        child: Row(children: [
          if (dot != null) ...[
            Container(width: 12, height: 12, decoration: BoxDecoration(color: dot, shape: BoxShape.circle)),
            const SizedBox(width: 10),
          ],
          Expanded(child: Semantics(header: true, child: Text(title, style: context.text.titleLarge))),
          if (trailing != null) trailing!,
        ]),
      );
}

/// One line that shrinks instead of breaking a word on small screens.
class Fit extends StatelessWidget {
  const Fit(this.text, {super.key, this.style, this.align = Alignment.center});
  final String text;
  final TextStyle? style;
  final Alignment align;

  @override
  Widget build(BuildContext context) =>
      FittedBox(fit: BoxFit.scaleDown, alignment: align, child: Text(text, maxLines: 1, style: style));
}

class HabitIcon extends StatelessWidget {
  const HabitIcon(this.icon, {super.key, required this.quick, this.size = 44});
  final IconData icon;
  final bool quick;
  final double size;

  @override
  Widget build(BuildContext context) {
    final color = context.tones.of(quick);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: color.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(size * .32)),
      child: Icon(icon, color: color, size: size * .55),
    );
  }
}

/// A number with minus and plus. Big steps for minutes, single ones for times.
class Stepper2 extends StatelessWidget {
  const Stepper2({
    super.key,
    required this.label,
    required this.value,
    required this.unit,
    required this.onChanged,
    this.min = 0,
    this.zeroText,
  });
  final String label;
  final int value, min;
  final Unit unit;
  final String? zeroText;
  final ValueChanged<int> onChanged;

  int _step(int v) => unit == Unit.times ? 1 : (v >= 120 ? 15 : 5);

  @override
  Widget build(BuildContext context) {
    final text = value == 0 && zeroText != null
        ? zeroText!
        : unit == Unit.minutes
            ? minutesText(value)
            : (value == 1 ? '1 time' : '$value times');
    final most = unit == Unit.minutes ? 720 : 50;
    // With large text the label gets its own line.
    final large = MediaQuery.textScalerOf(context).scale(10) > 11.5;
    final title = Text(label, style: context.text.bodyLarge);
    final controls = Row(children: [
      if (!large) Expanded(child: title),
      IconButton.outlined(
        tooltip: 'Less: $label',
        onPressed: value <= min ? null : () => onChanged(max(min, value - _step(value - 1))),
        icon: const Icon(Icons.remove_rounded),
      ),
      if (large)
        Expanded(child: Fit(text, style: context.text.titleMedium))
      else
        SizedBox(width: 86, child: Fit(text, style: context.text.titleMedium)),
      IconButton.outlined(
        tooltip: 'More: $label',
        onPressed: value >= most ? null : () => onChanged(value + _step(value)),
        icon: const Icon(Icons.add_rounded),
      ),
    ]);
    if (!large) return controls;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [title, const SizedBox(height: 4), controls]);
  }
}

/// The heart of the app: quick hits on the left, slow rewards on the right.
/// Stones grow as you use or do things, and the beam tips with the score.
class BalanceScale extends StatelessWidget {
  const BalanceScale({super.key, required this.score, required this.quick, required this.slow, this.height = 124});
  final int score;

  /// Size of each stone: 0 is a pebble, 1 is a full limit or goal.
  final List<double> quick, slow;
  final double height;

  factory BalanceScale.forDay(Store s, int day, {double height = 124}) => BalanceScale(
        score: s.score(day),
        height: height,
        quick: [
          for (final h in s.on(day, Kind.quick)) min(1.6, s.total(day, h.id) / max(1, h.goalOn(day))),
        ],
        slow: [for (final h in s.on(day, Kind.slow)) s.progress(h, day)],
      );

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.of(context).disableAnimations;
    return Semantics(
      label: 'Balance $score of 100, ${scoreWord(score)}',
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: (score - 50) / 50),
        duration: Duration(milliseconds: still ? 0 : 900),
        curve: Curves.easeOutBack,
        builder: (context, tilt, _) => CustomPaint(
          size: Size(double.infinity, height),
          painter: _ScalePainter(tilt, quick, slow, context.tones),
        ),
      ),
    );
  }
}

class _ScalePainter extends CustomPainter {
  _ScalePainter(this.tilt, this.quick, this.slow, this.t);
  final double tilt;
  final List<double> quick, slow;
  final Tones t;

  @override
  void paint(Canvas canvas, Size size) {
    final half = min(size.width / 2 - 14, 170.0);
    final pivot = Offset(size.width / 2, size.height * .66);
    final ink = Paint()..color = t.ink;

    canvas.drawPath(
      Path()
        ..moveTo(pivot.dx, pivot.dy)
        ..lineTo(pivot.dx + 24, size.height - 4)
        ..lineTo(pivot.dx - 24, size.height - 4)
        ..close(),
      ink..strokeJoin = StrokeJoin.round,
    );
    canvas.save();
    canvas.translate(pivot.dx, pivot.dy);
    canvas.rotate(tilt.clamp(-1.2, 1.2) * .2);
    canvas.drawLine(
      Offset(-half, 0),
      Offset(half, 0),
      Paint()
        ..color = t.ink
        ..strokeWidth = 7
        ..strokeCap = StrokeCap.round,
    );
    _stones(canvas, quick, -1, half, t.quick);
    _stones(canvas, slow, 1, half, t.slow);
    canvas.restore();
  }

  void _stones(Canvas canvas, List<double> sizes, int side, double half, Color color) {
    final shown = [...sizes]..sort((a, b) => b.compareTo(a));
    final radii = [for (final s in shown.take(6)) 6 + 17 * s];
    if (radii.isEmpty) return;
    final width = radii.fold(0.0, (a, r) => a + 2 * r + 3);
    final fit = min(1.0, (half - 26) / width);
    // Biggest stone furthest out, where it weighs the most.
    var x = half - 4;
    for (final r0 in radii) {
      final r = r0 * fit;
      x -= r;
      canvas.drawCircle(Offset(side * x, -r - 4), r, Paint()..color = color);
      x -= r + 3 * fit;
    }
  }

  @override
  bool shouldRepaint(_ScalePainter o) => true;
}

/// One habit on one day: what it is, how far along, and a quick way to log it.
class HabitRow extends StatelessWidget {
  const HabitRow({super.key, required this.habit, required this.day, required this.onTap, required this.onAdd});
  final Habit habit;
  final int day;
  final VoidCallback onTap, onAdd;

  @override
  Widget build(BuildContext context) {
    final s = context.store, t = context.tones;
    final used = s.total(day, habit.id), goal = habit.goalOn(day);
    final over = habit.isQuick && used > goal;
    final done = !habit.isQuick && used >= goal;
    final status = habit.isQuick
        ? goal == 0
            ? (used == 0 ? 'None so far' : '${habit.amountText(used)}, aiming for none')
            : over
                ? '${habit.amountText(used - goal)} over your ${habit.amountText(goal)}'
                : '${habit.unit == Unit.minutes ? minutesText(used) : used} of ${habit.amountText(goal)}'
        : done
            ? 'Done, ${habit.amountText(used)}'
            : '${habit.unit == Unit.minutes ? minutesText(used) : used} of ${habit.amountText(goal)}';
    return Panel(
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
      child: Row(children: [
        HabitIcon(habit.iconData, quick: habit.isQuick),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(habit.name, style: context.text.titleMedium, maxLines: 1, overflow: TextOverflow.ellipsis),
            Row(children: [
              if (over) ...[Icon(Icons.priority_high_rounded, size: 15, color: t.quick), const SizedBox(width: 2)],
              if (done) ...[Icon(Icons.check_rounded, size: 16, color: t.slow), const SizedBox(width: 4)],
              Flexible(child: Text(status, style: context.text.bodyMedium, maxLines: 2, overflow: TextOverflow.ellipsis)),
              if (habit.apps.isNotEmpty) ...[
                const SizedBox(width: 6),
                Tooltip(message: 'Counted from screen time', child: Icon(Icons.sync_rounded, size: 15, color: t.soft)),
              ],
            ]),
            const SizedBox(height: 7),
            ExcludeSemantics(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: goal == 0 ? (used > 0 ? 1 : 0) : min(1, used / goal),
                  minHeight: 6,
                  color: t.of(habit.isQuick),
                  backgroundColor: t.line,
                ),
              ),
            ),
          ]),
        ),
        const SizedBox(width: 4),
        IconButton(
          tooltip: 'Log ${habit.name}',
          onPressed: onAdd,
          iconSize: 26,
          icon: Icon(!habit.isQuick && done ? Icons.check_circle_rounded : Icons.add_circle_outline_rounded,
              color: done ? t.slow : t.ink),
        ),
      ]),
    );
  }
}

Future<bool> confirm(BuildContext context, String title, String body, String yes) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(yes)),
        ],
      ),
    ) ??
    false;
