import 'package:flutter/material.dart';

import '../model.dart';
import '../theme.dart';
import '../widgets.dart';
import 'day.dart';

class DiaryScreen extends StatefulWidget {
  const DiaryScreen({super.key});
  @override
  State<DiaryScreen> createState() => _DiaryScreenState();
}

class _DiaryScreenState extends State<DiaryScreen> {
  static const _names = [
    'January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December' //
  ];

  /// Months back from the current one.
  int _back = 0;
  String _find = '';

  @override
  Widget build(BuildContext context) {
    final s = context.store, now = dateOf(s.today), t = context.tones;
    final first = DateTime.utc(now.year, now.month - _back);
    final start = dayOf(first), length = DateTime.utc(first.year, first.month + 1, 0).day;
    final notes = [
      for (final d in s.diary.values)
        if (d.note.isNotEmpty && d.note.toLowerCase().contains(_find.toLowerCase())) d
    ]..sort((a, b) => b.day.compareTo(a.day));
    final hasNotes = s.diary.values.any((d) => d.note.isNotEmpty);

    return SafeArea(
      child: CustomScrollView(slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          sliver: SliverList.list(children: [
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 10),
              child: Text('Diary', style: context.text.headlineMedium),
            ),
            Panel(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 14),
              child: Column(children: [
                Row(children: [
                  IconButton(
                    tooltip: 'Month before',
                    onPressed: start <= s.firstDay ? null : () => setState(() => _back++),
                    icon: const Icon(Icons.chevron_left_rounded),
                  ),
                  Expanded(
                    child: Text('${_names[first.month - 1]} ${first.year}',
                        textAlign: TextAlign.center, style: context.text.titleMedium),
                  ),
                  IconButton(
                    tooltip: 'Month after',
                    onPressed: _back == 0 ? null : () => setState(() => _back--),
                    icon: const Icon(Icons.chevron_right_rounded),
                  ),
                ]),
                Row(children: [
                  for (final n in weekdayNames)
                    Expanded(child: Text(n[0], textAlign: TextAlign.center, style: context.text.labelMedium)),
                ]),
                const SizedBox(height: 6),
                GridView.count(
                  crossAxisCount: 7,
                  shrinkWrap: true,
                  primary: false,
                  mainAxisSpacing: 4,
                  crossAxisSpacing: 4,
                  children: [
                    for (var i = 1; i < first.weekday; i++) const SizedBox(),
                    for (var i = 0; i < length; i++) _cell(start + i),
                  ],
                ),
                const SizedBox(height: 12),
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Text('Low balance', style: context.text.bodySmall),
                  const SizedBox(width: 8),
                  for (final v in const [0, 25, 50, 75, 100])
                    Container(width: 18, height: 12, margin: const EdgeInsets.symmetric(horizontal: 1), color: _shade(t, v)),
                  const SizedBox(width: 8),
                  Text('High', style: context.text.bodySmall),
                ]),
              ]),
            ),
            if (hasNotes) ...[
              const Heading('Your notes'),
              TextField(
                decoration: InputDecoration(
                    hintText: 'Search your notes', prefixIcon: const Icon(Icons.search_rounded), fillColor: t.card),
                onChanged: (v) => setState(() => _find = v),
              ),
              const SizedBox(height: 12),
              if (notes.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(4),
                  child: Text('No note has “$_find” in it.', style: context.text.bodyMedium),
                ),
            ] else
              Padding(
                padding: const EdgeInsets.all(8),
                child: Text('Notes you write in the evening will collect here. Tap any day to add one.',
                    style: context.text.bodyMedium),
              ),
          ]),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          sliver: SliverList.builder(
            itemCount: notes.length,
            itemBuilder: (context, i) => Panel(
              onTap: () => openDay(context, notes[i].day),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(child: Text(dayLabel(notes[i].day, s.today), style: context.text.titleMedium)),
                  if (notes[i].mood != null)
                    Icon(moodIcons[notes[i].mood! - 1], size: 22, color: t.soft, semanticLabel: moodNames[notes[i].mood! - 1]),
                ]),
                const SizedBox(height: 4),
                Text(notes[i].note, maxLines: 4, overflow: TextOverflow.ellipsis, style: context.text.bodyLarge),
              ]),
            ),
          ),
        ),
      ]),
    );
  }

  Color _shade(Tones t, int score) => Color.lerp(t.slow.withValues(alpha: .12), t.slow, score / 100)!;

  Widget _cell(int day) {
    final s = context.store, t = context.tones;
    final logged = s.logged(day), future = day > s.today;
    final score = logged ? s.score(day) : 0;
    final hasNote = s.diary[day]?.note.isNotEmpty ?? false;
    final light = Theme.of(context).brightness == Brightness.light;
    // Whichever of the two inks reads best on this shade.
    final ink = future
        ? t.soft.withValues(alpha: .5)
        : logged && score >= (light ? 88 : 65)
            ? (light ? Colors.white : t.page)
            : t.ink;
    return Semantics(
      button: !future,
      label: '${longDate(day)}${logged ? ', balance $score' : ''}${hasNote ? ', has a note' : ''}',
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: future ? null : () => openDay(context, day),
        child: Container(
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: logged ? _shade(t, score) : null,
            borderRadius: BorderRadius.circular(12),
            border: day == s.today ? Border.all(color: t.ink, width: 2) : null,
          ),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Text('${dateOf(day).day}', style: context.text.labelMedium?.copyWith(color: ink, height: 1.1)),
            if (hasNote)
              Container(
                width: 5,
                height: 5,
                margin: const EdgeInsets.only(top: 2),
                decoration: BoxDecoration(color: ink, shape: BoxShape.circle),
              ),
          ]),
        ),
      ),
    );
  }
}
