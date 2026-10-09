import assert from 'node:assert/strict';
import test from 'node:test';

// Emulator-only: uses no production credentials or external npm dependencies.
const project = 'demo-personal-expense';
const firestoreHost = process.env.FIRESTORE_EMULATOR_HOST;
const authHost = process.env.FIREBASE_AUTH_EMULATOR_HOST;
if (!firestoreHost || !authHost) throw new Error('Run with firebase emulators:exec --project demo-personal-expense --only firestore,auth');
const base = `http://${firestoreHost}/v1/projects/${project}/databases/(default)/documents`;

async function register(label) {
  const response = await fetch(`http://${authHost}/identitytoolkit.googleapis.com/v1/accounts:signUp?key=fake-key`, {
    method: 'POST', headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ email: `${label}-${Date.now()}@example.com`, password: 'test-password', returnSecureToken: true }),
  });
  assert.equal(response.status, 200);
  return response.json();
}

async function request(method, path, user, body) {
  const headers = { 'Content-Type': 'application/json' };
  if (user) headers.Authorization = `Bearer ${user.idToken}`;
  const response = await fetch(`${base}/${path}`, { method, headers, body: body && JSON.stringify(body) });
  const data = await response.json();
  return { status: response.status, data };
}

function category(ownerId, name = 'Food', type = 'expense') {
  return { fields: { ownerId: { stringValue: ownerId }, name: { stringValue: name }, type: { stringValue: type } } };
}

test('category ownership and validation rules', async (t) => {
  const a = await register('a');
  const b = await register('b');
  const path = `users/${a.localId}/categories/food`;
  const list = { structuredQuery: { from: [{ collectionId: 'categories' }], where: {
    fieldFilter: { field: { fieldPath: 'ownerId' }, op: 'EQUAL', value: { stringValue: a.localId } },
  } } };

  await t.test('owner can create, read, query and update', async () => {
    assert.equal((await request('PATCH', path, a, category(a.localId))).status, 200);
    assert.equal((await request('GET', path, a)).status, 200);
    assert.equal((await request('POST', `users/${a.localId}:runQuery`, a, list)).status, 200);
    assert.equal((await request('PATCH', path, a, category(a.localId, 'Salary', 'income'))).status, 200);
  });
  await t.test('anonymous users cannot read or write', async () => {
    assert.equal((await request('GET', path, null)).status, 403);
    assert.equal((await request('PATCH', path, null, category(a.localId))).status, 403);
  });
  await t.test('other user cannot get, query, create, update or delete', async () => {
    assert.equal((await request('GET', path, b)).status, 403);
    assert.equal((await request('POST', `users/${a.localId}:runQuery`, b, list)).status, 403);
    assert.equal((await request('PATCH', `${path}-new`, b, category(b.localId))).status, 403);
    assert.equal((await request('PATCH', path, b, category(a.localId, 'Hacked'))).status, 403);
    assert.equal((await request('DELETE', path, b)).status, 403);
    const original = await request('GET', path, a);
    assert.equal(original.data.fields.name.stringValue, 'Salary');
  });
  await t.test('ownerId cannot be forged or transferred', async () => {
    assert.equal((await request('PATCH', `${path}-forged`, a, category(b.localId))).status, 403);
    assert.equal((await request('PATCH', path, a, category(b.localId))).status, 403);
  });
  await t.test('invalid type and blank names rejected without replacing existing data', async () => {
    for (const type of ['saving', '', 'Income']) {
      assert.equal((await request('PATCH', path, a, category(a.localId, 'Food', type))).status, 403);
    }
    for (const name of ['', '   ', '\t\n']) {
      assert.equal((await request('PATCH', path, a, category(a.localId, name))).status, 403);
    }
    const original = await request('GET', path, a);
    assert.equal(original.data.fields.name.stringValue, 'Salary');
  });
  await t.test('no arbitrary name cap; valid multiline name allowed', async () => {
    assert.equal((await request('PATCH', path, a, category(a.localId, 'a'.repeat(5000)))).status, 200);
    assert.equal((await request('PATCH', path, a, category(a.localId, 'Food\nMeals'))).status, 200);
  });
  await t.test('owner can delete and unspecified collections stay closed', async () => {
    assert.equal((await request('DELETE', path, a)).status, 200);
    assert.equal((await request('PATCH', `users/${a.localId}/unknown/item`, a, category(a.localId))).status, 403);
  });
});
