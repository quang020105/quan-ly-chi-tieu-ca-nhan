import assert from 'node:assert/strict';
import test from 'node:test';
import { admin, authRequest, commit, data, dateKey, financialWrites, name, put, query, register, request, today, transaction, update } from '../support/emulator_client.mjs';

test('system audit: Auth identity and persisted financial integration under real rules', async (t) => {
  const a = await register('a'), b = await register('b'), uid = a.localId;
  const root = `users/${uid}`;
  for (const user of [a, b]) {
    for (const [id, type, categoryName] of [['food', 'expense', 'Ăn uống'], ['travel', 'expense', 'Đi lại'], ['salary', 'income', 'Lương']]) {
      assert.equal((await put(`users/${user.localId}/categories/${id}`, user, { ownerId: user.localId, name: categoryName, type })).status, 200);
    }
  }
  const date = today(), yesterday = today(-1);
  assert.equal((await put(`${root}/budgets/budget`, a, { ownerId: uid, month: date.month, year: date.year, scope: 'allExpenses', categoryId: null, categoryName: '', limitAmount: 1000 })).status, 200);
  const goal = { ownerId: uid, name: 'Tiết kiệm', targetAmount: 1000, savedAmount: 0, deadline: null };
  assert.equal((await put(`${root}/savingsGoals/goal`, a, goal)).status, 200);
  const schedule = { ownerId: uid, type: 'expense', amount: 120, categoryId: 'food', categoryName: 'Ăn uống', note: 'Định kỳ', frequency: 'day', status: 'active', nextDueDate: date, nextDueKey: dateKey(date), endDate: null, revision: 0, lastOccurrenceKey: null };
  assert.equal((await put(`${root}/recurringSchedules/schedule`, a, schedule)).status, 200);

  const reads = async (owner = uid, user = a) => {
    const result = await query(owner, 'transactions', user);
    assert.equal(result.status, 200, JSON.stringify(result.body));
    return result.records;
  };
  // This asserts persistence/source invariants, not a second implementation of
  // the Dart budget/dashboard/report calculators (tested by fake integration).
  const sum = (records, type) => records.filter((r) => r.type === type).reduce((total, r) => total + r.amount, 0);
  await t.test('AUTH: sign in, profile update, lookup and password reset use Auth emulator', async () => {
    const login = await authRequest('signInWithPassword', { email: a.email, password: 'test-password', returnSecureToken: true });
    assert.equal(login.status, 200);
    assert.equal(login.body.localId, uid);
    const profile = await authRequest('update', { idToken: a.idToken, displayName: 'An kiểm thử', returnSecureToken: true });
    assert.equal(profile.status, 200);
    const lookup = await authRequest('lookup', { idToken: profile.body.idToken ?? a.idToken });
    assert.equal(lookup.status, 200, JSON.stringify(lookup.body));
    assert.equal(lookup.body.users[0].displayName, 'An kiểm thử');
    assert.equal(lookup.body.users[0].email, a.email);
    const reset = await authRequest('sendOobCode', { requestType: 'PASSWORD_RESET', email: a.email });
    assert.equal(reset.status, 200);
    // SDK signOut clears local identity, covered by provider/router tests. Auth
    // does not invalidate already-issued tokens on ordinary client signOut.
  });
  await t.test('FLOW-01/02/03/04: add/edit/move/delete are visible in fresh full owner queries', async () => {
    const original = transaction(uid, 'crud', { amount: 200 });
    assert.equal((await commit(a, financialWrites(uid, 'crud', original))).status, 200);
    assert.equal(sum(await reads(), 'expense'), 200);
    assert.equal((await put(`${root}/transactions/crud`, a, { ...original, amount: 350 })).status, 200);
    assert.equal(sum(await reads(), 'expense'), 350);
    const changed = { ...original, amount: 350, categoryId: 'travel', categoryName: 'Đi lại', transactionDate: yesterday, dateKey: dateKey(yesterday) };
    assert.equal((await put(`${root}/transactions/crud`, a, changed)).status, 200);
    const reloaded = await reads();
    assert.equal(reloaded.length, 1);
    assert.equal(reloaded[0].categoryId, 'travel');
    assert.deepEqual(reloaded[0].transactionDate, yesterday);
    assert.equal(sum(reloaded, 'expense'), 350);
    assert.equal((await request('DELETE', `${root}/transactions/crud`, a)).status, 200);
    assert.deepEqual(await reads(), []);
    assert.equal((await commit(a, financialWrites(uid, 'crud', original))).status, 403);
    assert.deepEqual(await reads(), []); // Immutable receipt prevents resurrection.
  });

  const key = `recurring_schedule_${dateKey(date)}`;
  const next = today(1);
  const generated = transaction(uid, key, { amount: 120, note: 'Định kỳ' });
  const marker = { ownerId: uid, scheduleId: 'schedule', dueDate: date, dueKey: dateKey(date), transactionId: key };
  const advanced = { ...schedule, nextDueDate: next, nextDueKey: dateKey(next), revision: 1, lastOccurrenceKey: key };
  const occurrenceWrites = [...financialWrites(uid, key, generated), update(`${root}/recurringOccurrences/${key}`, marker), update(`${root}/recurringSchedules/schedule`, advanced)];
  await t.test('FLOW-07: incomplete/rejected recurring commits preserve unprocessed occurrence and schedule', async () => {
    for (const incomplete of [occurrenceWrites.slice(0, 2), occurrenceWrites.slice(2), [occurrenceWrites[2]], [occurrenceWrites[3]]]) {
      assert.equal((await commit(a, incomplete)).status, 403);
      for (const collection of ['transactions', 'transactionRequests', 'recurringOccurrences']) {
        assert.equal((await request('GET', `${root}/${collection}/${key}`, admin)).status, 404);
      }
      assert.deepEqual(data((await request('GET', `${root}/recurringSchedules/schedule`, a)).body.fields), schedule);
    }
  });
  await t.test('FLOW-05/06/12: complete recurring commit and repeated retry have exactly one financial record', async () => {
    assert.equal((await commit(a, occurrenceWrites)).status, 200);
    assert.equal((await commit(a, occurrenceWrites)).status, 403);
    const records = await reads();
    assert.equal(records.length, 1);
    assert.equal(records[0].id, key);
    assert.deepEqual(records[0].transactionDate, date);
    assert.equal(sum(records, 'expense'), 120);
    assert.deepEqual(data((await request('GET', `${root}/recurringOccurrences/${key}`, a)).body.fields), marker);
  });
  await t.test('FLOW-08: atomic savings contribution changes savings only and delete leaves no orphan', async () => {
    const before = await reads();
    const budgetBefore = (await request('GET', `${root}/budgets/budget`, a)).body.fields;
    const ledger = { ownerId: uid, goalId: 'goal', entries: { c1: { amount: 500, createdAt: new Date() } }, totalAmount: 500, lastContributionId: 'c1' };
    const writes = [update(`${root}/savingsContributions/goal`, ledger), update(`${root}/savingsGoals/goal`, { ...goal, savedAmount: 500 })];
    assert.equal((await commit(a, [writes[0]])).status, 403);
    assert.equal((await commit(a, [writes[1]])).status, 403);
    assert.equal((await commit(a, writes)).status, 200);
    assert.equal((await commit(a, writes)).status, 403);
    assert.equal(data((await request('GET', `${root}/savingsGoals/goal`, a)).body.fields).savedAmount, 500);
    assert.deepEqual(await reads(), before);
    assert.equal(sum(await reads(), 'income'), 0);
    assert.equal(sum(await reads(), 'expense'), 120);
    assert.deepEqual((await request('GET', `${root}/budgets/budget`, a)).body.fields, budgetBefore);
    assert.equal((await request('DELETE', `${root}/savingsGoals/goal`, a)).status, 403);
    assert.equal((await commit(a, [{ delete: name(`${root}/savingsContributions/goal`) }, { delete: name(`${root}/savingsGoals/goal`) }])).status, 200);
    assert.equal((await request('GET', `${root}/savingsContributions/goal`, admin)).status, 404);
    assert.equal((await request('GET', `${root}/savingsGoals/goal`, admin)).status, 404);
    // Recreate valid owned fixtures for the collection access matrix below.
    assert.equal((await put(`${root}/savingsGoals/goal`, a, goal)).status, 200);
    assert.equal((await commit(a, writes)).status, 200);
  });
  await t.test('FLOW-09/10: own-account reads are isolated; anonymous/other-account CRUD denied for EVERY collection', async () => {
    assert.equal((await commit(b, financialWrites(b.localId, 'own-b', transaction(b.localId, 'own-b', { amount: 999 })))).status, 200);
    assert.equal(sum(await reads(b.localId, b), 'expense'), 999);
    assert.equal(sum(await reads(), 'expense'), 120);
    const fixtures = [['categories', 'food'], ['budgets', 'budget'], ['savingsGoals', 'goal'], ['savingsContributions', 'goal'], ['recurringSchedules', 'schedule'], ['recurringOccurrences', key], ['transactions', key], ['transactionRequests', key]];
    for (const [collection, id] of fixtures) {
      const path = `${root}/${collection}/${id}`;
      const existing = await request('GET', path, a);
      assert.equal(existing.status, 200);
      const body = existing.body.fields;
      for (const foreign of [null, b]) {
        assert.equal((await request('GET', path, foreign)).status, 403, collection);
        assert.equal((await query(uid, collection, foreign)).status, 403, `${collection} query`);
        assert.equal((await request('PATCH', path, foreign, { fields: body })).status, 403, `${collection} update`);
        assert.equal((await request('PATCH', `${root}/${collection}/forged-new`, foreign, { fields: body })).status, 403, `${collection} create`);
        assert.equal((await request('DELETE', path, foreign)).status, 403, `${collection} delete`);
      }
    }
    for (const path of [`${root}/reports/secret`, `${root}/profile/secret`, `${root}/unknown/item`, root]) {
      assert.equal((await put(path, a, { ownerId: uid })).status, 403);
      assert.equal((await request('GET', path, a)).status, 403);
    }
  });
});
