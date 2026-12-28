// Runs the real migrations and seed.sql in PGlite (Postgres compiled to WASM),
// with the few pieces Supabase normally provides stubbed below.
import { readFileSync, readdirSync } from 'node:fs';
import { randomUUID } from 'node:crypto';
import { PGlite } from '@electric-sql/pglite';
import { pgcrypto } from '@electric-sql/pglite/contrib/pgcrypto';

const root = new URL('../', import.meta.url);

const supabaseShim = `
  CREATE ROLE anon NOLOGIN;
  CREATE ROLE authenticated NOLOGIN;
  CREATE ROLE service_role NOLOGIN BYPASSRLS;
  GRANT USAGE ON SCHEMA public TO anon, authenticated, service_role;
  ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT ALL ON TABLES TO anon, authenticated, service_role;
  ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT ALL ON FUNCTIONS TO anon, authenticated, service_role;
  ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT ALL ON SEQUENCES TO anon, authenticated, service_role;
  CREATE SCHEMA auth;
  GRANT USAGE ON SCHEMA auth TO anon, authenticated, service_role;
  CREATE FUNCTION auth.jwt() RETURNS jsonb LANGUAGE sql STABLE AS
    $$ SELECT NULLIF(current_setting('request.jwt.claims', true), '')::jsonb $$;`;

export const setupSql = () => [
  supabaseShim,
  ...readdirSync(new URL('migrations/', root)).sort()
    .map((f) => readFileSync(new URL(`migrations/${f}`, root), 'utf8')),
  readFileSync(new URL('seed.sql', root), 'utf8'),
];

export const SCHOOL = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
export const OTHER_SCHOOL = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';
export const users = {
  superAdmin: { app_user_id: '11111111-1111-4111-8111-111111111111', app_role: 'super_admin' },
  headmaster: { app_user_id: '11111111-1111-4111-8111-111111111112', app_role: 'school_admin' },
  teacher3A: { app_user_id: '11111111-1111-4111-8111-111111111113', app_role: 'teacher' },
};
export const seed = {
  class3A: 'c0000003-0000-4000-8000-000000000003',
  kavya: '50000001-0000-4000-8000-000000000001', // 3A, holds loanKavya
  karthik: '50000001-0000-4000-8000-000000000002', // 3A
  anitha: '50000001-0000-4000-8000-000000000003', // 4A
  surya: '50000001-0000-4000-8000-000000000004', // inactive, holds loanOverdue
  book: 'b0000001-0000-4000-8000-000000000001',
  copyBorrowed: 'd0000001-0000-4000-8000-000000000001',
  copyFree: 'd0000002-0000-4000-8000-000000000002',
  copyOverdue: 'd0000003-0000-4000-8000-000000000003',
  loanKavya: 'e0000001-0000-4000-8000-000000000001',
  loanOverdue: 'e0000002-0000-4000-8000-000000000002',
};

export async function createDb() {
  const db = await PGlite.create({ extensions: { pgcrypto } });
  for (const sql of setupSql()) await db.exec(sql);

  /** Calls an RPC as a signed-in user, like PostgREST does. */
  async function rpc(user, name, args) {
    const keys = Object.keys(args);
    await db.exec('SAVEPOINT call');
    try {
      await db.query(`SELECT set_config('request.jwt.claims', $1, true)`,
        [user ? JSON.stringify({ role: 'authenticated', ...user }) : '']);
      await db.exec(`SET LOCAL ROLE ${user ? 'authenticated' : 'anon'}`);
      const { rows } = await db.query(
        `SELECT ${name}(${keys.map((k, i) => `${k} => $${i + 1}`).join(', ')}) AS out`,
        keys.map((k) => args[k]));
      await db.exec('RESET ROLE');
      return rows[0].out;
    } catch (e) {
      await db.exec('ROLLBACK TO SAVEPOINT call');
      throw e;
    }
  }

  return {
    db,
    rpc,
    push: (user, mutations, school = SCHOOL) => rpc(user, 'sync_push',
      { p_school_id: school, p_device_id: 'test-phone', p_mutations: mutations }),
    pull: (user, since = 0, limit = 500, school = SCHOOL) => rpc(user, 'sync_pull',
      { p_school_id: school, p_since_version: since, p_limit: limit }),
    row: async (table, id, key = 'id') =>
      (await db.query(`SELECT * FROM ${table} WHERE ${key} = $1`, [id])).rows[0],
    rows: async (sql, params) => (await db.query(sql, params)).rows,
  };
}

export const mutation = (entity, payload, at = '2027-02-15T04:30:00.000Z', op = 'upsert') => ({
  idempotency_key: randomUUID(), entity, op, client_timestamp: at, payload,
});

export const issue = (copy, student, at, id = randomUUID()) => mutation('loan', {
  id, school_id: SCHOOL, copy_id: copy, student_id: student, issued_by_user_id: null,
  issued_at_client: at, due_date: '2027-02-22', status: 'active',
  condition_on_issue: 'good', is_deleted: false,
}, at);

export const giveBack = (loan, at, condition = 'good') => mutation('loan_return', {
  loan_id: loan, returned_at_client: at, returned_to_user_id: null,
  condition_on_return: condition, notes: null,
}, at);
