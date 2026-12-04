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

## Build APK

```sh
flutter build apk --release
```

Output: `build/app/outputs/flutter-apk/app-release.apk`.

The GitHub Actions workflow creates the Android platform scaffold, runs static analysis and tests, builds the release APK and uploads it as a downloadable workflow artifact.

## Current scope

The first Android milestone is an offline local two-player game. Online matchmaking, shared accounts, voice, cloud ratings, tournament operations and an offline computer opponent require the backend / engine milestones and are not represented as live features yet.
