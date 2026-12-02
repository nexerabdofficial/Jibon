# JIBON v0.1 — offline Android alpha source

This is an **early functional prototype**, NOT the complete frozen PRD. It has offline SQLite, a hybrid summary dashboard, routine scheduling via local notification, in-app recorded voice capture/preview, shopping-to-expense posting, income/expense tracking, and medicine reminders/confirmation. It does **not** yet provide automatic background recorded-voice playback, advanced recurrence, budgets, medicine photos, encryption, backups, or production-ready alarm reliability. Do not depend on it for critical medication.

## Ubuntu / Flutter setup

Unzip the folder, then run from inside `jibon_mvp`:

```bash
flutter create --platforms=android --project-name=jibon .
flutter pub get
```

Edit `android/app/src/main/AndroidManifest.xml` to add **inside `<manifest>`**, before `<application>`:

```xml
<uses-permission android:name="android.permission.POST_NOTIFICATIONS" />
<uses-permission android:name="android.permission.RECORD_AUDIO" />
<uses-permission android:name="android.permission.RECEIVE_BOOT_COMPLETED" />
```

For scheduled notifications, follow the installed `flutter_local_notifications` package's Android setup (including Gradle desugaring, scheduled receiver declarations and minimum SDK requirements) matching the resolved package version. These steps are important; without them scheduled alerts may fail. Then:

```bash
flutter run
# or
flutter build apk --debug
```

No Flutter SDK exists in the generation environment, so compilation and on-device alarm testing **have not been performed**. Run `flutter analyze` and `flutter test` locally before trusting the build. This source does not modify any LalKhata or KhojKhobor project.
