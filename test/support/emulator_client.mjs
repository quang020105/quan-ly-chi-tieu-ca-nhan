import assert from 'node:assert/strict';

// No credentials, production URLs, npm packages or SDK singleton are used.
export const project = 'demo-personal-expense';
const host = process.env.FIRESTORE_EMULATOR_HOST;
const authHost = process.env.FIREBASE_AUTH_EMULATOR_HOST;
if (!host || !authHost) throw new Error('Run with firebase emulators:exec --only firestore,auth');
for (const address of [host, authHost]) {
  if (!/^(localhost|127\.0\.0\.1|\[::1\]):\d+$/.test(address)) {
    throw new Error('These tests only access local emulators');
  }
}
const base = `http://${host}/v1/projects/${project}/databases/(default)/documents`;
export const admin = { idToken: 'owner' };
export const name = (path) => `projects/${project}/databases/(default)/documents/${path}`;
export function encode(value) {
  if (value === null) return { nullValue: null };
  if (value instanceof Date) return { timestampValue: value.toISOString() };
  if (typeof value === 'string') return { stringValue: value };
  if (typeof value === 'number') return Number.isInteger(value) ? { integerValue: `${value}` } : { doubleValue: value };
  if (typeof value === 'boolean') return { booleanValue: value };
  return { mapValue: { fields: fields(value) } };
}
export const fields = (data) => Object.fromEntries(Object.entries(data).map(([key, value]) => [key, encode(value)]));
function decode(value) {
  if ('integerValue' in value) return Number(value.integerValue);
  if ('doubleValue' in value) return value.doubleValue;
  if ('stringValue' in value) return value.stringValue;
  if ('nullValue' in value) return null;
  if ('booleanValue' in value) return value.booleanValue;
  if ('timestampValue' in value) return value.timestampValue;
  return data(value.mapValue?.fields ?? {});
}
export const data = (encoded) => Object.fromEntries(Object.entries(encoded).map(([key, value]) => [key, decode(value)]));
export const update = (path, body, extra = {}) => ({ update: { name: name(path), fields: fields(body) }, ...extra });

export async function request(method, path, user, body) {
  const response = await fetch(`${base}${path.startsWith(':') ? '' : '/'}${path}`, {
    method, headers: { 'Content-Type': 'application/json', ...(user ? { Authorization: `Bearer ${user.idToken}` } : {}) },
    body: body && JSON.stringify(body),
  });
  return { status: response.status, body: await response.json() };
}
export async function authRequest(action, body) {
  const response = await fetch(`http://${authHost}/identitytoolkit.googleapis.com/v1/accounts:${action}?key=fake-key`, {
    method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body),
  });
  return { status: response.status, body: await response.json() };
}
export async function register(label) {
  const result = await authRequest('signUp', { email: `audit-${label}-${crypto.randomUUID()}@example.com`, password: 'test-password', returnSecureToken: true });
  assert.equal(result.status, 200, JSON.stringify(result.body));
  return result.body;
}
export const commit = (user, writes) => request('POST', ':commit', user, { writes });
export async function put(path, user, body) {
  const result = await request('PATCH', path, user, { fields: fields(body) });
  return result;
}
export async function query(uid, collection, user) {
  const result = await request('POST', `users/${uid}:runQuery`, user, { structuredQuery: {
    from: [{ collectionId: collection }], where: { fieldFilter: {
      field: { fieldPath: 'ownerId' }, op: 'EQUAL', value: encode(uid),
    } },
  } });
  if (result.status !== 200) return result;
  return { ...result, records: result.body.filter((entry) => entry.document).map((entry) => ({ id: entry.document.name.split('/').at(-1), ...data(entry.document.fields) })) };
}
export function today(offset = 0) {
  const local = new Date(Date.now() + (7 + offset * 24) * 3600000);
  return { year: local.getUTCFullYear(), month: local.getUTCMonth() + 1, day: local.getUTCDate() };
}
export const dateKey = (date) => date.year * 10000 + date.month * 100 + date.day;
export function transaction(uid, id, overrides = {}) {
  const date = overrides.transactionDate ?? today();
  return { ownerId: uid, requestId: id, type: 'expense', amount: 100, categoryId: 'food', categoryName: 'Ăn uống', transactionDate: date, dateKey: dateKey(date), note: 'Chi kiểm thử', ...overrides };
}
export function financialWrites(uid, id, body) {
  const { ownerId, requestId, categoryName, ...payload } = body;
  return [update(`users/${uid}/transactions/${id}`, body), update(`users/${uid}/transactionRequests/${id}`, { ownerId: uid, transactionId: id, payload })];
}
