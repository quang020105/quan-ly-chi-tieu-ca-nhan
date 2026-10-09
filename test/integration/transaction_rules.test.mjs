import assert from 'node:assert/strict';
import test from 'node:test';

const project = 'demo-personal-expense';
const host = process.env.FIRESTORE_EMULATOR_HOST;
const authHost = process.env.FIREBASE_AUTH_EMULATOR_HOST;
if (!host || !authHost) throw new Error('Run with Firebase emulators:exec');
const base = `http://${host}/v1/projects/${project}/databases/(default)/documents`;
const admin = { idToken: 'owner' };
const integer = (value) => ({ integerValue: `${value}` });
const documentName = (path) => `projects/${project}/databases/(default)/documents/${path}`;
const decodeFields = (fields) => Object.fromEntries(Object.entries(fields).map(([key, value]) => [key, value.integerValue === undefined ? value.stringValue : Number(value.integerValue)]));

async function request(method, path, user, body) {
  const headers = { 'Content-Type': 'application/json' };
  if (user) headers.Authorization = `Bearer ${user.idToken}`;
  const response = await fetch(`${base}${path.startsWith(':') ? '' : '/'}${path}`, { method, headers, body: body && JSON.stringify(body) });
  return { status: response.status, data: await response.json() };
}
async function register(label) {
  const response = await fetch(`http://${authHost}/identitytoolkit.googleapis.com/v1/accounts:signUp?key=fake-key`, {
    method: 'POST', headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ email: `transaction-${label}-${Date.now()}@example.com`, password: 'test-password', returnSecureToken: true }),
  });
  assert.equal(response.status, 200); return response.json();
}
function calendar(offset = 0) {
  const local = new Date(Date.now() + (7 + offset * 24) * 3600000);
  const y = local.getUTCFullYear(), m = local.getUTCMonth() + 1, d = local.getUTCDate();
  return { transactionDate: { mapValue: { fields: { year: integer(y), month: integer(m), day: integer(d) } } }, dateKey: integer(y * 10000 + m * 100 + d) };
}
function fields(uid, id, overrides = {}) {
  return { ownerId: { stringValue: uid }, requestId: { stringValue: id }, type: { stringValue: 'income' }, amount: integer(1),
    categoryId: { stringValue: 'income' }, categoryName: { stringValue: 'Salary' }, ...calendar(), note: { stringValue: '' }, ...overrides };
}
function receipt(uid, id, transaction) {
  const payload = { ...transaction }; delete payload.ownerId; delete payload.requestId; delete payload.categoryName;
  return { ownerId: { stringValue: uid }, transactionId: { stringValue: id }, payload: { mapValue: { fields: payload } } };
}
function writes(uid, id, transaction) {
  return [{ update: { name: documentName(`users/${uid}/transactions/${id}`), fields: transaction } },
    { update: { name: documentName(`users/${uid}/transactionRequests/${id}`), fields: receipt(uid, id, transaction) } }];
}
const commit = (user, operations) => request('POST', ':commit', user, { writes: operations });

test('transactions: ownership, validation, atomic receipts and fresh financial reads', async (t) => {
  const a = await register('a'), b = await register('b'), uid = a.localId;
  for (const [id, type, name] of [['income', 'income', 'Salary'], ['expense', 'expense', 'Food']]) {
    assert.equal((await request('PATCH', `users/${uid}/categories/${id}`, a, { fields: {
      ownerId: { stringValue: uid }, type: { stringValue: type }, name: { stringValue: name } } })).status, 200);
  }
  let next = 0;
  const rejected = async (overrides) => {
    const id = `invalid-${next++}`;
    const result = await commit(a, writes(uid, id, fields(uid, id, overrides)));
    assert.equal(result.status, 403, JSON.stringify(result.data));
    assert.equal((await request('GET', `users/${uid}/transactions/${id}`, admin)).status, 404);
    assert.equal((await request('GET', `users/${uid}/transactionRequests/${id}`, admin)).status, 404);
  };
  await t.test('type and integer money: missing/unknown/decimal/boundaries', async () => {
    for (const type of ['', 'Income', 'other']) await rejected({ type: { stringValue: type } });
    for (const amount of [0, -1, 1000000001]) await rejected({ amount: integer(amount) });
    await rejected({ amount: { doubleValue: 1.5 } }); await rejected({ amount: { doubleValue: 1 } });
    await rejected({ amount: { stringValue: '1' } });
    for (const amount of [1, 1000000000]) {
      const id = `valid-${amount}`; assert.equal((await commit(a, writes(uid, id, fields(uid, id, { amount: integer(amount) })))).status, 200);
    }
  });
  await t.test('category required, existing, owned, exact matching type', async () => {
    await rejected({ categoryId: { stringValue: '' } }); await rejected({ categoryId: { stringValue: 'missing' } });
    await rejected({ categoryId: { stringValue: 'expense' }, categoryName: { stringValue: 'Food' } });
    await rejected({ type: { stringValue: 'expense' } });
    assert.equal((await request('PATCH', `users/${uid}/categories/foreign`, admin, { fields: {
      ownerId: { stringValue: b.localId }, type: { stringValue: 'income' }, name: { stringValue: 'Private' } } })).status, 200);
    await rejected({ categoryId: { stringValue: 'foreign' }, categoryName: { stringValue: 'Private' } });
  });
  await t.test('valid date today/yesterday allowed, tomorrow/invalid calendar/key mismatch rejected', async () => {
    const id = 'yesterday'; assert.equal((await commit(a, writes(uid, id, fields(uid, id, calendar(-1))))).status, 200);
    await rejected(calendar(1)); await rejected({ dateKey: integer(99991231) });
    await rejected({ transactionDate: { nullValue: null } });
    await rejected({ transactionDate: { mapValue: { fields: { year: integer(2025), month: integer(2), day: integer(29) } } }, dateKey: integer(20250229) });
  });
  await t.test('note preserves spaces, allows 255 codepoints, rejects 256 including emoji', async () => {
    for (const note of ['', ' a\n ', 'a'.repeat(255), '🙂'.repeat(255)]) {
      const id = `note-${next++}`; const result = await commit(a, writes(uid, id, fields(uid, id, { note: { stringValue: note } })));
      assert.equal(result.status, 200, JSON.stringify(result.data));
      assert.equal((await request('GET', `users/${uid}/transactions/${id}`, a)).data.fields.note.stringValue, note);
    }
    await rejected({ note: { stringValue: 'a'.repeat(256) } }); await rejected({ note: { stringValue: '🙂'.repeat(256) } });
  });
  await t.test('record and receipt must commit together; receipts cannot be forged/changed/deleted', async () => {
    const id = 'atomic'; const pair = writes(uid, id, fields(uid, id));
    assert.equal((await commit(a, [pair[0]])).status, 403); assert.equal((await commit(a, [pair[1]])).status, 403);
    assert.equal((await request('GET', `users/${uid}/transactions/${id}`, admin)).status, 404);
    assert.equal((await request('GET', `users/${uid}/transactionRequests/${id}`, admin)).status, 404);
    assert.equal((await commit(a, pair)).status, 200);
    assert.equal((await commit(a, pair)).status, 403); // App retries read receipt instead of writing again.
    assert.equal((await request('DELETE', `users/${uid}/transactionRequests/${id}`, a)).status, 403);
    assert.equal((await request('PATCH', `users/${uid}/transactionRequests/${id}`, a, { fields: receipt(uid, id, fields(uid, id, { amount: integer(2) })) })).status, 403);
  });
  await t.test('cross-user and anonymous CRUD/query are denied; ownership cannot change', async () => {
    const id = 'atomic', path = `users/${uid}/transactions/${id}`;
    const query = { structuredQuery: { from: [{ collectionId: 'transactions' }], where: {
      fieldFilter: { field: { fieldPath: 'ownerId' }, op: 'EQUAL', value: { stringValue: uid } } } } };
    for (const user of [null, b]) {
      assert.equal((await request('GET', path, user)).status, 403);
      assert.equal((await request('POST', `users/${uid}:runQuery`, user, query)).status, 403);
      assert.equal((await request('PATCH', path, user, { fields: fields(uid, id) })).status, 403);
      assert.equal((await request('DELETE', path, user)).status, 403);
      assert.equal((await request('GET', `users/${uid}/transactionRequests/${id}`, user)).status, 403);
    }
    assert.equal((await request('PATCH', path, a, { fields: fields(b.localId, id) })).status, 403);
  });
  await t.test('same-key concurrent creates leave one record and one immutable receipt', async () => {
    const id = 'concurrent'; const pair = writes(uid, id, fields(uid, id));
    const results = await Promise.all([commit(a, pair), commit(a, pair)]);
    assert.equal(results.filter((result) => result.status === 200).length, 1);
    assert.equal((await request('GET', `users/${uid}/transactions/${id}`, a)).status, 200);
    assert.equal((await request('GET', `users/${uid}/transactionRequests/${id}`, a)).status, 200);
    const changed = writes(uid, id, fields(uid, id, { amount: integer(2) }));
    assert.equal((await commit(a, changed)).status, 403);
    assert.equal((await request('GET', `users/${uid}/transactions/${id}`, a)).data.fields.amount.integerValue, '1');
  });
  await t.test('category deletion in the same commit cannot produce a dangling new transaction', async () => {
    const categoryPath = `users/${uid}/categories/temporary`;
    assert.equal((await request('PATCH', categoryPath, a, { fields: { ownerId: { stringValue: uid }, type: { stringValue: 'income' }, name: { stringValue: 'Temp' } } })).status, 200);
    const id = 'deleted-category'; const transaction = fields(uid, id, { categoryId: { stringValue: 'temporary' }, categoryName: { stringValue: 'Temp' } });
    assert.equal((await commit(a, [...writes(uid, id, transaction), { delete: documentName(categoryPath) }])).status, 403);
    assert.equal((await request('GET', categoryPath, a)).status, 200);
    assert.equal((await request('GET', `users/${uid}/transactions/${id}`, admin)).status, 404);
  });
  await t.test('fresh source reflects add/edit/delete; receipt prevents resurrection after delete', async () => {
    const id = 'refresh'; const path = `users/${uid}/transactions/${id}`;
    const original = fields(uid, id, { type: { stringValue: 'expense' }, categoryId: { stringValue: 'expense' }, categoryName: { stringValue: 'Food' }, amount: integer(100) });
    assert.equal((await commit(a, writes(uid, id, original))).status, 200);
    assert.equal(decodeFields((await request('GET', path, a)).data.fields).amount, 100);
    assert.equal((await request('PATCH', path, a, { fields: { ...original, amount: integer(200) } })).status, 200);
    assert.equal(decodeFields((await request('GET', path, a)).data.fields).amount, 200);
    const receiptBefore = (await request('GET', `users/${uid}/transactionRequests/${id}`, a)).data.fields;
    assert.equal(receiptBefore.payload.mapValue.fields.amount.integerValue, '100');
    assert.equal((await request('DELETE', path, a)).status, 200);
    assert.equal((await commit(a, [{ update: { name: documentName(path), fields: original } }])).status, 403);
    assert.equal((await request('GET', path, admin)).status, 404);
    assert.deepEqual((await request('GET', `users/${uid}/transactionRequests/${id}`, a)).data.fields, receiptBefore);
  });
});
