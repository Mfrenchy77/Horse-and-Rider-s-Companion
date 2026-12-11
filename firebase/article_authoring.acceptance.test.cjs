'use strict';
const {test} = require('node:test');
const assert = require('node:assert/strict');
const {randomUUID} = require('node:crypto');
const req = require('node:module').createRequire(require('node:path').resolve(__dirname, '../functions/package.json'));
const {initializeApp, deleteApp} = req('firebase-admin/app');
const {getFirestore} = req('firebase-admin/firestore');
const {getAuth} = req('firebase-admin/auth');
const {getStorage} = req('firebase-admin/storage');
const sharp = req('sharp');
const project = 'demo-horse-rules';
const functionsHost = process.env.FUNCTIONS_EMULATOR_HOST || '127.0.0.1:5001';
function local(host) { assert.match(host || '', /^(http:\/\/)?(127\.0\.0\.1|localhost):\d+$/); }
async function call(name, token, data) {
  return fetch(`http://${functionsHost}/${project}/us-central1/${name}`, {method: 'POST',
    headers: {'Content-Type': 'application/json', Origin: 'http://127.0.0.1:5059', ...(token ? {Authorization: `Bearer ${token}`} : {})}, body: JSON.stringify({data})});
}
test('exported HTTP callables enforce private ownership and publish once with preserved social data', async () => {
  [process.env.FIRESTORE_EMULATOR_HOST, process.env.STORAGE_EMULATOR_HOST, process.env.FIREBASE_AUTH_EMULATOR_HOST, functionsHost].forEach(local);
  const app = initializeApp({projectId: project, storageBucket: `${project}.appspot.com`}, `acceptance-${randomUUID()}`);
  const db = getFirestore(app); const auth = getAuth(app); const bucket = getStorage(app).bucket();
  const id = `acceptance_${randomUUID()}`; const editId = `${id}_edit`;
  const users = [];
  async function account(role) {
    const email = `${role}-${randomUUID()}@example.com`;
    const user = await auth.createUser({email, emailVerified: true, password: 'Local-emulator-only-123!'}); users.push(user.uid);
    if (role === 'editor') await auth.setCustomUserClaims(user.uid, {editor: true});
    const response = await fetch(`http://${process.env.FIREBASE_AUTH_EMULATOR_HOST}/identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=demo-api-key`, {
      method: 'POST', headers: {'Content-Type': 'application/json'}, body: JSON.stringify({email, password: 'Local-emulator-only-123!', returnSecureToken: true})});
    assert.equal(response.status, 200); return {uid: user.uid, token: (await response.json()).idToken};
  }
  try {
    const owner = await account('author'); const editor = await account('editor');
    const malformed = await call('privateResourceArticlePhoto', owner.token, null);
    assert.equal(malformed.status, 400);
    assert.equal((await malformed.json()).error.status, 'INVALID_ARGUMENT');
    const base = {draftOwnerUid: owner.uid, status: 'editing', draftRevision: 1, title: 'Helping Your Horse Find a Balanced Halt', summary: '',
      content: '[{"insert":"Ask for a balanced halt.\\n"}]', contentFormat: 'quill_delta_v1', contentSchemaVersion: 1,
      linkedResourceId: null, baseArticleRevision: 0, skillTreeIds: ['rider.mounted.walk']};
    await db.collection('ResourceDrafts').doc(id).set(base);
    const bytes = await sharp({create: {width: 8, height: 6, channels: 3, background: 'teal'}}).png().toBuffer();
    const upload = {action: 'upload', draftId: id, contentType: 'image/png', bytes: bytes.toString('base64')};
    for (const token of [null, editor.token]) assert.equal((await call('privateResourceArticlePhoto', token, upload)).status, 403);
    const response = await call('privateResourceArticlePhoto', owner.token, upload);
    assert.equal(response.status, 200, await response.clone().text());
    assert.match(response.headers.get('cache-control'), /private.*no-store/);
    assert.equal(response.headers.get('access-control-allow-origin'), 'http://127.0.0.1:5059');
    const photo = (await response.json()).result;
    assert(!JSON.stringify(photo).includes('token=')); assert(!photo.url);
    const file = bucket.file(photo.storagePath);
    assert.equal((await file.getMetadata())[0].cacheControl, 'private, no-store');
    const read = await call('privateResourceArticlePhoto', owner.token, {action: 'read', draftId: id, ...photo});
    assert.equal(read.status, 200); assert.match(read.headers.get('cache-control'), /no-store/);
    assert((await read.json()).result.bytes.length > 0);
    assert(!(await file.getMetadata())[0].metadata?.firebaseStorageDownloadTokens);
    await db.collection('ResourceDrafts').doc(id).update({coverImage: photo, articleImages: [], videoId: 'M7lc1UVf-VE', videoStartSeconds: 5});
    const publish = {draftId: id, expectedDraftRevision: 1, expectedArticleRevision: 0, operationId: 'http-publish'};
    const first = await call('publishResourceArticle', owner.token, publish);
    assert.equal(first.status, 200, await first.clone().text());
    assert.deepEqual((await first.json()).result, (await (await call('publishResourceArticle', owner.token, publish)).json()).result);
    let live = (await db.collection('Resources').doc(id).get()).data();
    const approved = live.coverImage;
    assert.equal(live.articleRevision, 1); assert.equal(live.authorUid, owner.uid);
    await db.collection('Resources').doc(id).update({comments: [{comment: 'Keep this comment'}], rating: 2, numberOfRates: 1});
    await db.collection('ResourceDrafts').doc(editId).set({...base, draftOwnerUid: editor.uid, linkedResourceId: id,
      baseArticleRevision: 1, baseSkillTreeIds: base.skillTreeIds, skillTreeIdsDirty: false, coverImage: approved,
      articleImages: [], videoId: live.videoId, videoStartSeconds: live.videoStartSeconds, content: '[{"insert":"Edited lesson.\\n"}]'});
    const edited = await call('publishResourceArticle', editor.token, {draftId: editId, expectedDraftRevision: 1, expectedArticleRevision: 1, operationId: 'http-edit'});
    assert.equal(edited.status, 200, await edited.clone().text());
    live = (await db.collection('Resources').doc(id).get()).data();
    assert.equal(live.articleRevision, 2); assert.equal(live.authorUid, owner.uid); assert.equal(live.lastEditByUid, editor.uid);
    assert.equal(live.rating, 2); assert.equal(live.numberOfRates, 1); assert.deepEqual(live.comments, [{comment: 'Keep this comment'}]);
    assert.deepEqual(live.coverImage, approved);
    assert(!JSON.stringify(live).includes('token='));
    const bad = await call('privateResourceArticlePhoto', owner.token, {action: 'read', draftId: editId, ...photo});
    assert.equal(bad.status, 403);
  } finally {
    const [files] = await bucket.getFiles({prefix: `resources/articles/${id}/`});
    for (const prefix of users.map((uid) => `resource_drafts/${uid}/${id}/`)) files.push(...(await bucket.getFiles({prefix}))[0]);
    await Promise.all(files.map((file) => file.delete({ignoreNotFound: true})));
    await Promise.all([db.collection('ResourceDrafts').doc(id).delete(), db.collection('ResourceDrafts').doc(editId).delete(), db.collection('Resources').doc(id).delete(), ...users.map((uid) => auth.deleteUser(uid))]);
    await deleteApp(app);
  }
});
