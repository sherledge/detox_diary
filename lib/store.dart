import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'model.dart';

typedef Insight = ({String title, String body});
typedef LimitTip = ({Habit habit, int goal, String reason});
typedef Milestone = ({String name, String detail, double progress});

enum ChallengeDay { won, missed, unknown, today, ahead }

/// All of the app's data. Everything is read into memory at start and every
/// change is written straight to the phone's own database.
class Store extends ChangeNotifier {
  Store({DateTime Function()? clock}) : now = clock ?? DateTime.now;

  final DateTime Function() now;
  int get today => dayOf(now());

  late Database _db;
  List<Habit> habits = [];
  Map<int, Map<int, Entry>> entries = {}; // day -> habit -> entry
  Map<int, DiaryDay> diary = {};
  List<Urge> urges = [];
  List<FocusSession> sessions = [];
  List<Challenge> challenges = [];
  Map<String, String> settings = {};

  static const tables = ['habits', 'entries', 'diary', 'urges', 'sessions', 'challenges', 'settings'];

  Future<void> open({String? path}) async {
    _db = await openDatabase(
      path ?? p.join(await getDatabasesPath(), 'detox_diary.db'),
      version: 1,
      onCreate: (db, _) async {
        await db.execute('CREATE TABLE habits(id INTEGER PRIMARY KEY, name TEXT NOT NULL, icon TEXT NOT NULL, '
            'kind INTEGER NOT NULL, unit INTEGER NOT NULL, goals TEXT NOT NULL, usual INTEGER NOT NULL, '
            'weekdays INTEGER NOT NULL, plan TEXT NOT NULL, apps TEXT NOT NULL, created INTEGER NOT NULL, ended INTEGER)');
        await db.execute('CREATE TABLE entries(day INTEGER NOT NULL, habit INTEGER NOT NULL, manual INTEGER NOT NULL, '
            'auto INTEGER NOT NULL, PRIMARY KEY(day, habit))');
        await db.execute('CREATE TABLE diary(day INTEGER PRIMARY KEY, mood INTEGER, note TEXT NOT NULL)');
        await db.execute('CREATE TABLE urges(at INTEGER NOT NULL, habit INTEGER, reason TEXT NOT NULL, passed INTEGER NOT NULL)');
        await db.execute('CREATE TABLE sessions(at INTEGER NOT NULL, habit INTEGER, minutes INTEGER NOT NULL)');
        await db.execute('CREATE TABLE challenges(id INTEGER PRIMARY KEY, habit INTEGER NOT NULL, start INTEGER NOT NULL, length INTEGER NOT NULL)');
        await db.execute('CREATE TABLE settings(name TEXT PRIMARY KEY, value TEXT NOT NULL)');
      },
    );
    await _load();
  }

  Future<void> close() => _db.close();

  Future<void> _load() async {
    DateTime time(Object? ms) => DateTime.fromMillisecondsSinceEpoch(ms as int);
    habits = [for (final r in await _db.query('habits', orderBy: 'id')) Habit.fromRow(r)];
    entries = {};
    for (final r in await _db.query('entries')) {
      (entries[r['day'] as int] ??= {})[r['habit'] as int] =
          Entry(manual: r['manual'] as int, auto: r['auto'] as int);
    }
    diary = {
      for (final r in await _db.query('diary'))
        r['day'] as int: DiaryDay(r['day'] as int, mood: r['mood'] as int?, note: r['note'] as String)
    };
    urges = [
      for (final r in await _db.query('urges', orderBy: 'at'))
        Urge(at: time(r['at']), habitId: r['habit'] as int?, trigger: r['reason'] as String, passed: r['passed'] == 1)
    ];
    sessions = [
      for (final r in await _db.query('sessions', orderBy: 'at'))
        FocusSession(at: time(r['at']), habitId: r['habit'] as int?, minutes: r['minutes'] as int)
    ];
    challenges = [
      for (final r in await _db.query('challenges', orderBy: 'start'))
        Challenge(id: r['id'] as int, habitId: r['habit'] as int, start: r['start'] as int, length: r['length'] as int)
    ];
    settings = {for (final r in await _db.query('settings')) r['name'] as String: r['value'] as String};
    notifyListeners();
  }

  // ---- Settings ----

  Future<void> set(String name, String? value) async {
    if (value == null) {
      settings.remove(name);
    } else {
      settings[name] = value;
    }
    notifyListeners();
    if (value == null) {
      await _db.delete('settings', where: 'name = ?', whereArgs: [name]);
    } else {
      await _db.insert('settings', {'name': name, 'value': value}, conflictAlgorithm: ConflictAlgorithm.replace);
    }
  }

  // ---- Habits ----

  Habit? habit(int? id) {
    for (final h in habits) {
      if (h.id == id) return h;
    }
    return null;
  }

  /// Every habit that has not been removed.
  List<Habit> current(Kind kind) => [for (final h in habits) if (h.kind == kind && h.ended == null) h];
  List<Habit> on(int day, Kind kind) => [for (final h in habits) if (h.kind == kind && h.activeOn(day)) h];

  bool nameTaken(String name, Kind kind, {int? except}) => current(kind)
      .any((h) => h.id != except && h.name.trim().toLowerCase() == name.trim().toLowerCase());

  Future<Habit> addHabit(Preset x, {int usual = 0, int? goal, int weekdays = 127, List<String> apps = const []}) async {
    final h = Habit(
      id: habits.fold(0, (a, h) => max(a, h.id)) + 1,
      name: x.name.trim(),
      icon: x.icon,
      kind: x.kind,
      unit: x.unit,
      goals: {today: goal ?? x.goal},
      usual: usual,
      weekdays: weekdays,
      plan: x.plan,
      apps: apps,
      created: today,
    );
    habits.add(h);
    notifyListeners();
    await _db.insert('habits', h.toRow());
    return h;
  }

  Future<void> saveHabit(Habit h, {int? goal}) async {
    final old = habit(h.id)!;
    if (goal != null && goal != old.goalOn(today)) h = h.copyWith(goals: {...old.goals, today: goal});
    habits[habits.indexOf(old)] = h;
    // Different linked apps: drop today's automatic count so it is read afresh.
    if (!listEquals(old.apps, h.apps)) await _write(today, h.id, Entry(manual: entry(today, h.id).manual));
    notifyListeners();
    await _db.update('habits', h.toRow(), where: 'id = ?', whereArgs: [h.id]);
  }

  /// Hides a habit from today on. Its past days stay in the history.
  Future<void> endHabit(int id) => saveHabit(habit(id)!.copyWith(ended: today));

  Future<void> restoreHabit(Habit h) => saveHabit(h);

  // ---- Logging ----

  Entry entry(int day, int id) => entries[day]?[id] ?? const Entry();
  int total(int day, int id) => entry(day, id).total;

  Future<void> _write(int day, int id, Entry e) async {
    (entries[day] ??= {})[id] = e;
    notifyListeners();
    await _db.insert('entries', {'day': day, 'habit': id, 'manual': e.manual, 'auto': e.auto},
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> add(int day, int id, int amount) {
    final e = entry(day, id);
    return _write(day, id, Entry(manual: max(0, e.manual + amount), auto: e.auto));
  }

  /// Android forgets old usage details, so a later, smaller reading never wins.
  Future<void> setAuto(int day, int id, int minutes) async {
    final e = entry(day, id);
    if (minutes > e.auto) await _write(day, id, Entry(manual: e.manual, auto: minutes));
  }

  Future<void> saveDiary(int day, {int? mood, required String note}) async {
    if (mood == null && note.trim().isEmpty) {
      diary.remove(day);
      notifyListeners();
      await _db.delete('diary', where: 'day = ?', whereArgs: [day]);
      return;
    }
    diary[day] = DiaryDay(day, mood: mood, note: note.trim());
    notifyListeners();
    await _db.insert('diary', {'day': day, 'mood': mood, 'note': note.trim()},
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> addUrge(Urge u) async {
    urges.add(u);
    notifyListeners();
    await _db.insert('urges', {
      'at': u.at.millisecondsSinceEpoch,
      'habit': u.habitId,
      'reason': u.trigger,
      'passed': u.passed ? 1 : 0,
    });
  }

  // ---- Focus timer ----

  /// The running timer, kept in settings so it survives the app being closed.
  ({DateTime start, DateTime end, int? habitId})? get focus {
    final parts = settings['focus']?.split(',');
    if (parts == null) return null;
    return (
      start: DateTime.fromMillisecondsSinceEpoch(int.parse(parts[0])),
      end: DateTime.fromMillisecondsSinceEpoch(int.parse(parts[1])),
      habitId: int.tryParse(parts[2]),
    );
  }

  Future<void> startFocus(int? habitId, int minutes) {
    final start = now();
    final end = start.add(Duration(minutes: minutes));
    return set('focus', '${start.millisecondsSinceEpoch},${end.millisecondsSinceEpoch},${habitId ?? ''}');
  }

  /// Ends the timer and logs the whole minutes done. Returns those minutes.
  Future<int> finishFocus() async {
    final f = focus;
    if (f == null) return 0;
    final end = now().isBefore(f.end) ? now() : f.end;
    final minutes = max(0, end.difference(f.start).inMinutes);
    await set('focus', null);
    if (minutes == 0) return 0;
    sessions.add(FocusSession(at: end, habitId: f.habitId, minutes: minutes));
    await _db.insert('sessions', {'at': end.millisecondsSinceEpoch, 'habit': f.habitId, 'minutes': minutes});
    final h = habit(f.habitId);
    if (h != null) await add(dayOf(end), h.id, h.unit == Unit.minutes ? minutes : 1);
    notifyListeners();
    return minutes;
  }

  int get focusMinutes => sessions.fold(0, (a, s) => a + s.minutes);

  // ---- Scoring ----

  /// 1 while a quick hit is within its limit, sliding to 0 at double the limit.
  double control(Habit h, int day) {
    final used = total(day, h.id), limit = h.goalOn(day);
    if (used <= limit) return 1;
    // With a limit of zero, one slip costs half and a second costs the rest.
    final room = limit > 0 ? limit : (h.unit == Unit.times ? 2 : 30);
    return max(0, 1 - (used - limit) / room);
  }

  double progress(Habit h, int day) => min(1, total(day, h.id) / max(1, h.goalOn(day)));

  /// 0 to 100: half for quick hits kept in check, half for slow rewards done.
  int score(int day) {
    double? mean(Iterable<double> xs) => xs.isEmpty ? null : xs.reduce((a, b) => a + b) / xs.length;
    final quick = mean(on(day, Kind.quick).map((h) => control(h, day)));
    final slow = mean(on(day, Kind.slow).map((h) => progress(h, day)));
    if (quick == null && slow == null) return 50;
    if (quick == null || slow == null) return ((quick ?? slow!) * 100).round();
    return ((quick + slow) * 50).round();
  }

  /// A day only counts in the history if something was recorded on it.
  bool logged(int day) => diary.containsKey(day) || (entries[day]?.values.any((e) => e.total > 0) ?? false);

  int get firstDay {
    final days = [...entries.keys, ...diary.keys, for (final h in habits) h.created];
    return days.isEmpty ? today : days.reduce(min);
  }

  List<int> loggedDays(int from, int to) => [for (var d = from; d <= to; d++) if (logged(d)) d];

  int? averageScore(int from, int to) {
    final days = loggedDays(from, to);
    return days.isEmpty ? null : (days.fold(0, (a, d) => a + score(d)) / days.length).round();
  }

  int quickMinutes(int day) => habits
      .where((h) => h.isQuick && h.unit == Unit.minutes && h.activeOn(day))
      .fold(0, (a, h) => a + total(day, h.id));

  bool kept(Habit h, int day) => h.isQuick ? total(day, h.id) <= h.goalOn(day) : total(day, h.id) >= h.goalOn(day);

  /// Days in a row. Quick hits: days with nothing recorded are skipped, not
  /// counted. Slow rewards: rest days are skipped. Today only ever adds.
  int streak(Habit h) {
    var n = 0;
    for (var d = today; d >= h.created; d--) {
      if (!h.activeOn(d) || (h.isQuick && !logged(d))) continue;
      if (kept(h, d)) {
        n++;
      } else if (h.isQuick || d != today) {
        break;
      }
    }
    return n;
  }

  /// Minutes below the "usual day", over days that were really recorded.
  int get minutesWonBack {
    var sum = 0;
    for (final h in habits.where((h) => h.isQuick && h.unit == Unit.minutes && h.usual > 0)) {
      // Today is not over yet, so it does not count.
      for (var d = h.created; d < today; d++) {
        if (h.activeOn(d) && logged(d)) sum += h.usual - total(d, h.id);
      }
    }
    return max(0, sum);
  }

  // ---- Challenges ----

  Future<void> startChallenge(int habitId, int length) async {
    final c = Challenge(
      id: challenges.fold(0, (a, c) => max(a, c.id)) + 1,
      habitId: habitId,
      start: today,
      length: length,
    );
    challenges.add(c);
    notifyListeners();
    await _db.insert('challenges', {'id': c.id, 'habit': c.habitId, 'start': c.start, 'length': c.length});
  }

  Future<void> dropChallenge(int id) async {
    challenges.removeWhere((c) => c.id == id);
    notifyListeners();
    await _db.delete('challenges', where: 'id = ?', whereArgs: [id]);
  }

  List<Challenge> get runningChallenges =>
      [for (final c in challenges) if (c.lastDay >= today && habit(c.habitId)?.ended == null) c];

  ChallengeDay challengeDay(Challenge c, int day) {
    final h = habit(c.habitId);
    if (day > today) return ChallengeDay.ahead;
    if (h == null || (day < today && !logged(day))) return ChallengeDay.unknown;
    if (!kept(h, day)) return ChallengeDay.missed;
    return day == today ? ChallengeDay.today : ChallengeDay.won;
  }

  int challengeWins(Challenge c) =>
      [for (var d = c.start; d <= c.lastDay; d++) if (challengeDay(c, d) == ChallengeDay.won) d].length;

  // ---- What the numbers say ----

  /// Suggests a tighter limit when it has become easy, or a kinder one when it
  /// is missed most days. Looks at the last 7 recorded days since the last change.
  LimitTip? get limitTip {
    final busy = {for (final c in runningChallenges) c.habitId};
    for (final h in current(Kind.quick)) {
      if (busy.contains(h.id)) continue; // Do not move the goal during a challenge.
      final goal = h.goalOn(today);
      final since = h.goals.keys.reduce(max);
      if (settings['tip${h.id}'] == '$since' || goal == 0) continue;
      final days = loggedDays(max(since, today - 14), today - 1);
      if (days.length < 7) continue;
      final last = days.sublist(days.length - 7);
      final wins = last.where((d) => kept(h, d)).length;
      final average = last.fold(0, (a, d) => a + total(d, h.id)) / 7;
      int tidy(double x) => h.unit == Unit.minutes ? max(5, (x / 5).round() * 5) : max(0, x.round());
      if (wins >= 6) {
        final next = h.unit == Unit.minutes ? tidy(goal * 0.85) : goal - 1;
        if (next < goal) {
          return (habit: h, goal: next, reason: 'You stayed within your limit on $wins of your last 7 days. Ready for a little less?');
        }
      } else if (wins <= 1) {
        final next = tidy((goal + average) / 2);
        if (next > goal) {
          return (habit: h, goal: next, reason: 'This limit is hard right now. A limit you can keep works better than one you cannot.');
        }
      }
    }
    return null;
  }

  Future<void> dismissTip(LimitTip tip) => set('tip${tip.habit.id}', '${tip.habit.goals.keys.reduce(max)}');

  List<Insight> get insights {
    final out = <Insight>[];
    final since = today - 59;
    final recent = [for (final u in urges) if (dayOf(u.at) >= since) u];
    if (recent.length >= 5) {
      final counts = <String, int>{};
      for (final u in recent) {
        counts[u.trigger] = (counts[u.trigger] ?? 0) + 1;
      }
      final top = counts.entries.reduce((a, b) => b.value > a.value ? b : a);
      out.add((
        title: 'Most common reason: ${top.key.toLowerCase()}',
        body: '${top.value} of your last ${recent.length} urges started this way. Plan something small for that moment.',
      ));
      const parts = ['at night', 'in the morning', 'in the afternoon', 'in the evening'];
      final byPart = List.filled(4, 0);
      for (final u in recent) {
        byPart[u.at.hour ~/ 6]++;
      }
      final peak = byPart.reduce(max);
      if (peak * 2 > recent.length) {
        out.add((
          title: 'Urges come ${parts[byPart.indexOf(peak)]}',
          body: '$peak of ${recent.length} happened then. Try putting the phone in another room at that time.',
        ));
      }
    }

    final days = loggedDays(since, today - 1);
    // Mood with and without each slow reward. A pattern, not proof.
    ({Habit h, double gap, double yes, double no})? best;
    for (final h in current(Kind.slow)) {
      final yes = <int>[], no = <int>[];
      for (final d in days.where((d) => h.existsOn(d))) {
        final mood = diary[d]?.mood;
        if (mood != null) (total(d, h.id) > 0 ? yes : no).add(mood);
      }
      if (yes.length < 4 || no.length < 4) continue;
      double mean(List<int> xs) => xs.reduce((a, b) => a + b) / xs.length;
      final gap = mean(yes) - mean(no);
      if (gap >= 0.5 && gap > (best?.gap ?? 0)) best = (h: h, gap: gap, yes: mean(yes), no: mean(no));
    }
    if (best != null) {
      out.add((
        title: '${best.h.name} and better moods go together',
        body: 'Your mood averages ${best.yes.toStringAsFixed(1)} of 5 on days with it and '
            '${best.no.toStringAsFixed(1)} without. That is a pattern, not proof.',
      ));
    }

    if (days.length >= 14) {
      final byDay = List.generate(7, (_) => <int>[]);
      for (final d in days) {
        byDay[dateOf(d).weekday - 1].add(score(d));
      }
      final all = days.fold(0, (a, d) => a + score(d)) / days.length;
      var worst = -1;
      var low = all - 8;
      for (var i = 0; i < 7; i++) {
        if (byDay[i].length < 2) continue;
        final mean = byDay[i].reduce((a, b) => a + b) / byDay[i].length;
        if (mean < low) {
          low = mean;
          worst = i;
        }
      }
      if (worst >= 0) {
        out.add((
          title: '${weekdayNames[worst]}s are your hardest day',
          body: 'They average ${low.round()}, against ${all.round()} overall. Decide on ${weekdayNames[(worst + 6) % 7]} what that day will look like.',
        ));
      }
    }
    return out;
  }

  List<Milestone> get milestones {
    final passed = urges.where((u) => u.passed).length;
    final bestStreak = [...current(Kind.quick), ...current(Kind.slow)].fold(0, (a, h) => max(a, streak(h)));
    final daysLogged = loggedDays(firstDay, today).length;
    final notes = diary.values.where((d) => d.note.isNotEmpty).length;
    Milestone make(String name, String detail, num have, num need) =>
        (name: name, detail: detail, progress: min(1, have / need).toDouble());
    return [
      make('First page', 'Write in your diary', notes, 1),
      make('One week in', 'Record 7 days', daysLogged, 7),
      make('Urge surfer', 'Let 10 urges pass', passed, 10),
      make('Steady', 'Keep one habit for 7 days', bestStreak, 7),
      make('Deep diver', 'Focus for 10 hours', focusMinutes, 600),
      make('A day back', 'Win back 24 hours', minutesWonBack, 1440),
      make('New normal', 'Keep one habit for 30 days', bestStreak, 30),
      make('Diarist', 'Write on 30 days', notes, 30),
    ];
  }

  // ---- Backup ----

  Future<String> export() async => jsonEncode({
        'app': 'detox_diary',
        'version': 1,
        for (final t in tables) t: await _db.query(t),
      });

  /// Replaces everything with a backup. If anything is wrong with the file,
  /// nothing changes.
  Future<void> import(String text) async {
    final Object? data;
    try {
      data = jsonDecode(text);
    } on FormatException {
      throw const FormatException('This is not a Detox Diary backup.');
    }
    if (data is! Map<String, dynamic> || data['app'] != 'detox_diary') {
      throw const FormatException('This is not a Detox Diary backup.');
    }
    final Map<String, dynamic> backup = data;
    if (backup['version'] != 1) throw const FormatException('This backup is from a newer version of the app.');
    try {
      await _db.transaction((tx) async {
        for (final t in tables) {
          await tx.delete(t);
          for (final row in backup[t] as List) {
            await tx.insert(t, (row as Map).cast<String, Object?>());
          }
        }
        // Reading the habits back proves they are usable before we commit.
        for (final r in await tx.query('habits')) {
          Habit.fromRow(r).goalOn(0);
        }
      });
    } catch (_) {
      throw const FormatException('This backup is damaged. Nothing was changed.');
    }
    await _load();
  }

  Future<void> eraseEverything() async {
    await _db.transaction((tx) async {
      for (final t in tables) {
        await tx.delete(t);
      }
    });
    await _load();
  }
}
