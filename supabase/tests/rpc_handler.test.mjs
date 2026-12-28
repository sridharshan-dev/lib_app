import test from 'node:test';
import assert from 'node:assert/strict';
import { rpcHandler } from '../functions/_shared/rpc_handler.ts';

const handler = (reply, calls = []) => rpcHandler('sync_pull', (b) => ({ p_school_id: b.school_id }), {
  supabaseUrl: 'http://db', anonKey: 'anon',
  fetch: async (url, init) => { calls.push({ url, init }); return reply; },
});
const post = (body = '{"school_id":"s"}', headers = { Authorization: 'Bearer firebase' }) =>
  new Request('http://x', { method: 'POST', headers, body });
const reply = (status, body) => new Response(JSON.stringify(body), { status });

test('forwards the caller’s own token and returns the result', async () => {
  const calls = [];
  const res = await handler(reply(200, { has_more: false }), calls)(post());
  assert.equal(res.status, 200);
  assert.deepEqual(await res.json(), { has_more: false });
  assert.equal(calls[0].url, 'http://db/rest/v1/rpc/sync_pull');
  assert.equal(calls[0].init.headers.Authorization, 'Bearer firebase');
  assert.deepEqual(JSON.parse(calls[0].init.body), { p_school_id: 's' });
});

for (const [name, req, res, status, code] of [
  ['no token', post('{}', {}), null, 401, 'UNAUTHENTICATED'],
  ['bad JSON', post('{'), null, 400, 'VALIDATION_ERROR'],
  ['JSON list', post('[]'), null, 400, 'VALIDATION_ERROR'],
  ['GET', new Request('http://x'), null, 405, 'VALIDATION_ERROR'],
  ['RPC refusal', post(), reply(403, { code: 'PT403', message: 'FORBIDDEN_SCHOOL', details: 'd' }), 403, 'FORBIDDEN_SCHOOL'],
  ['expired token', post(), reply(401, { code: 'PGRST303', message: 'JWT expired' }), 401, 'UNAUTHENTICATED'],
  ['invalid uuid', post(), reply(400, { code: '22P02', message: 'invalid input' }), 400, 'VALIDATION_ERROR'],
  ['database error', post(), reply(500, { code: 'XX000', message: 'secret detail' }), 500, 'SERVER_ERROR'],
]) {
  test(`error: ${name}`, async () => {
    const out = await handler(res)(req);
    const body = await out.json();
    assert.equal(out.status, status);
    assert.equal(body.error_code, code);
    assert.ok(!body.message.includes('secret'));
  });
}
