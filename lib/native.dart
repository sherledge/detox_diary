import 'package:flutter/services.dart';

typedef AppUse = ({String id, String name, int minutes});

/// Talks to the Android side (MainActivity.kt). On anything that is not
/// Android these features are simply unavailable.
class Native {
  static const _channel = MethodChannel('detox/native');

  static Future<T?> _call<T>(String method, [Object? args]) async {
    try {
      return await _channel.invokeMethod<T>(method, args);
    } on MissingPluginException {
      return null;
    }
  }

  // Screen time
  static Future<bool> usageAllowed() async => await _call<bool>('usageAllowed') ?? false;
  static Future<void> openUsageSettings() => _call('openUsageSettings');
  static Future<List<AppUse>> usage(DateTime from, DateTime to) async {
    final rows = await _call<List>('usage', {'from': from.millisecondsSinceEpoch, 'to': to.millisecondsSinceEpoch});
    return [
      for (final r in (rows ?? []).cast<Map>())
        (id: r['id'] as String, name: r['name'] as String, minutes: r['minutes'] as int)
    ];
  }

  static Future<Map<String, String>> apps() async {
    final rows = (await _call<List>('apps') ?? []).cast<Map>();
    return {for (final r in rows) r['id'] as String: r['name'] as String};
  }

  // Notifications
  static Future<bool> notifyAllowed() async => await _call<bool>('notifyAllowed') ?? false;
  static Future<bool> askNotify() async => await _call<bool>('askNotify') ?? false;
  static Future<void> setReminder(int minute) => _call('setReminder', {'minute': minute});
  static Future<void> focusStart(DateTime end, String name) =>
      _call('focusStart', {'end': end.millisecondsSinceEpoch, 'name': name});
  static Future<void> focusStop() => _call('focusStop');
  static Future<void> widget(int day, int score, String word) =>
      _call('widget', {'day': day, 'score': score, 'word': word});

  // Backup files
  static Future<bool> saveFile(String name, String text) async =>
      await _call<bool>('saveFile', {'name': name, 'text': text}) ?? false;
  static Future<String?> openFile() => _call<String>('openFile');

  // App lock
  static Future<bool> canLock() async => await _call<bool>('canLock') ?? false;
  static Future<bool> unlock() async => await _call<bool>('unlock') ?? true;
  static Future<void> secure(bool on) => _call('secure', on);
}
