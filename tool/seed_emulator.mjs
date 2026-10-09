// Development-only command. Not imported or bundled by the Flutter app.
// The shared client refuses missing/non-loopback emulator addresses and fixes
// projectId to demo-personal-expense. No production service is reachable.
import assert from 'node:assert/strict';
import {
  authRequest, request, put, commit, update, financialWrites, transaction,
  today, project,
} from '../test/support/emulator_client.mjs';

const email = 'demo@example.com';
const password = 'demo-password'; // Local emulator fixture, never a real account.
let login = await authRequest('signInWithPassword', { email, password, returnSecureToken: true });
if (login.status !== 200) {
  const reason = login.body?.error?.message;
  if (!['EMAIL_NOT_FOUND', 'INVALID_LOGIN_CREDENTIALS'].includes(reason)) {
    throw new Error('Emulator sign-in failed; no data was written');
  }
  login = await authRequest('signUp', { email, password, returnSecureToken: true });
}
assert.equal(login.status, 200, 'Could not create/sign in to the local demo account');
const user = login.body;
const uid = user.localId;
const root = `users/${uid}`;
const date = today();

async function missing(path) {
  const result = await request('GET', path, user);
  if (result.status === 404) return true;
  assert.equal(result.status, 200, `Could not inspect ${path}`);
  return false;
}
async function createOnce(path, body) {
  if (!await missing(path)) return;
  const result = await put(path, user, body);
  assert.equal(result.status, 200, `Seed failed for ${path}`);
}
if (!user.displayName) {
  const updated = await authRequest('update', { idToken: user.idToken, displayName: 'Tài khoản demo' });
  assert.equal(updated.status, 200, 'Could not set the local demo display name');
}
await createOnce(`${root}/categories/seed-food`, {
  ownerId: uid, name: 'Ăn uống', type: 'expense',
});
await createOnce(`${root}/categories/seed-electricity`, {
  ownerId: uid, name: 'Điện sinh hoạt', type: 'expense',
});
await createOnce(`${root}/categories/seed-salary`, {
  ownerId: uid, name: 'Lương', type: 'income',
});
for (const [id, categoryId, categoryName, type, amount, note] of [
  ['seed-salary', 'seed-salary', 'Lương', 'income', 10000000, 'Lương tháng hiện tại'],
  ['seed-meal', 'seed-food', 'Ăn uống', 'expense', 250000, 'Bữa ăn cùng gia đình'],
  ['seed-electricity', 'seed-electricity', 'Điện sinh hoạt', 'expense', 200000, 'Thanh toán tiền điện'],
]) {
  // Receipt remains after edit/delete. Rerunning seed cannot recreate the item.
  if (!await missing(`${root}/transactionRequests/${id}`)) continue;
  const body = transaction(uid, id, {
    categoryId, categoryName, type, amount, note, transactionDate: date,
  });
  const result = await commit(user, financialWrites(uid, id, body).map((write) => ({
    ...write, currentDocument: { exists: false },
  })));
  assert.equal(result.status, 200, `Atomic transaction seed failed: ${id}`);
}
await createOnce(`${root}/budgets/seed-${date.year}-${date.month}`, {
  ownerId: uid, month: date.month, year: date.year, scope: 'allExpenses',
  categoryId: null, categoryName: '', limitAmount: 1000000,
});
if (await missing(`${root}/savingsGoals/seed-laptop`)) {
  const result = await commit(user, [update(`${root}/savingsGoals/seed-laptop`, {
    ownerId: uid, name: 'Mua máy tính', targetAmount: 10000000,
    savedAmount: 0, deadline: null,
  }, { currentDocument: { exists: false } })]);
  assert.equal(result.status, 200, 'Goal seed failed');
}
console.log(`Development data ready in ${project}. Sign in with ${email} / ${password}.`);
console.log('Existing records were preserved. No production service or admin bypass was used.');
