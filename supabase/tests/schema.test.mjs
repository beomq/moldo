import assert from 'node:assert/strict';
import { readFileSync, readdirSync } from 'node:fs';
import { before, beforeEach, test } from 'node:test';
import { PGlite } from '@electric-sql/pglite';

const migrations = new URL('../migrations/', import.meta.url);
const A = '00000000-0000-4000-8000-00000000000a';
const B = '00000000-0000-4000-8000-00000000000b';
const C = '00000000-0000-4000-8000-00000000000c';
let db;

// Supabase가 기본으로 제공하는 역할, auth 스키마, 기본 권한을 재현한다.
const bootstrap = `
  create role anon nologin; create role authenticated nologin;
  create role service_role nologin bypassrls;
  grant usage on schema public to anon, authenticated, service_role;
  alter default privileges in schema public grant all on tables to anon, authenticated, service_role;
  alter default privileges in schema public grant all on functions to anon, authenticated, service_role;
  create schema auth; grant usage on schema auth to anon, authenticated;
  create table auth.users (id uuid primary key, raw_user_meta_data jsonb);
  create function auth.uid() returns uuid language sql stable as
    $$ select nullif(current_setting('request.jwt.claim.sub', true), '')::uuid $$;
  create publication supabase_realtime;
`;

async function as(uid, sql, params = []) {
  return db.transaction(async (tx) => {
    await tx.query("select set_config('request.jwt.claim.sub', $1, true)", [uid ?? '']);
    await tx.exec(`set local role ${uid ? 'authenticated' : 'anon'}`);
    return (await tx.query(sql, params)).rows;
  });
}
const rpc = async (uid, fn, args = {}) => {
  const keys = Object.keys(args);
  const list = keys.map((k, i) => `${k} => $${i + 1}`).join(', ');
  const rows = await as(uid, `select public.${fn}(${list}) as r`, keys.map((k) => args[k]));
  return rows[0]?.r;
};
const admin = async (sql, params) => (await db.query(sql, params)).rows;
const rejects = (promise, pattern) => assert.rejects(promise, pattern);
const today = async () => (await admin("select private.today_kst()::text as d"))[0].d;
const newGroup = async (uid = A, extra = {}) =>
  rpc(uid, 'create_group', { p_group: { groupName: '테스트', category: '개발', ...extra } });

before(async () => {
  db = new PGlite();
  await db.exec(bootstrap);
  for (const file of readdirSync(migrations).filter((f) => f.endsWith('.sql')).sort()) {
    await db.exec(readFileSync(new URL(file, migrations), 'utf8'));
  }
});

beforeEach(async () => {
  await db.exec('delete from auth.users');
  for (const [id, name] of [[A, '가온'], [B, '나래'], [C, '다솜']]) {
    await admin('insert into auth.users values ($1, $2)', [id, { name }]);
  }
});

test('가입하면 프로필이 생기고 소셜 이름을 닉네임으로 쓴다', async () => {
  assert.equal((await rpc(A, 'get_my_profile')).nickname, '가온');
});

test('비로그인 사용자는 어떤 테이블과 RPC도 쓸 수 없다', async () => {
  const tables = await admin("select tablename from pg_tables where schemaname='public'");
  assert.equal(tables.length, 19);
  for (const { tablename } of tables) {
    await rejects(as(null, `select * from public.${tablename}`), /permission denied/);
  }
  const fns = await admin(`select p.oid::regprocedure::text as f from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
    where n.nspname in ('public','private') and has_function_privilege('anon', p.oid, 'execute')`);
  assert.deepEqual(fns, []);
});

test('로그인 사용자도 테이블에 직접 쓸 수 없고 비공개 테이블은 읽을 수 없다', async () => {
  const rows = await admin(`select tablename,
      has_table_privilege('authenticated', 'public.'||tablename, 'insert,update,delete,truncate') as w,
      has_table_privilege('authenticated', 'public.'||tablename, 'select') as r
    from pg_tables where schemaname='public'`);
  assert.deepEqual(rows.filter((x) => x.w), []);
  assert.deepEqual(rows.filter((x) => x.r).map((x) => x.tablename).sort(), ['groups', 'mates']);
  const noRls = await admin(`select relname from pg_class c join pg_namespace n on n.oid=c.relnamespace
    where n.nspname='public' and relkind='r' and not relrowsecurity`);
  assert.deepEqual(noRls, []);
});

test('SECURITY DEFINER 함수는 모두 search_path를 고정한다', async () => {
  const bad = await admin(`select proname from pg_proc p join pg_namespace n on n.oid=p.pronamespace
    where n.nspname in ('public','private')
      and (proconfig is null or not 'search_path=""' = any(proconfig))`);
  assert.deepEqual(bad, []);
});

test('프로필 수정은 본인 행에만 적용되고 음수 젬은 0이 된다', async () => {
  await rpc(A, 'update_my_profile', { p_updates: { gems: -5, nickname: ' 새이름 ', level: 3 } });
  assert.deepEqual(
    (({ gems, nickname, level }) => ({ gems, nickname, level }))(await rpc(A, 'get_my_profile')),
    { gems: 0, nickname: '새이름', level: 3 });
  assert.equal((await rpc(B, 'get_my_profile')).nickname, '나래');
});

test('일부만 보낸 프로필 수정은 보내지 않은 값을 그대로 둔다', async () => {
  const progress = { gems: 400, exp: 900, level: 5, streak: 12 };
  const read = async () => {
    const { gems, exp, level, streak } = await rpc(A, 'get_my_profile');
    return { gems, exp, level, streak };
  };
  await rpc(A, 'update_my_profile', { p_updates: progress });
  await rpc(A, 'update_my_profile', { p_updates: { nickname: '새이름' } });
  assert.deepEqual(await read(), progress);
  await rpc(A, 'update_my_profile', { p_updates: { gems: 385 } });
  assert.deepEqual(await read(), { ...progress, gems: 385 });
});

test('초대코드는 멤버에게만 보인다', async () => {
  const g = await newGroup();
  assert.match(g.inviteCode, /^[0-9A-F]{8}$/);
  const seen = (await rpc(B, 'list_groups')).find((x) => x.groupId === g.groupId);
  assert.equal(seen.inviteCode, '');
  assert.equal(seen.members.length, 1);
  assert.deepEqual(await as(B, 'select * from public.groups'), []);
  assert.equal((await as(A, 'select * from public.groups')).length, 1);
  await rejects(rpc(B, 'get_group', { p_group_id: g.groupId }), /not_member/);
});

test('공개 모임은 바로 가입하고 내 모임 목록에 나온다', async () => {
  const g = await newGroup();
  await rpc(B, 'join_group', { p_group_id: g.groupId });
  await rpc(B, 'join_group', { p_group_id: g.groupId });
  assert.deepEqual((await rpc(B, 'list_my_groups')).map((x) => x.groupId), [g.groupId]);
  assert.deepEqual((await rpc(B, 'get_group', { p_group_id: g.groupId })).members, [A, B]);
});

test('승인제 모임은 승인이나 초대코드 없이는 들어갈 수 없다', async () => {
  const g = await newGroup(A, { isApprovalRequired: true });
  const id = { p_group_id: g.groupId };
  await rejects(rpc(B, 'join_group', id), /approval_required/);
  await rpc(B, 'request_join_group', id);
  await rejects(rpc(B, 'approve_member', { ...id, p_target: B }), /not_creator/);
  await rejects(rpc(A, 'approve_member', { ...id, p_target: C }), /request_not_found/);
  await rpc(A, 'approve_member', { ...id, p_target: B });
  assert.equal((await rpc(A, 'get_group', id)).waitingMembers.length, 0);
  assert.equal(await rpc(C, 'join_group_by_code', { ...id, p_code: 'WRONG' }), false);
  assert.equal(await rpc(C, 'join_group_by_code', { ...id, p_code: g.inviteCode.toLowerCase() }), true);
  assert.equal((await rpc(C, 'get_group', id)).members.length, 3);
});

test('최소 레벨과 강퇴를 서버가 검사한다', async () => {
  const high = await newGroup(A, { minLevel: 3 });
  await rejects(rpc(B, 'join_group', { p_group_id: high.groupId }), /level_too_low/);
  const g = await newGroup();
  const id = { p_group_id: g.groupId };
  await rpc(B, 'join_group', id);
  await rejects(rpc(B, 'kick_member', { ...id, p_target: A }), /not_creator/);
  await rpc(A, 'kick_member', { ...id, p_target: B });
  await rejects(rpc(B, 'join_group', id), /banned/);
  await rejects(rpc(B, 'join_group_by_code', { ...id, p_code: g.inviteCode }), /banned/);
  const seen = (await rpc(B, 'list_groups')).find((x) => x.groupId === g.groupId);
  assert.deepEqual(seen.kickedMembers, [B]);
});

test('상태는 같은 모임 멤버와 신청을 받은 방장만 볼 수 있다', async () => {
  const g = await newGroup(A, { isApprovalRequired: true });
  await rpc(B, 'update_my_status', { p_status: {
    isFocusing: true, timerState: 'focusing', todayFocusMinutes: 30,
    startTime: '2026-12-22T03:00:00Z', targetGroupIds: [g.groupId, 'other'],
    groupFocusSeconds: { [g.groupId]: 60 } } });
  assert.equal((await as(A, 'select * from public.mates')).length, 0);
  await rpc(B, 'request_join_group', { p_group_id: g.groupId });
  assert.equal((await as(A, 'select * from public.mates')).length, 1);
  assert.equal((await as(C, 'select * from public.mates')).length, 0);
  const [mine] = await as(B, 'select * from public.mates');
  assert.equal(mine.nickname, '나래');
  assert.deepEqual(mine.target_group_ids, []); // 가입하지 않은 모임은 걸러진다
});

test('날짜별 집중 분을 저장하고, 보내지 않는 이전 앱의 상태는 비운다', async () => {
  const weekly = async () =>
    (await as(B, 'select weekly_focus_minutes from public.mates'))[0].weekly_focus_minutes;
  await rpc(B, 'update_my_status', { p_status: { weeklyFocusMinutes: [0, 0, 0, 0, 0, 45, 60] } });
  assert.deepEqual(await weekly(), [0, 0, 0, 0, 0, 45, 60]);
  await rpc(B, 'update_my_status', { p_status: {} });
  assert.equal(await weekly(), null);
});

test('7일치 0~1440의 수가 아닌 주간 값은 저장하지 않는다', async () => {
  for (const broken of [
    [10, 20, 30],
    [0, 0, 0, 'x', 0, 0, 0],
    [0, 0, 0, 0, 0, 0, 1441],
    [0, 0, 0, 0, 0, 0, -1],
    'weekly',
  ]) {
    await rpc(B, 'update_my_status', { p_status: {
      weeklyFocusMinutes: broken, weeklyGardenData: broken } });
    const [row] = await as(B,
      'select weekly_focus_minutes, weekly_garden_data from public.mates');
    assert.equal(row.weekly_focus_minutes, null, JSON.stringify(broken));
    assert.deepEqual(row.weekly_garden_data, [0, 0, 0, 0, 0, 0, 0], JSON.stringify(broken));
  }
});

test('출석 보상은 하루 한 번이며 수령 전까지 지급 내역에 남는다', async () => {
  const g = await newGroup();
  const args = { p_group_id: g.groupId, p_day: await today(), p_is_late: false };
  assert.equal(await rpc(A, 'check_in_group', args), 5);
  assert.equal(await rpc(A, 'check_in_group', args), 0);
  const grants = await rpc(A, 'pending_gem_grants');
  assert.deepEqual(grants.map((x) => [x.amount, x.reason]), [[5, 'attendance']]);
  await rpc(B, 'ack_gem_grants', { p_ids: grants.map((x) => x.id) }); // 남의 내역은 무시
  assert.equal((await rpc(A, 'pending_gem_grants')).length, 1);
  await rpc(A, 'ack_gem_grants', { p_ids: grants.map((x) => x.id) });
  assert.deepEqual(await rpc(A, 'pending_gem_grants'), []);
  assert.deepEqual((await rpc(A, 'get_group', { p_group_id: g.groupId, p_today: args.p_day })).checkedInMembers, [A]);
});

test('목표가 15분보다 짧은 모임은 출석만 남기고 젬과 보상 문구가 없다', async () => {
  const day = await today();
  for (const [seconds, gems] of [[0, 0], [600, 0], [900, 5]]) {
    const g = await newGroup(A, { targetStudySeconds: seconds, penaltyGems: 20 });
    const id = { p_group_id: g.groupId };
    await rpc(B, 'join_group', id);
    assert.equal(await rpc(A, 'check_in_group', { ...id, p_day: day, p_is_late: false }), gems);
    const grants = await rpc(A, 'pending_gem_grants');
    assert.deepEqual(grants.map((x) => x.amount), gems ? [gems] : [], `${seconds}초`);
    const group = await rpc(A, 'get_group', { ...id, p_today: day });
    assert.deepEqual(group.checkedInMembers, [A]);
    const message = group.guestbook.find((m) => m.message.includes('출석 완료')).message;
    assert.equal(message.includes('출석 보상'), gems > 0, `${seconds}초`);
    // 지각 벌금은 목표와 상관없다.
    assert.equal(await rpc(B, 'check_in_group', { ...id, p_day: day, p_is_late: true }), -20);
  }
});

test('지각은 벌금, 사전 신청은 면제, 지난 날짜 출석은 거부한다', async () => {
  const g = await newGroup(A, { penaltyGems: 20 });
  const id = { p_group_id: g.groupId };
  const day = await today();
  await rpc(B, 'join_group', id);
  assert.equal(await rpc(A, 'check_in_group', { ...id, p_day: day, p_is_late: true }), -20);
  await rpc(B, 'excuse_from_group', { ...id, p_day: day });
  assert.deepEqual((await rpc(B, 'get_group', { ...id, p_today: day })).excusedMembers, [B]);
  assert.equal(await rpc(B, 'check_in_group', { ...id, p_day: day, p_is_late: true }), 0);
  await rejects(rpc(A, 'check_in_group', { ...id, p_day: '2020-01-01', p_is_late: false }), /invalid_day/);
  await rejects(rpc(C, 'check_in_group', { ...id, p_day: day, p_is_late: false }), /not_member/);
});

test('보스 공격은 정산당 한 번이고 격파 보상은 모든 멤버에게 한 번 지급된다', async () => {
  const g = await newGroup();
  const id = { p_group_id: g.groupId };
  await rpc(B, 'join_group', id);
  const hit = (uid, s, d) => rpc(uid, 'attack_boss', { ...id, p_damage: d, p_settlement_id: s });
  await hit(A, 's1', 400); await hit(A, 's1', 400);
  assert.equal((await rpc(A, 'get_group', id)).bossCurrentHp, 600);
  await rejects(rpc(A, 'reset_boss', id), /boss_still_alive/);
  await hit(B, 's1', 999999); // 최대 1440으로 제한되지만 격파에는 충분
  await hit(B, 's2', 100);
  for (const uid of [A, B]) {
    assert.deepEqual((await rpc(uid, 'pending_gem_grants')).map((x) => x.amount), [100]);
  }
  await rejects(rpc(B, 'reset_boss', id), /not_creator/);
  await rpc(A, 'reset_boss', id);
  const next = await rpc(A, 'get_group', id);
  assert.equal(next.bossCurrentHp, next.bossMaxHp);
  await rejects(hit(C, 'x', 10), /not_member/);
});

test('방명록은 같은 사람이 여러 번 신고해도 한 번만 센다', async () => {
  const g = await newGroup();
  const id = { p_group_id: g.groupId };
  await rpc(B, 'join_group', id);
  await rpc(B, 'post_guestbook', { ...id, p_message: '화이팅' });
  await rejects(rpc(C, 'post_guestbook', { ...id, p_message: '침입' }), /not_member/);
  const [m] = (await rpc(A, 'get_group', id)).guestbook;
  assert.deepEqual([m.nickname, m.message, m.reportCount], ['나래', '화이팅', 0]);
  await rpc(A, 'report_guestbook', { p_message_id: m.id });
  await rpc(A, 'report_guestbook', { p_message_id: m.id });
  await rejects(rpc(C, 'report_guestbook', { p_message_id: m.id }), /not_member/);
  assert.equal((await rpc(A, 'get_group', id)).guestbook[0].reportCount, 1);
});

test('게임 점수는 최고 기록만 남고 하위 변경은 모임 revision을 올린다', async () => {
  const g = await newGroup();
  const id = { p_group_id: g.groupId };
  const rev = async () => (await admin('select revision from public.groups where id=$1', [g.groupId]))[0].revision;
  const start = await rev();
  await rpc(A, 'report_game_score', { ...id, p_game_id: 'slasher', p_score: 50 });
  assert.ok((await rev()) > start);
  await rpc(A, 'report_game_score', { ...id, p_game_id: 'slasher', p_score: 10 });
  assert.deepEqual((await rpc(A, 'get_group', id)).gameScores, { [A]: { slasher: 50 } });
});

test('설정 변경, 위임, 탈퇴, 해체는 권한을 지킨다', async () => {
  const g = await newGroup();
  const id = { p_group_id: g.groupId };
  await rpc(B, 'join_group', id);
  await rejects(rpc(B, 'update_group_settings', { ...id, p_updates: { groupName: 'x' } }), /not_creator/);
  await rpc(A, 'update_group_settings', { ...id, p_updates: { meetDays: [1, 3], focusSchedules: ['07:00'], meetTime: '07:00' } });
  const updated = await rpc(B, 'get_group', id);
  assert.deepEqual([updated.groupName, updated.meetDays, updated.focusSchedules, updated.meetTime],
    ['테스트', [1, 3], ['07:00'], '07:00']);
  await rejects(rpc(A, 'leave_group', id), /creator_must_delegate/);
  await rejects(rpc(B, 'delete_group', id), /not_creator/);
  await rejects(rpc(A, 'delegate_creator', { ...id, p_target: C }), /target_not_member/);
  await rpc(A, 'delegate_creator', { ...id, p_target: B });
  await rpc(A, 'leave_group', id);
  assert.deepEqual((await rpc(B, 'get_group', id)).members, [B]);
  await rpc(B, 'leave_group', id);
  assert.deepEqual(await rpc(B, 'list_groups'), []);
});

test('탈퇴하면 개인 데이터가 지워지고 모임은 다음 멤버에게 넘어간다', async () => {
  const shared = await newGroup();
  const solo = await newGroup();
  await rpc(B, 'join_group', { p_group_id: shared.groupId });
  await rpc(A, 'post_guestbook', { p_group_id: shared.groupId, p_message: '안녕' });
  await rpc(A, 'update_my_status', { p_status: {} });
  await rpc(A, 'delete_my_account');
  assert.equal((await admin('select 1 from auth.users where id=$1', [A])).length, 0);
  assert.equal((await admin('select 1 from public.mates where uid=$1', [A])).length, 0);
  const left = await rpc(B, 'list_groups');
  assert.deepEqual(left.map((x) => [x.groupId, x.creatorUid]), [[shared.groupId, B]]);
  assert.notEqual(solo.groupId, shared.groupId);
  assert.deepEqual((await rpc(B, 'get_group', { p_group_id: shared.groupId })).guestbook, []);
});

test('연결 해제용 토큰은 서버만 다루고 탈퇴하면 함께 지워진다', async () => {
  const server = (sql, params) => db.transaction(async (tx) => {
    await tx.exec('set local role service_role');
    return (await tx.query(sql, params)).rows;
  });
  const save = 'select public.save_provider_token($1, $2, $3)';
  await server(save, [A, 'naver', '처음']);
  await server(save, [A, 'naver', '다시']);
  const read = 'select public.get_provider_tokens($1) as r';
  assert.deepEqual((await server(read, [A]))[0].r, [{ provider: 'naver', token: '다시' }]);
  assert.deepEqual((await server(read, [B]))[0].r, []);
  await rejects(server(save, [A, 'google', 'x']), /check constraint/);

  for (const uid of [A, null]) {
    await rejects(as(uid, read, [A]), /permission denied/);
    await rejects(as(uid, save, [A, 'naver', 'x']), /permission denied/);
    await rejects(as(uid, 'select * from private.provider_tokens'), /permission denied/);
  }
  await rpc(A, 'delete_my_account');
  assert.deepEqual(await admin('select * from private.provider_tokens'), []);
});

const give = (uid, gems) => rpc(uid, 'update_my_profile', { p_updates: { gems } });
const buy = (uid, opId, itemId) => rpc(uid, 'buy_item', { p_op_id: opId, p_item_id: itemId });
const keep = (uid, items) => rpc(uid, 'keep_items', { p_items: items });
const gemsOf = async (uid) => (await rpc(uid, 'get_my_profile')).gems;

test('물건을 사면 서버의 값만큼 젬이 빠지고 물건이 남는다', async () => {
  await give(A, 1000);
  assert.deepEqual(await buy(A, 'op-1', 'head_crown'),
    { status: 'bought', gems: 400, items: ['head_crown'] });
  assert.equal(await gemsOf(A), 400);
});

test('같은 op_id를 다시 보내도 젬은 한 번만 빠진다', async () => {
  await give(A, 1000);
  await buy(A, 'op-1', 'cyber'); // 응답을 받지 못했다고 치고 다시 보낸다
  assert.deepEqual(await buy(A, 'op-1', 'cyber'),
    { status: 'bought', gems: 700, items: ['cyber'] });
  assert.equal(await gemsOf(A), 700);
});

test('두 기기가 같은 물건을 사도 젬은 한 번만 빠진다', async () => {
  await give(A, 1000);
  await Promise.all([buy(A, 'phone', 'head_beanie'), buy(A, 'tablet', 'head_beanie')]);
  assert.equal(await gemsOf(A), 800);
  assert.deepEqual(await keep(A, []), ['head_beanie']);
});

test('젬이 모자라면 빼지 않고 서버의 잔액을 알려 준다', async () => {
  await give(A, 100);
  assert.deepEqual(await buy(A, 'op-1', 'cosmic'),
    { status: 'insufficient_gems', gems: 100, items: [] });
  await rejects(buy(A, 'op-2', 'free_everything'), /unknown_item/);
});

test('가진 목록은 합치기만 하고 모르는 이름은 버리며 젬을 건드리지 않는다', async () => {
  await give(A, 50);
  assert.deepEqual(await keep(A, ['head_crown', 'nope']), ['head_crown']);
  assert.deepEqual(await keep(A, ['cyber']), ['cyber', 'head_crown']);
  assert.deepEqual(await keep(A, []), ['cyber', 'head_crown']);
  assert.deepEqual(await keep(B, []), []);
  assert.equal(await gemsOf(A), 50);
  await rejects(as(A, "insert into public.owned_items values ('" + A + "', 'cosmic')"), /permission denied/);
});

const day = async (offset) =>
  (await admin('select (private.today_kst() + $1::integer)::text as d', [offset]))[0].d;
const apply = (uid, opId, { gems = 0, exp = 0, earned, focus = null }) =>
  rpc(uid, 'apply_progress', {
    p_op_id: opId, p_gems: gems, p_exp: exp, p_earned_day: earned, p_focus_day: focus });
const profile = async (uid) => {
  const { gems, exp, level, streak, lastSuccessDate } = await rpc(uid, 'get_my_profile');
  return { gems, exp, level, streak, lastSuccessDate };
};

test('증감은 op_id마다 한 번만 더하고 레벨은 앱의 표로 나눈다', async () => {
  const earned = await day(0);
  await give(A, 100);
  await apply(A, 'a', { gems: 50, exp: 240, earned });
  await apply(A, 'a', { gems: 50, exp: 240, earned });
  await apply(A, 'b', { exp: 200, earned: await day(-1) });
  assert.deepEqual(await profile(A),
    { gems: 150, exp: 80, level: 2, streak: 0, lastSuccessDate: null });
});

test('상한은 번 날로 세고, 넘친 만큼은 요청한 값과 함께 남긴다', async () => {
  for (const offset of [-2, -1, 0]) {
    await apply(A, 'gems' + offset, { gems: 5000, exp: 240, earned: await day(offset) });
  }
  assert.equal((await profile(A)).gems, 15000);
  await apply(A, 'over', { gems: 70, exp: 9, earned: await day(0) });
  assert.equal((await profile(A)).gems, 15000);
  const [row] = await admin("select * from public.progress_ops where op_id = 'over'");
  assert.deepEqual(
    [row.gems_requested, row.gems_applied, row.exp_requested, row.exp_applied],
    [70, 0, 9, 0]);
});

test('너무 오래됐거나 먼 앞날의 번 날은 받는 범위로 옮겨 센다', async () => {
  await apply(A, 'old', { gems: 1, earned: '2000-01-01' });
  await apply(A, 'ahead', { gems: 1, earned: '2999-01-01' });
  const rows = await admin('select op_id, earned_day::text as d from public.progress_ops order by op_id');
  assert.deepEqual(rows.map((r) => r.d), [await day(1), await day(-90)]);
  await rejects(apply(A, 'neg', { gems: -1, earned: await day(0) }), /invalid_input/);
});

test('연속일은 사흘이 순서대로 와도 뒤바뀌어 와도 3이다', async () => {
  for (const [uid, order] of [[A, [-2, -1, 0]], [B, [0, -2, -1]]]) {
    for (const offset of order) {
      await apply(uid, 'f' + offset, { earned: await day(offset), focus: await day(offset) });
    }
    const got = await profile(uid);
    assert.deepEqual([got.streak, got.lastSuccessDate], [3, await day(0)]);
  }
  await apply(C, 'x', { earned: await day(0), focus: await day(0) });
  await apply(C, 'y', { earned: await day(-3), focus: await day(-3) });
  assert.equal((await profile(C)).streak, 1);
});

test('장부를 쓰기 전의 연속 기록에 이어진다', async () => {
  await rpc(A, 'update_my_profile', { p_updates: { streak: 5, lastSuccessDate: await day(-1) } });
  await apply(A, 'f', { earned: await day(0), focus: await day(0) });
  assert.equal((await profile(A)).streak, 6);
});

test('서버 지급은 옛 함수와 새 함수 가운데 하나로만 처리된다', async () => {
  await give(A, 10);
  const grant = async (key, amount) => (await admin(
    "insert into public.gem_grants (uid, amount, reason, source_key) values ($1, $2, 'attendance', $3) returning id",
    [A, amount, key]))[0].id;
  const fresh = await grant('one', 30);
  const taken = await grant('two', 100);
  await rpc(A, 'ack_gem_grants', { p_ids: [taken] });
  const run = () => rpc(A, 'ack_and_apply_grants', { p_ids: [fresh, taken] });
  assert.equal(await run(), 40);
  assert.equal(await run(), 40);
});

test('옛 계정 기록은 계정당 한 번만 옮기고 값을 낮추지 않는다', async () => {
  await give(A, 900);
  const first = await rpc(A, 'import_legacy_progress', {
    p_gems: 500, p_exp: 40, p_level: 3, p_streak: 4, p_last_day: await day(-1) });
  assert.deepEqual([first.gems, first.level, first.exp, first.streak], [900, 3, 40, 4]);
  const second = await rpc(A, 'import_legacy_progress', {
    p_gems: 99999, p_exp: 0, p_level: 5, p_streak: 99, p_last_day: await day(0) });
  assert.deepEqual(second, first);
  assert.equal((await profile(A)).level, 3);
});

test('장부의 기준값은 계정당 한 번만 정하고, 같은 시작을 다시 보내면 같게 답한다', async () => {
  await give(A, 500);
  const start = (opId, gems) => rpc(A, 'start_progress_ledger', {
    p_op_id: opId, p_gems: gems, p_exp: 40, p_level: 2, p_streak: null, p_last_day: null });
  const first = await start('phone', 700);
  assert.deepEqual([first.first, first.gems, first.level, first.exp], [true, 700, 2, 40]);
  await apply(A, 'earned', { gems: 100, earned: await day(0) });
  const again = await start('phone', 700);
  assert.deepEqual([again.first, again.gems], [true, 800]);
  const other = await start('tablet', 500);
  assert.deepEqual([other.first, other.gems], [false, 800]);
});

test('옛 값의 기기가 먼저 장부를 시작해도 서버의 더 큰 값은 남는다', async () => {
  await rpc(A, 'update_my_profile', { p_updates: {
    gems: 1000, level: 3, exp: 100, streak: 6, lastSuccessDate: await day(0) } });
  const got = await rpc(A, 'start_progress_ledger', {
    p_op_id: 'old', p_gems: 200, p_exp: 0, p_level: 1, p_streak: 2, p_last_day: await day(-9) });
  assert.deepEqual([got.first, got.gems, got.level, got.exp, got.streak, got.lastSuccessDate],
    [true, 1000, 3, 100, 6, await day(0)]);
});

test('옮긴 계정의 젬과 경험치는 증분으로만 바뀐다', async () => {
  await rpc(A, 'start_progress_ledger', { p_op_id: 'new', p_gems: 15, p_exp: 15, p_level: 1 });
  await apply(B, 'only-op', { gems: 7, exp: 7, earned: await day(0) });
  for (const uid of [A, B]) {
    await rpc(uid, 'update_my_profile', {
      p_updates: { gems: 1, exp: 1, level: 4, nickname: '새이름' } });
  }
  const got = async (uid) => {
    const { gems, exp, level, nickname } = await rpc(uid, 'get_my_profile');
    return [gems, exp, level, nickname];
  };
  assert.deepEqual(await got(A), [15, 15, 1, '새이름']);
  assert.deepEqual(await got(B), [7, 7, 1, '새이름']);
});

test('마지막 성공일이 같으면 더 긴 연속일을 남긴다', async () => {
  await rpc(A, 'update_my_profile', { p_updates: { streak: 2, lastSuccessDate: await day(0) } });
  const got = await rpc(A, 'start_progress_ledger', {
    p_op_id: 'phone', p_gems: 0, p_exp: 0, p_level: 1, p_streak: 5, p_last_day: await day(0) });
  assert.equal(got.streak, 5);
});

test('증감과 가져오기로 오른 레벨은 모임에 보이는 값에도 적는다', async () => {
  const shown = async (uid) =>
    (await as(uid, 'select avatar_level from public.mates where uid = auth.uid()'))[0].avatar_level;
  for (const uid of [A, B]) {
    await rpc(uid, 'update_my_profile', { p_updates: { nickname: '모임원', level: 1 } });
  }
  for (const offset of [-1, 0]) {
    await apply(A, 'e' + offset, { exp: 240, earned: await day(offset) });
  }
  await rpc(B, 'import_legacy_progress', {
    p_gems: 0, p_exp: 0, p_level: 3, p_streak: 0 });
  assert.deepEqual([await shown(A), await shown(B)], [2, 3]);
});

test('서버의 레벨 표는 앱의 것과 같다', async () => {
  const sql = readFileSync(new URL('20261226020000_progress_ops.sql', migrations), 'utf8');
  const app = readFileSync(new URL('../../lib/timer/reward_engine.dart', migrations), 'utf8');
  const floors = (text, pattern) => text.match(pattern)[1].split(',').map(Number);
  assert.deepEqual(
    floors(sql, /array\[([0-9, ]+)\]/),
    floors(app, /const floors = \[([0-9, ]+)\]/));
});
