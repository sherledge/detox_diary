import 'dart:convert';

import 'package:flutter/material.dart';

/// Days are whole numbers (days since 1970), so counting never trips over
/// clock changes. The phone's own calendar decides which day it is.
int dayOf(DateTime t) => DateTime.utc(t.year, t.month, t.day).millisecondsSinceEpoch ~/ 86400000;
DateTime dateOf(int day) => DateTime.fromMillisecondsSinceEpoch(day * 86400000, isUtc: true);

/// Midnight at the start of [day], on the phone's clock.
DateTime localStart(int day) {
  final d = dateOf(day);
  return DateTime(d.year, d.month, d.day);
}

const weekdayNames = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
String shortDate(int day) => '${dateOf(day).day} ${_months[dateOf(day).month - 1]}';
String longDate(int day) => '${weekdayNames[dateOf(day).weekday - 1]}, ${shortDate(day)}';
String dayLabel(int day, int today) => day == today
    ? 'Today'
    : day == today - 1
        ? 'Yesterday'
        : longDate(day);

String minutesText(int m) => m < 60
    ? '$m min'
    : m % 60 == 0
        ? '${m ~/ 60} h'
        : '${m ~/ 60} h ${m % 60} min';

/// A quick hit is an easy reward to keep under a limit.
/// A slow reward takes some effort and has a daily goal.
enum Kind { quick, slow }

enum Unit { minutes, times }

const habitIcons = <String, IconData>{
  'phone': Icons.phone_android_rounded,
  'video': Icons.smart_display_rounded,
  'game': Icons.sports_esports_rounded,
  'tv': Icons.live_tv_rounded,
  'food': Icons.fastfood_rounded,
  'drink': Icons.local_drink_rounded,
  'shop': Icons.shopping_bag_rounded,
  'private': Icons.visibility_off_rounded,
  'dice': Icons.casino_rounded,
  'smoke': Icons.smoking_rooms_rounded,
  'news': Icons.newspaper_rounded,
  'chat': Icons.chat_bubble_rounded,
  'book': Icons.menu_book_rounded,
  'gym': Icons.fitness_center_rounded,
  'calm': Icons.self_improvement_rounded,
  'walk': Icons.directions_walk_rounded,
  'learn': Icons.school_rounded,
  'art': Icons.palette_rounded,
  'work': Icons.track_changes_rounded,
  'people': Icons.groups_rounded,
  'write': Icons.edit_note_rounded,
  'cook': Icons.soup_kitchen_rounded,
  'sleep': Icons.bedtime_rounded,
  'music': Icons.music_note_rounded,
  'nature': Icons.park_rounded,
  'star': Icons.star_rounded,
};

class Habit {
  Habit({
    required this.id,
    required this.name,
    required this.icon,
    required this.kind,
    required this.unit,
    required this.goals,
    required this.created,
    this.usual = 0,
    this.weekdays = 127,
    this.plan = '',
    this.apps = const [],
    this.ended,
  });

  final int id;
  final String name;
  final String icon;
  final Kind kind;
  final Unit unit;

  /// Limit (quick) or target (slow), keyed by the day it started to apply, so
  /// changing a limit today never rewrites how past days were scored.
  final Map<int, int> goals;

  /// What a normal day looked like before (minutes habits only). 0 = not set.
  final int usual;

  /// Bit 0 is Monday. Slow rewards only count on their chosen days.
  final int weekdays;

  /// "When I want this, I will ... instead."
  final String plan;

  /// Package names whose screen time is counted automatically.
  final List<String> apps;
  final int created;
  final int? ended;

  bool get isQuick => kind == Kind.quick;
  IconData get iconData => habitIcons[icon] ?? Icons.star_rounded;

  int goalOn(int day) {
    final starts = goals.keys.toList()..sort();
    var goal = goals[starts.first]!;
    for (final s in starts) {
      if (s <= day) goal = goals[s]!;
    }
    return goal;
  }

  bool existsOn(int day) => day >= created && (ended == null || day < ended!);
  bool activeOn(int day) =>
      existsOn(day) && (isQuick || weekdays & (1 << (dateOf(day).weekday - 1)) != 0);

  String amountText(int n) => unit == Unit.minutes ? minutesText(n) : (n == 1 ? '1 time' : '$n times');

  Map<String, Object?> toRow() => {
        'id': id,
        'name': name,
        'icon': icon,
        'kind': kind.index,
        'unit': unit.index,
        'goals': jsonEncode(goals.map((k, v) => MapEntry('$k', v))),
        'usual': usual,
        'weekdays': weekdays,
        'plan': plan,
        'apps': jsonEncode(apps),
        'created': created,
        'ended': ended,
      };

  factory Habit.fromRow(Map<String, Object?> r) => Habit(
        id: r['id'] as int,
        name: r['name'] as String,
        icon: r['icon'] as String,
        kind: Kind.values[r['kind'] as int],
        unit: Unit.values[r['unit'] as int],
        goals: (jsonDecode(r['goals'] as String) as Map<String, dynamic>)
            .map((k, v) => MapEntry(int.parse(k), v as int)),
        usual: r['usual'] as int,
        weekdays: r['weekdays'] as int,
        plan: r['plan'] as String,
        apps: (jsonDecode(r['apps'] as String) as List).cast<String>(),
        created: r['created'] as int,
        ended: r['ended'] as int?,
      );

  Habit copyWith({
    String? name,
    String? icon,
    Unit? unit,
    Map<int, int>? goals,
    int? usual,
    int? weekdays,
    String? plan,
    List<String>? apps,
    int? ended,
  }) =>
      Habit(
        id: id,
        name: name ?? this.name,
        icon: icon ?? this.icon,
        kind: kind,
        unit: unit ?? this.unit,
        goals: goals ?? this.goals,
        usual: usual ?? this.usual,
        weekdays: weekdays ?? this.weekdays,
        plan: plan ?? this.plan,
        apps: apps ?? this.apps,
        created: created,
        ended: ended ?? this.ended,
      );
}

/// What was logged for one habit on one day.
class Entry {
  const Entry({this.manual = 0, this.auto = 0});
  final int manual;
  final int auto;
  int get total => manual + auto;
}

const moodNames = ['Rough', 'Low', 'Okay', 'Good', 'Great'];
const moodIcons = [
  Icons.sentiment_very_dissatisfied_rounded,
  Icons.sentiment_dissatisfied_rounded,
  Icons.sentiment_neutral_rounded,
  Icons.sentiment_satisfied_rounded,
  Icons.sentiment_very_satisfied_rounded,
];

class DiaryDay {
  const DiaryDay(this.day, {this.mood, this.note = ''});
  final int day;

  /// 1 to 5, or null when not set.
  final int? mood;
  final String note;
}

const triggers = ['Bored', 'Stressed', 'Tired', 'Lonely', 'Avoiding something', 'Just habit'];

class Urge {
  const Urge({required this.at, required this.habitId, required this.trigger, required this.passed});
  final DateTime at;
  final int? habitId;
  final String trigger;
  final bool passed;
}

class FocusSession {
  const FocusSession({required this.at, required this.habitId, required this.minutes});
  final DateTime at;
  final int? habitId;
  final int minutes;
}

class Challenge {
  const Challenge({required this.id, required this.habitId, required this.start, required this.length});
  final int id;
  final int habitId;
  final int start;
  final int length;
  int get lastDay => start + length - 1;
}

class Preset {
  const Preset(this.name, this.icon, this.kind, this.unit, this.goal, [this.plan = '']);
  final String name, icon, plan;
  final Kind kind;
  final Unit unit;
  final int goal;
}

const presets = [
  Preset('Social media', 'phone', Kind.quick, Unit.minutes, 45, 'message one real friend'),
  Preset('Short videos', 'video', Kind.quick, Unit.minutes, 20, 'stand up and drink some water'),
  Preset('Gaming', 'game', Kind.quick, Unit.minutes, 60, 'go outside for ten minutes'),
  Preset('Binge watching', 'tv', Kind.quick, Unit.minutes, 60, 'read a few pages'),
  Preset('News scrolling', 'news', Kind.quick, Unit.minutes, 15, 'check once, in the evening'),
  Preset('Junk food', 'food', Kind.quick, Unit.times, 1, 'eat a piece of fruit first'),
  Preset('Sugary drinks', 'drink', Kind.quick, Unit.times, 1, 'have cold water'),
  Preset('Impulse shopping', 'shop', Kind.quick, Unit.times, 0, 'write it down and wait a day'),
  Preset('Adult content', 'private', Kind.quick, Unit.times, 0, 'leave the room and walk'),
  Preset('Gambling', 'dice', Kind.quick, Unit.times, 0, 'call someone I trust'),
  Preset('Smoking or vaping', 'smoke', Kind.quick, Unit.times, 5, 'take ten slow breaths'),
  Preset('Reading', 'book', Kind.slow, Unit.minutes, 20),
  Preset('Exercise', 'gym', Kind.slow, Unit.minutes, 30),
  Preset('Walk outside', 'walk', Kind.slow, Unit.minutes, 20),
  Preset('Meditation', 'calm', Kind.slow, Unit.minutes, 10),
  Preset('Learning', 'learn', Kind.slow, Unit.minutes, 25),
  Preset('Creative work', 'art', Kind.slow, Unit.minutes, 30),
  Preset('Deep work', 'work', Kind.slow, Unit.minutes, 50),
  Preset('Music practice', 'music', Kind.slow, Unit.minutes, 20),
  Preset('Time with people', 'people', Kind.slow, Unit.times, 1),
  Preset('Cook a meal', 'cook', Kind.slow, Unit.times, 1),
  Preset('Sleep on time', 'sleep', Kind.slow, Unit.times, 1),
];
