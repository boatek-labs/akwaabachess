const test = require('node:test');
const assert = require('node:assert/strict');
const { app } = require('../src/index');

test('health endpoint reports service status', async () => {
  const server = app.listen(0);
  try {
    const address = server.address();
    const response = await fetch(`http://127.0.0.1:${address.port}/health`);
    assert.equal(response.status, 200);
    const body = await response.json();
    assert.equal(body.ok, true);
    assert.equal(body.service, 'akwaaba-chess');
  } finally {
    server.close();
  }
});