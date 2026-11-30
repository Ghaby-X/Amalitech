import { after, before, describe, test } from 'node:test';
import assert from 'node:assert/strict';

import { createApp } from '../src/app.js';

describe('fincorp-ledger', () => {
  let server;
  let baseUrl;

  before(async () => {
    server = createApp().listen(0);
    await new Promise((resolve) => server.once('listening', resolve));
    baseUrl = `http://127.0.0.1:${server.address().port}`;
  });

  after(() => server.close());

  test('GET /health reports ok', async () => {
    const res = await fetch(`${baseUrl}/health`);
    assert.equal(res.status, 200);
    assert.deepEqual(await res.json(), { status: 'ok' });
  });

  test('GET /api/accounts lists accounts', async () => {
    const res = await fetch(`${baseUrl}/api/accounts`);
    assert.equal(res.status, 200);
    const accounts = await res.json();
    assert.ok(accounts.length > 0);
    assert.ok(accounts.every((a) => a.id && a.currency));
  });

  test('GET /api/accounts/:id returns one account', async () => {
    const res = await fetch(`${baseUrl}/api/accounts/ACC-1001`);
    assert.equal(res.status, 200);
    assert.equal((await res.json()).owner, 'Treasury');
  });

  test('GET /api/accounts/:id 404s for unknown ids', async () => {
    const res = await fetch(`${baseUrl}/api/accounts/NOPE`);
    assert.equal(res.status, 404);
  });

  test('does not advertise the framework', async () => {
    const res = await fetch(`${baseUrl}/health`);
    assert.equal(res.headers.get('x-powered-by'), null);
  });
});
