import { readFileSync, readdirSync } from 'node:fs';
import { PGlite } from '@electric-sql/pglite';

const migrations = new URL('../migrations/', import.meta.url);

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

/** 마이그레이션을 모두 적용한 빈 데이터베이스와, 사용자로서 부르는 도구. */
export async function openDatabase() {
  const db = new PGlite();
  await db.exec(bootstrap);
  for (const file of readdirSync(migrations).filter((f) => f.endsWith('.sql')).sort()) {
    await db.exec(readFileSync(new URL(file, migrations), 'utf8'));
  }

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
  return { db, as, rpc, admin };
}
