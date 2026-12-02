# JIBON v0.3 combined functional test

Before testing, **copy/back up your existing app database** and use the upgraded source in a separate directory. Do not uninstall an app containing important data. Flutter analyze and actual device tests must be run on a machine with Flutter SDK.

1. `flutter pub get && dart format lib/main.dart lib/v03_pages.dart && flutter analyze`
2. `flutter run -d linux` and open each tab; check no exceptions in terminal.
3. Routine: create 'Nayfa' profile, add a 09:30 PM reminder, switch to My Routine and back, check profile separation; record/preview voice (Linux recording support may vary); restart app and verify persistence; delete reminder.
4. Bazar: add rice 5 kg at 70, eggs 12 pcs at 12; planned total must show ৳494.00; check rice only and post; verify Money has exactly one -৳350.00 Bazar entry; post again and verify no duplicate; remaining estimated budget excludes posted rice.
5. Money: create Income category Salary and Expense category Electricity Bill; add income ৳5000 and expense ৳750; yearly report shows category totals for current year. Negative or zero amount must not save.
6. Medicine: add item with camera/gallery photo, choose 08:15 PM, save and restart; verify thumbnail, mark Taken then Skipped today; delete item. Linux camera may be unavailable; test camera on Android.
7. Android: `flutter build apk --debug`; install on test phone; check RECORD_AUDIO, POST_NOTIFICATIONS permissions, gallery/camera and scheduled notifications while foreground/background/after reboot. **Do not rely on this prototype for medication safety.**

Known limitations: background personalized voice playback not implemented; notification timing uses inexact scheduling; Bazar records an estimated amount as expense when posted, not a separately entered actual checkout price; reports currently show current calendar year only; no authentication or cloud sync.
