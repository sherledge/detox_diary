import 'dart:io';
import 'dart:ui' as ui;

import 'package:detox_diary/store.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

/// Opens every screen on different phones and fails on any overflow or crash.
/// With SHOTS=1 it also saves pictures to build/shots.
void main() {
  setUpAll(loadFonts);

  Future<void> shot(WidgetTester t, String name) async {
    expect(t.takeException(), isNull, reason: name);
    if (Platform.environment['SHOTS'] != '1') return;
    await t.runAsync(() async {
      final layer = t.binding.renderViews.first.debugLayer! as OffsetLayer;
      final view = t.view.physicalSize;
      final image = await layer.toImage(Offset.zero & view, pixelRatio: 1);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      File('build/shots/$name.png')
        ..createSync(recursive: true)
        ..writeAsBytesSync(bytes!.buffer.asUint8List());
    });
  }

  Future<void> down(WidgetTester t, double by) async {
    await t.drag(find.byType(Scrollable).hitTestable().first, Offset(0, -by));
    await t.settle();
  }

  Future<void> tour(WidgetTester t, String set, {required Size size, double text = 1, String theme = 'light'}) async {
    final phone = Phone()
      ..install()
      ..usageAllowed = true
      ..usage = (_) => [
            {'id': 'a', 'name': 'Instagram', 'minutes': 48},
            {'id': 'b', 'name': 'YouTube', 'minutes': 31},
            {'id': 'c', 'name': 'WhatsApp', 'minutes': 22},
          ];
    late Store s;
    await t.runAsync(() async {
      s = await openStore(phone);
      await s.set('theme', theme);
    });
    await t.start(s, size: size, text: text);
    await shot(t, '$set-01-welcome');
    await t.tapText('Set up my balance');
    await t.tapText('Social media');
    await shot(t, '$set-02-pick');
    await t.tapText('Continue');
    await t.tapText('Reading');
    await t.tapText('Continue');
    await shot(t, '$set-03-limits');
    await t.tapText('Continue');
    await shot(t, '$set-04-reminder');
    await t.pumpWidget(const SizedBox());
    await t.runAsync(() async {
      await s.eraseEverything();
      await fillHistory(s, phone);
      await s.set('theme', theme);
    });
    await t.start(s, size: size, text: text);
    await shot(t, '$set-05-today');
    await down(t, 600);
    await shot(t, '$set-06-today-more');
    await down(t, 900);
    await shot(t, '$set-07-today-end');
    await t.tapText('I feel an urge');
    await shot(t, '$set-08-urge');
    await t.tap(find.widgetWithText(ChoiceChip, 'Short videos'));
    await t.settle();
    await t.tapText('Bored');
    await t.tapText('Breathe with me');
    await t.pump(const Duration(seconds: 3));
    await shot(t, '$set-09-breathe');
    await t.tapText('It passed');
    await shot(t, '$set-10-passed');
    await t.tapText('Back to today');
    await t.tapText('Focus');
    await shot(t, '$set-11-focus');
    await t.runAsync(() => s.startFocus(3, 25));
    phone.now = phone.now.add(const Duration(minutes: 9, seconds: 14));
    await t.settle(1200);
    await shot(t, '$set-12-focus-on');
    await t.tapText('Finish early');
    await t.tapText('Progress');
    await t.pump(const Duration(seconds: 6));
    await t.settle();
    await t.tapText('30 days');
    await shot(t, '$set-13-progress');
    for (var i = 1; i < 5; i++) {
      await down(t, 650);
      await shot(t, '$set-13-progress-$i');
    }
    await t.tapText('Diary');
    await shot(t, '$set-14-diary');
    await t.tapText('Today');
    await down(t, -3000);
    await t.tapText('Yesterday');
    await shot(t, '$set-15-day');
    await t.pageBack();
    await t.settle();
    await t.tapTip('Settings');
    await shot(t, '$set-16-settings');
    await t.pageBack();
    await t.settle();
    await t.tapTip('Add a quick hit');
    await shot(t, '$set-17-new');
    await t.pageBack();
    await t.settle();
    await t.tapTip('Log Short videos');
    await shot(t, '$set-18-log');
    await t.pumpWidget(const SizedBox());
    await t.runAsync(s.close);
  }

  testWidgets('normal phone, light', (t) => tour(t, 'light', size: const Size(393, 852)));
  testWidgets('normal phone, dark', (t) => tour(t, 'dark', size: const Size(393, 852), theme: 'dark'));
  testWidgets('small phone, big text', (t) => tour(t, 'small', size: const Size(320, 600), text: 1.4));
}
