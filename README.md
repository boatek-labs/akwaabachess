# AKWAABA CHESS

A Ghana-born chess platform for players, schools and tournaments.

## Repository

- `web/` — responsive Ghana-inspired website, player sign-in surface and local browser chess board.
- `apps/mobile/` — Flutter Android app with offline two-player chess.
- `server/` — Express API, Google sign-in verification, PostgreSQL access and authenticated Socket.IO room/matchmaking prototype.
- `database/schema.sql` — PostgreSQL schema for players, ratings, schools, games and tournament rounds.
- `render.yaml` / `Dockerfile` — deployable Node.js + WebSocket service blueprint.
- `.github/workflows/` — web, server, Android and Windows checks/builds.

## Local development

```sh
cd server
cp .env.example .env
npm install
npm test
npm start
```

Apply `database/schema.sql` to PostgreSQL before using account, profile, rankings, school standings, game-history or tournament routes.

## Configuration you must complete

These are intentionally left for the project owner; no private credentials are committed:

1. **Neon/PostgreSQL:** create a database and run `database/schema.sql`. Put its connection string in the backend host as `DATABASE_URL` (enable SSL as required by the provider).
2. **Google OAuth:** create a Web OAuth client in Google Cloud. Set its client ID as `GOOGLE_CLIENT_ID` on the backend and in `web/config.js` as `googleClientId`. Add `https://akwaaba-chess.vercel.app` to authorised JavaScript origins.
3. **Backend host:** connect this repository to Render and deploy the included `render.yaml`. Set `DATABASE_URL`, `GOOGLE_CLIENT_ID`, and `ALLOWED_ORIGINS=https://akwaaba-chess.vercel.app`. Render generates `JWT_SECRET` from the blueprint; keep it private and at least 32 characters.
4. **Website API config:** set `apiBaseUrl` in `web/config.js` to the deployed backend origin (no trailing slash). Redeploy the Vercel site after changing it.
5. **OAuth redirect/origins:** ensure the Vercel domain is an authorised origin in Google Cloud and that the same client ID is used by the website and server.

Never put database URLs, JWT secrets or OAuth client secrets in source control or chat. The browser only needs the public Google Web client ID; server secrets belong in the hosting provider's environment settings.

## Hosting

The static website is deployed on Vercel at https://akwaaba-chess.vercel.app. The Socket.IO service must run on a persistent Node.js host that supports WebSockets; Vercel's static output deployment is not that host. The Render Blueprint is prepared but still requires the owner to connect the service and set the provider credentials.

## Implemented foundation

- Local two-player chess in browser and Flutter Android, with legal move validation, move history, undo and board flip.
- Google ID-token verification and signed player sessions in the API.
- Player profile/rating retrieval, player game-history endpoint, player leaderboard endpoint, school standings endpoint and tournament listing/registration endpoints.
- Authenticated Socket.IO handshake, invite rooms, quick pairing and server-side legal move validation.
- Ghana-led homepage redesign with flag colours integrated into the hero and a flatter, less card-heavy layout.

## Still in development

The live multiplayer client is not yet connected to the authenticated Socket.IO service. Rooms are held in memory, so a server restart loses active matches and multiple backend instances are not supported. Completed games are not yet written to PostgreSQL and ratings are not yet calculated. Tournament creation, pairing generation and round progression still need admin workflows. School administration, Stockfish AI, voice chat, downloadable offline lessons/puzzles, spectator mode, moderation/reporting and anti-cheat are not complete. The Android and Windows desktop apps are not yet connected to accounts or online play. Do not present placeholder rankings or events as live data.

## Build workflows

GitHub Actions builds the Android APK and Windows desktop application and runs web/server checks. Downloaded build artifacts are test builds, not store releases.
