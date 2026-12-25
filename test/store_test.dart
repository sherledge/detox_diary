import 'package:detox_diary/main.dart';
import 'package:detox_diary/model.dart';
import 'package:detox_diary/store.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Phone phone;
  late Store s;
  setUp(() async {
    phone = Phone()..install();
    s = await openStore(phone);
  });
  tearDown(() => s.close());

  test('a day starts at 50, rises with slow rewards and falls past a limit', () async {
    final video = await s.addHabit(preset('Short videos')); // limit 20 min
    final read = await s.addHabit(preset('Reading')); // goal 20 min
    expect(s.score(s.today), 50);
    await s.add(s.today, read.id, 10);
    expect(s.score(s.today), 75);
    await s.add(s.today, video.id, 20);
    expect(s.score(s.today), 75, reason: 'using the limit costs nothing');
    await s.add(s.today, video.id, 10);
    expect(s.score(s.today), 50);
    await s.add(s.today, video.id, 500);
    expect(s.score(s.today), 25);
    await s.add(s.today, video.id, -9999);
    expect(s.total(s.today, video.id), 0);
  });

  test('a limit of none: one slip costs half, two cost the rest', () async {
    final h = await s.addHabit(preset('Gambling'));
    expect(s.score(s.today), 100);
    await s.add(s.today, h.id, 1);
    expect(s.score(s.today), 50);
    await s.add(s.today, h.id, 1);
    expect(s.score(s.today), 0);
  });

  test('changing a limit does not rewrite the past', () async {
    final h = await s.addHabit(preset('Short videos'));
    final first = s.today;
    await s.add(first, h.id, 20);
    phone.now = phone.now.add(const Duration(days: 1));
    await s.saveHabit(h, goal: 5);
    expect(s.habit(h.id)!.goalOn(first), 20);
    expect(s.habit(h.id)!.goalOn(s.today), 5);
    expect(s.kept(s.habit(h.id)!, first), true);
  });

  test('removed habits leave today but keep their history, and can come back', () async {
    final h = await s.addHabit(preset('Reading'));
    final first = s.today;
    await s.add(first, h.id, 20);
    phone.now = phone.now.add(const Duration(days: 1));
    final before = s.habit(h.id)!;
    await s.endHabit(h.id);
    expect(s.on(s.today, Kind.slow), isEmpty);
    expect(s.on(first, Kind.slow), hasLength(1));
    expect(s.nameTaken('reading', Kind.slow), false);
    await s.restoreHabit(before);
    expect(s.on(s.today, Kind.slow), hasLength(1));
  });

  test('streaks skip rest days and unrecorded days', () async {
    final start = phone.now; // Thursday
    final gym = await s.addHabit(preset('Exercise'), weekdays: 21); // Mon, Wed, Fri
    final video = await s.addHabit(preset('Short videos'));
    for (final (days, minutes) in [(1, 30), (4, 30), (6, 30)]) {
      phone.now = start.add(Duration(days: days));
      await s.add(s.today, gym.id, minutes);
    }
    expect(s.streak(s.habit(gym.id)!), 3);
    expect(s.streak(s.habit(video.id)!), 3, reason: 'only recorded days count');
    await s.add(s.today, video.id, 60);
    expect(s.streak(s.habit(video.id)!), 0);
    phone.now = start.add(const Duration(days: 8)); // Friday, not done yet
    expect(s.streak(s.habit(gym.id)!), 3);
    phone.now = start.add(const Duration(days: 11)); // Monday after a missed Friday
    expect(s.streak(s.habit(gym.id)!), 0);
  });

  test('time won back ignores today and days without a record', () async {
    final h = await s.addHabit(preset('Short videos'), usual: 90);
    await s.add(s.today, h.id, 30);
    expect(s.minutesWonBack, 0);
    phone.now = phone.now.add(const Duration(days: 3));
    expect(s.minutesWonBack, 60);
  });

  test('focus timer survives a restart, logs once and never too much', () async {
    final h = await s.addHabit(preset('Reading'));
    await s.startFocus(h.id, 25);
    phone.now = phone.now.add(const Duration(hours: 3));
    expect(await s.finishFocus(), 25);
    expect(await s.finishFocus(), 0);
    expect(s.total(s.today, h.id), 25);
    await s.startFocus(null, 25);
    phone.now = phone.now.add(const Duration(seconds: 40));
    expect(await s.finishFocus(), 0);
    expect(s.sessions, hasLength(1));
  });

  test('challenge days: won, missed, unknown, today and ahead', () async {
    final h = await s.addHabit(preset('Junk food')); // limit 1
    await s.startChallenge(h.id, 5);
    await s.add(s.today, h.id, 1);
    phone.now = phone.now.add(const Duration(days: 1));
    await s.add(s.today, h.id, 2);
    phone.now = phone.now.add(const Duration(days: 2));
    final c = s.challenges.single;
    expect([for (var i = 0; i < 5; i++) s.challengeDay(c, c.start + i)],
        [ChallengeDay.won, ChallengeDay.missed, ChallengeDay.unknown, ChallengeDay.today, ChallengeDay.ahead]);
    expect(s.challengeWins(c), 1);
    phone.now = phone.now.add(const Duration(days: 2));
    expect(s.runningChallenges, isEmpty);
  });

  Future<Habit> week(int minutes) async {
    final h = await s.addHabit(preset('Short videos'), goal: 40);
    for (var i = 0; i < 7; i++) {
      await s.add(s.today, h.id, minutes);
      phone.now = phone.now.add(const Duration(days: 1));
    }
    return h;
  }

  test('suggests less when a limit is easy, and stops when told to', () async {
    await week(20);
    expect(s.limitTip!.goal, 35);
    await s.dismissTip(s.limitTip!);
    expect(s.limitTip, isNull);
  });

  test('suggests a kinder limit when it is missed every day', () async {
    final h = await week(100);
    expect(s.limitTip!.goal, 70);
    await s.saveHabit(h, goal: s.limitTip!.goal);
    expect(s.limitTip, isNull);
  });

  test('screen time adds to manual minutes and never shrinks', () async {
    final h = await s.addHabit(preset('Short videos'), apps: ['app.clips']);
    await s.add(s.today, h.id, 5);
    phone.usageAllowed = true;
    var minutes = 30;
    phone.usage = (_) => [
          {'id': 'app.clips', 'name': 'Clips', 'minutes': minutes},
          {'id': 'app.maps', 'name': 'Maps', 'minutes': 99},
        ];
    await syncScreenTime(s);
    expect(s.total(s.today, h.id), 35);
    minutes = 10;
    await syncScreenTime(s);
    expect(s.total(s.today, h.id), 35);
    expect(s.entries.keys, [s.today], reason: 'nothing before the habit existed');
    await s.saveHabit(s.habit(h.id)!.copyWith(apps: ['app.maps']));
    await syncScreenTime(s);
    expect(s.total(s.today, h.id), 104);
  });

  test('insights and milestones come from the records', () async {
    expect(s.insights, isEmpty);
    await fillHistory(s, phone);
    final titles = s.insights.map((i) => i.title).join('\n');
    expect(titles, contains('bored'));
    expect(titles, contains('evening'));
    expect(titles, contains('Reading and better moods'));
    expect(titles, contains('Sundays'));
    expect(s.milestones.firstWhere((m) => m.name == 'First page').progress, 1);
  });

  test('a backup brings everything back, and a bad one changes nothing', () async {
    await fillHistory(s, phone);
    final backup = await s.export();
    final score = s.averageScore(s.today - 30, s.today);
    await s.eraseEverything();
    expect(s.habits, isEmpty);
    await s.import(backup);
    expect(s.averageScore(s.today - 30, s.today), score);
    expect(await s.export(), backup);
    for (final bad in ['hello', '[]', '{"app":"x"}', '{"app":"detox_diary","version":1,"habits":[{"id":1}]}',
        backup.replaceFirst('"goals":"{', '"goals":"')]) {
      await expectLater(s.import(bad), throwsFormatException);
      expect(await s.export(), backup);
    }
  });

  test('days follow the calendar, not hours', () {
    expect(dayOf(DateTime(2027, 1, 1, 0, 1)) - dayOf(DateTime(2026, 12, 31, 23, 59)), 1);
    expect(dateOf(dayOf(DateTime(2027, 2, 28)) + 1).month, 3);
    expect(localStart(dayOf(DateTime(2027, 5, 6, 13))), DateTime(2027, 5, 6));
  });
}
