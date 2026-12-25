import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'model.dart';
import 'native.dart';
import 'screens/diary.dart';
import 'screens/focus.dart';
import 'screens/onboarding.dart';
import 'screens/progress.dart';
import 'screens/today.dart';
import 'store.dart';
import 'theme.dart';
import 'widgets.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    for (final font in ['DMSans', 'Nunito']) {
      yield LicenseEntryWithLineBreaks([font], await rootBundle.loadString('assets/fonts/OFL-$font.txt'));
    }
  });
  final store = Store();
  await store.open();
  runApp(DetoxApp(store: store));
}

/// Reads the last week of screen time into the habits that are linked to apps.
Future<void> syncScreenTime(Store s) async {
  final linked = [for (final h in s.current(Kind.quick)) if (h.apps.isNotEmpty && h.unit == Unit.minutes) h];
  if (linked.isEmpty || !await Native.usageAllowed()) return;
  for (var d = s.today - 6; d <= s.today; d++) {
    final wanted = [for (final h in linked) if (h.existsOn(d)) h];
    if (wanted.isEmpty) continue;
    final uses = await Native.usage(localStart(d), d == s.today ? s.now() : localStart(d + 1));
    for (final h in wanted) {
      await s.setAuto(d, h.id, uses.where((u) => h.apps.contains(u.id)).fold(0, (a, u) => a + u.minutes));
    }
  }
}

class DetoxApp extends StatelessWidget {
  const DetoxApp({super.key, required this.store});
  final Store store;

  @override
  Widget build(BuildContext context) => StoreScope(
        store: store,
        child: Builder(
          builder: (context) => MaterialApp(
            title: 'Detox Diary',
            debugShowCheckedModeBanner: false,
            theme: buildTheme(Brightness.light),
            darkTheme: buildTheme(Brightness.dark),
            themeMode: switch (context.store.settings['theme']) {
              'light' => ThemeMode.light,
              'dark' => ThemeMode.dark,
              _ => ThemeMode.system,
            },
            builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
              value: (Theme.of(context).brightness == Brightness.light
                      ? SystemUiOverlayStyle.dark
                      : SystemUiOverlayStyle.light)
                  .copyWith(statusBarColor: Colors.transparent, systemNavigationBarColor: Colors.transparent),
              child: LockGate(child: child!),
            ),
            home: context.store.settings['ready'] == '1' ? const Shell() : const Onboarding(),
          ),
        ),
      );
}

/// Covers the whole app until the phone's own lock is passed.
class LockGate extends StatefulWidget {
  const LockGate({super.key, required this.child});
  final Widget child;

  @override
  State<LockGate> createState() => _LockGateState();
}

class _LockGateState extends State<LockGate> with WidgetsBindingObserver {
  bool? _locked;
  bool _asking = false;
  DateTime? _left;

  bool get _on => context.store.settings['lock'] == '1';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_locked == null) {
      _locked = _on;
      if (_on) {
        Native.secure(true);
        WidgetsBinding.instance.addPostFrameCallback((_) => _unlock());
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_asking) return;
    if (state == AppLifecycleState.paused) _left = DateTime.now();
    if (state == AppLifecycleState.resumed && _left != null) {
      final away = DateTime.now().difference(_left!);
      _left = null;
      if (_on && !_locked! && away > const Duration(seconds: 30)) {
        setState(() => _locked = true);
        _unlock();
      }
    }
  }

  Future<void> _unlock() async {
    if (_asking) return;
    _asking = true;
    var ok = false;
    try {
      ok = await Native.unlock();
    } on PlatformException {
      ok = false;
    }
    _asking = false;
    if (mounted && ok) setState(() => _locked = false);
  }

  @override
  Widget build(BuildContext context) => Stack(children: [
        // Kept alive but out of reach, so an unsaved note is not lost.
        ExcludeSemantics(
          excluding: _locked!,
          child: ExcludeFocus(excluding: _locked!, child: Offstage(offstage: _locked!, child: widget.child)),
        ),
        if (_locked!)
          Positioned.fill(
            child: Material(
              color: context.tones.page,
              child: Center(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.lock_rounded, size: 44, color: context.tones.ink),
                  const SizedBox(height: 16),
                  Text('Your diary is locked', style: context.text.titleLarge),
                  const SizedBox(height: 20),
                  FilledButton(onPressed: _unlock, child: const Text('Unlock')),
                ]),
              ),
            ),
          ),
      ]);
}

class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> with WidgetsBindingObserver {
  int _tab = 0;
  Store? _store;
  String _shown = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final first = _store == null;
    _store = context.store;
    if (first) WidgetsBinding.instance.addPostFrameCallback((_) => _refresh());
    _updateWidget();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh() async {
    final s = _store!;
    if (mounted) setState(() {}); // It may be a new day.
    final f = s.focus;
    if (f != null && !s.now().isBefore(f.end)) await finishFocusAndSay(this, s);
    try {
      await syncScreenTime(s);
    } on PlatformException {
      // Screen time could not be read; manual logging still works.
    }
  }

  void _updateWidget() {
    final s = _store!, score = s.score(s.today);
    final now = '${s.today}/$score';
    if (now == _shown) return;
    _shown = now;
    Native.widget(s.today, score, scoreWord(score));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: IndexedStack(index: _tab, children: [
          const TodayScreen(),
          FocusScreen(visible: _tab == 1),
          const ProgressScreen(),
          const DiaryScreen(),
        ]),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _tab,
          onDestinationSelected: (i) => setState(() => _tab = i),
          destinations: const [
            NavigationDestination(icon: Icon(Icons.balance_rounded), label: 'Today'),
            NavigationDestination(icon: Icon(Icons.timer_outlined), selectedIcon: Icon(Icons.timer_rounded), label: 'Focus'),
            NavigationDestination(icon: Icon(Icons.bar_chart_rounded), label: 'Progress'),
            NavigationDestination(
                icon: Icon(Icons.menu_book_outlined), selectedIcon: Icon(Icons.menu_book_rounded), label: 'Diary'),
          ],
        ),
      );
}
