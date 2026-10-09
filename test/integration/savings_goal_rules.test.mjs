import assert from 'node:assert/strict';
import test from 'node:test';

const project = 'demo-personal-expense';
const firestoreHost = process.env.FIRESTORE_EMULATOR_HOST;
const authHost = process.env.FIREBASE_AUTH_EMULATOR_HOST;
if (!firestoreHost || !authHost) throw new Error('Run this test through Firebase emulators:exec');
const base = `http://${firestoreHost}/v1/projects/${project}/databases/(default)/documents`;
const admin = { idToken: 'owner' }; // Firestore Emulator-only admin token for fixture seeding.

async function register(label) {
  const response = await fetch(`http://${authHost}/identitytoolkit.googleapis.com/v1/accounts:signUp?key=fake-key`, {
    method: 'POST', headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ email: `goal-${label}-${Date.now()}@example.com`, password: 'test-password', returnSecureToken: true }),
  });
  assert.equal(response.status, 200);
  return response.json();
}
async function request(method, path, user, body) {
  const headers = { 'Content-Type': 'application/json' };
  if (user) headers.Authorization = `Bearer ${user.idToken}`;
  const response = await fetch(`${base}/${path}`, { method, headers, body: body && JSON.stringify(body) });
  return { status: response.status, data: await response.json() };
}
function goal(uid, overrides = {}) {
  return { fields: { ownerId: { stringValue: uid }, name: { stringValue: 'Mua xe' }, targetAmount: { integerValue: '1000000' },
    savedAmount: { integerValue: '0' }, deadline: { nullValue: null }, contributions: { mapValue: { fields: {} } }, ...overrides } };
}
function deadline(year, month, day) {
  return { mapValue: { fields: { year: { integerValue: `${year}` }, month: { integerValue: `${month}` }, day: { integerValue: `${day}` } } } };
}

test('savings goal ownership, integer boundaries and atomic deletion', async (t) => {
  const a = await register('a'); const b = await register('b');
  const path = `users/${a.localId}/savingsGoals/goal`;
  const query = { structuredQuery: { from: [{ collectionId: 'savingsGoals' }], where: {
    fieldFilter: { field: { fieldPath: 'ownerId' }, op: 'EQUAL', value: { stringValue: a.localId } },
  } } };

  await t.test('owner can create, get, query, update with inclusive target bounds', async () => {
    assert.equal((await request('PATCH', path, a, goal(a.localId, { targetAmount: { integerValue: '1' } }))).status, 200);
    assert.equal((await request('GET', path, a)).status, 200);
    assert.equal((await request('POST', `users/${a.localId}:runQuery`, a, query)).status, 200);
    assert.equal((await request('PATCH', path, a, goal(a.localId, { targetAmount: { integerValue: '1000000000' } }))).status, 200);
  });
  await t.test('invalid integer boundaries and non-integer storage rejected', async () => {
    for (const value of ['0', '-1', '1000000001']) {
      assert.equal((await request('PATCH', path, a, goal(a.localId, { targetAmount: { integerValue: value } }))).status, 403);
    }
    for (const value of [{ doubleValue: 1.5 }, { doubleValue: 1 }, { stringValue: '1' }]) {
      assert.equal((await request('PATCH', path, a, goal(a.localId, { targetAmount: value }))).status, 403);
    }
    assert.equal((await request('GET', path, a)).data.fields.targetAmount.integerValue, '1000000000');
  });
  await t.test('name required with no arbitrary length cap; deadline calendar-only', async () => {
    for (const name of ['', ' \t\n']) {
      assert.equal((await request('PATCH', path, a, goal(a.localId, { name: { stringValue: name } }))).status, 403);
    }
    assert.equal((await request('PATCH', path, a, goal(a.localId, { name: { stringValue: 'a'.repeat(5000) } }))).status, 200);
    for (const date of [deadline(2000, 1, 1), deadline(2099, 12, 31), deadline(2024, 2, 29)]) {
      assert.equal((await request('PATCH', path, a, goal(a.localId, { deadline: date }))).status, 200);
    }
    for (const date of [deadline(2025, 2, 29), deadline(2026, 4, 31), deadline(2026, 13, 1)]) {
      assert.equal((await request('PATCH', path, a, goal(a.localId, { deadline: date }))).status, 403);
    }
  });
  await t.test('anonymous and foreign users cannot read/query/write/delete or forge ownership', async () => {
    for (const user of [null, b]) {
      assert.equal((await request('GET', path, user)).status, 403);
      assert.equal((await request('POST', `users/${a.localId}:runQuery`, user, query)).status, 403);
      assert.equal((await request('PATCH', path, user, goal(a.localId))).status, 403);
      assert.equal((await request('DELETE', path, user)).status, 403);
    }
    assert.equal((await request('PATCH', `${path}-forged`, a, goal(b.localId))).status, 403);
    assert.equal((await request('PATCH', path, a, goal(b.localId))).status, 403);
  });
  await t.test('goal editor cannot change saved money or create independent contribution documents', async () => {
    const contributions = { mapValue: { fields: { c1: { mapValue: { fields: { amount: { integerValue: '250000' } } } } } } };
    assert.equal((await request('PATCH', `${path}-saved`, a, goal(a.localId, { savedAmount: { integerValue: '1' } }))).status, 403);
    assert.equal((await request('PATCH', `${path}-contributions`, a, goal(a.localId, { contributions }))).status, 403);
    assert.equal((await request('PATCH', path, a, goal(a.localId, { savedAmount: { integerValue: '1' } }))).status, 403);
    assert.equal((await request('PATCH', path, a, goal(a.localId, { contributions }))).status, 403);
    assert.equal((await request('PATCH', `${path}/contributions/orphan`, a, { fields: { amount: { integerValue: '1' } } })).status, 403);
  });
  await t.test('editing retains contributions; denied delete is unchanged; authorized delete removes whole aggregate', async () => {
    const contributions = { mapValue: { fields: { c1: { mapValue: { fields: { amount: { integerValue: '250000' } } } } } } };
    const funded = goal(a.localId, { savedAmount: { integerValue: '250000' }, contributions });
    assert.equal((await request('PATCH', path, admin, funded)).status, 200);
    const edit = { fields: { ...funded.fields, targetAmount: { integerValue: '1' }, name: { stringValue: 'Edited' } } };
    assert.equal((await request('PATCH', path, a, edit)).status, 200);
    const before = (await request('GET', path, a)).data.fields;
    assert.deepEqual(before.contributions, contributions);
    assert.equal(before.savedAmount.integerValue, '250000');
    assert.equal((await request('DELETE', path, b)).status, 403);
    assert.deepEqual((await request('GET', path, a)).data.fields, before);
    assert.equal((await request('DELETE', path, a)).status, 200);
    assert.equal((await request('GET', path, a)).status, 404);
    assert.equal((await request('GET', `${path}/contributions/orphan`, admin)).status, 404);
  });
  await t.test('CRUD leaves existing transaction data intact and cannot create income/expense', async () => {
    const transactionPath = `users/${a.localId}/transactions/sentinel`;
    const transaction = { fields: { amount: { integerValue: '123' }, type: { stringValue: 'income' } } };
    assert.equal((await request('PATCH', transactionPath, admin, transaction)).status, 200);
    const transactionQuery = { structuredQuery: { from: [{ collectionId: 'transactions' }] } };
    const readTransactions = async () => (await request('POST', `users/${a.localId}:runQuery`, admin, transactionQuery)).data
      .filter((item) => item.document).map((item) => item.document);
    const before = await readTransactions();
    assert.equal((await request('PATCH', path, a, goal(a.localId))).status, 200);
    assert.equal((await request('DELETE', path, a)).status, 200);
    assert.deepEqual(await readTransactions(), before);
    assert.equal((await request('PATCH', `users/${a.localId}/transactions/new`, a, transaction)).status, 403);
  });
});
