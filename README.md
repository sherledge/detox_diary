# Detox Diary

Keep quick hits (scrolling, junk food, gaming) and slow rewards (reading, moving, making things) in balance.
Every day tips a seesaw one way or the other, and the app helps you tip it back.

<p>
  <img src="docs/today.png" width="200" alt="Today screen with the balance"/>
  <img src="docs/urge.png" width="200" alt="Breathing through an urge"/>
  <img src="docs/progress.png" width="200" alt="Progress charts"/>
  <img src="docs/diary.png" width="200" alt="Diary calendar in dark mode"/>
</p>

## What it does

- **Balance score** from 0 to 100, with limits for quick hits and goals for slow rewards
- **Real screen time**: link apps to a quick hit and Android counts the minutes
- **I feel an urge**: name it, breathe for 90 seconds, see your own plan, note how it went
- **Focus timer** that logs itself and keeps going when the phone is locked
- **Limits that adapt**: suggests less when a limit is easy, and more when it is too hard
- **Diary** with mood, notes, search and a calendar
- **Progress**: charts, time won back, urge triggers, patterns, challenges and milestones
- **Home screen widget**, evening reminder, dark mode, app lock
- **Private**: no account, no ads and no internet permission. Backups are files you keep yourself.

## How the score works

Half of the score is keeping quick hits within their limits. It only drops when you go over, reaching zero at double the limit.
The other half is progress towards that day's slow goals. So a new day starts at 50.
It is a picture of your choices, not a measurement of dopamine and not medical advice.

## Code

| Path | What is there |
| --- | --- |
| `lib/model.dart` | Habits, days and the built-in ideas |
| `lib/store.dart` | Saving, scoring, insights and backup |
| `lib/screens/` | One file per screen |
| `lib/native.dart` | The bridge to the Android code |
| `android/app/src/main/kotlin/` | Screen time, reminders, widget, lock and files |
| `test/` | Scoring, full app flows, and a tour of every screen |

## Build

Needs Flutter 3.27 or newer, JDK 17 and Android SDK 36. Runs on Android 8 and up.

```
flutter pub get
flutter test
flutter build apk --release
```

Set `SHOTS=1` when running `test/look_test.dart` to save pictures of every screen in `build/shots`.

Release builds are signed with the debug key. Before publishing on the Play Store, set up your own upload key.

## Made by

Shabeer, Anex Shaju, Aswin Das CH, Gowthamkrishna VP and Toms John
