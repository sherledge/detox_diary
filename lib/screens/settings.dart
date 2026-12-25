import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../main.dart';
import '../native.dart';
import '../theme.dart';
import '../widgets.dart';
import 'habit_editor.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> with WidgetsBindingObserver {
  bool _usage = false;
  bool _notify = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _check();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _check();
  }

  Future<void> _check() async {
    final usage = await Native.usageAllowed(), notify = await Native.notifyAllowed();
    if (mounted) {
      setState(() {
        _usage = usage;
        _notify = notify;
      });
    }
  }

  Future<void> _remind(int? minute) async {
    final s = context.store;
    if (minute != null && !await Native.askNotify()) {
      await _check();
      if (mounted) context.say('Notifications are off for Detox Diary. Turn them on in Android settings.');
      return;
    }
    await Native.setReminder(minute ?? -1);
    await s.set('remind', minute?.toString());
    await _check();
  }

  Future<void> _lock(bool on) async {
    final s = context.store;
    if (on && !await Native.canLock()) {
      if (mounted) context.say('Set a screen lock on this phone first.');
      return;
    }
    if (!await Native.unlock()) return;
    await s.set('lock', on ? '1' : null);
    await Native.secure(on);
  }

  Future<void> _backup() async {
    final s = context.store, d = s.now();
    String two(int n) => n.toString().padLeft(2, '0');
    try {
      final saved =
          await Native.saveFile('detox-diary-${d.year}-${two(d.month)}-${two(d.day)}.json', await s.export());
      if (saved && mounted) context.say('Backup saved. It is not encrypted, so keep it somewhere private.');
    } on PlatformException {
      if (mounted) context.say('The backup could not be saved. Try another folder.');
    }
  }

  Future<void> _restore() async {
    final s = context.store;
    if (!await confirm(context, 'Restore a backup?',
        'Everything in the app now will be replaced by what is in the backup.', 'Choose file')) {
      return;
    }
    try {
      final text = await Native.openFile();
      if (text == null) return;
      await s.import(text);
      await Native.setReminder(int.tryParse(s.settings['remind'] ?? '') ?? -1);
      await Native.secure(s.settings['lock'] == '1');
      await syncScreenTime(s);
      if (mounted) context.say('Backup restored.');
    } on FormatException catch (e) {
      if (mounted) context.say(e.message);
    } on PlatformException {
      if (mounted) context.say('That file could not be opened.');
    }
  }

  Future<void> _erase() async {
    final s = context.store;
    if (!await confirm(context, 'Erase everything?',
        'All habits, records and notes on this phone will be deleted. This cannot be undone.', 'Erase everything')) {
      return;
    }
    await Native.setReminder(-1);
    await Native.focusStop();
    await Native.secure(false);
    if (mounted) Navigator.popUntil(context, (r) => r.isFirst);
    await s.eraseEverything();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.store;
    final minute = int.tryParse(s.settings['remind'] ?? '');
    final time = minute == null ? const TimeOfDay(hour: 21, minute: 0) : TimeOfDay(hour: minute ~/ 60, minute: minute % 60);
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 32), children: [
          _group([
            SwitchListTile(
              title: const Text('Evening reminder'),
              subtitle: Text(minute == null
                  ? 'Off'
                  : _notify
                      ? 'Around ${time.format(context)}'
                      : 'Notifications are blocked in Android settings'),
              value: minute != null,
              onChanged: (on) => _remind(on ? 21 * 60 : null),
            ),
            if (minute != null)
              ListTile(
                title: const Text('Reminder time'),
                trailing: Text(time.format(context), style: context.text.labelLarge),
                onTap: () async {
                  final t = await showTimePicker(context: context, initialTime: time);
                  if (t != null) await _remind(t.hour * 60 + t.minute);
                },
              ),
            ListTile(
              title: const Text('Screen time'),
              subtitle: Text(_usage ? 'On. Link apps inside each quick hit.' : 'Off. Tap to let the diary count app minutes.'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => _usage ? Native.openUsageSettings() : askUsageAccess(context),
            ),
          ]),
          _group([
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
              child: SegmentedButton<String>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: 'system', label: Fit('Automatic')),
                  ButtonSegment(value: 'light', label: Fit('Light')),
                  ButtonSegment(value: 'dark', label: Fit('Dark')),
                ],
                selected: {s.settings['theme'] ?? 'system'},
                onSelectionChanged: (v) => s.set('theme', v.first),
              ),
            ),
            SwitchListTile(
              title: const Text('Lock the diary'),
              subtitle: const Text('Opens with your fingerprint or phone PIN'),
              value: s.settings['lock'] == '1',
              onChanged: _lock,
            ),
          ]),
          _group([
            ListTile(
              title: const Text('Save a backup'),
              subtitle: const Text('Your data is only on this phone, so keep a copy'),
              onTap: _backup,
            ),
            ListTile(title: const Text('Restore a backup'), onTap: _restore),
            ListTile(title: const Text('Erase everything'), onTap: _erase),
          ]),
          const Heading('How the balance works'),
          Panel(
            child: Text(
              'Each day starts at 50. Half of the score is keeping quick hits within their limits, and it only drops when you go over. '
              'The other half fills up as you reach your slow goals.\n\n'
              'No app can measure dopamine. This score is a simple picture of your choices, not a medical one. '
              'If a habit feels out of your control, a doctor or counsellor can help, and asking is a strong move.',
              style: context.text.bodyLarge?.copyWith(fontSize: 15),
            ),
          ),
          const Heading('Made by'),
          Panel(
            child: Text('Shabeer, Anex Shaju, Aswin Das CH, Gowthamkrishna VP and Toms John',
                style: context.text.bodyLarge?.copyWith(fontSize: 15)),
          ),
          Center(
            child: TextButton(
              onPressed: () => showLicensePage(context: context, applicationName: 'Detox Diary', applicationVersion: '2.0.0'),
              child: const Text('Version 2.0.0 and licences'),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _group(List<Widget> children) =>
      Panel(padding: const EdgeInsets.symmetric(vertical: 4), child: Column(children: children));
}
