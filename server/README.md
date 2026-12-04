# Akwaaba Chess server

Node.js + Express health API and Socket.IO room server. The current implementation supports room creation, joining by invite code, quick pairing, legal server-validated moves, game-state broadcasts and disconnect cleanup.

## Run

```sh
cd server
npm install
npm test
npm start
```

The server listens on port 3001 by default. Set `ALLOWED_ORIGINS` to a comma-separated allowlist before exposing it publicly.

## Security / production work still required

This is a multiplayer prototype, not a production deployment. It does not yet authenticate identities, persist live games, rate-limit sockets, provide abuse reporting, run TURN/WebRTC, or maintain authoritative rating updates. Do not expose it publicly with unrestricted CORS. Add authenticated sessions, a persistent room store, request limits and moderation before opening public matchmaking to students.


CI runs the Node.js health endpoint test on every server change.
