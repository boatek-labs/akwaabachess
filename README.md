# AKWAABA CHESS

A Ghana-born chess platform built for local communities and players everywhere.

## Project direction

- Web platform: player profiles, rankings, schools, tournaments, results, academy and downloads.
- Android and Windows clients: Flutter/Dart.
- Backend: Node.js, PostgreSQL and Socket.IO for real-time play.
- Chess engine: Stockfish for offline analysis and AI play.

## Repository structure

- `web/` — responsive public platform and web experience.
- `apps/mobile/` — planned Flutter Android client.
- `apps/desktop/` — planned Flutter Windows client.
- `server/` — planned Node.js API and real-time game server.
- `docs/` — architecture and product documentation.

The web experience is the first implementation milestone. Multiplayer, accounts, rankings and tournament operations will be connected to the backend in later milestones; the interface will not pretend those services are live before they exist.

## Development

Open `web/index.html` directly for the static first milestone, or serve the repository root with any static development server.
