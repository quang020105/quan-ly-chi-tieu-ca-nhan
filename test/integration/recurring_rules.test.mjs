import assert from 'node:assert/strict';
import test from 'node:test';

const project = 'demo-personal-expense';
const host = process.env.FIRESTORE_EMULATOR_HOST, authHost = process.env.FIREBASE_AUTH_EMULATOR_HOST;
if (!host || !authHost) throw new Error('Run with Firebase emulators:exec');
const base = `http://${host}/v1/projects/${project}/databases/(default)/documents`;
const admin = { idToken: 'owner' };
const name = (path) => `projects/${project}/databases/(default)/documents/${path}`;
const int = (value) => ({ integerValue: `${value}` });
const str = (value) => ({ stringValue: value });
const map = (fields) => ({ mapValue: { fields } });
const dayMap = (date) => map({ year: int(date.year), month: int(date.month), day: int(date.day) });
const keyDate = (date) => date.year * 10000 + date.month * 100 + date.day;
function today(offset = 0) {
  const local = new Date(Date.now() + (7 + offset * 24) * 3600000);
  return { year: local.getUTCFullYear(), month: local.getUTCMonth() + 1, day: local.getUTCDate() };
}
function advance(date, frequency) {
  if (frequency === 'month') {
    const next = new Date(Date.UTC(date.year, date.month, 1));
    const last = new Date(Date.UTC(next.getUTCFullYear(), next.getUTCMonth() + 1, 0)).getUTCDate();
    return { year: next.getUTCFullYear(), month: next.getUTCMonth() + 1, day: Math.min(date.day, last) };
  }
  const next = new Date(Date.UTC(date.year, date.month - 1, date.day + (frequency === 'week' ? 7 : 1)));
  return { year: next.getUTCFullYear(), month: next.getUTCMonth() + 1, day: next.getUTCDate() };
}
async function request(method, path, user, body) {
  const response = await fetch(`${base}${path.startsWith(':') ? '' : '/'}${path}`, {
    method, headers: { 'Content-Type': 'application/json', ...(user ? { Authorization: `Bearer ${user.idToken}` } : {}) },
    body: body && JSON.stringify(body) });
  return { status: response.status, data: await response.json() };
}
async function register(label) {
  const response = await fetch(`http://${authHost}/identitytoolkit.googleapis.com/v1/accounts:signUp?key=fake-key`, {
    method: 'POST', headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ email: `recurring-${label}-${Date.now()}@example.com`, password: 'test-password', returnSecureToken: true }) });
  assert.equal(response.status, 200); return response.json();
}
const commit = (user, writes) => request('POST', ':commit', user, { writes });
const write = (path, fields) => ({ update: { name: name(path), fields } });
function schedule(uid, date = today(), frequency = 'day', end = null) {
  return { ownerId: str(uid), type: str('expense'), amount: int(100), categoryId: str('e'), categoryName: str('Điện'), note: str('recurring'),
    frequency: str(frequency), status: str('active'), nextDueDate: dayMap(date), nextDueKey: int(keyDate(date)),
    endDate: end ? dayMap(end) : { nullValue: null }, revision: int(0), lastOccurrenceKey: { nullValue: null } };
}
function occurrence(uid, id, source, due = today(), frequency = 'day') {
  const key = `recurring_${id}_${keyDate(due)}`, next = advance(due, frequency);
  const payload = { type: source.type, amount: source.amount, categoryId: source.categoryId, note: source.note,
    transactionDate: dayMap(due), dateKey: int(keyDate(due)) };
  const financial = { ...payload, ownerId: str(uid), requestId: str(key), categoryName: source.categoryName };
  return { key, writes: [write(`users/${uid}/transactions/${key}`, financial),
    write(`users/${uid}/transactionRequests/${key}`, { ownerId: str(uid), transactionId: str(key), payload: map(payload) }),
    write(`users/${uid}/recurringOccurrences/${key}`, { ownerId: str(uid), scheduleId: str(id), dueDate: dayMap(due), dueKey: int(keyDate(due)), transactionId: str(key) }),
    write(`users/${uid}/recurringSchedules/${id}`, { ...source, nextDueDate: dayMap(next), nextDueKey: int(keyDate(next)), revision: int(1), lastOccurrenceKey: str(key) })] };
}
test('one recurring module: scoped CRUD and atomic exactly-once occurrence', async (t) => {
  const a = await register('a'), b = await register('b'), uid = a.localId;
  const category = { ownerId: str(uid), type: str('expense'), name: str('Điện') };
  const categoryPath = `users/${uid}/categories/e`;
  assert.equal((await request('PATCH', categoryPath, a, { fields: category })).status, 200);
  const create = async (id, source) => {
    const result = await request('PATCH', `users/${uid}/recurringSchedules/${id}`, a, { fields: source });
    assert.equal(result.status, 200, JSON.stringify(result.data));
  };
  const denied = async (id, source, due = today(), frequency = 'day') => {
    await create(id, source); const attempt = occurrence(uid, id, source, due, frequency);
    const result = await commit(a, attempt.writes); assert.equal(result.status, 403, JSON.stringify(result.data));
    for (const collection of ['transactions', 'transactionRequests', 'recurringOccurrences']) {
      assert.equal((await request('GET', `users/${uid}/${collection}/${attempt.key}`, admin)).status, 404);
    }
    assert.deepEqual((await request('GET', `users/${uid}/recurringSchedules/${id}`, a)).data.fields, source);
  };
  await t.test('frequency/status/schema and amount validated on schedule save', async () => {
    for (const overrides of [{ frequency: str('year') }, { status: str('completed') }, { amount: int(0) },
      { amount: int(1000000001) }, { amount: { doubleValue: 1.5 } }, { ownerId: str(b.localId) }]) {
      assert.equal((await request('PATCH', `users/${uid}/recurringSchedules/invalid`, a, { fields: { ...schedule(uid), ...overrides } })).status, 403);
    }
  });
  await t.test('each missing atomic component denies the entire commit', async () => {
    for (let missing = 0; missing < 4; missing++) {
      const id = `partial-${missing}`, source = schedule(uid); await create(id, source);
      const attempt = occurrence(uid, id, source);
      assert.equal((await commit(a, attempt.writes.filter((_, i) => i !== missing))).status, 403);
      for (const collection of ['transactions', 'transactionRequests', 'recurringOccurrences']) {
        assert.equal((await request('GET', `users/${uid}/${collection}/${attempt.key}`, admin)).status, 404);
      }
      assert.deepEqual((await request('GET', `users/${uid}/recurringSchedules/${id}`, a)).data.fields, source);
    }
  });
  await t.test('paused, not due, after end date cannot produce transactions', async () => {
    const paused = { ...schedule(uid), status: str('paused'), revision: int(1) };
    await create('paused', schedule(uid));
    assert.equal((await request('PATCH', `users/${uid}/recurringSchedules/paused`, a, { fields: paused })).status, 200);
    assert.equal((await commit(a, occurrence(uid, 'paused', paused).writes)).status, 403);
    await denied('future', schedule(uid, today(1)), today(1));
    await denied('expired', schedule(uid, today(), 'day', today(-1)));
  });
  await t.test('today and overdue, inclusive end dates, ordinary financial collection', async () => {
    for (const [id, due, end] of [['today', today(), today()], ['overdue', today(-1), today()]]) {
      const source = schedule(uid, due, 'day', end); await create(id, source);
      const attempt = occurrence(uid, id, source, due);
      const result = await commit(a, attempt.writes); assert.equal(result.status, 200, JSON.stringify(result.data));
      const financial = await request('GET', `users/${uid}/transactions/${attempt.key}`, a);
      assert.equal(financial.data.fields.dateKey.integerValue, `${keyDate(due)}`);
      assert.equal(financial.data.fields.amount.integerValue, '100');
      assert.equal((await request('GET', `users/${uid}/recurringOccurrences/${attempt.key}`, a)).status, 200);
    }
  });
  await t.test('DAY/WEEK/MONTH calculation and month-end policy enforced', async () => {
    for (const [id, due, frequency] of [['day-year', {year: today().year - 1, month: 12, day: 31}, 'day'],
      ['week-year', {year: today().year - 1, month: 12, day: 28}, 'week'],
      ['month-end', {year: today().year - 1, month: 1, day: 31}, 'month']]) {
      const source = schedule(uid, due, frequency); await create(id, source);
      const attempt = occurrence(uid, id, source, due, frequency);
      const wrong = structuredClone(attempt.writes); wrong[3].update.fields.nextDueDate = dayMap(due); wrong[3].update.fields.nextDueKey = int(keyDate(due));
      assert.equal((await commit(a, wrong)).status, 403);
      const result = await commit(a, attempt.writes); assert.equal(result.status, 200, JSON.stringify(result.data));
    }
  });
  await t.test('missing/foreign/wrong-type category leaves no partial state', async () => {
    for (const variant of ['missing', 'foreign', 'type']) {
      const id = `category-${variant}`, source = schedule(uid); await create(id, source);
      if (variant === 'missing') await request('DELETE', categoryPath, admin);
      else await request('PATCH', categoryPath, admin, { fields: { ...category, ...(variant === 'foreign' ? { ownerId: str(b.localId) } : { type: str('income') }) } });
      const attempt = occurrence(uid, id, source); assert.equal((await commit(a, attempt.writes)).status, 403);
      assert.equal((await request('GET', `users/${uid}/recurringOccurrences/${attempt.key}`, admin)).status, 404);
      await request('PATCH', categoryPath, admin, { fields: category });
    }
  });
  await t.test('concurrent/replayed occurrences cannot duplicate or modify immutable receipts', async () => {
    const source = schedule(uid); await create('race', source); const attempt = occurrence(uid, 'race', source);
    const results = await Promise.all([commit(a, attempt.writes), commit(a, attempt.writes)]);
    assert.equal(results.filter((r) => r.status === 200).length, 1);
    assert.equal((await commit(a, attempt.writes)).status, 403);
    assert.equal((await request('DELETE', `users/${uid}/recurringOccurrences/${attempt.key}`, a)).status, 403);
    assert.equal((await request('DELETE', `users/${uid}/transactions/${attempt.key}`, a)).status, 200);
    assert.equal((await commit(a, attempt.writes)).status, 403);
    assert.equal((await request('GET', `users/${uid}/transactions/${attempt.key}`, a)).status, 404);
  });
  await t.test('ownership and schedule deletion preserve financial history', async () => {
    const source = schedule(uid); await create('privacy', source); const attempt = occurrence(uid, 'privacy', source);
    assert.equal((await commit(a, attempt.writes)).status, 200);
    for (const user of [b, null]) {
      assert.equal((await request('GET', `users/${uid}/recurringSchedules/privacy`, user)).status, 403);
      assert.equal((await request('DELETE', `users/${uid}/recurringSchedules/privacy`, user)).status, 403);
      assert.equal((await request('GET', `users/${uid}/recurringOccurrences/${attempt.key}`, user)).status, 403);
    }
    assert.equal((await request('DELETE', `users/${uid}/recurringSchedules/privacy`, a)).status, 200);
    assert.equal((await request('GET', `users/${uid}/transactions/${attempt.key}`, a)).status, 200);
  });
});
