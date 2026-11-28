# ARISE

A personal Solo-Leveling-style fitness system for iOS, built with Flutter. Daily quests, XP, ranks, penalties and a year-long climb from E-Rank to Monarch.

## Requirements

- A Mac with Xcode (recent) and CocoaPods
- Flutter 3.32.5 or newer (developed on 3.32.5; `pubspec.yaml` needs Dart SDK `^3.8.1`)
- iOS deployment target: 15.0
- A paid Apple Developer account. Install straight from Xcode to your iPhone; development provisioning lasts about 1 year (no TestFlight or App Store needed). Re-run from Xcode to renew.
- A Firebase project

## 1. Firebase setup

1. Create a Firebase project in the console.
2. Authentication: enable the **Apple** and **Email/Password** providers.
3. Create a **Firestore** database.
4. Configure the app:
   ```
   dart pub global activate flutterfire_cli
   flutterfire configure --platforms=ios
   ```
   This overwrites `lib/firebase_options.dart` and adds `GoogleService-Info.plist`.
5. Deploy the security rules:
   ```
   firebase deploy --only firestore:rules
   ```
   or paste the contents of `firestore.rules` into the Firestore Rules tab in the console.

## 2. Build and run on the Mac

```
flutter pub get
cd ios && pod install
open Runner.xcworkspace
```

(Open `ios/Runner.xcworkspace`, not the `.xcodeproj`.)

In Xcode:

1. Select the Runner target, then Signing & Capabilities.
2. Set your **Team**.
3. Confirm the **Sign in with Apple** capability is present (the entitlement is already in `ios/Runner/Runner.entitlements`).

On the iPhone:

1. Enable **Developer Mode** (Settings, Privacy & Security, Developer Mode) and restart if asked.
2. Plug it in and trust the computer.
3. Select the device in Xcode (or `flutter devices`) and press Run.

**Podfile note:** `ios/Podfile` was hand-written on Windows. If `pod install` complains, delete `ios/Podfile` and `ios/Podfile.lock`, run `flutter build ios --config-only` to regenerate, then set `platform :ios, '15.0'` at the top again.

## 3. Device verification checklist

- [ ] Sign in (Apple and/or email) succeeds and lands on the HUD.
- [ ] Complete a full daily quest; XP and stats update.
- [ ] A notification arrives (wait for 19:50, or change the phone clock close to a scheduled time).
- [ ] Turn on airplane mode, complete a quest, turn it off, and confirm the data re-syncs to Firestore.

## Notifications

Allow notifications when prompted. System notifications are scheduled 7 days ahead; opening the app refreshes them. Schedule:

| Time  | Notification |
|-------|--------------|
| 19:50 | Daily Quest |
| 21:30, 22:30, 23:30 | Warnings |
| 22:00 | Emergency quest |
| 07:20 | Awakening (optional, toggle in Settings) |

The game day ends at 01:00.

## How the System works

- **Daily Quest:** a new quest each day. Complete it to earn XP, keep your streak and raise your stats.
- **Fatigued:** a short ~12 minute version for bad days. Pays 70% XP but keeps your streak.
- **Emergency:** after 22:00 you can still save the day with a 7 minute quest.
- **Penalty Zone:** missing a day sends you here; clear it to recover.
- **Return of the Hunter:** the comeback flow after a long absence.
- **Day-14 Job Change:** on day 14 you choose your class.
- **Rank trials:** advancing a rank requires passing a trial.
- **Recovery Period:** every 6th week is a lighter recovery week.
- **Ranks:** E, D, C, B, A, S, then Monarch, over roughly one year.
- **Monarch Trial:** the final test on day 365.

## Development

```
flutter test
flutter analyze
```

The `lib/domain` layer is pure Dart (no Flutter or Firebase imports).
