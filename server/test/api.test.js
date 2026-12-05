const test = require('node:test');
const assert = require('node:assert/strict');
const { app } = require('../src/index');

async function withServer(run) {
  const server = app.listen(0);
  try { await run(`http://127.0.0.1:${server.address().port}`); }
  finally { await new Promise(resolve => server.close(resolve)); }
}

test('Google sign-in rejects missing credentials', async () => {
  await withServer(async base => {
    const response = await fetch(base + '/api/auth/google', {
      method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify({})
    });
    assert.equal(response.status, 400);
    assert.match((await response.json()).error, /credential/i);
  });
});

test('private player endpoint requires a session', async () => {
  await withServer(async base => {
    const response = await fetch(base + '/api/me');
    assert.equal(response.status, 401);
  });
});

test('leaderboard validates time control', async () => {
  await withServer(async base => {
    const response = await fetch(base + '/api/leaderboard?timeControl=unlimited');
    assert.equal(response.status, 400);
  });
});

test('readiness reports missing database configuration', async () => {
  const previous = process.env.DATABASE_URL;
  delete process.env.DATABASE_URL;
  await withServer(async base => {
    const response = await fetch(base + '/ready');
    assert.equal(response.status, 503);
  });
  if (previous !== undefined) process.env.DATABASE_URL = previous;
});

test('player search requires a useful search term', async () => {
  await withServer(async base => {
    const response = await fetch(base + '/api/players/search?q=a');
    assert.equal(response.status, 400);
  });
});

test('public player profile validates its identifier', async () => {
  await withServer(async base => {
    const response = await fetch(base + '/api/players/not-a-uuid');
    assert.equal(response.status, 400);
  });
});

test('friend list requires authentication', async () => {
  await withServer(async base => {
    const response = await fetch(base + '/api/friends');
    assert.equal(response.status, 401);
  });
});

test('friend requests reject malformed player IDs', async () => {
  await withServer(async base => {
    const response = await fetch(base + '/api/friends/not-a-uuid/request', {
      method: 'POST', headers: { 'content-type': 'application/json' }, body: '{}'
    });
    assert.equal(response.status, 401);
  });
});

test('reports require authentication', async () => {
  await withServer(async base => {
    const response = await fetch(base + '/api/reports', {
      method: 'POST', headers: { 'content-type': 'application/json' }, body: '{}'
    });
    assert.equal(response.status, 401);
  });
});

test('tournament standings validate tournament IDs', async () => {
  await withServer(async base => {
    const response = await fetch(base + '/api/tournaments/not-a-uuid/standings');
    assert.equal(response.status, 400);
  });
});
