import 'package:detox_diary/model.dart';
import 'package:detox_diary/store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

void main() {
  late Phone phone;
  late Store s;
  setUp(() async {
    phone = Phone()..install();
    s = await openStore(phone);
  });
  tearDown(() => s.close());

  testWidgets('first run: pick habits, set a limit, get reminders, land on Today', (t) async {
    await t.start(s);
    await t.tapText('Set up my balance');
    await t.tapText('Short videos');
    await t.tapText('Continue');
    await t.tapText('Reading');
    await t.tapText('Continue');
    await t.tapTip('More: Daily limit');
    await t.tapText('Continue');
    await t.tapText('Remind me each evening');
    expect(find.text('I feel an urge'), findsOneWidget);
    expect(s.current(Kind.quick).single.goalOn(s.today), 25);
    expect((phone.calls['setReminder'] as Map)['minute'], 21 * 60);
    expect((phone.calls['widget'] as Map)['score'], 50);
    expect(t.takeException(), isNull);
  });

  Future<void> ready() async {
    await s.addHabit(preset('Short videos'));
    await s.addHabit(preset('Junk food'));
    await s.addHabit(preset('Reading'));
    await s.set('ready', '1');
  }

  testWidgets('log, undo, and write in the diary', (t) async {
    await t.runAsync(ready);
    await t.start(s);
    await t.tapTip('Log Junk food');
    expect(s.total(s.today, 2), 1);
    await t.tapText('Undo');
    expect(s.total(s.today, 2), 0);
    await t.tapTip('Log Reading');
    await t.tapText('+15');
    await t.tapText('+5');
    expect(s.score(s.today), 100);
    await t.tapAt(const Offset(200, 40));
    await t.settle();
    await t.tapText('Good');
    await t.enterText(find.byType(TextField), 'Quiet evening');
    await t.settle(2400);
    expect(s.diary[s.today]!.mood, 4);
    expect(s.diary[s.today]!.note, 'Quiet evening');
    expect(t.takeException(), isNull);
  });

  testWidgets('add, refuse a double, edit and remove a habit', (t) async {
    await t.runAsync(ready);
    await t.start(s);
    await t.tapTip('Add a quick hit');
    await t.enterText(find.byType(TextField).first, ' junk FOOD ');
    await t.tapText('Save');
    expect(find.text('You already have this one.'), findsOneWidget);
    await t.enterText(find.byType(TextField).first, 'Late coffee');
    await t.tapText('Count times');
    await t.tapText('Save');
    expect(s.current(Kind.quick).last.name, 'Late coffee');
    await t.tapText('Late coffee');
    await t.tapText('Change limit and details');
    await t.tapText('Remove from my list');
    expect(s.current(Kind.quick), hasLength(2));
    await t.tapText('Undo');
    expect(s.current(Kind.quick), hasLength(3));
    expect(t.takeException(), isNull);
  });

  testWidgets('riding out an urge records what happened', (t) async {
    await t.runAsync(ready);
    await t.start(s);
    await t.tapText('I feel an urge');
    await t.tap(find.widgetWithText(ChoiceChip, 'Short videos'));
    await t.settle();
    await t.tapText('Bored');
    await t.tapText('Breathe with me');
    expect(find.textContaining('water', findRichText: true), findsOneWidget);
    await t.pump(const Duration(seconds: 95));
    expect(find.text('How is it now?'), findsOneWidget);
    await t.tapText('It passed');
    expect(s.urges.single.passed, true);
    expect(find.text('You let it pass.'), findsOneWidget);
    await t.tapText('Back to today');
    expect(t.takeException(), isNull);
  });

  testWidgets('focus timer runs, ends by itself and logs', (t) async {
    await t.runAsync(ready);
    await t.start(s);
    await t.tapText('Focus');
    await t.tap(find.widgetWithText(ChoiceChip, 'Reading'));
    await t.settle();
    await t.tapText('Start 25 min');
    expect(phone.calls.containsKey('focusStart'), true);
    expect(find.text('Finish early'), findsOneWidget);
    phone.now = phone.now.add(const Duration(minutes: 26));
    await t.pump(const Duration(seconds: 1));
    await t.settle();
    expect(s.total(s.today, 3), 25);
    expect(find.text('25 min of reading logged.'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('settings: lock, backup, erase', (t) async {
    await t.runAsync(ready);
    await t.start(s);
    await t.tapTip('Settings');
    await t.tapText('Lock the diary');
    expect(s.settings['lock'], '1');
    expect(phone.calls['secure'], true);
    await t.tapText('Save a backup');
    expect(phone.file, contains('Short videos'));
    await t.tapText('Erase everything');
    await t.tap(find.widgetWithText(FilledButton, 'Erase everything'));
    await t.settle();
    expect(s.habits, isEmpty);
    expect(find.text('Set up my balance'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('a locked diary shows nothing until it is unlocked', (t) async {
    await t.runAsync(ready);
    await t.runAsync(() => s.set('lock', '1'));
    phone.unlock = false;
    await t.start(s);
    expect(find.text('Your diary is locked'), findsOneWidget);
    expect(find.text('Short videos'), findsNothing);
    phone.unlock = true;
    await t.tapText('Unlock');
    expect(find.text('Short videos'), findsOneWidget);
  });
}
