import assert from 'node:assert/strict';
import { generateKeyPairSync, verify } from 'node:crypto';
import { afterEach, beforeEach, test } from 'node:test';
import { deleteAccount, linkProvider } from '../functions/_shared/handlers.ts';
import { appleClientSecret } from '../functions/_shared/providers.ts';

const { publicKey, privateKey } = generateKeyPairSync('ec', { namedCurve: 'P-256' });
const pem = privateKey.export({ type: 'pkcs8', format: 'pem' });
const originalFetch = globalThis.fetch;
const originalError = console.error;
let env, calls, replies, logs;

const json = (status, body) => () => Response.json(body, { status });
const user = (...providers) =>
  json(200, { id: 'uid-1', identities: providers.map((provider) => ({ provider })) });
const post = (body, headers = { Authorization: 'Bearer user-jwt' }) =>
  new Request('https://x.test', { method: 'POST', headers, body: JSON.stringify(body ?? {}) });
const read = (name) => env[name];
const called = (part) => calls.filter((call) => call.url.includes(part));

beforeEach(() => {
  env = {
    SUPABASE_URL: 'https://p.test',
    SUPABASE_SERVICE_ROLE_KEY: 'service-jwt',
    NAVER_CLIENT_SECRET: 'naver-secret',
    APPLE_KEY_ID: 'KEY123',
    APPLE_PRIVATE_KEY: pem,
  };
  calls = [];
  logs = [];
  replies = {
    '/auth/v1/user': user('custom:naver', 'apple'),
    '/rpc/get_provider_tokens': json(200, [
      { provider: 'apple', token: 'apple-refresh' },
      { provider: 'naver', token: 'naver-refresh' },
    ]),
    '/rpc/save_provider_token': () => new Response(null, { status: 204 }),
    '/rpc/delete_my_account': () => new Response(null, { status: 204 }),
    'nid.naver.com/oauth2/revoke': () => new Response(null, { status: 200 }),
    'appleid.apple.com/auth/revoke': () => new Response(null, { status: 200 }),
    'appleid.apple.com/auth/token': json(200, { refresh_token: 'apple-refresh' }),
  };
  globalThis.fetch = async (url, init = {}) => {
    calls.push({ url: String(url), headers: init.headers, body: String(init.body ?? '') });
    const key = Object.keys(replies).find((part) => String(url).includes(part));
    if (!key) throw new Error('예상하지 못한 요청: ' + url);
    return replies[key]();
  };
  console.error = (...args) => logs.push(args.join(' '));
});
afterEach(() => {
  globalThis.fetch = originalFetch;
  console.error = originalError;
});

test('탈퇴하면 두 연결을 모두 끊은 다음 본인 권한으로 계정을 지운다', async () => {
  const response = await deleteAccount(post(), read);
  assert.deepEqual(await response.json(), {
    deleted: true, revoked: ['apple', 'naver'], failed: [],
  });
  const naver = new URLSearchParams(called('naver.com')[0].body);
  assert.equal(naver.get('token'), 'naver-refresh');
  assert.equal(naver.get('client_secret'), 'naver-secret');
  assert.equal(new URLSearchParams(called('apple.com')[0].body).get('token'), 'apple-refresh');
  assert.ok(calls.at(-1).url.endsWith('/rpc/delete_my_account'));
  assert.equal(calls.at(-1).headers.Authorization, 'Bearer user-jwt');
});

test('제공자 장애면 계정을 남겨 두고 다시 시도하게 한다', async () => {
  for (const broken of [json(503, { error: 'temporarily_unavailable' }), () => { throw new TypeError('network'); }]) {
    calls = [];
    replies['nid.naver.com/oauth2/revoke'] = broken;
    assert.equal((await deleteAccount(post(), read)).status, 503);
    assert.equal(called('delete_my_account').length, 0);
  }
});

test('비밀키가 없거나 틀리면 기록을 남기고 탈퇴는 끝낸다', async () => {
  delete env.APPLE_PRIVATE_KEY;
  replies['nid.naver.com/oauth2/revoke'] = json(401, { error: 'invalid_client' });
  const response = await deleteAccount(post(), read);
  assert.deepEqual(await response.json(), {
    deleted: true, revoked: [], failed: ['apple', 'naver'],
  });
  assert.equal(called('delete_my_account').length, 1);
  assert.match(logs.join('\n'), /APPLE_PRIVATE_KEY 미설정/);
  assert.match(logs.join('\n'), /naver: 401 invalid_client/);
  assert.doesNotMatch(logs.join('\n'), /naver-secret|naver-refresh|apple-refresh/);
});

test('이미 지워진 계정의 재요청은 성공으로 답한다', async () => {
  replies['/auth/v1/user'] = json(403, { error_code: 'user_not_found' });
  assert.equal((await (await deleteAccount(post(), read)).json()).deleted, true);
  assert.equal(calls.length, 1);
});

test('로그인하지 않은 요청은 거부한다', async () => {
  for (const handler of [deleteAccount, linkProvider]) {
    assert.equal((await handler(post({}, {}), read)).status, 401);
    assert.equal(calls.length, 0);
    replies['/auth/v1/user'] = json(403, { error_code: 'bad_jwt' });
    assert.equal((await handler(post(), read)).status, 401);
    assert.equal(calls.length, 1);
    calls = [];
  }
});

test('네이버는 받은 토큰을, 애플은 코드를 바꾼 토큰을 보관한다', async () => {
  await linkProvider(post({ provider: 'naver', credential: 'naver-refresh' }), read);
  await linkProvider(post({ provider: 'apple', credential: 'one-time-code' }), read);
  assert.deepEqual(called('save_provider_token').map((call) => JSON.parse(call.body)), [
    { p_uid: 'uid-1', p_provider: 'naver', p_token: 'naver-refresh' },
    { p_uid: 'uid-1', p_provider: 'apple', p_token: 'apple-refresh' },
  ]);
  assert.equal(called('save_provider_token')[0].headers.Authorization, 'Bearer service-jwt');
  assert.equal(new URLSearchParams(called('auth/token')[0].body).get('code'), 'one-time-code');
});

test('형식이 틀리거나 연결하지 않은 제공자는 보관하지 않는다', async () => {
  for (const body of [{}, { provider: 'google', credential: 'x' }, { provider: 'naver' }]) {
    assert.equal((await linkProvider(post(body), read)).status, 400);
  }
  replies['/auth/v1/user'] = user('apple');
  const naver = post({ provider: 'naver', credential: 'x' });
  assert.equal((await linkProvider(naver, read)).status, 403);
  assert.equal(called('save_provider_token').length, 0);
});

test('애플 client_secret은 규격에 맞게 서명하고 줄바꿈이 깨진 키도 읽는다', async () => {
  for (const key of [pem, pem.replaceAll('\n', '\\n'), pem.replaceAll('\n', ' ')]) {
    env.APPLE_PRIVATE_KEY = key;
    const [head, body, signature] = (await appleClientSecret(read, 1_000_000)).split('.');
    const decode = (part) => JSON.parse(Buffer.from(part, 'base64url'));
    assert.deepEqual(decode(head), { alg: 'ES256', kid: 'KEY123' });
    assert.deepEqual(decode(body), {
      iss: 'Q4E6NKD9VN', iat: 1000, exp: 1300,
      aud: 'https://appleid.apple.com', sub: 'com.beomseok.moldo',
    });
    assert.ok(verify('sha256', Buffer.from(head + '.' + body),
      { key: publicKey, dsaEncoding: 'ieee-p1363' }, Buffer.from(signature, 'base64url')));
  }
});
