import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { test } from 'node:test';
import { authRequest, request, query, put, data } from '../support/emulator_client.mjs';

test('development seed refuses a non-local endpoint before any network request', () => {
  const result = spawnSync(process.execPath, ['tool/seed_emulator.mjs'], {
    env: { ...process.env, FIRESTORE_EMULATOR_HOST: 'production.invalid:443' },
    encoding: 'utf8', timeout: 10000,
  });
  assert.notEqual(result.status, 0);
  assert.match(result.stderr, /only access local emulators/);
});

test('seed uses authenticated rules, atomic receipts and preserves edits on rerun', async () => {
  function seed() {
    const result = spawnSync(process.execPath, ['tool/seed_emulator.mjs'], {
      env: process.env, encoding: 'utf8', timeout: 30000,
    });
    assert.equal(result.status, 0, result.stderr);
  }
  seed();
  const login = await authRequest('signInWithPassword', {
    email: 'demo@example.com', password: 'demo-password', returnSecureToken: true,
  });
  assert.equal(login.status, 200);
  const user = login.body, uid = user.localId;
  const categories = await query(uid, 'categories', user);
  const financial = await query(uid, 'transactions', user);
  assert.equal(categories.records.length, 3);
  assert.equal(financial.records.length, 3);
  for (const id of ['seed-salary', 'seed-meal', 'seed-electricity']) {
    assert.equal((await request('GET', `users/${uid}/transactionRequests/${id}`, user)).status, 200);
  }
  assert.equal(financial.records.filter((item) => item.type === 'income').reduce((sum, item) => sum + item.amount, 0), 10000000);
  assert.equal(financial.records.filter((item) => item.type === 'expense').reduce((sum, item) => sum + item.amount, 0), 450000);
  assert.equal((await query(uid, 'budgets', user)).records.length, 1);
  assert.equal((await query(uid, 'savingsGoals', user)).records[0].savedAmount, 0);
  const path = `users/${uid}/transactions/seed-meal`;
  const original = await request('GET', path, user);
  const edited = { ...data(original.body.fields), note: 'Ghi chú đã sửa trong demo' };
  assert.equal((await put(path, user, edited)).status, 200);
  seed();
  const reloaded = await query(uid, 'transactions', user);
  assert.equal(reloaded.records.length, 3);
  assert.equal(reloaded.records.find((row) => row.id === 'seed-meal').note, edited.note);
});
