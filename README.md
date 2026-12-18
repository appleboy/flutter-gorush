# flutter-gorush

A Flutter demo app for [gorush](https://github.com/appleboy/gorush), the push notification server.

One phone can demo the whole flow:

1. **Device**: shows this device's **FCM token** (gorush platform 2) and, on iOS, its **APNs token** (gorush platform 1), plus an inbox of the notifications it receives.
2. **Send**: builds a notification and sends it through gorush `POST /api/push`. It defaults to this device's token, and **curl** copies the equivalent request.
3. **Server**: shows gorush health, version and `/api/stat/app` statistics.

The settings screen (gear icon) holds the gorush URL, an optional bearer token (for gorush [API authentication](https://github.com/appleboy/gorush/blob/master/docs/authentication.md)), and the APNs topic and gateway.

<img src="./images/screen-shot.gif">

## Requirements

- Flutter 3.50+ (Dart 3.14+)
- A Firebase project (for FCM)
- iOS: Xcode, a real device, and an Apple developer account with Push Notifications enabled
- Android: Android SDK, minSdk 24

Application ID / bundle ID: `com.appleboy.gorush`

## 1. Configure Firebase

The Firebase config files are **not committed** (they are in `.gitignore`). After cloning, get them again in one of two ways. Either way you need a Google account with access to the Firebase project.

| File                       | Put it in      |
| -------------------------- | -------------- |
| `google-services.json`     | `android/app/` |
| `GoogleService-Info.plist` | `ios/Runner/`  |

**Option A: FlutterFire CLI**

```bash
npm install -g firebase-tools
dart pub global activate flutterfire_cli

firebase login
flutterfire configure \
  --project=<firebase-project-id> \
  --platforms=android,ios \
  --android-package-name=com.appleboy.gorush \
  --ios-bundle-id=com.appleboy.gorush
```

If the apps are already registered, this only downloads the config files again. If FlutterFire edits the Gradle files to add the Google Services plugin, revert those edits: this project already applies the plugin when `google-services.json` exists.

**Option B: Firebase Console**

Project settings → General → *Your apps* → pick the Android / iOS app `com.appleboy.gorush` → download the config file. You can download it again at any time.

Without these files the app still builds and runs. Gradle and Xcode print a warning, the Device page shows *Firebase: not configured*, and you can still send pushes to tokens you paste in by hand.

> **Never commit server-side credentials.** The Firebase service account JSON and the APNs `.p8` / `.p12` key belong to gorush, not this repo. `.gitignore` blocks the common file names.

### iOS: APNs

1. In Xcode, open `ios/Runner.xcworkspace`, select your Team, and check that the **Push Notifications** capability is on (`Runner.entitlements` is already wired in).
2. Create an APNs key (`.p8`) in the Apple Developer portal.
3. Upload it to Firebase (Project settings → Cloud Messaging → Apple app configuration) so FCM can deliver to iOS.
4. Configure gorush with the same key so it can send to APNs directly.

## 2. Run gorush

Minimal `config.yml`:

```yaml
core:
  port: "8088"
  sync: true # return per-token failures in the response (useful for demos)

android:
  enabled: true
  key_path: "firebase-service-account.json" # Firebase → Service accounts → Generate new private key

ios:
  enabled: true
  key_path: "AuthKey_XXXXXXXXXX.p8"
  key_type: "p8"
  key_id: "XXXXXXXXXX"
  team_id: "YYYYYYYYYY"
  production: false
```

```bash
gorush -c config.yml
```

See the [gorush docs](https://github.com/appleboy/gorush/tree/master/docs) for every option.

## 3. Run the app

```bash
flutter pub get
flutter run
```

Then open **Settings** and set the gorush URL:

| Where the app runs | URL                            |
| ------------------ | ------------------------------ |
| Android emulator   | `http://10.0.2.2:8088`         |
| iOS simulator      | `http://localhost:8088`        |
| Real device        | `http://<your-LAN-IP>:8088`    |

Use **Test connection**, then go to **Send** and press **Send push**.

### FCM vs APNs

| Send mode          | gorush `platform` | Token                | Works on      |
| ------------------ | ----------------- | -------------------- | ------------- |
| FCM (platform 2)   | `2`               | FCM registration ID  | Android, iOS  |
| APNs (platform 1)  | `1`               | APNs device token    | iOS only      |

For APNs, debug builds get **sandbox** tokens, so keep *Production gateway* off unless the app comes from TestFlight or the App Store.

> Demo-only network settings: Android allows cleartext HTTP (`usesCleartextTraffic`) and iOS allows local-network HTTP (`NSAllowsLocalNetworking`), so a gorush on your LAN works without TLS. Use HTTPS for anything real.

## Development

```bash
flutter analyze
flutter test
```

Project layout:

```text
lib/
├── main.dart                      # bootstrap (SharedPreferences, background handler, ProviderScope)
└── src/
    ├── app.dart                   # MaterialApp + bottom navigation
    ├── gorush/                    # gorush REST client and models
    ├── push/push_controller.dart  # Firebase Messaging, tokens, local notifications
    ├── settings/settings.dart     # persisted server settings + providers
    └── ui/                        # Device / Send / Server / Settings pages
```
