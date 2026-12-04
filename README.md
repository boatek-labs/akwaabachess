# AKWAABA CHESS

A Ghana-born chess platform for players, schools and tournaments.

## Repository

- `web/` — responsive website and local browser chess board.
- `apps/mobile/` — Flutter Android app with offline two-player chess.
- `server/` — Express API, Google sign-in verification, PostgreSQL access and Socket.IO multiplayer prototype.
- `database/schema.sql` — PostgreSQL schema for players, ratings, schools, games and tournament rounds.
- `render.yaml` / `Dockerfile` — deployable Node.js + WebSocket service blueprint.
- `.github/workflows/` — web, server and Android checks/builds.

## Local development

```sh
cd server
cp .env.example .env
npm install
npm test
npm start
```

Apply `database/schema.sql` to a PostgreSQL database before using account, profile, rankings, game-history or tournament API routes. Set `DATABASE_URL`, `JWT_SECRET`, `GOOGLE_CLIENT_ID` and a comma-separated `ALLOWED_ORIGINS`. The browser OAuth client ID must match the server's Google client ID.

## Hosting

The static website is deployed on Vercel at https://akwaaba-chess.vercel.app. The Socket.IO service must run on a persistent Node.js host that supports WebSockets; Vercel's static output deployment is not that host. A Render Blueprint is included in `render.yaml`, but it still requires a connected Render account and environment configuration. Do not publish the server until PostgreSQL and Google OAuth are configured.

## Current limitations

The Android and browser clients currently offer local two-player chess. The server supports ephemeral invite rooms and quick pairing with server-side legal move validation. Account APIs, Google credential verification, profiles, rankings and tournament listing endpoints have been added, but they require live credentials and a migrated database. Live rooms are still held in memory and are not persistent or horizontally scalable. Clients are not yet wired to the authenticated online service. Ratings, tournament operations, Stockfish AI, voice chat, school administration, moderation and anti-cheat are not complete. Do not present placeholder data as live competition data.

## Android

The Android Actions workflow runs analysis and tests, builds a release APK and uploads it as an artifact. The APK is a local-play build at this stage.
