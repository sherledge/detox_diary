import 'dart:async';

import 'package:flutter/material.dart';

import '../model.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';
import 'today.dart';

void openDay(BuildContext context, int day) =>
    Navigator.push(context, MaterialPageRoute(builder: (_) => DayScreen(day: day)));

/// Any day in the past: read it, or fill in what was missed.
class DayScreen extends StatelessWidget {
  const DayScreen({super.key, required this.day});
  final int day;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(dayLabel(day, context.store.today))),
        body: SafeArea(
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: [
            BalanceHero(day: day),
            const Heading('How it felt'),
            Panel(child: DiaryEditor(day: day)),
            HabitList(day: day, kind: Kind.quick),
            HabitList(day: day, kind: Kind.slow),
          ]),
        ),
      );
}

const _prompts = [
  'What felt really good today, not just easy?',
  'When did you reach for your phone without a reason?',
  'What would you like tomorrow to have more of?',
  'Who or what made today better?',
  'What did you do instead of scrolling?',
  'What was hard today, and how did you handle it?',
  'What are you proud of, however small?',
];

/// Mood and a note. Saves by itself while you type.
class DiaryEditor extends StatefulWidget {
  const DiaryEditor({super.key, required this.day});
  final int day;

  @override
  State<DiaryEditor> createState() => _DiaryEditorState();
}

class _DiaryEditorState extends State<DiaryEditor> with WidgetsBindingObserver {
  final _note = TextEditingController();
  late Store _store;
  Timer? _timer;
  bool _started = false;
  bool _dirty = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _store = context.store;
    final saved = _store.diary[widget.day]?.note ?? '';
    // Pick up edits made on another screen, but never overwrite typing.
    if (!_started || (!_dirty && saved != _note.text.trim())) _note.text = saved;
    _started = true;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    // Saving redraws other screens, so wait until this one is gone.
    if (_dirty) {
      final note = _note.text, store = _store, day = widget.day;
      Future(() => store.saveDiary(day, mood: store.diary[day]?.mood, note: note));
    }
    _note.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused && _dirty) _save();
  }

  Future<void> _save() async {
    _timer?.cancel();
    _dirty = false;
    await _store.saveDiary(widget.day, mood: _store.diary[widget.day]?.mood, note: _note.text);
  }

  @override
  Widget build(BuildContext context) {
    final mood = context.store.diary[widget.day]?.mood;
    return Column(children: [
      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        for (var i = 0; i < 5; i++)
          Expanded(
            child: Semantics(
              button: true,
              selected: mood == i + 1,
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () {
                  _dirty = false;
                  _timer?.cancel();
                  _store.saveDiary(widget.day, mood: mood == i + 1 ? null : i + 1, note: _note.text);
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  decoration: BoxDecoration(
                    color: mood == i + 1 ? context.tones.hero : null,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(children: [
                    Icon(moodIcons[i], size: 32, color: mood == i + 1 ? context.tones.ink : context.tones.soft),
                    const SizedBox(height: 2),
                    Fit(moodNames[i], style: context.text.labelMedium),
                  ]),
                ),
              ),
            ),
          ),
      ]),
      const SizedBox(height: 14),
      TextField(
        controller: _note,
        minLines: 2,
        maxLines: 10,
        maxLength: 5000,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(hintText: _prompts[widget.day % _prompts.length], hintMaxLines: 2, counterText: ''),
        onChanged: (_) {
          _dirty = true;
          _timer?.cancel();
          _timer = Timer(const Duration(seconds: 1), _save);
        },
      ),
    ]);
  }
}
