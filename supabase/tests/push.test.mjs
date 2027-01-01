import assert from 'node:assert/strict';
import { generateKeyPairSync, verify } from 'node:crypto';
import { afterEach, beforeEach, test } from 'node:test';
import { sendPush } from '../functions/_shared/handlers.ts';
import { openDatabase } from './database.mjs';

const A = '00000000-0000-4000-8000-00000000000a';
const B = '00000000-0000-4000-8000-00000000000b';
const C = '00000000-0000-4000-8000-00000000000c';
const all = ['join_request', 'join_approved'];
const { db, as, rpc, admin } = await openDatabase();
const { publicKey, privateKey } = generateKeyPairSync('rsa', { modulusLength: 2048 });
const account = {
  client_email: 'push@moldo.test',
  project_id: 'moldo-test',
  private_key: privateKey.export({ type: 'pkcs8', format: 'pem' }),
};
const originalFetch = globalThis.fetch;
const originalError = console.error;
let env, messages, refusals, logs;

const server = (fn, args = {}) => db.transaction(async (tx) => {
  await tx.exec('set local role service_role');
  const keys = Object.keys(args);
  const list = keys.map((k, i) => k + ' => $' + (i + 1)).join(', ');
  return (await tx.query('select public.' + fn + '(' + list + ') as r', Object.values(args))).rows[0].r;
});

/** Supabase와 Google을 대신한다. DB 함수는 실제로 부르고, FCM은 받은 것을 적기만 한다. */
async function fakeFetch(input, init = {}) {
  const url = String(input);
  if (url.endsWith('/auth/v1/user')) {
    const uid = init.headers.Authorization.slice('Bearer '.length);
    return uid === 'expired'
      ? Response.json({ error_code: 'bad_jwt' }, { status: 403 })
      : Response.json({ id: uid, identities: [] });
  }
  if (url.includes('/rest/v1/rpc/')) {
    assert.equal(init.headers.Authorization, 'Bearer service-jwt');
    return Response.json(await server(url.split('/rpc/')[1], JSON.parse(init.body)));
  }
  if (url === 'https://oauth2.googleapis.com/token') {
    const [head, body, signature] = init.body.get('assertion').split('.');
    assert.ok(verify('sha256', Buffer.from(head + '.' + body), publicKey, Buffer.from(signature, 'base64url')));
    assert.equal(JSON.parse(Buffer.from(body, 'base64url')).iss, account.client_email);
    return Response.json({ access_token: 'google-token' });
  }
  assert.equal(url, 'https://fcm.googleapis.com/v1/projects/moldo-test/messages:send');
  assert.equal(init.headers.Authorization, 'Bearer google-token');
  const { message } = JSON.parse(init.body);
  const refusal = refusals[message.token];
  if (refusal) return Response.json({ error: refusal }, { status: refusal.code });
  messages.push(message);
  return Response.json({ name: 'ok' });
}

const call = (bearer = C) => sendPush(
  new Request('https://x.test', { method: 'POST', headers: { Authorization: 'Bearer ' + bearer } }),
  (name) => env[name]);
/** 보내고, 이번에 FCM이 받은 것을 [토큰, 종류]로 돌려준다. */
async function push() {
  messages = [];
  assert.equal((await call()).status, 200);
  return messages.map((m) => [m.token, m.data.kind]).sort();
}
const register = (uid, token, kinds = all, locale = 'ko') =>
  rpc(uid, 'register_push_device', { p_token: token, p_locale: locale, p_kinds: kinds });
const devices = async () =>
  (await admin('select token from private.push_devices order by token')).map((row) => row.token);

beforeEach(async () => {
  await db.exec('delete from auth.users');
  for (const [id, name] of [[A, '가온'], [B, '나래'], [C, '다솜']]) {
    await admin('insert into auth.users values ($1, $2)', [id, { name }]);
  }
  env = {
    SUPABASE_URL: 'https://p.test',
    SUPABASE_SERVICE_ROLE_KEY: 'service-jwt',
    FIREBASE_SERVICE_ACCOUNT_KEY: JSON.stringify(account),
  };
  messages = [];
  refusals = {};
  logs = [];
  globalThis.fetch = fakeFetch;
  console.error = (...args) => logs.push(args.join(' '));
});
afterEach(() => {
  globalThis.fetch = originalFetch;
  console.error = originalError;
});

/** 가온이 방장인 승인제 모임. */
async function approvalGroup() {
  const g = await rpc(A, 'create_group', { p_group: { groupName: '아침 코딩', isApprovalRequired: true } });
  return { p_group_id: g.groupId };
}

test('신청은 방장에게, 승인은 신청한 사람에게 한 번씩만 알린다', async () => {
  const id = await approvalGroup();
  await register(A, 'a-phone');
  await register(B, 'b-phone', all, 'en');
  await register(C, 'c-phone');

  await rpc(B, 'request_join_group', id);
  await rpc(B, 'request_join_group', id);
  assert.deepEqual(await push(), [['a-phone', 'join_request']]);
  assert.deepEqual(messages[0].notification, {
    title: '아침 코딩', body: '나래 님이 가입을 신청했어요. 모임방에서 확인해 보세요.',
  });
  assert.deepEqual(messages[0].data,
    { kind: 'join_request', groupId: id.p_group_id, recipient: A });
  assert.deepEqual(await push(), []);

  await rpc(A, 'approve_member', { ...id, p_target: B });
  assert.deepEqual(await push(), [['b-phone', 'join_approved']]);
  assert.match(messages[0].notification.body, /^Your request to join was approved/);
  assert.equal(messages[0].data.recipient, B);
  assert.deepEqual(await push(), []);
});

test('스스로 들어간 사람과 이미 멤버인 사람의 신청은 알리지 않는다', async () => {
  const id = await approvalGroup();
  const { inviteCode } = await rpc(A, 'get_group', id);
  await register(A, 'a-phone');
  await register(B, 'b-phone');
  await rpc(A, 'request_join_group', id);
  await rpc(B, 'join_group_by_code', { ...id, p_code: inviteCode });
  await rpc(B, 'request_join_group', id);
  assert.deepEqual(await push(), []);
});

test('거절당하고 거듭 신청해도 한 사람이 한 모임에서 한 시간에 한 번만 알린다', async () => {
  const id = await approvalGroup();
  await register(A, 'a-phone');
  const again = async () => {
    await rpc(A, 'reject_member', { ...id, p_target: B });
    await rpc(B, 'request_join_group', id);
    return push();
  };
  await rpc(B, 'request_join_group', id);
  assert.equal((await push()).length, 1);
  assert.deepEqual(await again(), []);
  await rpc(C, 'request_join_group', id);
  assert.equal((await push()).length, 1, '다른 사람의 신청은 막지 않는다');
  await rpc(B, 'request_join_group', await approvalGroup());
  assert.equal((await push()).length, 1, '다른 모임의 신청은 막지 않는다');
  await admin("update private.push_notices set created_at = created_at - interval '61 minutes'");
  await rpc(B, 'request_join_group', id);
  assert.deepEqual(await push(), [], '아직 기다리는 신청을 다시 눌러도 알리지 않는다');
  assert.equal((await again()).length, 1);
});

test('한 사람이 같은 방장의 여러 모임에 신청해도 한 시간에 세 번까지만 알린다', async () => {
  await register(A, 'a-phone');
  await register(C, 'c-phone');
  for (let i = 0; i < 5; i++) await rpc(B, 'request_join_group', await approvalGroup());
  assert.equal((await push()).length, 3);
  await rpc(B, 'request_join_group', await approvalGroup());
  assert.deepEqual(await push(), [], '이미 보낸 것도 센다');

  await rpc(C, 'request_join_group', await approvalGroup());
  assert.deepEqual(await push(), [['a-phone', 'join_request']], '다른 사람의 신청은 막지 않는다');
  const other = await rpc(C, 'create_group', { p_group: { groupName: '저녁 독서', isApprovalRequired: true } });
  await rpc(B, 'request_join_group', { p_group_id: other.groupId });
  assert.deepEqual(await push(), [['c-phone', 'join_request']], '다른 방장에게는 따로 센다');

  await admin("update private.push_notices set created_at = created_at - interval '61 minutes'");
  await rpc(B, 'request_join_group', await approvalGroup());
  assert.deepEqual(await push(), [['a-phone', 'join_request']]);
});

test('보내기 전에 사정이 달라진 알림은 보내지 않는다', async () => {
  for (const [uid, token] of [[A, 'a-phone'], [B, 'b-phone'], [C, 'c-phone']]) await register(uid, token);

  const rejected = await approvalGroup();
  await rpc(B, 'request_join_group', rejected);
  await rpc(A, 'reject_member', { ...rejected, p_target: B });
  assert.deepEqual(await push(), [], '거절한 신청');

  const delegated = await approvalGroup();
  const { inviteCode } = await rpc(A, 'get_group', delegated);
  await rpc(C, 'join_group_by_code', { ...delegated, p_code: inviteCode });
  await rpc(B, 'request_join_group', delegated);
  await rpc(A, 'delegate_creator', { ...delegated, p_target: C });
  assert.deepEqual(await push(), [], '더는 방장이 아닌 사람');

  for (const [uid, leave, args] of [[B, 'leave_group', {}], [A, 'kick_member', { p_target: B }]]) {
    const id = await approvalGroup();
    await rpc(B, 'request_join_group', id);
    await rpc(A, 'approve_member', { ...id, p_target: B });
    await rpc(uid, leave, { ...id, ...args });
    assert.deepEqual(await push(), [], leave);
  }

  const late = await approvalGroup();
  await rpc(B, 'request_join_group', late);
  await admin("update private.push_notices set created_at = created_at - interval '61 minutes'");
  assert.deepEqual(await push(), [], '한 시간이 지난 일');
});

test('나갔다 다시 들어와도 지난 가입의 승인 알림은 오지 않는다', async () => {
  await register(B, 'b-phone');
  for (const end of ['leave_group', 'kick_member']) {
    const id = await approvalGroup();
    const approve = async () => {
      await rpc(B, 'request_join_group', id);
      await rpc(A, 'approve_member', { ...id, p_target: B });
    };
    await approve();
    if (end === 'leave_group') await rpc(B, end, id);
    else {
      await rpc(A, end, { ...id, p_target: B });
      await admin('delete from public.group_bans');
    }
    const { inviteCode } = await rpc(A, 'get_group', id);
    await rpc(B, 'join_group_by_code', { ...id, p_code: inviteCode });
    assert.deepEqual(await push(), [], end + ' 뒤 초대 코드로 들어옴');

    await rpc(B, 'leave_group', id);
    await approve();
    await rpc(B, 'leave_group', id);
    await approve();
    assert.deepEqual(await push(), [['b-phone', 'join_approved']], '마지막 승인만');
  }
});

test('끝난 신청의 알림은 다시 신청해도 겹쳐 오지 않는다', async () => {
  await register(A, 'a-phone');
  const id = await approvalGroup();
  const { inviteCode } = await rpc(A, 'get_group', id);
  await rpc(B, 'request_join_group', id);
  await rpc(C, 'request_join_group', id);
  await rpc(A, 'reject_member', { ...id, p_target: B });
  assert.deepEqual((await admin('select actor from private.push_notices')).map((row) => row.actor), [C],
    '다른 사람의 신청은 건드리지 않는다');
  await rpc(A, 'reject_member', { ...id, p_target: C });
  await rpc(B, 'request_join_group', id);
  await rpc(B, 'join_group_by_code', { ...id, p_code: inviteCode });
  await rpc(B, 'leave_group', id);
  await rpc(B, 'request_join_group', id);
  assert.deepEqual(await push(), [['a-phone', 'join_request']]);

  await rpc(A, 'reject_member', { ...id, p_target: B });
  await rpc(B, 'request_join_group', id);
  assert.deepEqual(await push(), [], '이미 알린 뒤에는 한 시간을 지킨다');
});

test('기기마다 켜 둔 종류만 보낸다', async () => {
  const id = await approvalGroup();
  await register(A, 'a-phone');
  await register(A, 'a-pad', ['join_approved']);
  await register(A, 'a-old');
  await register(A, 'a-old', []);
  await rpc(B, 'request_join_group', id);
  assert.deepEqual(await push(), [['a-phone', 'join_request']]);
  await assert.rejects(register(A, 'x', ['marketing']), /check constraint/);
});

test('한 휴대폰에서 계정을 바꾸면 새 계정의 알림만 온다', async () => {
  const id = await approvalGroup();
  await register(A, 'shared');
  await register(C, 'shared');
  await rpc(B, 'request_join_group', id);
  assert.deepEqual(await push(), []);
});

test('한 계정의 기기는 최근 10대만 남긴다', async () => {
  for (let i = 0; i < 12; i++) {
    await admin("update private.push_devices set updated_at = updated_at - interval '1 minute'");
    await register(A, 'phone-' + String(i).padStart(2, '0'));
  }
  await register(B, 'b-phone');
  const left = await devices();
  assert.equal(left.length, 11);
  assert.deepEqual(left.slice(0, 2), ['b-phone', 'phone-02']);
});

test('없어진 기기만 지우고, 한 기기의 실패가 다른 기기를 막지 않는다', async () => {
  const id = await approvalGroup();
  for (const token of ['alive', 'badly-written', 'gone', 'unavailable']) await register(A, token);
  const fcmError = (code, errorCode) => ({ code, details: [{ errorCode }] });
  refusals = {
    gone: fcmError(404, 'UNREGISTERED'),
    'badly-written': fcmError(400, 'INVALID_ARGUMENT'),
    unavailable: fcmError(503, 'UNAVAILABLE'),
  };
  await rpc(B, 'request_join_group', id);
  assert.deepEqual(await push(), [['alive', 'join_request']]);
  assert.deepEqual(await devices(), ['alive', 'badly-written', 'unavailable']);
  assert.equal(logs.length, 2);
  assert.doesNotMatch(logs.join(), /badly-written|google-token/);
});

test('열쇠가 없거나 틀리면 알림을 집지 않고, 열쇠를 로그에 남기지 않는다', async () => {
  const id = await approvalGroup();
  await register(A, 'a-phone');
  await rpc(B, 'request_join_group', id);
  for (const key of [undefined, 'secret-not-json', JSON.stringify({ ...account, private_key: 'secret' })]) {
    env.FIREBASE_SERVICE_ACCOUNT_KEY = key;
    assert.equal((await call()).status, 503);
  }
  assert.equal(logs.length, 3);
  assert.doesNotMatch(logs.join(), /secret/);
  env.FIREBASE_SERVICE_ACCOUNT_KEY = JSON.stringify(account);
  assert.deepEqual(await push(), [['a-phone', 'join_request']]);
});

test('로그인하지 않은 요청은 보내지 못한다', async () => {
  assert.equal((await call('expired')).status, 401);
});

test('기기와 알림은 서버만 다루고 탈퇴하면 함께 지워진다', async () => {
  const id = await approvalGroup();
  await register(A, 'a-phone');
  await register(B, 'b-phone');
  await rpc(B, 'request_join_group', id);
  for (const uid of [A, null]) {
    for (const sql of ['select * from private.push_devices', 'select * from private.push_notices',
      'select public.claim_push_notices()', "select public.remove_push_device('b-phone')"]) {
      await assert.rejects(as(uid, sql), /permission denied/);
    }
  }
  await assert.rejects(as(null, "select public.register_push_device('x', 'ko', '{}')"), /permission denied/);
  await rpc(B, 'delete_my_account');
  assert.deepEqual(await devices(), ['a-phone']);
  assert.deepEqual(await admin('select * from private.push_notices'), []);
});
