import 'dart:io';

import 'package:detox_diary/main.dart';
import 'package:detox_diary/model.dart';
import 'package:detox_diary/store.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// A fake phone: a clock that can be moved, and the Android side.
class Phone {
  DateTime now = DateTime(2027, 1, 14, 20, 30); // a Thursday
  bool usageAllowed = false;
  List<Map<String, Object>> Function(int from) usage = (_) => [];
  bool notify = true;
  bool unlock = true;
  String? file;
  final calls = <String, Object?>{};

  void install() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(const MethodChannel('detox/native'), (call) async {
        calls[call.method] = call.arguments;
        return switch (call.method) {
          'usageAllowed' => usageAllowed,
          'usage' => usage((call.arguments as Map)['from'] as int),
          'apps' => [
              {'id': 'app.clips', 'name': 'Clips'},
              {'id': 'app.maps', 'name': 'Maps'},
            ],
          'notifyAllowed' || 'askNotify' => notify,
          'canLock' => true,
          'unlock' => unlock,
          'saveFile' => () {
              file = (call.arguments as Map)['text'] as String;
              return true;
            }(),
          'openFile' => file,
          _ => null,
        };
      });
}

Future<Store> openStore(Phone phone) async {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfiNoIsolate;
  final store = Store(clock: () => phone.now);
  await store.open(path: inMemoryDatabasePath);
  return store;
}

Preset preset(String name) => presets.firstWhere((p) => p.name == name);

Future<void> loadFonts() async {
  Future<void> load(String family, List<String> files) async {
    final loader = FontLoader(family);
    for (final f in files) {
      loader.addFont(File(f).readAsBytes().then((b) => ByteData.sublistView(b)));
    }
    await loader.load();
  }

  await load('Nunito', ['assets/fonts/Nunito-Black.ttf']);
  await load('DMSans', [for (final f in ['36pt-Regular', '36pt-Medium', '18pt-Bold']) 'assets/fonts/DMSans_$f.ttf']);
  final flutter = File(Platform.resolvedExecutable).parent.parent.parent.parent.path;
  final cache = flutter;
  await load('MaterialIcons', ['$cache/artifacts/material_fonts/MaterialIcons-Regular.otf']);
}

extension AppTester on WidgetTester {
  /// Lets real database work finish, then draws.
  Future<void> settle([int ms = 600]) async {
    for (var i = 0; i < 3; i++) {
      await runAsync(() => Future<void>.delayed(const Duration(milliseconds: 15)));
      await pump(Duration(milliseconds: ms ~/ 2));
    }
  }

  Future<void> start(Store store, {Size size = const Size(393, 852), double text = 1}) async {
    view.devicePixelRatio = 2;
    view.physicalSize = size * 2;
    platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(() {
      view.reset();
      platformDispatcher.clearAllTestValues();
    });
    await pumpWidget(DetoxApp(store: store));
    await settle();
  }

  Future<void> tapText(String text) async {
    for (var i = 0; i < 12 && find.text(text).evaluate().isEmpty; i++) {
      await drag(find.byType(Scrollable).hitTestable().first, const Offset(0, -200));
      await settle();
    }
    final f = find.text(text).hitTestable();
    if (f.evaluate().isEmpty) await ensureVisible(find.text(text).last);
    await pump();
    await tap(find.text(text).hitTestable().last);
    await settle();
  }

  Future<void> tapTip(String tip) async {
    for (var i = 0; i < 12 && find.byTooltip(tip).evaluate().isEmpty; i++) {
      await drag(find.byType(Scrollable).hitTestable().first, const Offset(0, -200));
      await settle();
    }
    await ensureVisible(find.byTooltip(tip).last);
    await pump();
    await tap(find.byTooltip(tip).last);
    await settle();
  }
}

/// Six weeks of believable records, for the charts and insights.
Future<void> fillHistory(Store s, Phone p) async {
  final end = p.now;
  p.now = end.subtract(const Duration(days: 42));
  final video = await s.addHabit(preset('Short videos'), usual: 90, goal: 30);
  final junk = await s.addHabit(preset('Junk food'));
  final read = await s.addHabit(preset('Reading'));
  final walk = await s.addHabit(preset('Walk outside'));
  await s.addHabit(preset('Exercise'), weekdays: 21);
  const notes = [
    'Left the phone in the kitchen. Read for an hour without noticing.',
    'Long day. Scrolled in bed again, but stopped earlier than yesterday.',
    'Walked home instead of taking the bus. Clear head.',
  ];
  for (var i = 42; i > 0; i--) {
    p.now = end.subtract(Duration(days: i));
    final d = s.today;
    if (i % 11 == 5) continue; // a forgotten day
    final weekend = dateOf(d).weekday == 7;
    await s.add(d, video.id, weekend ? 75 : 15 + (i * 7) % 20);
    if (i % 3 == 0) await s.add(d, junk.id, weekend ? 3 : 1);
    if (i % 2 == 0) await s.add(d, read.id, 25);
    if (i % 3 != 1) await s.add(d, walk.id, 20);
    await s.saveDiary(d, mood: i % 2 == 0 ? 4 + i % 4 ~/ 2 : 3, note: i % 4 == 1 ? notes[i ~/ 4 % 3] : '');
    if (i % 4 == 0) {
      await s.addUrge(Urge(at: p.now, habitId: video.id, trigger: i % 12 == 0 ? 'Tired' : 'Bored', passed: i % 8 != 0));
    }
  }
  p.now = end;
  await s.add(s.today, video.id, 20);
  await s.add(s.today, read.id, 25);
  await s.add(s.today, walk.id, 10);
  await s.startChallenge(junk.id, 7);
  await s.set('ready', '1');
}
