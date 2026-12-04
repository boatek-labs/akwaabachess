const http = require('node:http');
const crypto = require('node:crypto');
const express = require('express');
const cors = require('cors');
const { Server } = require('socket.io');
const { Chess } = require('chess.js');

const app = express();
app.use(cors({ origin: process.env.ALLOWED_ORIGINS?.split(',') || '*' }));
app.use(express.json({ limit: '32kb' }));

app.get('/health', (_req, res) => res.json({ ok: true, service: 'akwaaba-chess', timestamp: new Date().toISOString() }));

const server = http.createServer(app);
const io = new Server(server, {
  cors: { origin: process.env.ALLOWED_ORIGINS?.split(',') || '*', methods: ['GET', 'POST'] },
  pingInterval: 25000,
  pingTimeout: 20000,
});

const rooms = new Map();
const queue = [];
const makeCode = () => crypto.randomBytes(3).toString('hex').toUpperCase();
const snapshot = room => ({
  code: room.code,
  fen: room.game.fen(),
  turn: room.game.turn(),
  pgn: room.game.pgn(),
  status: room.game.isGameOver() ? (room.game.isCheckmate() ? 'checkmate' : 'draw') : 'playing',
  players: [...room.players.entries()].map(([id, player]) => ({ id, name: player.name, color: player.color, connected: io.sockets.sockets.has(id) })),
});

function createRoom(socket, name) {
  let code = makeCode();
  while (rooms.has(code)) code = makeCode();
  const room = { code, game: new Chess(), players: new Map(), createdAt: Date.now() };
  room.players.set(socket.id, { name: safeName(name), color: 'w' });
  rooms.set(code, room);
  socket.join(code);
  return room;
}
function safeName(value) {
  return String(value || 'Player').replace(/[<>\u0000-\u001f]/g, '').trim().slice(0, 24) || 'Player';
}
function sendState(room) { io.to(room.code).emit('game_state', snapshot(room)); }

io.on('connection', socket => {
  socket.emit('server_ready', { socketId: socket.id });

  socket.on('create_game', (payload = {}, reply = () => {}) => {
    const room = createRoom(socket, payload.name);
    reply({ ok: true, room: snapshot(room), color: 'w' });
  });

  socket.on('join_game', (payload = {}, reply = () => {}) => {
    const code = String(payload.code || '').trim().toUpperCase();
    const room = rooms.get(code);
    if (!room) return reply({ ok: false, error: 'Game not found.' });
    if (room.players.size >= 2) return reply({ ok: false, error: 'This game already has two players.' });
    const color = room.players.size === 0 ? 'w' : 'b';
    room.players.set(socket.id, { name: safeName(payload.name), color });
    socket.join(code);
    sendState(room);
    reply({ ok: true, room: snapshot(room), color });
  });

  socket.on('find_match', (payload = {}, reply = () => {}) => {
    const waitingIndex = queue.findIndex(item => item.socketId !== socket.id && io.sockets.sockets.has(item.socketId));
    if (waitingIndex < 0) {
      queue.push({ socketId: socket.id, name: safeName(payload.name) });
      reply({ ok: true, waiting: true });
      return;
    }
    const waiting = queue.splice(waitingIndex, 1)[0];
    const opponent = io.sockets.sockets.get(waiting.socketId);
    if (!opponent) return reply({ ok: false, error: 'Opponent disconnected. Try again.' });
    const room = createRoom(opponent, waiting.name);
    room.players.set(socket.id, { name: safeName(payload.name), color: 'b' });
    socket.join(room.code);
    sendState(room);
    reply({ ok: true, waiting: false, room: snapshot(room), color: 'b' });
    opponent.emit('match_found', { room: snapshot(room), color: 'w' });
  });

  socket.on('make_move', (payload = {}, reply = () => {}) => {
    const room = rooms.get(String(payload.code || '').toUpperCase());
    if (!room || !room.players.has(socket.id)) return reply({ ok: false, error: 'You are not a player in this game.' });
    const player = room.players.get(socket.id);
    if (player.color !== room.game.turn()) return reply({ ok: false, error: 'It is not your turn.' });
    if (room.game.isGameOver()) return reply({ ok: false, error: 'This game has ended.' });
    try {
      const move = room.game.move({ from: payload.from, to: payload.to, ...(payload.promotion ? { promotion: payload.promotion } : {}) });
      if (!move) return reply({ ok: false, error: 'Illegal move.' });
      sendState(room);
      reply({ ok: true, move, room: snapshot(room) });
    } catch {
      reply({ ok: false, error: 'Invalid move.' });
    }
  });

  socket.on('leave_game', (payload = {}) => {
    const room = rooms.get(String(payload.code || '').toUpperCase());
    if (!room) return;
    room.players.delete(socket.id);
    socket.leave(room.code);
    if (room.players.size === 0) rooms.delete(room.code);
    else sendState(room);
  });

  socket.on('disconnect', () => {
    for (const index of queue.map(item => item.socketId).indexOf(socket.id) >= 0 ? [queue.findIndex(item => item.socketId === socket.id)] : []) {
      if (index >= 0) queue.splice(index, 1);
    }
    for (const [code, room] of rooms) {
      if (room.players.delete(socket.id)) {
        if (room.players.size === 0) rooms.delete(code);
        else sendState(room);
      }
    }
  });
});

const port = Number(process.env.PORT || 3001);
if (require.main === module) server.listen(port, () => console.log(`Akwaaba Chess server listening on :${port}`));
module.exports = { app, server, io, rooms };