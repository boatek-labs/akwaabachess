const jwt = require('jsonwebtoken');
const { OAuth2Client } = require('google-auth-library');
const { query } = require('./db');

const googleClient = new OAuth2Client();
function createSession(user) {
  if (!process.env.JWT_SECRET || process.env.JWT_SECRET.length < 32) {
    throw new Error('JWT_SECRET must contain at least 32 characters.');
  }
  return jwt.sign({ sub: user.id, name: user.display_name }, process.env.JWT_SECRET, { expiresIn: '7d', issuer: 'akwaaba-chess' });
}
function requireAuth(req, res, next) {
  const token = (req.headers.authorization || '').replace(/^Bearer\s+/i, '');
  if (!token) return res.status(401).json({ error: 'Sign in to continue.' });
  try {
    req.auth = jwt.verify(token, process.env.JWT_SECRET, { issuer: 'akwaaba-chess' });
    next();
  } catch {
    return res.status(401).json({ error: 'Your session has expired. Please sign in again.' });
  }
}
async function googleSignIn(idToken) {
  if (!process.env.GOOGLE_CLIENT_ID) throw new Error('Google sign-in is not configured yet.');
  const ticket = await googleClient.verifyIdToken({ idToken, audience: process.env.GOOGLE_CLIENT_ID });
  const payload = ticket.getPayload();
  if (!payload || !payload.sub || !payload.email || !payload.email_verified) throw new Error('Google account could not be verified.');
  const name = String(payload.name || payload.given_name || 'Chess player').replace(/[<>\u0000-\u001f]/g, '').trim().slice(0, 40) || 'Chess player';
  const avatar = typeof payload.picture === 'string' && payload.picture.startsWith('https://') ? payload.picture : null;
  const result = await query(
    `INSERT INTO users (display_name, email, google_sub, avatar_url, country_code)
     VALUES ($1, $2, $3, $4, 'GH')
     ON CONFLICT (google_sub) DO UPDATE SET
       display_name = EXCLUDED.display_name,
       email = EXCLUDED.email,
       avatar_url = COALESCE(EXCLUDED.avatar_url, users.avatar_url)
     RETURNING id, display_name, username, email, avatar_url, country_code, created_at`,
    [name, payload.email.toLowerCase(), payload.sub, avatar]
  );
  const user = result.rows[0];
  await query(`INSERT INTO player_ratings (user_id, time_control)
    SELECT $1, controls.value FROM unnest(ARRAY['bullet','blitz','rapid','classical']) AS controls(value)
    ON CONFLICT (user_id, time_control) DO NOTHING`, [user.id]);
  return { user, token: createSession(user) };
}
module.exports = { requireAuth, googleSignIn };
