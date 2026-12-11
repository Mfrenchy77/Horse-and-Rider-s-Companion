'use strict';
const {test, before} = require('node:test');
const assert = require('node:assert/strict');
const {randomUUID} = require('node:crypto');
const host = process.env.FIREBASE_STORAGE_EMULATOR_HOST || '127.0.0.1:9199';
const project = 'demo-horse-rules';
const base = `http://${host}/v0/b/${project}.appspot.com/o`;
function token(uid, claims = {}) {
  const now = Math.floor(Date.now() / 1000);
  return `${Buffer.from('{"alg":"none","typ":"JWT"}').toString('base64url')}.${Buffer.from(JSON.stringify({sub: uid, user_id: uid, aud: project,
    iss: `https://securetoken.google.com/${project}`, iat: now, exp: now + 3600, email_verified: true, ...claims})).toString('base64url')}.`;
}
const owner = token('media-owner');
const admin = token('admin', {admin: true});
const other = token('other');
const draftId = `storage_${randomUUID()}`;
const path = `resource_drafts/media-owner/${draftId}/${randomUUID()}.png`;
const headers = (auth) => auth ? {Authorization: `Bearer ${auth}`} : {};
async function upload(path, auth, override = {}, bytes = Buffer.from('png')) {
  const boundary = 'article_boundary';
  const meta = {name: path, contentType: 'image/png', cacheControl: 'private, no-store', metadata: {firebaseStorageDownloadTokens: ''}, ...override};
  const body = Buffer.concat([Buffer.from(`--${boundary}\r\nContent-Type: application/json; charset=UTF-8\r\n\r\n${JSON.stringify(meta)}\r\n--${boundary}\r\nContent-Type: ${meta.contentType}\r\n\r\n`), bytes, Buffer.from(`\r\n--${boundary}--`)]);
  return fetch(`${base}?uploadType=multipart&name=${encodeURIComponent(path)}`, {method: 'POST', headers: {...headers(auth), 'Content-Type': `multipart/related; boundary=${boundary}`}, body});
}
function get(path, auth, query = 'alt=media') { return fetch(`${base}/${encodeURIComponent(path)}?${query}`, {headers: headers(auth)}); }
function remove(path, auth) { return fetch(`${base}/${encodeURIComponent(path)}`, {method: 'DELETE', headers: headers(auth)}); }
before(async () => {
  assert.match(host, /^(127\.0\.0\.1|localhost):\d+$/);
  const response = await fetch(`http://${process.env.FIRESTORE_EMULATOR_HOST || '127.0.0.1:8080'}/v1/projects/${project}/databases/(default)/documents/ResourceDrafts/${draftId}`, {
    method: 'PATCH', headers: {Authorization: 'Bearer owner', 'Content-Type': 'application/json'},
    body: JSON.stringify({fields: {draftOwnerUid: {stringValue: 'media-owner'}, status: {stringValue: 'editing'}}})});
  assert.equal(response.status, 200, await response.text());
});
test('token-minting REST upload/get denied; server-created private object allows owner delete only', async () => {
  const response = await upload(path, owner);
  // Firebase REST upload injects a sharing token. Rules intentionally reject it.
  assert.equal(response.status, 403, await response.clone().text());
  const {createRequire} = require('node:module');
  const req = createRequire(require('node:path').resolve(__dirname, '../functions/package.json'));
  const {initializeApp, deleteApp} = req('firebase-admin/app');
  const {getStorage} = req('firebase-admin/storage');
  process.env.STORAGE_EMULATOR_HOST = `http://${host}`;
  const app = initializeApp({projectId: project, storageBucket: `${project}.appspot.com`}, `storage-${randomUUID()}`);
  const file = getStorage(app).bucket().file(path);
  await file.save(Buffer.from('png'), {resumable: false, metadata: {contentType: 'image/png', cacheControl: 'private, no-store', metadata: {}}});
  assert(!((await file.getMetadata())[0].metadata || {}).firebaseStorageDownloadTokens);
  await deleteApp(app);
  assert.equal((await get(path, owner)).status, 403);
  for (const auth of [null, other, admin, token('media-owner', {email_verified: false})]) {
    assert.equal((await get(path, auth)).status, 403);
    assert.equal((await remove(path, auth)).status, 403);
    assert.equal((await upload(path.replace('.png', `${randomUUID()}.png`), auth)).status, 403);
  }
  assert.equal((await fetch(`${base}?prefix=${encodeURIComponent(`resource_drafts/media-owner/${draftId}/`)}`, {headers: headers(owner)})).status, 403);
  assert.equal((await upload(path, owner)).status, 403);
  assert.equal((await get(path, null, 'alt=media&token=copied-token')).status, 403);
  assert.equal((await remove(path, owner)).status, 204);
});
test('requires bound owner draft, strict object name, private cache and no download token metadata', async () => {
  for (const [p, metadata, bytes] of [
    [path.replace(draftId, 'missing'), {}], [path.replace('media-owner/', 'other/'), {}],
    [path.replace(/[^/]+$/, 'photo.png'), {}],
    [path, {metadata: {firebaseStorageDownloadTokens: 'public-secret'}}],
    [path, {contentType: 'text/html'}], [path, {}, Buffer.alloc(10 * 1024 * 1024 + 1)]]) {
    assert.equal((await upload(p, owner, metadata, bytes)).status, 403);
  }
});
test('public articles are read-only and all legacy cover writes retired, including admin', async () => {
  for (const prefix of ['resources/articles/r/v1', 'covers/person@example.com/r']) {
    const p = `${prefix}/seed.png`;
    assert.equal((await upload(p, 'owner')).status, 200);
    assert.equal((await get(p, null)).status, 200);
    for (const auth of [null, owner, other, admin]) {
      assert.equal((await upload(`${prefix}/${randomUUID()}.png`, auth)).status, 403);
      assert.equal((await upload(p, auth)).status, 403);
      assert.equal((await remove(p, auth)).status, 403);
    }
    await remove(p, 'owner');
  }
});

test('retired Resources_Cover writes/deletes remain denied for every client role', async () => {
  const path = `Resources_Cover/example/${randomUUID()}.png`;
  assert.equal((await upload(path, 'owner')).status, 200);
  for (const auth of [null, owner, other, admin]) {
    assert.equal((await upload(path, auth)).status, 403);
    assert.equal((await remove(path, auth)).status, 403);
  }
  await remove(path, 'owner');
});
