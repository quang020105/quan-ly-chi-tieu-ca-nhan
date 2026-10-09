import assert from 'node:assert/strict';
import test from 'node:test';

const project = 'demo-personal-expense';
const host = process.env.FIRESTORE_EMULATOR_HOST, authHost = process.env.FIREBASE_AUTH_EMULATOR_HOST;
if (!host || !authHost) throw new Error('Run with Firebase emulators:exec');
const base = `http://${host}/v1/projects/${project}/databases/(default)/documents`;
const admin = { idToken: 'owner' };
const int = (value) => ({ integerValue: `${value}` });
const str = (value) => ({ stringValue: value });
const nil = { nullValue: null };
const documentName = (path) => `projects/${project}/databases/(default)/documents/${path}`;
async function request(method, path, user, body) {
  const response = await fetch(`${base}${path.startsWith(':') ? '' : '/'}${path}`, {
    method, headers: { 'Content-Type': 'application/json', ...(user ? { Authorization: `Bearer ${user.idToken}` } : {}) },
    body: body && JSON.stringify(body) });
  return { status: response.status, data: await response.json() };
}
async function register(label) {
  const response = await fetch(`http://${authHost}/identitytoolkit.googleapis.com/v1/accounts:signUp?key=fake-key`, {
    method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({
      email: `budget-${label}-${Date.now()}@example.com`, password: 'test-password', returnSecureToken: true }) });
  assert.equal(response.status, 200); return response.json();
}
function budget(uid, overrides = {}) {
  return { ownerId: str(uid), month: int(10), year: int(2026), scope: str('allExpenses'),
    categoryId: nil, categoryName: str(''), limitAmount: int(1000000), ...overrides };
}
test('budgets: scoped CRUD, valid period/scope/limit and atomic category validation', async (t) => {
  const a = await register('a'), b = await register('b'), uid = a.localId;
  for (const [id, type, name] of [['e', 'expense', 'Điện'], ['i', 'income', 'Salary']]) {
    assert.equal((await request('PATCH', `users/${uid}/categories/${id}`, a, { fields: { ownerId: str(uid), type: str(type), name: str(name) } })).status, 200);
  }
  assert.equal((await request('PATCH', `users/${uid}/categories/foreign`, admin, { fields: { ownerId: str(b.localId), type: str('expense'), name: str('Private') } })).status, 200);
  let next = 0;
  const rejected = async (overrides) => {
    const id = `invalid-${next++}`, result = await request('PATCH', `users/${uid}/budgets/${id}`, a, { fields: budget(uid, overrides) });
    assert.equal(result.status, 403, JSON.stringify(result.data));
    assert.equal((await request('GET', `users/${uid}/budgets/${id}`, admin)).status, 404);
  };
  await t.test('limit 0/1/1 billion/1 billion+1 and integer type', async () => {
    for (const value of [0, -1, 1000000001]) await rejected({ limitAmount: int(value) });
    for (const value of [{ doubleValue: 1.5 }, { doubleValue: 1 }, str('1')]) await rejected({ limitAmount: value });
    for (const value of [1, 1000000000]) {
      const result = await request('PATCH', `users/${uid}/budgets/limit-${value}`, a, { fields: budget(uid, { limitAmount: int(value) }) });
      assert.equal(result.status, 200, JSON.stringify(result.data));
    }
  });
  await t.test('calendar validity without past/current/future restriction or uniqueness rule', async () => {
    for (const month of [0, -1, 13]) await rejected({ month: int(month) });
    await rejected({ month: str('10') }); await rejected({ year: str('2026') }); await rejected({ year: { doubleValue: 2026.5 } });
    await rejected({ year: int(-271821), month: int(4) }); await rejected({ year: int(275760), month: int(10) });
    for (const [id, year, month] of [['past', 2000, 1], ['current', 2026, 10], ['future', 2099, 12],
      ['calendar-min', -271821, 5], ['calendar-max', 275760, 9], ['overlap', 2026, 10]]) {
      const result = await request('PATCH', `users/${uid}/budgets/${id}`, a, { fields: budget(uid, { month: int(month), year: int(year) }) });
      assert.equal(result.status, 200, JSON.stringify(result.data));
    }
  });
  await t.test('scope required and category must exist, be owned and expense', async () => {
    for (const scope of ['', 'income', 'other']) await rejected({ scope: str(scope) });
    const missingScope = budget(uid); delete missingScope.scope;
    assert.equal((await request('PATCH', `users/${uid}/budgets/missing-scope`, a, { fields: missingScope })).status, 403);
    await rejected({ scope: str('category') });
    for (const [id, name] of [['missing', ''], ['i', 'Salary'], ['foreign', 'Private']]) {
      await rejected({ scope: str('category'), categoryId: str(id), categoryName: str(name) });
    }
    const result = await request('PATCH', `users/${uid}/budgets/category`, a, { fields: budget(uid, { scope: str('category'), categoryId: str('e'), categoryName: str('Điện') }) });
    assert.equal(result.status, 200, JSON.stringify(result.data));
    await rejected({ categoryId: str('e'), categoryName: str('Điện') });
    await rejected({ spent: int(0) });
  });
  await t.test('atomic save cannot select a category deleted in the same commit', async () => {
    const path = `users/${uid}/categories/temporary`;
    await request('PATCH', path, a, { fields: { ownerId: str(uid), type: str('expense'), name: str('Temp') } });
    const result = await request('POST', ':commit', a, { writes: [
      { update: { name: documentName(`users/${uid}/budgets/atomic`), fields: budget(uid, { scope: str('category'), categoryId: str('temporary'), categoryName: str('Temp') }) } },
      { delete: documentName(path) }] });
    assert.equal(result.status, 403);
    assert.equal((await request('GET', `users/${uid}/budgets/atomic`, admin)).status, 404);
    assert.equal((await request('GET', path, a)).status, 200);
  });
  await t.test('other user/anonymous CRUD and list denied; update/delete own permitted', async () => {
    const path = `users/${uid}/budgets/current`;
    const query = { structuredQuery: { from: [{ collectionId: 'budgets' }], where: { fieldFilter: {
      field: { fieldPath: 'ownerId' }, op: 'EQUAL', value: str(uid) } } } };
    for (const user of [b, null]) {
      assert.equal((await request('GET', path, user)).status, 403);
      assert.equal((await request('PATCH', path, user, { fields: budget(uid) })).status, 403);
      assert.equal((await request('DELETE', path, user)).status, 403);
      assert.equal((await request('POST', `users/${uid}:runQuery`, user, query)).status, 403);
    }
    assert.equal((await request('PATCH', path, a, { fields: budget(b.localId) })).status, 403);
    assert.equal((await request('POST', `users/${uid}:runQuery`, a, query)).status, 200);
    assert.equal((await request('PATCH', path, a, { fields: budget(uid, { limitAmount: int(2000000) }) })).status, 200);
    assert.equal((await request('DELETE', path, a)).status, 200);
  });
});
