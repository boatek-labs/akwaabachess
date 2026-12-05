const http = require('node:http');
const crypto = require('node:crypto');
const express = require('express');
const cors = require('cors');
const helmet = require('helmet');
const rateLimit = require('express-rate-limit');
const jwt = require('jsonwebtoken');
const { Server } = require('socket.io');
const { Chess } = require('chess.js');
const { query, checkDatabase, withTransaction } = require('./db');
const { requireAuth, googleSignIn } = require('./auth');

const allowedOrigins = (process.env.ALLOWED_ORIGINS || 'http://localhost:3000,http://localhost:5500')
  .split(',').map(value => value.trim()).filter(Boolean);
const app = express();
app.disable('x-powered-by');
app.use(helmet({ crossOriginEmbedderPolicy: false }));
app.use(cors({
  origin(origin, callback) {
    if (!origin || allowedOrigins.includes(origin)) return callback(null, true);
    return callback(new Error('Origin is not allowed by CORS.'));
  },
  credentials: true,
}));
app.use(express.json({ limit: '32kb' }));

const authLimiter = rateLimit({ windowMs: 15 * 60 * 1000, limit: 20, standardHeaders: 'draft-7', legacyHeaders: false });
const apiLimiter = rateLimit({ windowMs: 60 * 1000, limit: 120, standardHeaders: 'draft-7', legacyHeaders: false });

app.get('/health', (_req, res) => res.json({ ok: true, service: 'akwaaba-chess', timestamp: new Date().toISOString() }));
app.get('/ready', async (_req, res) => {
  try { await checkDatabase(); res.json({ ok: true, database: 'connected' }); }
  catch { res.status(503).json({ ok: false, database: 'unavailable' }); }
});
app.use('/api', apiLimiter);

app.post('/api/auth/google', authLimiter, async (req, res) => {
  const idToken = req.body?.credential;
  if (typeof idToken !== 'string' || idToken.length > 10000) return res.status(400).json({ error: 'A valid Google credential is required.' });
  try {
    const result = await googleSignIn(idToken);
    res.json(result);
  } catch (error) {
    const unavailable = /not configured|DATABASE_URL|JWT_SECRET/.test(error.message);
    res.status(unavailable ? 503 : 401).json({ error: unavailable ? 'Sign-in is not configured on the server yet.' : 'Google sign-in could not be verified.' });
  }
});

app.get('/api/me', requireAuth, async (req, res) => {
  try {
    const result = await query('SELECT id, display_name, username, email, avatar_url, country_code, created_at FROM users WHERE id = $1', [req.auth.sub]);
    if (!result.rowCount) return res.status(404).json({ error: 'Player account not found.' });
    const ratings = await query('SELECT time_control, rating, games_played, wins, draws, losses FROM player_ratings WHERE user_id = $1 ORDER BY time_control', [req.auth.sub]);
    res.json({ user: result.rows[0], ratings: ratings.rows });
  } catch { res.status(503).json({ error: 'Player data is temporarily unavailable.' }); }
});

app.get('/api/leaderboard', async (req, res) => {
  const control = String(req.query.timeControl || 'rapid').toLowerCase();
  if (!['bullet', 'blitz', 'rapid', 'classical'].includes(control)) return res.status(400).json({ error: 'Unsupported time control.' });
  try {
    const result = await query(
      `SELECT u.id, u.display_name, u.username, u.avatar_url, u.country_code, r.rating, r.games_played
       FROM player_ratings r JOIN users u ON u.id = r.user_id
       WHERE r.time_control = $1 AND r.games_played > 0
       ORDER BY r.rating DESC, r.games_played DESC LIMIT 50`, [control]
    );
    res.json({ timeControl: control, players: result.rows });
  } catch { res.status(503).json({ error: 'Rankings are not available until the database is connected.' }); }
});

app.get('/api/players/search', async (req,res)=>{
  const term=String(req.query.q||'').trim().replace(/[\\%_]/g,'').slice(0,32);
  if(term.length<2) return res.status(400).json({error:'Enter at least two characters.'});
  try { const result=await query(`SELECT id,display_name,username,avatar_url,country_code FROM users
    WHERE display_name ILIKE $1 OR username ILIKE $1 ORDER BY display_name LIMIT 20`,['%'+term+'%']);
    res.json({players:result.rows});
  } catch { res.status(503).json({error:'Player search is temporarily unavailable.'}); }
});
app.get('/api/players/:id', async (req, res) => {
  const id=String(req.params.id||'');
  if (!/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(id)) return res.status(400).json({error:'A valid player ID is required.'});
  try {
    const player=await query('SELECT id,display_name,username,avatar_url,country_code,created_at FROM users WHERE id=$1',[id]);
    if(!player.rowCount) return res.status(404).json({error:'Player not found.'});
    const ratings=await query('SELECT time_control,rating,games_played,wins,draws,losses FROM player_ratings WHERE user_id=$1 ORDER BY time_control',[id]);
    const recent=await query(`SELECT g.id,g.result,g.time_control,g.started_at,g.finished_at,
      CASE WHEN g.white_player=$1 THEN 'white' ELSE 'black' END AS player_color,
      opponent.display_name AS opponent_name, opponent.id AS opponent_id
      FROM games g LEFT JOIN users opponent ON opponent.id=CASE WHEN g.white_player=$1 THEN g.black_player ELSE g.white_player END
      WHERE (g.white_player=$1 OR g.black_player=$1) AND g.finished_at IS NOT NULL
      ORDER BY g.finished_at DESC LIMIT 10`,[id]);
    res.json({player:player.rows[0],ratings:ratings.rows,recentGames:recent.rows});
  } catch { res.status(503).json({error:'Player profile is temporarily unavailable.'}); }
});

app.get('/api/games', requireAuth, async (req, res) => {
  try {
    const result = await query(
      `SELECT g.id, g.result, g.time_control, g.pgn, g.started_at, g.finished_at,
       CASE WHEN g.white_player = $1 THEN 'white' ELSE 'black' END AS player_color,
       opponent.display_name AS opponent_name
       FROM games g LEFT JOIN users opponent
       ON opponent.id = CASE WHEN g.white_player = $1 THEN g.black_player ELSE g.white_player END
       WHERE g.white_player = $1 OR g.black_player = $1
       ORDER BY g.started_at DESC LIMIT 50`, [req.auth.sub]
    );
    res.json({ games: result.rows });
  } catch { res.status(503).json({ error: 'Match history is temporarily unavailable.' }); }
});

app.post('/api/tournaments/:id/join', requireAuth, async (req, res) => {
  const tournamentId = String(req.params.id || '');
  if (!/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(tournamentId)) {
    return res.status(400).json({ error: 'A valid tournament ID is required.' });
  }
  try {
    const result = await query(
      `INSERT INTO tournament_entries (tournament_id, user_id)
       SELECT id, $2 FROM tournaments
       WHERE id = $1 AND status = 'registration'
       ON CONFLICT (tournament_id, user_id) DO NOTHING
       RETURNING tournament_id, user_id, registered_at`,
      [tournamentId, req.auth.sub]
    );
    if (result.rowCount) return res.status(201).json({ joined: true, entry: result.rows[0] });
    const tournament = await query('SELECT status FROM tournaments WHERE id = $1', [tournamentId]);
    if (!tournament.rowCount) return res.status(404).json({ error: 'Tournament not found.' });
    if (tournament.rows[0].status !== 'registration') return res.status(409).json({ error: 'Registration is not open for this tournament.' });
    return res.status(409).json({ error: 'You are already registered for this tournament.' });
  } catch { return res.status(503).json({ error: 'Tournament registration is temporarily unavailable.' }); }
});


const validUuid = value => /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(String(value || ''));

app.get('/api/friends', requireAuth, async (req,res) => {
  try {
    const result=await query(`SELECT f.id,f.status,f.created_at,
      CASE WHEN f.requester_id=$1 THEN f.addressee_id ELSE f.requester_id END AS player_id,
      u.display_name,u.username,u.avatar_url,
      CASE WHEN f.requester_id=$1 THEN 'sent' ELSE 'received' END AS direction
      FROM friendships f JOIN users u ON u.id=CASE WHEN f.requester_id=$1 THEN f.addressee_id ELSE f.requester_id END
      WHERE f.requester_id=$1 OR f.addressee_id=$1 ORDER BY f.updated_at DESC LIMIT 100`,[req.auth.sub]);
    res.json({friends:result.rows});
  } catch {res.status(503).json({error:'Friend list is temporarily unavailable.'});}
});
app.post('/api/friends/:id/request', requireAuth, async (req,res) => {
  const target=req.params.id;
  if(!validUuid(target)||target===req.auth.sub) return res.status(400).json({error:'Choose a valid player.'});
  try {
    const exists=await query('SELECT id FROM users WHERE id=$1',[target]);
    if(!exists.rowCount) return res.status(404).json({error:'Player not found.'});
    const blocked=await query('SELECT 1 FROM player_blocks WHERE (blocker_id=$1 AND blocked_id=$2) OR (blocker_id=$2 AND blocked_id=$1)',[req.auth.sub,target]);
    if(blocked.rowCount) return res.status(403).json({error:'Friend requests are unavailable between these accounts.'});
    const result=await query(`INSERT INTO friendships(requester_id,addressee_id,status)
      VALUES($1,$2,'pending') ON CONFLICT(requester_id,addressee_id)
      DO UPDATE SET status=CASE WHEN friendships.status='declined' THEN 'pending' ELSE friendships.status END,updated_at=NOW()
      RETURNING id,status`,[req.auth.sub,target]);
    res.status(201).json({request:result.rows[0]});
  } catch {res.status(503).json({error:'Could not send friend request.'});}
});
app.post('/api/friends/:id/respond', requireAuth, async (req,res) => {
  const requestId=req.params.id, action=String(req.body?.action||'');
  if(!validUuid(requestId)||!['accept','decline'].includes(action)) return res.status(400).json({error:'Invalid friend response.'});
  try {
    const result=await query(`UPDATE friendships SET status=$1,updated_at=NOW()
      WHERE id=$2 AND addressee_id=$3 AND status='pending' RETURNING id,status`,
      [action==='accept'?'accepted':'declined',requestId,req.auth.sub]);
    if(!result.rowCount) return res.status(404).json({error:'Pending friend request not found.'});
    res.json({request:result.rows[0]});
  } catch {res.status(503).json({error:'Could not update friend request.'});}
});
app.post('/api/players/:id/block', requireAuth, async (req,res) => {
  const target=req.params.id;
  if(!validUuid(target)||target===req.auth.sub) return res.status(400).json({error:'Choose a valid player.'});
  try {
    await query('INSERT INTO player_blocks(blocker_id,blocked_id) VALUES($1,$2) ON CONFLICT DO NOTHING',[req.auth.sub,target]);
    await query(`DELETE FROM friendships WHERE (requester_id=$1 AND addressee_id=$2) OR (requester_id=$2 AND addressee_id=$1)`,[req.auth.sub,target]);
    res.json({blocked:true});
  } catch {res.status(503).json({error:'Could not block this player.'});}
});
app.delete('/api/players/:id/block', requireAuth, async (req,res) => {
  if(!validUuid(req.params.id)) return res.status(400).json({error:'A valid player ID is required.'});
  try {await query('DELETE FROM player_blocks WHERE blocker_id=$1 AND blocked_id=$2',[req.auth.sub,req.params.id]);res.json({blocked:false});}
  catch {res.status(503).json({error:'Could not update block list.'});}
});
app.post('/api/reports', requireAuth, async (req,res) => {
  const {reportedPlayerId,gameId,category,details}=req.body||{};
  if(!validUuid(reportedPlayerId)||reportedPlayerId===req.auth.sub||!['harassment','cheating','inappropriate_chat','impersonation','other'].includes(category)) return res.status(400).json({error:'Choose a valid player and report category.'});
  if(details!=null && (typeof details!=='string'||details.length>1000)) return res.status(400).json({error:'Report details must be under 1000 characters.'});
  if(gameId!=null&&!validUuid(gameId)) return res.status(400).json({error:'Invalid game reference.'});
  try {
    const result=await query(`INSERT INTO player_reports(reporter_id,reported_id,game_id,category,details)
      VALUES($1,$2,$3,$4,$5) RETURNING id,status,created_at`,[req.auth.sub,reportedPlayerId,gameId||null,category,details||null]);
    res.status(201).json({report:result.rows[0]});
  } catch {res.status(503).json({error:'Could not submit report.'});}
});

const tournamentAdmins = new Set((process.env.TOURNAMENT_ADMIN_IDS || '').split(',').map(v => v.trim()).filter(Boolean));
function requireTournamentAdmin(req, res, next) {
  if (!req.auth?.sub || !tournamentAdmins.has(req.auth.sub)) return res.status(403).json({ error: 'Tournament administrator access is required.' });
  next();
}
function makePairings(players, playedPairs, format) {
  const remaining = [...players];
  const pairs = [];
  while (remaining.length > 1) {
    const first = remaining.shift();
    let index = remaining.findIndex(p => !playedPairs.has([first.user_id, p.user_id].sort().join(':')));
    if (index < 0) index = 0;
    const second = remaining.splice(index, 1)[0];
    pairs.push([first, second]);
  }
  return { pairs, bye: remaining[0] || null };
}
app.post('/api/tournaments/:id/admin/start', requireAuth, requireTournamentAdmin, async (req,res) => {
  const id=req.params.id;
  if(!validUuid(id)) return res.status(400).json({error:'A valid tournament ID is required.'});
  try {
    const result=await withTransaction(async client=>{
      const tournament=(await client.query("SELECT id,format,status FROM tournaments WHERE id=$1 FOR UPDATE",[id])).rows[0];
      if(!tournament) return {status:404,error:'Tournament not found.'};
      if(tournament.status!=='registration') return {status:409,error:'Tournament must be open for registration before it can start.'};
      const players=(await client.query("SELECT user_id,seed,score FROM tournament_entries WHERE tournament_id=$1 ORDER BY seed NULLS LAST,score DESC,registered_at,user_id",[id])).rows;
      if(players.length<2) return {status:409,error:'At least two registered players are required.'};
      await client.query("UPDATE tournaments SET status='live' WHERE id=$1",[id]);
      const {pairs,bye}=makePairings(players,new Set(),tournament.format);
      for(const [a,b] of pairs) await client.query("INSERT INTO tournament_rounds(tournament_id,round_number,white_player,black_player) VALUES($1,1,$2,$3)",[id,a.user_id,b.user_id]);
      if(bye){await client.query("INSERT INTO tournament_rounds(tournament_id,round_number,white_player,black_player,result) VALUES($1,1,$2,NULL,'1-0')",[id,bye.user_id]);await client.query("UPDATE tournament_entries SET score=score+1 WHERE tournament_id=$1 AND user_id=$2",[id,bye.user_id]);}
      return {status:200,round:1,pairings:pairs.length,bye:bye?.user_id||null};
    });
    res.status(result.status||200).json(result);
  } catch(error){console.error('Tournament start failed:',error.message);res.status(503).json({error:'Could not start this tournament.'});}
});
app.post('/api/tournaments/:id/admin/results', requireAuth, requireTournamentAdmin, async (req,res) => {
  const id=req.params.id, roundId=req.body?.roundId, result=req.body?.result;
  if(!validUuid(id)||!validUuid(roundId)||!['1-0','0-1','1/2-1/2'].includes(result)) return res.status(400).json({error:'Provide a valid pairing and result.'});
  try {
    const outcome=await withTransaction(async client=>{
      const tournament=await client.query("SELECT format FROM tournaments WHERE id=$1 FOR UPDATE",[id]);
      if(!tournament.rowCount) return false;
      if(tournament.rows[0].format==='knockout' && result==='1/2-1/2') return 'knockout_draw';
      const updated=await client.query("UPDATE tournament_rounds SET result=$1 WHERE id=$2 AND tournament_id=$3 AND result='*' AND black_player IS NOT NULL RETURNING white_player,black_player",[result,roundId,id]);
      if(!updated.rowCount) return false;
      const {white_player,black_player}=updated.rows[0];
      if(result==='1-0') await client.query("UPDATE tournament_entries SET score=score+1 WHERE tournament_id=$1 AND user_id=$2",[id,white_player]);
      else if(result==='0-1') await client.query("UPDATE tournament_entries SET score=score+1 WHERE tournament_id=$1 AND user_id=$2",[id,black_player]);
      else await client.query("UPDATE tournament_entries SET score=score+0.5 WHERE tournament_id=$1 AND user_id=ANY($2::uuid[])",[id,[white_player,black_player]]);
      return true;
    });
    if(outcome==='knockout_draw') return res.status(409).json({error:'Knockout draws require a decisive tiebreak result before advancing.'});
    if(!outcome) return res.status(409).json({error:'Pairing not found or result already recorded.'});
    res.json({saved:true});
  } catch(error){console.error('Tournament result failed:',error.message);res.status(503).json({error:'Could not save tournament result.'});}
});
app.post('/api/tournaments/:id/admin/next-round', requireAuth, requireTournamentAdmin, async (req,res) => {
  const id=req.params.id;
  if(!validUuid(id)) return res.status(400).json({error:'A valid tournament ID is required.'});
  try {
    const outcome=await withTransaction(async client=>{
      const tournament=(await client.query("SELECT id,format,status FROM tournaments WHERE id=$1 FOR UPDATE",[id])).rows[0];
      if(!tournament) return {status:404,error:'Tournament not found.'};
      if(tournament.status!=='live') return {status:409,error:'Tournament is not live.'};
      const latest=await client.query("SELECT COALESCE(MAX(round_number),0)::int AS round FROM tournament_rounds WHERE tournament_id=$1",[id]);
      const current=latest.rows[0].round;
      const pending=await client.query("SELECT 1 FROM tournament_rounds WHERE tournament_id=$1 AND round_number=$2 AND result='*' LIMIT 1",[id,current]);
      if(pending.rowCount) return {status:409,error:'Record every result in the current round first.'};
      let players=(await client.query("SELECT user_id,seed,score FROM tournament_entries WHERE tournament_id=$1 ORDER BY score DESC,seed NULLS LAST,registered_at,user_id",[id])).rows;
      if(tournament.format==='knockout' && current>0){
        const winners=await client.query(`SELECT CASE WHEN result='1-0' THEN white_player ELSE black_player END AS user_id
          FROM tournament_rounds WHERE tournament_id=$1 AND round_number=$2 AND black_player IS NOT NULL
          UNION ALL SELECT white_player FROM tournament_rounds WHERE tournament_id=$1 AND round_number=$2 AND black_player IS NULL`,[id,current]);
        const ids=new Set(winners.rows.map(x=>x.user_id));
        players=players.filter(p=>ids.has(p.user_id));
        if(players.length<=1){await client.query("UPDATE tournaments SET status='completed' WHERE id=$1",[id]);return {status:200,completed:true};}
      }
      const played=await client.query("SELECT white_player,black_player FROM tournament_rounds WHERE tournament_id=$1 AND black_player IS NOT NULL",[id]);
      const playedPairs=new Set(played.rows.map(p=>[p.white_player,p.black_player].sort().join(':')));
      const {pairs,bye}=makePairings(players,playedPairs,tournament.format);
      if(!pairs.length){await client.query("UPDATE tournaments SET status='completed' WHERE id=$1",[id]);return {status:200,completed:true};}
      const next=current+1;
      for(const [a,b] of pairs) await client.query("INSERT INTO tournament_rounds(tournament_id,round_number,white_player,black_player) VALUES($1,$2,$3,$4)",[id,next,a.user_id,b.user_id]);
      if(bye){await client.query("INSERT INTO tournament_rounds(tournament_id,round_number,white_player,black_player,result) VALUES($1,$2,$3,NULL,'1-0')",[id,next,bye.user_id]);await client.query("UPDATE tournament_entries SET score=score+1 WHERE tournament_id=$1 AND user_id=$2",[id,bye.user_id]);}
      return {status:200,round:next,pairings:pairs.length,bye:bye?.user_id||null};
    });
    res.status(outcome.status||200).json(outcome);
  } catch(error){console.error('Tournament next round failed:',error.message);res.status(503).json({error:'Could not generate the next round.'});}
});

app.get('/api/tournaments/:id/standings', async (req,res) => {
  if(!validUuid(req.params.id)) return res.status(400).json({error:'A valid tournament ID is required.'});
  try {
    const result=await query(`SELECT e.user_id,u.display_name,u.username,e.seed,e.score,
      COUNT(r.id)::int AS games_played,
      COUNT(r.id) FILTER (WHERE r.result='1-0' AND r.white_player=e.user_id OR r.result='0-1' AND r.black_player=e.user_id)::int AS wins
      FROM tournament_entries e JOIN users u ON u.id=e.user_id
      LEFT JOIN tournament_rounds r ON r.tournament_id=e.tournament_id AND (r.white_player=e.user_id OR r.black_player=e.user_id)
      WHERE e.tournament_id=$1 GROUP BY e.user_id,u.display_name,u.username,e.seed,e.score
      ORDER BY e.score DESC,e.seed NULLS LAST,u.display_name`,[req.params.id]);
    res.json({standings:result.rows});
  } catch {res.status(503).json({error:'Tournament standings are unavailable.'});}
});
app.get('/api/tournaments/:id/rounds', async (req,res) => {
  if(!validUuid(req.params.id)) return res.status(400).json({error:'A valid tournament ID is required.'});
  try {
    const result=await query(`SELECT r.id,r.round_number,r.result,r.game_id,
      w.display_name AS white_name,b.display_name AS black_name
      FROM tournament_rounds r LEFT JOIN users w ON w.id=r.white_player
      LEFT JOIN users b ON b.id=r.black_player WHERE r.tournament_id=$1
      ORDER BY r.round_number,r.id`,[req.params.id]);
    res.json({rounds:result.rows});
  } catch {res.status(503).json({error:'Tournament rounds are unavailable.'});}
});

app.get('/api/schools/leaderboard', async (_req, res) => {
  try {
    const result = await query(
      `SELECT s.id, s.name, s.region, COUNT(DISTINCT sm.user_id)::int AS members,
       COALESCE(ROUND(AVG(r.rating))::int, 0) AS average_rating,
       COUNT(DISTINCT g.id)::int AS recorded_games
       FROM schools s
       LEFT JOIN school_members sm ON sm.school_id = s.id
       LEFT JOIN player_ratings r ON r.user_id = sm.user_id AND r.time_control = 'rapid'
       LEFT JOIN games g ON g.white_player = sm.user_id OR g.black_player = sm.user_id
       GROUP BY s.id ORDER BY average_rating DESC, members DESC LIMIT 50`
    );
    res.json({ schools: result.rows });
  } catch { res.status(503).json({ error: 'School standings are not available until the database is connected.' }); }
});

app.get('/api/tournaments', async (_req, res) => {
  try {
    const result = await query(
      `SELECT t.id, t.name, t.description, t.format, t.time_control, t.status, t.starts_at,
       COUNT(e.user_id)::int AS participants
       FROM tournaments t LEFT JOIN tournament_entries e ON e.tournament_id = t.id
       WHERE t.status <> 'draft'
       GROUP BY t.id ORDER BY t.starts_at NULLS LAST, t.created_at DESC LIMIT 50`
    );
    res.json({ tournaments: result.rows });
  } catch { res.status(503).json({ error: 'Tournament listings are not available until the database is connected.' }); }
});

const server = http.createServer(app);
const io = new Server(server, {
  cors: { origin: allowedOrigins, methods: ['GET', 'POST'] },
  pingInterval: 25000,
  pingTimeout: 20000,
  maxHttpBufferSize: 1e5,
});

io.use((socket, next) => {
  const token = socket.handshake.auth?.token;
  if (!token || !process.env.JWT_SECRET) return next(new Error('Sign in is required for online play.'));
  try {
    const session = jwt.verify(token, process.env.JWT_SECRET, { issuer: 'akwaaba-chess' });
    socket.data.playerId = session.sub;
    socket.data.playerName = safeName(session.name);
    next();
  } catch { next(new Error('Your session has expired. Please sign in again.')); }
});

const rooms = new Map();
const queue = [];
const reconnectTimers = new Map();
const voiceOptIns = new Set();
const pendingChallenges = new Map();
const RECONNECT_GRACE_MS = 60_000;
const CONTROL_MS = { bullet: 60000, blitz: 300000, rapid: 600000, classical: 1800000 };
const makeCode = () => crypto.randomBytes(3).toString('hex').toUpperCase();
const snapshot = room => ({
  code: room.code,
  fen: room.game.fen(),
  turn: room.game.turn(),
  pgn: room.game.pgn(),
  status: room.game.isGameOver() ? (room.game.isCheckmate() ? 'checkmate' : 'draw') : (room.gameResult ? 'finished' : 'playing'),
  clocks: room.clocks ? { w: Math.max(0, room.clocks.w - (room.activeClock === 'w' ? Date.now() - room.clockStartedAt : 0)), b: Math.max(0, room.clocks.b - (room.activeClock === 'b' ? Date.now() - room.clockStartedAt : 0)) } : null,
  players: [...room.players.entries()].map(([id, player]) => ({ id, name: player.name, color: player.color, connected: io.sockets.sockets.has(id) })),
  spectators: room.spectators?.size || 0,
});

function safeName(value) {
  return String(value || 'Player').replace(/[<>\u0000-\u001f]/g, '').trim().slice(0, 24) || 'Player';
}
function createRoom(socket, name) {
  let code = makeCode();
  while (rooms.has(code)) code = makeCode();
  const room = { code, game: new Chess(), players: new Map(), createdAt: Date.now(), gameId: null, timeControl: 'rapid', clocks: { w: 600000, b: 600000 }, activeClock: null, clockStartedAt: 0, clockTimer: null, gameResult: null, persistenceStarted: false, spectators: new Set() };
  room.players.set(socket.id, { name: safeName(name), color: 'w', playerId: socket.data.playerId, connected: true });
  rooms.set(code, room);
  socket.join(code);
  return room;
}
function sendState(room) { io.to(room.code).emit('game_state', snapshot(room)); }
function stopClock(room) {
  if (room.activeClock) room.clocks[room.activeClock] = Math.max(0, room.clocks[room.activeClock] - (Date.now() - room.clockStartedAt));
  room.activeClock = null; room.clockStartedAt = 0;
  if (room.clockTimer) clearInterval(room.clockTimer); room.clockTimer = null;
}
function startClock(room) {
  if (room.players.size !== 2 || room.gameResult || room.game.isGameOver()) return;
  room.activeClock = room.game.turn(); room.clockStartedAt = Date.now();
  if (room.clockTimer) clearInterval(room.clockTimer);
  room.clockTimer = setInterval(() => {
    const side = room.activeClock;
    if (!side) return;
    const remaining = room.clocks[side] - (Date.now() - room.clockStartedAt);
    if (remaining <= 0) {
      room.clocks[side] = 0; room.gameResult = side === 'w' ? '0-1' : '1-0'; stopClock(room);
      if (room.gameId) persistRoomFinish(room, room.gameResult).catch(error => console.error('Timeout persistence failed:', error.message));
      io.to(room.code).emit('game_finished', { result: room.gameResult, reason: 'timeout' });
    }
    sendState(room);
  }, 500);
}

async function persistRoomStart(room) {
  if (room.persistenceStarted || room.players.size !== 2) return;
  room.persistenceStarted = true;
  const white = [...room.players.values()].find(player => player.color === 'w');
  const black = [...room.players.values()].find(player => player.color === 'b');
  try {
    const result = await query(
      `INSERT INTO games (white_player, black_player, time_control)
       VALUES ($1, $2, $3) RETURNING id`,
      [white.playerId, black.playerId, room.timeControl]
    );
    room.gameId = result.rows[0].id;
  } catch (error) {
    room.persistenceStarted = false;
    console.error('Could not persist game start:', error.message);
  }
}

async function persistRoomFinish(room, forcedResult = null) {
  if (!room.gameId || room.persistenceFinished) return;
  const result = forcedResult || (room.game.isCheckmate() ? (room.game.turn() === 'w' ? '0-1' : '1-0') : '1/2-1/2');
  room.persistenceFinished = true;
  try {
    await query(`WITH finished AS (
      UPDATE games SET result=$1, pgn=$2, final_fen=$3, finished_at=NOW()
      WHERE id=$4 AND finished_at IS NULL RETURNING white_player, black_player, time_control
    ), pair AS (
      SELECT f.white_player, f.black_player, f.time_control,
        MAX(r.rating) FILTER (WHERE r.user_id=f.white_player) AS wr,
        MAX(r.rating) FILTER (WHERE r.user_id=f.black_player) AS br
      FROM finished f JOIN player_ratings r ON r.user_id IN (f.white_player,f.black_player) AND r.time_control=f.time_control
      GROUP BY f.white_player,f.black_player,f.time_control
    ), delta AS (
      SELECT *, round(32 * ((CASE WHEN $1='1-0' THEN 1.0 WHEN $1='0-1' THEN 0.0 ELSE 0.5 END)
        - 1.0/(1.0+power(10.0,(br-wr)::numeric/400.0))))::int AS wd FROM pair
    ), updated AS (
      UPDATE player_ratings r SET
        rating=GREATEST(100,LEAST(4000,r.rating+CASE WHEN r.user_id=d.white_player THEN d.wd ELSE -d.wd END)),
        games_played=r.games_played+1,
        wins=r.wins+CASE WHEN (r.user_id=d.white_player AND $1='1-0') OR (r.user_id=d.black_player AND $1='0-1') THEN 1 ELSE 0 END,
        losses=r.losses+CASE WHEN (r.user_id=d.white_player AND $1='0-1') OR (r.user_id=d.black_player AND $1='1-0') THEN 1 ELSE 0 END,
        draws=r.draws+CASE WHEN $1='1/2-1/2' THEN 1 ELSE 0 END, updated_at=NOW()
      FROM delta d WHERE r.user_id IN (d.white_player,d.black_player) AND r.time_control=d.time_control RETURNING r.user_id
    ) SELECT COUNT(*)::int AS rated_players FROM updated`,
    [result, room.game.pgn(), room.game.fen(), room.gameId]);
  } catch (error) { room.persistenceFinished=false; console.error('Could not persist rated game result:',error.message); }
}
io.on('connection', socket => {
  socket.emit('server_ready', { socketId: socket.id });


  socket.on('challenge_player', async (payload = {}, reply = () => {}) => {
    const targetId=String(payload.playerId||'');
    const control=String(payload.timeControl||'rapid');
    if(!validUuid(targetId)||targetId===socket.data.playerId||!Object.hasOwn(CONTROL_MS,control)) return reply({ok:false,error:'Invalid challenge details.'});
    try {
      const relation=await query(`SELECT 1 FROM friendships f
        WHERE f.status='accepted' AND ((f.requester_id=$1 AND f.addressee_id=$2) OR (f.requester_id=$2 AND f.addressee_id=$1))
        AND NOT EXISTS (SELECT 1 FROM player_blocks b WHERE (b.blocker_id=$1 AND b.blocked_id=$2) OR (b.blocker_id=$2 AND b.blocked_id=$1))`,
        [socket.data.playerId,targetId]);
      if(!relation.rowCount) return reply({ok:false,error:'Direct challenges are available to accepted friends only.'});
      const target=[...io.sockets.sockets.values()].find(s=>s.data.playerId===targetId);
      if(!target) return reply({ok:false,error:'Your friend is not online right now.'});
      const id=crypto.randomBytes(12).toString('hex');
      pendingChallenges.set(id,{fromSocketId:socket.id,toSocketId:target.id,timeControl:control,createdAt:Date.now()});
      target.emit('challenge_received',{id,from:socket.data.playerName,timeControl:control});
      reply({ok:true,challengeId:id});
    } catch { reply({ok:false,error:'Could not send challenge.'}); }
  });
  socket.on('respond_challenge', async (payload = {}, reply = () => {}) => {
    const id=String(payload.challengeId||''), challenge=pendingChallenges.get(id);
    if(!challenge||challenge.toSocketId!==socket.id) return reply({ok:false,error:'Challenge expired or unavailable.'});
    pendingChallenges.delete(id);
    if(payload.accept!==true) {io.to(challenge.fromSocketId).emit('challenge_declined');return reply({ok:true,accepted:false});}
    const inviter=io.sockets.sockets.get(challenge.fromSocketId);
    if(!inviter) return reply({ok:false,error:'Challenger disconnected.'});
    const room=createRoom(inviter,inviter.data.playerName);
    room.timeControl=challenge.timeControl;
    room.clocks={w:CONTROL_MS[room.timeControl],b:CONTROL_MS[room.timeControl]};
    room.players.set(socket.id,{name:socket.data.playerName,color:'b',playerId:socket.data.playerId,connected:true});
    socket.join(room.code);
    await persistRoomStart(room);startClock(room);sendState(room);
    reply({ok:true,room:snapshot(room),color:'b'});
    inviter.emit('match_found',{room:snapshot(room),color:'w'});
  });
  socket.on('join_spectator', (payload = {}, reply = () => {}) => {
    const code=String(payload.code||'').trim().toUpperCase();
    const room=rooms.get(code);
    if(!room) return reply({ok:false,error:'Game not found.'});
    if(room.players.has(socket.id)) return reply({ok:false,error:'Players cannot join their own game as spectators.'});
    room.spectators.add(socket.id); socket.join(code);
    reply({ok:true,room:snapshot(room)});
  });
  socket.on('leave_spectator', (payload = {}) => {
    const room=rooms.get(String(payload.code||'').toUpperCase());
    if(room){room.spectators?.delete(socket.id);socket.leave(room.code);sendState(room);}
  });
  socket.on('voice_opt_in', (payload = {}, reply = () => {}) => {
    const room=rooms.get(String(payload.code||'').toUpperCase());
    if(!room||!room.players.has(socket.id)||room.players.size!==2) return reply({ok:false,error:'Voice is only available to players in a live two-player game.'});
    if(payload.enabled===true) voiceOptIns.add(socket.id); else voiceOptIns.delete(socket.id);
    const peer=[...room.players.keys()].find(id=>id!==socket.id);
    if(payload.enabled===true && peer && voiceOptIns.has(peer)) io.to(room.code).emit('voice_ready',{ready:true});
    if(payload.enabled!==true) io.to(room.code).emit('voice_ready',{ready:false});
    reply({ok:true,enabled:voiceOptIns.has(socket.id)});
  });
  socket.on('voice_signal', (payload = {}) => {
    const room=rooms.get(String(payload.code||'').toUpperCase());
    if(!room||!room.players.has(socket.id)||!voiceOptIns.has(socket.id)) return;
    const peer=[...room.players.keys()].find(id=>id!==socket.id);
    if(peer&&voiceOptIns.has(peer)&&['offer','answer','candidate'].includes(payload.kind))
      io.to(peer).emit('voice_signal',{kind:payload.kind,data:payload.data});
  });
  socket.on('create_game', (payload = {}, reply = () => {}) => {
    if (rooms.size >= 5000) return reply({ ok: false, error: 'The game service is busy. Try again shortly.' });
    const room = createRoom(socket, socket.data.playerName);
    const timeControl = String(payload.timeControl || 'rapid').toLowerCase();
    room.timeControl = ['bullet', 'blitz', 'rapid', 'classical'].includes(timeControl) ? timeControl : 'rapid';
    room.clocks = { w: CONTROL_MS[room.timeControl], b: CONTROL_MS[room.timeControl] };
    reply({ ok: true, room: snapshot(room), color: 'w' });
  });
  socket.on('join_game', async (payload = {}, reply = () => {}) => {
    const code = String(payload.code || '').trim().toUpperCase();
    const room = rooms.get(code);
    if (!room) return reply({ ok: false, error: 'Game not found.' });
    if (room.players.size >= 2) return reply({ ok: false, error: 'This game already has two players.' });
    const color = room.players.size === 0 ? 'w' : 'b';
    room.players.set(socket.id, { name: socket.data.playerName, color, playerId: socket.data.playerId, connected: true });
    socket.join(code);
    await persistRoomStart(room);
    startClock(room);
    sendState(room);
    reply({ ok: true, room: snapshot(room), color });
  });
  socket.on('find_match', async (payload = {}, reply = () => {}) => {
    const waitingIndex = queue.findIndex(item => item.socketId !== socket.id && io.sockets.sockets.has(item.socketId));
    if (waitingIndex < 0) {
      if (!queue.some(item => item.socketId === socket.id)) queue.push({ socketId: socket.id, name: socket.data.playerName, timeControl: ['bullet','blitz','rapid','classical'].includes(String(payload.timeControl)) ? String(payload.timeControl) : 'rapid' });
      return reply({ ok: true, waiting: true });
    }
    const waiting = queue.splice(waitingIndex, 1)[0];
    const opponent = io.sockets.sockets.get(waiting.socketId);
    if (!opponent) return reply({ ok: false, error: 'Opponent disconnected. Try again.' });
    const room = createRoom(opponent, waiting.name);
    room.timeControl = waiting.timeControl || 'rapid';
    room.clocks = { w: CONTROL_MS[room.timeControl], b: CONTROL_MS[room.timeControl] };
    room.players.set(socket.id, { name: socket.data.playerName, color: 'b', playerId: socket.data.playerId, connected: true });
    socket.join(room.code);
    await persistRoomStart(room);
    startClock(room);
    sendState(room);
    reply({ ok: true, waiting: false, room: snapshot(room), color: 'b' });
    opponent.emit('match_found', { room: snapshot(room), color: 'w' });
  });
  socket.on('reconnect_game', (payload = {}, reply = () => {}) => {
    const code = String(payload.code || '').trim().toUpperCase();
    const room = rooms.get(code);
    if (!room) return reply({ ok: false, error: 'Game is no longer available.' });
    const entry = [...room.players.entries()].find(([, player]) => player.playerId === socket.data.playerId);
    if (!entry) return reply({ ok: false, error: 'This account is not a player in that game.' });
    const [oldSocketId, player] = entry;
    const timerKey = `${code}:${player.playerId}`;
    clearTimeout(reconnectTimers.get(timerKey));
    reconnectTimers.delete(timerKey);
    room.players.delete(oldSocketId);
    player.connected = true;
    room.players.set(socket.id, player);
    socket.join(code);
    sendState(room);
    reply({ ok: true, room: snapshot(room), color: player.color });
  });
  socket.on('make_move', async (payload = {}, reply = () => {}) => {
    const room = rooms.get(String(payload.code || '').toUpperCase());
    if (!room || !room.players.has(socket.id)) return reply({ ok: false, error: 'You are not a player in this game.' });
    const player = room.players.get(socket.id);
    if (player.color !== room.game.turn()) return reply({ ok: false, error: 'It is not your turn.' });
    if (room.game.isGameOver() || room.gameResult) return reply({ ok: false, error: 'This game has ended.' });
    try {
      stopClock(room);
      const move = room.game.move({ from: payload.from, to: payload.to, ...(payload.promotion ? { promotion: payload.promotion } : {}) });
      startClock(room);
      sendState(room);
      if (room.game.isGameOver()) await persistRoomFinish(room);
      reply({ ok: true, move, room: snapshot(room) });
    } catch { reply({ ok: false, error: 'Invalid or illegal move.' }); }
  });
  socket.on('offer_draw', (payload = {}, reply = () => {}) => {
    const room = rooms.get(String(payload.code || '').toUpperCase());
    if (!room || !room.players.has(socket.id) || room.game.isGameOver() || room.gameResult) return reply({ ok: false, error: 'This game is not available.' });
    room.drawOffer = socket.id;
    socket.to(room.code).emit('draw_offered', { by: room.players.get(socket.id).name });
    sendState(room); reply({ ok: true });
  });
  socket.on('respond_draw', async (payload = {}, reply = () => {}) => {
    const room = rooms.get(String(payload.code || '').toUpperCase());
    if (!room || !room.drawOffer || room.drawOffer === socket.id || !room.players.has(socket.id)) return reply({ ok: false, error: 'There is no draw offer to respond to.' });
    if (payload.accept === true) {
      stopClock(room);
      room.gameResult = '1/2-1/2'; room.gameOverReason = 'agreement';
      if (room.gameId) { try { await persistRoomFinish(room, '1/2-1/2'); } catch (error) { console.error('Could not save agreed draw:', error.message); } }
      room.drawOffer = null; sendState(room); io.to(room.code).emit('game_finished', { result: room.gameResult, reason: 'draw_agreed' });
    } else { room.drawOffer = null; sendState(room); io.to(room.code).emit('draw_declined'); }
    reply({ ok: true });
  });
  socket.on('resign', async (payload = {}, reply = () => {}) => {
    const room = rooms.get(String(payload.code || '').toUpperCase());
    if (!room || !room.players.has(socket.id) || room.game.isGameOver()) return reply({ ok: false, error: 'This game is not available.' });
    stopClock(room);
    const color = room.players.get(socket.id).color;
    room.gameResult = color === 'w' ? '0-1' : '1-0'; room.gameOverReason = 'resignation';
    if (room.gameId) { try { await persistRoomFinish(room, room.gameResult); } catch (error) { console.error('Could not save resignation:', error.message); } }
    sendState(room); io.to(room.code).emit('game_finished', { result: room.gameResult, reason: 'resignation' }); reply({ ok: true });
  });
  socket.on('cancel_matchmaking', reply => {
    const index = queue.findIndex(item => item.socketId === socket.id);
    if (index >= 0) queue.splice(index, 1);
    if (typeof reply === 'function') reply({ ok: true });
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
    voiceOptIns.delete(socket.id);
    for(const room of rooms.values()){if(room.spectators?.delete(socket.id)) sendState(room);}
    const queueIndex = queue.findIndex(item => item.socketId === socket.id);
    if (queueIndex >= 0) queue.splice(queueIndex, 1);
    for (const [code, room] of rooms) {
      const player = room.players.get(socket.id);
      if (!player) continue;
      player.connected = false;
      sendState(room);
      const timerKey = `${code}:${player.playerId}`;
      clearTimeout(reconnectTimers.get(timerKey));
      reconnectTimers.set(timerKey, setTimeout(() => {
        reconnectTimers.delete(timerKey);
        const current = [...room.players.entries()].find(([, item]) => item.playerId === player.playerId);
        if (current && !current[1].connected) {
          room.players.delete(current[0]);
          if (room.players.size === 0) rooms.delete(code);
          else sendState(room);
        }
      }, RECONNECT_GRACE_MS));
    }
  });
});

const port = Number(process.env.PORT || 3001);
if (require.main === module) server.listen(port, () => console.log(`Akwaaba Chess server listening on :${port}`));
module.exports = { app, server, io, rooms };
