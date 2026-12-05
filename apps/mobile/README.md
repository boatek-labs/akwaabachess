# Akwaaba Chess — Android

Flutter app for offline over-the-board play on one device. It uses the Dart `chess` rules engine to validate legal moves, castling, en passant, promotions and game endings.

## Local development

```sh
cd apps/mobile
flutter create --platforms=android --org com.boateklabs --project-name akwaaba_chess .
flutter pub get
flutter analyze
flutter test
flutter run
```

## Google sign-in configuration

The Android app uses the Google Sign-In native flow and exchanges the Google ID token with `POST /api/auth/google`. The API verifies the token against the Web OAuth client ID configured on Render as `GOOGLE_CLIENT_ID`.

Google Cloud Console must contain:
- An Android OAuth client for package `com.boateklabs.akwaaba_chess` and the release signing SHA-1 fingerprint.
- The Web OAuth client used as the server client ID in the app and as `GOOGLE_CLIENT_ID` on Render.

The current release keystore fingerprint previously verified for this repository is:
`11:2C:6E:CE:F6:7C:3F:2A:D0:21:6E:91:49:70:B0:ED:F9:BB:14:6C`

Do not put a Google client secret, JWT secret, database URL or keystore password in the app or repository. The OAuth client IDs are public identifiers; private secrets remain server-side.

## Build APK

```sh
flutter build apk --release
```

Output: `build/app/outputs/flutter-apk/app-release.apk`.

The GitHub Actions workflow creates the Android platform scaffold, runs static analysis and tests, builds the release APK and uploads it as a downloadable workflow artifact.

## Current scope

The app includes offline local play and a basic offline computer opponent, plus Google account sign-in, online matchmaking/private rooms, player records, friend safety tools, spectator mode, and opt-in match voice. Online features require the production API, database schema and OAuth settings to be correctly configured; test voice on physical devices and networks before public release.
