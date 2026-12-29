import test, { before, beforeEach, afterEach } from 'node:test';
import assert from 'node:assert/strict';
import { createDb, giveBack, mutation, SCHOOL, seed, users } from './harness.mjs';
import { reminderSender } from '../functions/_shared/reminder_sender.ts';
import { smsProvider } from '../functions/_shared/sms.ts';

// 2027-02-15 is a Monday.
const MON = '2027-02-15'; const FRI = '2027-02-19'; const SAT = '2027-02-20';
const SUN = '2027-02-21'; const NEXT_MON = '2027-02-22';
let t;

before(async () => { t = await createDb(); });
beforeEach(async () => {
  await t.db.exec('BEGIN');
  // Only Kavya's loan matters unless a test says otherwise.
  await t.db.query(`UPDATE loans SET status = 'returned' WHERE id = $1`, [seed.loanOverdue]);
});
afterEach(() => t.db.exec('ROLLBACK'));

const daysLate = (days, on, loan = seed.loanKavya) =>
  t.db.query(`UPDATE loans SET due_date = $1::date - $2::int, status = 'active' WHERE id = $3`, [on, days, loan]);
const run = async (day) =>
  (await t.rows('SELECT private.queue_overdue_reminders($1::date) AS n', [day]))[0].n;
const reminders = () => t.rows(
  `SELECT reminder_type AS type, status, sent_date::text AS day, error_detail, provider_msg_id
   FROM reminders ORDER BY sent_date, created_at`);
const prompts = () => t.rows(`SELECT * FROM admin_notifications WHERE type = 'overdue_lost_prompt'`);
const claim = async () => (await t.rows('SELECT claim_reminders() AS out'))[0].out;
const markSent = () => t.db.exec(`UPDATE reminders SET status = 'sent' WHERE status = 'queued'`);

// --- cadence -----------------------------------------------------------------
for (const [days, type] of [
  [-1, null], [0, null], [1, 'overdue_day_1'], [6, 'overdue_day_1'], [7, 'overdue_day_7'], [29, 'overdue_day_7'],
]) {
  test(`${days} days late: ${type ?? 'nothing'}`, async () => {
    await daysLate(days, MON);
    assert.equal(await run(MON), type ? 1 : 0);
    assert.deepEqual((await reminders()).map((r) => [r.type, r.status]), type ? [[type, 'queued']] : []);
    assert.equal((await prompts()).length, 0);
  });
}

test('30 days late: the admin is asked once, no SMS, and "keep overdue" is final', async () => {
  await daysLate(30, MON);
  assert.equal(await run(MON), 0);
  assert.equal(await run(MON), 0);
  const [prompt, ...rest] = await prompts();
  assert.equal(rest.length, 0);
  assert.equal(prompt.ref_id, seed.loanKavya);
  assert.ok(!prompt.body.includes('+91'));
  await t.push(users.headmaster, [mutation('notification_read', { id: prompt.id })]);
  await run(FRI);
  assert.equal((await prompts()).length, 1);
  assert.equal((await t.row('loans', seed.loanKavya)).status, 'active');
});

test('each school’s own timings are used', async () => {
  await t.db.exec('UPDATE school_settings SET reminder_day_1 = 3, reminder_day_2 = 5, lost_prompt_days = 10');
  for (const [days, type] of [[2, undefined], [3, 'overdue_day_1'], [5, 'overdue_day_7'], [10, undefined]]) {
    await t.db.exec('SAVEPOINT s');
    await daysLate(days, MON);
    await run(MON);
    assert.equal((await reminders())[0]?.type, type);
    assert.equal((await prompts()).length, days === 10 ? 1 : 0);
    await t.db.exec('ROLLBACK TO s');
  }
});

test('returned, flagged and deleted loans, and closed schools, are left alone', async () => {
  await daysLate(1, MON);
  for (const sql of [
    `UPDATE loans SET status = 'returned'`, `UPDATE loans SET status = 'conflict_flagged'`,
    'UPDATE loans SET is_deleted = TRUE', 'UPDATE schools SET is_active = FALSE',
  ]) {
    await t.db.exec(`SAVEPOINT s; ${sql}`);
    assert.equal(await run(MON), 0, sql);
    await t.db.exec('ROLLBACK TO s');
  }
});

test('an inactive student’s parent is still reminded', async () => {
  await daysLate(1, MON, seed.loanOverdue);
  assert.equal(await run(MON), 1);
});

// --- school days -------------------------------------------------------------
test('Sunday is skipped and the reminder goes out on Monday', async () => {
  await daysLate(1, SUN);
  assert.equal(await run(SUN), 0);
  assert.equal(await run(NEXT_MON), 1);
});

test('Saturday follows the school’s setting', async () => {
  await daysLate(1, SAT);
  await t.db.exec('SAVEPOINT s; UPDATE school_settings SET skip_saturdays = TRUE');
  assert.equal(await run(SAT), 0);
  await t.db.exec('ROLLBACK TO s; UPDATE school_settings SET skip_saturdays = FALSE');
  assert.equal(await run(SAT), 1);
});

test('holidays are skipped, for SMS and Lost prompts, until the holiday is deleted', async () => {
  await t.db.query(`INSERT INTO school_holidays (school_id, holiday_date, label) VALUES ($1, $2, 'H')`, [SCHOOL, MON]);
  await daysLate(1, MON);
  await daysLate(40, MON, seed.loanOverdue);
  assert.equal(await run(MON), 0);
  assert.equal((await prompts()).length, 0);
  await t.db.exec('UPDATE school_holidays SET is_deleted = TRUE');
  assert.equal(await run(MON), 1);
  assert.equal((await prompts()).length, 1);
});

// --- no duplicates -----------------------------------------------------------
test('running twice, and on later days, never repeats a message', async () => {
  await daysLate(1, MON);
  assert.equal(await run(MON), 1);
  assert.equal(await run(MON), 0);
  await markSent();
  assert.equal(await run(MON), 0);
  assert.equal(await run(FRI), 0); // 5 days late
  assert.equal(await run(NEXT_MON), 1); // 8 days late: the second reminder
  assert.deepEqual((await reminders()).map((r) => r.type), ['overdue_day_1', 'overdue_day_7']);
});

test('a claimed reminder is never handed out twice', async () => {
  await daysLate(1, MON);
  await run(MON);
  assert.equal((await claim()).length, 1);
  assert.equal((await claim()).length, 0);
  assert.equal(await run(MON), 0);
});

test('an unconfirmed send is closed and retried on the next school day only', async () => {
  await daysLate(1, MON);
  await run(MON);
  await claim(); // the sender dies here
  assert.equal(await run('2027-02-16'), 1);
  assert.deepEqual((await reminders()).map((r) => [r.day, r.status]),
    [[MON, 'failed'], ['2027-02-16', 'queued']]);
});

test('a book returned before sending is not texted about', async () => {
  await daysLate(1, MON);
  await run(MON);
  await t.push(users.teacher3A, [giveBack(seed.loanKavya, '2027-02-15T02:30:00.000Z')]);
  assert.equal((await claim()).length, 0);
});

test('a missing template is recorded once a day and still flags the child', async () => {
  await t.db.exec(`UPDATE reminder_templates SET is_active = FALSE WHERE language = 'ta'`);
  await daysLate(7, MON);
  assert.equal(await run(MON), 0);
  assert.equal(await run(MON), 0);
  assert.deepEqual((await reminders()).map((r) => [r.type, r.status, r.error_detail]),
    [['overdue_day_7', 'failed', 'No active SMS template.']]);
});

// --- message text ------------------------------------------------------------
test('the message uses the school language, name, title and due date', async () => {
  await daysLate(1, MON);
  await run(MON);
  const [sms] = await claim();
  assert.equal(sms.phone, '+919876543210');
  assert.equal(sms.message, 'Kavya: "பூனைக்குட்டி பயணங்கள்" (14-02-2027) நூலை திருப்பவும்.');
  await t.db.exec(`ROLLBACK; BEGIN; UPDATE school_settings SET default_language = 'en'`);
  await daysLate(1, MON);
  await run(MON);
  assert.match((await claim())[0].message, /^Library reminder: Kavya, please return .* \(due 14-02-2027\)\.$/);
});

test('long titles are shortened to keep Tamil SMS within 70 characters', async () => {
  const render = async (title, language = 'ta') => (await t.rows(
    `SELECT private.render_sms(body_template, language, 'Karthik', $1, '2027-02-14') AS m
     FROM reminder_templates WHERE reminder_type = 'overdue_day_1' AND language = $2`, [title, language]))[0].m;
  const letters = 'பூனைக்குட்டி'.repeat(6);
  for (let cut = 0; cut < 12; cut++) {
    const message = await render(letters.slice(cut));
    assert.ok(message.length <= 70, `${message.length}`);
    const shown = message.match(/"(.*)…"/)[1];
    assert.ok(!/^[\u0BBE-\u0BCD]/.test(letters.slice(cut + shown.length)), 'cut inside a letter');
  }
  assert.ok((await render(letters, 'en')).includes(letters));
});

// --- access & scheduling -----------------------------------------------------
test('signed-in users cannot claim, finish or start reminders', async () => {
  for (const user of [users.teacher3A, users.superAdmin, null]) {
    await assert.rejects(t.rpc(user, 'claim_reminders', {}), { code: '42501' });
    await assert.rejects(t.rpc(user, 'finish_reminder', { p_id: seed.loanKavya, p_sent: true }), { code: '42501' });
    await assert.rejects(t.rpc(user, 'private.start_reminder_run', {}), { code: '42501' });
  }
});

test('the daily run calls the Edge Function only when there is something to send', async () => {
  const today = (await t.rows(`SELECT (now() AT TIME ZONE 'Asia/Kolkata')::date::text AS d`))[0].d;
  // Keep today a school day whenever this test happens to run.
  await t.db.exec(`CREATE OR REPLACE FUNCTION private.is_school_day(p_school_id UUID, p_date DATE)
    RETURNS BOOLEAN LANGUAGE sql AS 'SELECT TRUE';
    CREATE SCHEMA vault; CREATE SCHEMA net;
    CREATE TABLE vault.decrypted_secrets (name TEXT, decrypted_secret TEXT);
    CREATE TABLE net.calls (url TEXT, headers JSONB);
    CREATE FUNCTION net.http_post(url TEXT, headers JSONB, body JSONB, timeout_milliseconds INT)
      RETURNS BIGINT LANGUAGE sql AS 'INSERT INTO net.calls VALUES (url, headers); SELECT 1::bigint'`);
  const start = () => t.db.exec('SELECT private.start_reminder_run()');
  const calls = () => t.rows('SELECT * FROM net.calls');

  await start();
  assert.equal((await calls()).length, 0); // nothing overdue
  await daysLate(1, today);
  await t.db.exec('SAVEPOINT s');
  await start();
  assert.equal((await calls()).length, 0); // secrets missing: queued, not sent
  assert.equal((await reminders()).length, 1);
  await t.db.exec(`ROLLBACK TO s;
    INSERT INTO vault.decrypted_secrets VALUES ('project_url', 'https://p'), ('reminder_cron_secret', 'shh')`);
  await start();
  const [sent] = await calls();
  assert.equal(sent.url, 'https://p/functions/v1/send-reminders');
  assert.equal(sent.headers['x-cron-secret'], 'shh');
});

// --- Edge Function, against the real database --------------------------------
const sender = (over = {}) => reminderSender({
  supabaseUrl: 'http://db', serviceRoleKey: 'service', cronSecret: 'shh', sendSms: smsProvider('stub'),
  fetch: async (url, { body, headers }) => {
    assert.equal(headers.Authorization, 'Bearer service');
    const args = JSON.parse(body);
    const keys = Object.keys(args);
    const { rows } = await t.db.query(
      `SELECT ${url.split('/').pop()}(${keys.map((k, i) => `${k} => $${i + 1}`)}) AS out`, Object.values(args));
    return new Response(JSON.stringify(rows[0].out));
  },
  ...over,
});
const post = (secret = 'shh') => new Request('http://x', { method: 'POST', headers: { 'x-cron-secret': secret } });

test('stub provider: queued reminders end up sent, once', async () => {
  await daysLate(1, MON);
  await run(MON);
  assert.deepEqual(await (await sender()(post())).json(), { sent: 1, failed: 0 });
  assert.deepEqual(await (await sender()(post())).json(), { sent: 0, failed: 0 });
  const [r] = await reminders();
  assert.equal(r.status, 'sent');
  assert.match(r.provider_msg_id, /^stub-/);
});

test('a failed SMS is recorded, does not stop the others, and is retried', async () => {
  await daysLate(1, MON);
  await daysLate(7, MON, seed.loanOverdue);
  await run(MON);
  const sendSms = async ({ message }) => { if (message.includes('Kavya')) throw new Error('DND number'); return 'ok-1'; };
  assert.deepEqual(await (await sender({ sendSms })(post())).json(), { sent: 1, failed: 1 });
  assert.deepEqual((await reminders()).map((r) => [r.type, r.status, r.error_detail]).sort(),
    [['overdue_day_1', 'failed', 'DND number'], ['overdue_day_7', 'sent', null]]);
  assert.equal(await run('2027-02-16'), 1);
});

test('no provider or a wrong secret sends nothing and keeps the queue', async () => {
  await daysLate(1, MON);
  await run(MON);
  assert.equal(smsProvider(undefined), null);
  assert.equal((await sender({ sendSms: null })(post())).status, 503);
  assert.equal((await sender()(post('guess'))).status, 401);
  assert.equal((await sender({ cronSecret: undefined })(post(''))).status, 401);
  assert.equal((await claim()).length, 1);
});
