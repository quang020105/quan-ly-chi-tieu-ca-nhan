import assert from 'node:assert/strict';
import test from 'node:test';

const project = 'demo-personal-expense';
const host = process.env.FIRESTORE_EMULATOR_HOST;
const authHost = process.env.FIREBASE_AUTH_EMULATOR_HOST;
if (!host || !authHost) throw new Error('Run through firebase emulators:exec');
const base = `http://${host}/v1/projects/${project}/databases/(default)/documents`;
const admin = { idToken: 'owner' };
const name = (path) => `projects/${project}/databases/(default)/documents/${path}`;
const integer = (value) => ({ integerValue: `${value}` });

async function request(method, path, user, body) {
  const headers = { 'Content-Type': 'application/json' };
  if (user) headers.Authorization = `Bearer ${user.idToken}`;
  const response = await fetch(`${base}${path.startsWith(':') ? '' : '/'}${path}`, {
    method, headers, body: body && JSON.stringify(body),
  });
  return { status: response.status, data: await response.json() };
}
async function register(label) {
  const response = await fetch(`http://${authHost}/identitytoolkit.googleapis.com/v1/accounts:signUp?key=fake-key`, {
    method: 'POST', headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ email: `contribution-${label}-${Date.now()}@example.com`, password: 'test-password', returnSecureToken: true }),
  });
  assert.equal(response.status, 200); return response.json();
}
function goalFields(uid) {
  return { ownerId: { stringValue: uid }, name: { stringValue: 'Goal' }, targetAmount: integer(100),
    savedAmount: integer(0), deadline: { nullValue: null } };
}
function ledgerFields(uid, goalId, entries, total, last) {
  return { ownerId: { stringValue: uid }, goalId: { stringValue: goalId }, entries: { mapValue: { fields: entries } },
    totalAmount: Number.isInteger(total) ? integer(total) : { doubleValue: total }, lastContributionId: { stringValue: last } };
}
function contribution(amount) {
  return { mapValue: { fields: { amount: Number.isInteger(amount) ? integer(amount) : { doubleValue: amount },
    createdAt: { timestampValue: '2026-10-08T02:00:00Z' } } } };
}
async function prepare(uid, goalId, amount, id, user) {
  const goalPath = `users/${uid}/savingsGoals/${goalId}`;
  const ledgerPath = `users/${uid}/savingsContributions/${goalId}`;
  const goal = await request('GET', goalPath, user);
  assert.equal(goal.status, 200);
  const ledger = await request('GET', ledgerPath, user);
  assert.ok([200, 404].includes(ledger.status));
  const entries = ledger.status === 200 ? ledger.data.fields.entries.mapValue.fields ?? {} : goal.data.fields.contributions?.mapValue.fields ?? {};
  const total = Number(goal.data.fields.savedAmount.integerValue) + amount;
  const nextGoal = { ...goal.data.fields, savedAmount: Number.isInteger(total) ? integer(total) : { doubleValue: total } };
  delete nextGoal.contributions;
  return { goalPath, ledgerPath, writes: [
    { update: { name: name(ledgerPath), fields: ledgerFields(uid, goalId, { ...entries, [id]: contribution(amount) }, total, id) },
      currentDocument: ledger.status === 200 ? { updateTime: ledger.data.updateTime } : { exists: false } },
    { update: { name: name(goalPath), fields: nextGoal }, currentDocument: { updateTime: goal.data.updateTime } },
  ] };
}
const commit = (user, writes) => request('POST', ':commit', user, { writes });

test('contribution invariants and income/expense isolation', async (t) => {
  const a = await register('a'); const b = await register('b');
  const uid = a.localId;
  const goalPath = `users/${uid}/savingsGoals/g`;
  const ledgerPath = `users/${uid}/savingsContributions/g`;
  assert.equal((await request('PATCH', goalPath, a, { fields: goalFields(uid) })).status, 200);

  await t.test('no login, missing goal and foreign goal cannot create contribution history', async () => {
    const prepared = await prepare(uid, 'g', 50, 'c1', a);
    assert.equal((await commit(null, prepared.writes)).status, 403);
    assert.equal((await commit(b, prepared.writes)).status, 403);
    assert.equal((await request('GET', goalPath, a)).data.fields.savedAmount.integerValue, '0');
    assert.equal((await request('GET', ledgerPath, admin)).status, 404);
    const missing = `users/${uid}/savingsContributions/missing`;
    assert.equal((await request('PATCH', missing, a, { fields: ledgerFields(uid, 'missing', { c: contribution(50) }, 50, 'c') })).status, 403);
  });
  await t.test('invalid amounts reject the entire commit with no partial summary/history', async () => {
    for (const amount of [0, -1, 0.5, 1000000001]) {
      const prepared = await prepare(uid, 'g', amount, 'invalid', a);
      assert.equal((await commit(a, prepared.writes)).status, 403);
      assert.equal((await request('GET', ledgerPath, admin)).status, 404);
      assert.equal((await request('GET', goalPath, a)).data.fields.savedAmount.integerValue, '0');
    }
    const prepared = await prepare(uid, 'g', 50, 'c1', a);
    assert.equal((await commit(a, [prepared.writes[0]])).status, 403);
    assert.equal((await commit(a, [prepared.writes[1]])).status, 403);
  });
  await t.test('valid commits produce 50 then 100 percent; reloads do not add again', async () => {
    for (const [id, expected] of [['c1', 50], ['c2', 100]]) {
      const prepared = await prepare(uid, 'g', 50, id, a);
      const result = await commit(a, prepared.writes);
      assert.equal(result.status, 200, JSON.stringify(result.data));
      assert.equal(Number((await request('GET', goalPath, a)).data.fields.savedAmount.integerValue), expected);
    }
    for (let i = 0; i < 3; i++) {
      const ledger = (await request('GET', ledgerPath, a)).data.fields;
      const amounts = Object.values(ledger.entries.mapValue.fields).map((entry) => Number(entry.mapValue.fields.amount.integerValue));
      assert.equal(amounts.reduce((sum, amount) => sum + amount, 0), 100);
      assert.equal(amounts.length, 2);
    }
    assert.equal((await request('GET', ledgerPath, b)).status, 403);
  });
  await t.test('replay, contribution edits and non-atomic summary writes are rejected', async () => {
    const replay = await prepare(uid, 'g', 50, 'c1', a);
    assert.equal((await commit(a, replay.writes)).status, 403);
    assert.equal((await request('GET', goalPath, a)).data.fields.savedAmount.integerValue, '100');
    const prepared = await prepare(uid, 'g', 50, 'c3', a);
    prepared.writes[0].update.fields.entries.mapValue.fields.c1 = contribution(1);
    assert.equal((await commit(a, prepared.writes)).status, 403);
    assert.equal((await request('GET', ledgerPath, a)).data.fields.totalAmount.integerValue, '100');
  });
  await t.test('stale concurrent commits cannot overwrite a contribution; retry keeps both records', async () => {
    const first = await prepare(uid, 'g', 25, 'parallel-a', a);
    const second = await prepare(uid, 'g', 25, 'parallel-b', a);
    assert.equal((await commit(a, second.writes)).status, 200);
    assert.notEqual((await commit(a, first.writes)).status, 200);
    assert.equal((await request('GET', goalPath, a)).data.fields.savedAmount.integerValue, '125');
    assert.equal((await commit(a, (await prepare(uid, 'g', 25, 'parallel-a', a)).writes)).status, 200);
    const ledger = (await request('GET', ledgerPath, a)).data.fields;
    assert.equal(ledger.totalAmount.integerValue, '150');
    assert.equal(Object.keys(ledger.entries.mapValue.fields).length, 4);
  });
  await t.test('contributions leave transactions, totalIncome and totalExpense unchanged', async () => {
    for (const [id, type, amount] of [['income', 'income', 1000], ['expense', 'expense', 200]]) {
      assert.equal((await request('PATCH', `users/${uid}/transactions/${id}`, admin, { fields: { type: { stringValue: type }, amount: integer(amount) } })).status, 200);
    }
    const query = { structuredQuery: { from: [{ collectionId: 'transactions' }] } };
    const read = async () => (await request('POST', `users/${uid}:runQuery`, admin, query)).data.filter((item) => item.document).map((item) => item.document);
    const totals = (docs) => docs.reduce((result, document) => {
      const amount = Number(document.fields.amount.integerValue);
      if (document.fields.type.stringValue === 'income') result.totalIncome += amount;
      if (document.fields.type.stringValue === 'expense') result.totalExpense += amount;
      return result;
    }, { totalIncome: 0, totalExpense: 0 });
    const before = await read();
    assert.equal((await commit(a, (await prepare(uid, 'g', 50, 'c3', a)).writes)).status, 200);
    const after = await read();
    assert.deepEqual(after, before); assert.deepEqual(totals(after), totals(before));
    assert.deepEqual(totals(after), { totalIncome: 1000, totalExpense: 200 });
  });
  await t.test('legacy embedded history migrates once atomically and stays integer', async () => {
    const oldPath = `users/${uid}/savingsGoals/legacy`;
    const fields = { ...goalFields(uid), savedAmount: integer(25), contributions: { mapValue: { fields: { old: { mapValue: { fields: { amount: integer(25) } } } } } } };
    assert.equal((await request('PATCH', oldPath, admin, { fields })).status, 200);
    const result = await commit(a, (await prepare(uid, 'legacy', 25, 'new', a)).writes);
    assert.equal(result.status, 200, JSON.stringify(result.data));
    const goal = (await request('GET', oldPath, a)).data.fields;
    const ledger = (await request('GET', `users/${uid}/savingsContributions/legacy`, a)).data.fields;
    assert.equal(goal.contributions, undefined); assert.equal(goal.savedAmount.integerValue, '50');
    assert.equal(Object.keys(ledger.entries.mapValue.fields).length, 2);
  });
  await t.test('goal deletion must remove separate history in the same commit', async () => {
    assert.equal((await request('DELETE', goalPath, a)).status, 403);
    assert.equal((await request('DELETE', ledgerPath, a)).status, 403);
    assert.equal((await commit(a, [{ delete: name(goalPath) }, { delete: name(ledgerPath) }])).status, 200);
    assert.equal((await request('GET', goalPath, admin)).status, 404);
    assert.equal((await request('GET', ledgerPath, admin)).status, 404);
  });
  await t.test('empty goals can be deleted with the same atomic two-document operation', async () => {
    const emptyGoal = `users/${uid}/savingsGoals/empty`;
    const emptyLedger = `users/${uid}/savingsContributions/empty`;
    assert.equal((await request('PATCH', emptyGoal, a, { fields: goalFields(uid) })).status, 200);
    assert.equal((await commit(a, [{ delete: name(emptyGoal) }, { delete: name(emptyLedger) }])).status, 200);
    assert.equal((await request('GET', emptyGoal, admin)).status, 404);
    assert.equal((await request('GET', emptyLedger, admin)).status, 404);
  });
});
