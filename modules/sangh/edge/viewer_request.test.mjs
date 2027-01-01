// Run with `make test-edge`. CloudFront's own module is replaced by a stub.
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { test } from 'node:test';

const source = readFileSync(new URL('./viewer_request.js', import.meta.url), 'utf8')
  .replace("import cf from 'cloudfront';", '');

function load(get) {
  return new Function('cf', `${source}; return handler;`)({ kvs: () => ({ get }) });
}

const stored = load(async (key) => {
  assert.equal(key, 'ORIGIN_SECRET');
  return 'from-the-store';
});

const event = (uri, headers = {}) => ({ request: { uri, headers } });

test('adds the secret and keeps the rest of the request', async () => {
  const got = await stored(event('/me', { authorization: { value: 'Bearer x' } }));
  assert.equal(got.uri, '/me');
  assert.deepEqual(got.headers, {
    authorization: { value: 'Bearer x' },
    'x-origin-secret': { value: 'from-the-store' },
  });
});

test('replaces a secret sent by the caller, repeated headers included', async () => {
  const got = await stored(event('/me', {
    'x-origin-secret': { value: 'a', multiValue: [{ value: 'a' }, { value: 'b' }] },
  }));
  assert.deepEqual(got.headers['x-origin-secret'], { value: 'from-the-store' });
});

for (const uri of ['/internal', '/internal/health/deep', '//internal/events', '/Internal/x', '/%69nternal/x', '/internal%2Fx']) {
  test(`hides ${uri}`, async () => {
    assert.equal((await stored(event(uri))).statusCode, 404);
  });
}

for (const uri of ['/', '/internals', '/groups/internal', '/%zz']) {
  test(`passes ${uri}`, async () => {
    assert.equal((await stored(event(uri))).uri, uri);
  });
}

test('answers 503 while no secret is stored', async () => {
  const empty = load(async () => { throw new Error('KeyNotFound'); });
  assert.equal((await empty(event('/me'))).statusCode, 503);
});
