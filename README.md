# AKWAABA CHESS

A Ghana-born chess platform for players, schools and tournaments.

## What's in this repository

- `web/` — responsive website and playable browser chess board.
- `apps/mobile/` — Flutter Android app with offline two-player chess.
- `server/` — Node.js + Socket.IO multiplayer room prototype with server-side legal move validation.
- `database/schema.sql` — initial PostgreSQL schema for users, ratings, schools and match records.
- `.github/workflows/android.yml` — Flutter analysis, tests and release APK build.
- `.github/workflows/server.yml` — Node.js server tests.

## Android build

The Android workflow generates the native Android project files, installs Flutter dependencies, runs `flutter analyze`, runs tests, builds a release APK and uploads the APK as a workflow artifact. Run it from GitHub Actions or push a change under `apps/mobile/`.

## Local development

Browser game: open `web/play.html` using a local static server.

Android: see [apps/mobile/README.md](apps/mobile/README.md).

Server:
```sh
cd server
npm install
npm test
npm start
```

## Honest project status

The browser and Android clients currently support legal local two-player chess. The server contains room creation, invite-code joining, quick pairing and legal move broadcasts, but it is still a prototype. Authentication, persistent database integration, rating calculations, tournament operations, voice chat, moderation, Stockfish AI and production deployment are not yet complete. Do not treat prototype rooms as secure production matchmaking.

## Stack

Flutter/Dart, HTML/CSS/JavaScript, Node.js, Express, Socket.IO, chess.js, PostgreSQL and GitHub Actions.
