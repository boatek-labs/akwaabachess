# Akwaaba Chess server

Express API and Socket.IO game service. Node.js 20+ is required.

## Local run

```sh
cp .env.example .env
npm install
npm test
npm start
```

## Environment

- `DATABASE_URL`: PostgreSQL connection string. Apply `../database/schema.sql` first.
- `JWT_SECRET`: random secret of at least 32 characters.
- `GOOGLE_CLIENT_ID`: Google OAuth web client ID used by the browser and verified server-side.
- `ALLOWED_ORIGINS`: comma-separated exact origins. Do not use a wildcard in production.
- `PORT`: defaults to 3001.

## HTTP API

- `GET /health`: process health.
- `GET /ready`: database readiness.
- `POST /api/auth/google`: verifies a Google ID credential and returns a seven-day bearer session.
- `GET /api/me`: signed-in profile and time-control ratings.
- `GET /api/leaderboard?timeControl=rapid`: public leaderboard.
- `GET /api/games`: signed-in player's recent games.
- `GET /api/tournaments`: published tournament list.

Private endpoints require `Authorization: Bearer <session>`.

## Deployment

The repository includes a Dockerfile and Render Blueprint. Connect the GitHub repository in Render, create the service from the Blueprint, then set `DATABASE_URL` and `GOOGLE_CLIENT_ID`. The Blueprint generates `JWT_SECRET`. Apply the database schema and add the final public API origin to the website configuration before enabling online play.

## Important gaps

The current Socket.IO room state is in-memory and matchmaking is not authenticated. A restart loses active games; multiple service instances do not share rooms. Before public competitive use, implement Redis-backed room coordination, authenticated socket sessions, persistent game records, server-side clocks, abuse controls, reporting, moderation and rating integrity. Google sign-in API endpoints are not active until valid OAuth and database settings are supplied.
