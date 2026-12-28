import test, { before, beforeEach, afterEach } from 'node:test';
import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import { readFileSync } from 'node:fs';
import {
  createDb, giveBack, issue, mutation, OTHER_SCHOOL, SCHOOL, seed, users,
} from './harness.mjs';

const { headmaster, superAdmin, teacher3A } = users;
const T = (minute) => `2027-02-15T04:${String(minute).padStart(2, '0')}:00.000Z`;
let t;

before(async () => { t = await createDb(); });
beforeEach(() => t.db.exec('BEGIN'));
afterEach(() => t.db.exec('ROLLBACK'));

const statuses = (out) => out.results.map((r) => r.error_code ?? r.status);
const one = async (user, m) => (await t.push(user, [m])).results[0];
const addCopy = async (n) => {
  const id = randomUUID();
  await t.db.query(
    `INSERT INTO book_copies (id, school_id, book_id, copy_code) VALUES ($1, $2, $3, $4)`,
    [id, SCHOOL, seed.book, `TM-TM01-${String(n).padStart(6, '0')}`]);
  return id;
};
const addOtherSchool = () => t.db.exec(
  `INSERT INTO schools (id, code, name) VALUES ('${OTHER_SCHOOL}', 'TM02', 'Other')`);

// --- push basics -------------------------------------------------------------
test('contract sample push is applied', async () => {
  const sample = JSON.parse(readFileSync(new URL('../../docs/mocks/sync_push_sample.json', import.meta.url)));
  const out = await t.push(teacher3A, sample.mutations);
  assert.deepEqual(statuses(out), ['applied', 'applied']);
  assert.equal((await t.row('book_copies', seed.copyFree)).status, 'borrowed');
  assert.equal((await t.row('book_copies', seed.copyBorrowed)).status, 'on_shelf');
  assert.equal((await t.row('loans', seed.loanKavya)).status, 'returned');
});

test('retrying a push changes nothing and reports duplicate', async () => {
  const m = issue(seed.copyFree, seed.karthik, T(30));
  const first = await one(teacher3A, m);
  const second = await one(teacher3A, m);
  assert.equal(second.status, 'duplicate');
  assert.equal(second.server_version, first.server_version);
});

test('a rejected mutation does not stop the rest, and can be retried', async () => {
  const bad = mutation('book', { id: randomUUID(), title: 'X', language: 'fr' });
  const good = mutation('book', { id: randomUUID(), title: 'Y', language: 'en' });
  assert.deepEqual(statuses(await t.push(headmaster, [bad, good])), ['VALIDATION_ERROR', 'applied']);
  bad.payload.language = 'en';
  assert.equal((await one(headmaster, bad)).status, 'applied');
});

test('malformed mutations are rejected one by one', async () => {
  const bad = [
    { ...mutation('book', {}), idempotency_key: 'nope' },
    { ...mutation('book', { id: randomUUID(), title: 'A' }), client_timestamp: 'yesterday' },
    { ...mutation('book', null) },
    mutation('spaceship', { id: randomUUID() }),
    mutation('book', { id: randomUUID(), title: 'A' }, T(1), 'explode'),
    mutation('donation', { id: randomUUID() }),
  ];
  assert.deepEqual(new Set(statuses(await t.push(superAdmin, bad))), new Set(['VALIDATION_ERROR']));
});

test('batches over 100 are refused', () => assert.rejects(
  t.push(headmaster, Array.from({ length: 101 }, () => mutation('book', {}))),
  { code: 'PT400', message: 'VALIDATION_ERROR' }));

// --- access ------------------------------------------------------------------
test('signed-out, unassigned and deactivated users are refused', async () => {
  await assert.rejects(t.pull(null), { code: '42501' });
  await assert.rejects(t.pull({}), { code: 'PT401', message: 'UNAUTHENTICATED' });
  await addOtherSchool();
  await assert.rejects(t.pull(teacher3A, 0, 500, OTHER_SCHOOL), { code: 'PT403', message: 'FORBIDDEN_SCHOOL' });
  await assert.rejects(t.push(teacher3A, [], OTHER_SCHOOL), { message: 'FORBIDDEN_SCHOOL' });
  await t.db.query('UPDATE users SET is_active = FALSE WHERE id = $1', [teacher3A.app_user_id]);
  await assert.rejects(t.pull(teacher3A), { message: 'FORBIDDEN_SCHOOL' });
});

test('internal helpers cannot be called directly', async () => {
  await assert.rejects(t.rpc(teacher3A, 'private.close_notifications',
    { p_loan_id: seed.loanKavya, p_type: 'loan_conflict' }), { code: '42501' });
});

test('teachers cannot change the catalogue, students or settings', async () => {
  const out = await t.push(teacher3A, [
    mutation('book', { id: seed.book, title: 'Hacked' }),
    mutation('book_copy', { id: seed.copyFree, shelf: 'Z9' }),
    mutation('student', { id: seed.kavya, first_name: 'Hacked' }),
    mutation('school_settings', { school_id: SCHOOL, borrowing_limit: 9 }),
    mutation('wish_list_item', { id: randomUUID(), title: 'Mine', priority: 'low' }),
    mutation('loan', { id: seed.loanKavya, status: 'lost' }),
    mutation('loan', { id: seed.loanKavya }, T(1), 'soft_delete'),
  ]);
  assert.deepEqual(statuses(out), Array(7).fill('FORBIDDEN_ROLE'));
});

test('records of another school cannot be written or referenced', async () => {
  await addOtherSchool();
  const foreign = randomUUID();
  await t.db.query(`INSERT INTO books (id, school_id, title) VALUES ($1, $2, 'Theirs')`, [foreign, OTHER_SCHOOL]);
  const out = await t.push(headmaster, [
    mutation('book', { id: foreign, title: 'Stolen' }),
    mutation('book', { id: randomUUID(), school_id: OTHER_SCHOOL, title: 'X' }),
    mutation('book_copy', { id: randomUUID(), book_id: foreign, copy_code: 'TM-TM01-000050' }),
    mutation('book_copy', { id: randomUUID(), book_id: seed.book, copy_code: 'TM-TM02-000050' }),
  ]);
  assert.deepEqual(statuses(out).sort(),
    ['FORBIDDEN_SCHOOL', 'VALIDATION_ERROR', 'VALIDATION_ERROR', 'VALIDATION_ERROR']);
  assert.equal((await t.row('books', foreign)).title, 'Theirs');
});

// --- lending guards ----------------------------------------------------------
test('issue guards: inactive student, unknown copy, damaged copy, limit', async () => {
  assert.equal((await one(teacher3A, issue(seed.copyFree, seed.surya, T(1)))).error_code, 'STUDENT_INACTIVE');
  assert.equal((await one(teacher3A, issue(randomUUID(), seed.karthik, T(1)))).error_code, 'COPY_NOT_FOUND');
  const [a, b, c] = [await addCopy(11), await addCopy(12), await addCopy(13)];
  await t.db.query(`UPDATE book_copies SET status = 'damaged' WHERE id = $1`, [c]);
  assert.equal((await one(teacher3A, issue(c, seed.karthik, T(1)))).error_code, 'COPY_UNAVAILABLE');
  assert.deepEqual(statuses(await t.push(teacher3A, [
    issue(a, seed.karthik, T(1)), issue(b, seed.karthik, T(2)), issue(seed.copyFree, seed.karthik, T(3)),
  ])), ['applied', 'applied', 'BORROW_LIMIT_EXCEEDED']);
});

test('an inactive student can still return', async () => {
  assert.equal((await one(teacher3A, giveBack(seed.loanOverdue, T(1)))).status, 'applied');
});

test('returning twice keeps the first return', async () => {
  await one(teacher3A, giveBack(seed.loanKavya, T(1), 'fair'));
  assert.equal((await one(teacher3A, giveBack(seed.loanKavya, T(9), 'damaged'))).status, 'applied');
  assert.equal((await t.row('loans', seed.loanKavya)).condition_on_return, 'fair');
  assert.equal((await t.row('book_copies', seed.copyBorrowed)).status, 'on_shelf');
});

// --- conflicts (Q3) ----------------------------------------------------------
test('double issue: the later phone is flagged and the admin is told', async () => {
  const first = issue(seed.copyFree, seed.karthik, T(10));
  const later = issue(seed.copyFree, seed.anitha, T(20));
  await one(teacher3A, first);
  const out = await t.push(headmaster, [later]);
  assert.equal(out.results[0].status, 'conflict_flagged');
  assert.equal(out.results[0].error_code, 'DOUBLE_ISSUE_CONFLICT');
  assert.equal(out.results[0].conflict_with_loan_id, first.payload.id);
  assert.deepEqual(out.conflicts, [{ winning_loan_id: first.payload.id, losing_loan_id: later.payload.id }]);
  const notes = await t.rows(`SELECT * FROM admin_notifications WHERE type = 'loan_conflict'`);
  assert.deepEqual(notes.map((n) => n.ref_id), [later.payload.id]);
  // Losing the response and retrying must still report the conflict.
  assert.equal((await one(headmaster, later)).status, 'conflict_flagged');
});

test('double issue: an earlier issue that syncs late takes over', async () => {
  const later = issue(seed.copyFree, seed.anitha, T(20));
  const earlier = issue(seed.copyFree, seed.karthik, T(10));
  await one(headmaster, later);
  const out = await t.push(teacher3A, [earlier]);
  assert.equal(out.results[0].status, 'applied');
  assert.deepEqual(out.conflicts, [{ winning_loan_id: earlier.payload.id, losing_loan_id: later.payload.id }]);
  const loser = await t.row('loans', later.payload.id);
  assert.equal(loser.status, 'conflict_flagged');
  assert.equal(loser.conflict_with_loan_id, earlier.payload.id);
  assert.equal((await t.row('book_copies', seed.copyFree)).status, 'borrowed');
});

test('three phones: the earliest wins whatever the sync order', async () => {
  const [a, b, c] = [[10, seed.karthik], [20, seed.anitha], [30, seed.kavya]]
    .map(([m, s]) => issue(seed.copyFree, s, T(m)));
  for (const order of [[a, b, c], [c, b, a], [b, c, a], [c, a, b]]) {
    await t.db.exec('SAVEPOINT s');
    for (const m of order) await one(headmaster, m);
    assert.equal((await t.row('loans', a.payload.id)).status, 'active');
    for (const m of [b, c]) {
      const l = await t.row('loans', m.payload.id);
      assert.equal(l.status, 'conflict_flagged');
      assert.equal(l.conflict_with_loan_id, a.payload.id);
    }
    await t.db.exec('ROLLBACK TO s');
  }
});

test('issue, return, issue on two phones is not a conflict once all is synced', async () => {
  const a = issue(seed.copyFree, seed.karthik, T(10));
  const aBack = giveBack(a.payload.id, T(20));
  const b = issue(seed.copyFree, seed.anitha, T(30));
  for (const order of [[a, b, aBack], [b, a, aBack], [a, aBack, b]]) {
    await t.db.exec('SAVEPOINT s');
    for (const m of order) await one(headmaster, m);
    assert.equal((await t.row('loans', a.payload.id)).status, 'returned');
    assert.equal((await t.row('loans', b.payload.id)).status, 'active');
    assert.equal((await t.row('book_copies', seed.copyFree)).status, 'borrowed');
    const open = await t.rows(`SELECT 1 FROM admin_notifications WHERE type = 'loan_conflict' AND resolved_at IS NULL`);
    assert.equal(open.length, 0);
    await t.db.exec('ROLLBACK TO s');
  }
});

test('returning the flagged loan leaves the winner and copy alone', async () => {
  const a = issue(seed.copyFree, seed.karthik, T(10));
  const b = issue(seed.copyFree, seed.anitha, T(20));
  await t.push(headmaster, [a, b, giveBack(b.payload.id, T(30))]);
  assert.equal((await t.row('loans', a.payload.id)).status, 'active');
  assert.equal((await t.row('book_copies', seed.copyFree)).status, 'borrowed');
});

test('admin resolves a conflict either way; teachers cannot', async () => {
  const a = issue(seed.copyFree, seed.karthik, T(10));
  const b = issue(seed.copyFree, seed.anitha, T(20));
  await t.push(headmaster, [a, b]);
  const args = (w, l) => ({ p_winning_loan_id: w.payload.id, p_losing_loan_id: l.payload.id, p_resolution_note: 'ok' });
  await assert.rejects(t.rpc(teacher3A, 'resolve_loan_conflict', args(a, b)), { message: 'FORBIDDEN_ROLE' });
  for (const [w, l] of [[a, b], [b, a]]) {
    await t.db.exec('SAVEPOINT s');
    await t.rpc(headmaster, 'resolve_loan_conflict', args(w, l));
    await t.rpc(headmaster, 'resolve_loan_conflict', args(w, l)); // safe to repeat
    assert.equal((await t.row('loans', w.payload.id)).status, 'active');
    assert.equal((await t.row('loans', l.payload.id)).status, 'conflict_resolved');
    const open = await t.rows(`SELECT 1 FROM admin_notifications WHERE type = 'loan_conflict' AND resolved_at IS NULL`);
    assert.equal(open.length, 0);
    await t.db.exec('ROLLBACK TO s');
  }
  await assert.rejects(t.rpc(headmaster, 'resolve_loan_conflict',
    { p_winning_loan_id: a.payload.id, p_losing_loan_id: seed.loanKavya }), { message: 'VALIDATION_ERROR' });
});

// --- lost, damaged, wish list, reviews (F9, F10, F14) -------------------------
const wishes = (copy) => t.rows(
  `SELECT * FROM wish_list_items WHERE source_copy_id = $1 AND NOT is_deleted`, [copy]);

test('a teacher returning a damaged book leaves exactly one wish list item', async () => {
  const wish = mutation('wish_list_item', {
    id: randomUUID(), school_id: SCHOOL, source_copy_id: seed.copyBorrowed, title: 'Tampered', priority: 'high',
  }, T(5));
  const out = await t.push(teacher3A, [wish, giveBack(seed.loanKavya, T(5), 'damaged')]);
  assert.deepEqual(statuses(out), ['applied', 'applied']);
  const items = await wishes(seed.copyBorrowed);
  assert.deepEqual(items.map((w) => w.id), [wish.payload.id]);
  assert.notEqual(items[0].title, 'Tampered');
  assert.equal((await t.row('book_copies', seed.copyBorrowed)).status, 'damaged');
});

test('confirming lost, as the app sends it, leaves one wish list item', async () => {
  const wish = { id: randomUUID(), school_id: SCHOOL, source_copy_id: seed.copyOverdue, title: 'The Banyan Tree', priority: 'high' };
  const out = await t.push(headmaster, [
    mutation('book_copy', { id: seed.copyOverdue, status: 'lost', condition: 'good', is_deleted: false }, T(5)),
    mutation('loan', { id: seed.loanOverdue, status: 'lost' }, T(5)),
    mutation('wish_list_item', wish, T(5)),
  ]);
  assert.deepEqual(statuses(out), ['applied', 'applied', 'applied']);
  assert.equal((await t.row('loans', seed.loanOverdue)).status, 'lost');
  const copy = await t.row('book_copies', seed.copyOverdue);
  assert.equal(copy.status, 'lost');
  assert.equal(copy.shelf, 'B1'); // not in the payload, so untouched
  assert.deepEqual((await wishes(seed.copyOverdue)).map((w) => w.id), [wish.id]);
});

test('dismissing the 30-day prompt keeps the loan active', async () => {
  const id = randomUUID();
  await t.db.query(`INSERT INTO admin_notifications (id, school_id, type, title, body, ref_id)
    VALUES ($1, $2, 'overdue_lost_prompt', 't', 'b', $3)`, [id, SCHOOL, seed.loanOverdue]);
  assert.equal((await one(headmaster, mutation('notification_read', { id, is_read: true }))).status, 'applied');
  const n = await t.row('admin_notifications', id);
  assert.ok(n.is_read && n.resolved_at);
  assert.equal((await t.row('loans', seed.loanOverdue)).status, 'active');
});

test('a review takes its student and book from the loan', async () => {
  const review = (rating) => mutation('loan_review', {
    id: randomUUID(), loan_id: seed.loanKavya, student_id: seed.surya, rating, teacher_comment: 'Nice',
  });
  assert.equal((await one(teacher3A, review('loved'))).status, 'applied');
  assert.equal((await one(teacher3A, review('okay'))).status, 'applied');
  const rows = await t.rows('SELECT * FROM loan_reviews');
  assert.equal(rows.length, 1);
  assert.equal(rows[0].rating, 'okay');
  assert.equal(rows[0].student_id, seed.kavya);
});

// --- catalogue & settings ----------------------------------------------------
test('class, student, book and copy saved at one instant apply in any order', async () => {
  const [cls, student, book, copy] = Array.from({ length: 4 }, () => randomUUID());
  const out = await t.push(headmaster, [
    mutation('student', { id: student, class_id: cls, first_name: 'New', roll_number: '1', gender: 'girl', parent_phone: '+919876500000' }),
    mutation('book_copy', { id: copy, book_id: book, copy_code: 'TM-TM01-000077', status: 'on_shelf' }),
    mutation('book', { id: book, title: 'New', language: 'en' }),
    mutation('class', { id: cls, name: '6', section: 'B' }),
  ]);
  assert.deepEqual(statuses(out), Array(4).fill('applied'));
});

test('a stale copy edit cannot put a borrowed book back on the shelf', async () => {
  await one(headmaster, mutation('book_copy', { id: seed.copyBorrowed, shelf: 'C2', status: 'on_shelf' }));
  const copy = await t.row('book_copies', seed.copyBorrowed);
  assert.deepEqual([copy.status, copy.shelf], ['borrowed', 'C2']);
});

test('settings, templates and holidays merge onto the existing row', async () => {
  const out = await t.push(headmaster, [
    mutation('school_settings', { school_id: SCHOOL, borrowing_limit: 3, is_deleted: false }),
    mutation('reminder_template', { id: randomUUID(), reminder_type: 'overdue_day_1', channel: 'sms', language: 'ta', body_template: 'புதிது' }),
    mutation('school_holiday', { id: randomUUID(), holiday_date: '2027-01-14', label: 'Pongal 2' }),
    mutation('school_settings', { school_id: SCHOOL, borrowing_limit: 99 }),
  ]);
  assert.deepEqual(statuses(out), ['applied', 'applied', 'applied', 'VALIDATION_ERROR']);
  assert.equal((await t.row('school_settings', SCHOOL, 'school_id')).borrowing_limit, 3);
  assert.equal((await t.rows('SELECT 1 FROM school_holidays')).length, 1);
  assert.equal((await t.rows('SELECT 1 FROM reminder_templates')).length, 4);
});

test('deletes are soft, reach other phones, and free the roll number', async () => {
  const { next_version: since } = await t.pull(headmaster);
  assert.equal((await one(headmaster, mutation('student', { id: seed.karthik }, T(1), 'soft_delete'))).status, 'applied');
  const { changes } = await t.pull(headmaster, since);
  assert.deepEqual(changes.students.map((s) => [s.id, s.is_deleted]), [[seed.karthik, true]]);
  assert.equal((await one(headmaster, mutation('student', {
    id: randomUUID(), class_id: seed.class3A, first_name: 'Next', roll_number: '2', gender: 'boy', parent_phone: '+919876500001',
  }))).status, 'applied');
});

test('changes are audited with the person who made them', async () => {
  await one(headmaster, mutation('book', { id: seed.book, title: 'Renamed' }));
  const [log] = await t.rows(
    `SELECT * FROM audit_logs WHERE entity_id = $1 AND action = 'UPDATE'`, [seed.book]);
  assert.equal(log.actor_uid, headmaster.app_user_id);
  assert.equal(log.after_data.title, 'Renamed');
});

// --- pull --------------------------------------------------------------------
test('pull matches the contract sample shape', async () => {
  const sample = JSON.parse(readFileSync(new URL('../../docs/mocks/sync_pull_sample.json', import.meta.url)));
  const out = await t.pull(headmaster);
  assert.equal(out.has_more, false);
  for (const [table, rows] of Object.entries(sample.changes)) {
    assert.ok(Array.isArray(out.changes[table]), table);
    for (const key of Object.keys(rows[0] ?? {})) assert.ok(key in out.changes[table][0], `${table}.${key}`);
  }
});

test('parent phones reach only admins and that class’s teacher', async () => {
  const phones = async (user) => Object.fromEntries(
    (await t.pull(user)).changes.students.map((s) => [s.id, 'parent_phone' in s]));
  assert.deepEqual(await phones(teacher3A),
    { [seed.kavya]: true, [seed.karthik]: true, [seed.anitha]: false, [seed.surya]: false });
  assert.ok(Object.values(await phones(headmaster)).every(Boolean));
});

test('teachers see only their own user record; no one sees firebase_uid', async () => {
  assert.deepEqual((await t.pull(teacher3A)).changes.users.map((u) => u.id), [teacher3A.app_user_id]);
  const all = (await t.pull(headmaster)).changes.users;
  assert.equal(all.length, 3);
  assert.ok(all.every((u) => !('firebase_uid' in u)));
});

test('paging returns every row exactly once', async () => {
  const count = (p) => Object.values(p.changes).flat().length;
  const total = count(await t.pull(headmaster));
  let since = 0; let seen = 0; let page; let pages = 0;
  do {
    page = await t.pull(headmaster, since, 4);
    seen += count(page);
    since = page.next_version;
    assert.ok(++pages < 50);
  } while (page.has_more);
  assert.equal(seen, total);
  assert.equal(count(await t.pull(headmaster, since)), 0);
});
