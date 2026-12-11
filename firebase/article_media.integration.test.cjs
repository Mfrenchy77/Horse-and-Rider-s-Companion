'use strict';
const {test} = require('node:test');
const assert = require('node:assert/strict');
const {randomUUID} = require('node:crypto');
const requireFunctions = require('node:module').createRequire(require('node:path').resolve(__dirname, '../functions/package.json'));
const {initializeApp, deleteApp} = requireFunctions('firebase-admin/app');
const {getFirestore, FieldValue} = requireFunctions('firebase-admin/firestore');
const {getStorage} = requireFunctions('firebase-admin/storage');
const sharp = requireFunctions('sharp');
const {privateArticlePhotoHandler} = require('../functions/article_private_media');
const {publishResourceArticleHandler} = require('../functions/resource_articles');
test('real private byte round trip, versioned promotion, retries, edit preservation, conflict/partial failure cleanup', async () => {
  for (const host of [process.env.FIRESTORE_EMULATOR_HOST, process.env.STORAGE_EMULATOR_HOST]) assert.match(host || '', /^(http:\/\/)?(127\.0\.0\.1|localhost):\d+$/);
  const app = initializeApp({projectId: 'demo-horse-rules', storageBucket: 'demo-horse-rules.appspot.com'}, `media-${randomUUID()}`);
  const db = getFirestore(app); const bucket = getStorage(app).bucket();
  const id = `media_${randomUUID()}`; const ref = db.collection('ResourceDrafts').doc(id);
  const liveRef = db.collection('Resources').doc(id);
  const auth = {uid: 'owner', token: {email_verified: true}};
  const privatePhoto = privateArticlePhotoHandler(db, bucket);
  const bytes = await sharp({create: {width: 8, height: 6, channels: 3, background: 'red'}}).png().toBuffer();
  const base = {draftOwnerUid: 'owner', status: 'editing', draftRevision: 1, title: 'Photo lesson', summary: '',
    content: '[{"insert":"Halt\\n"}]', contentFormat: 'quill_delta_v1', contentSchemaVersion: 1,
    linkedResourceId: null, baseArticleRevision: 0, skillTreeIds: []};
  const publish = publishResourceArticleHandler(db, {bucket, serverTimestamp: () => FieldValue.serverTimestamp()});
  const request = (draftId, articleRevision = 0, operationId = 'op') => ({auth, data: {draftId, expectedDraftRevision: 1, expectedArticleRevision: articleRevision, operationId}});
  const extraDrafts = [];
  try {
    await ref.set(base);
    for (const deniedAuth of [null, {uid: 'other', token: {email_verified: true, admin: true}}]) {
      await assert.rejects(privatePhoto({auth: deniedAuth, data: {action: 'upload', draftId: id, bytes: bytes.toString('base64'), contentType: 'image/png'}}));
    }
    const photo = await privatePhoto({auth, data: {action: 'upload', draftId: id, bytes: bytes.toString('base64'), contentType: 'image/png'}});
    const uploaded = bucket.file(photo.storagePath);
    let meta = (await uploaded.getMetadata())[0];
    assert.equal(meta.cacheControl, 'private, no-store'); assert(!meta.metadata?.firebaseStorageDownloadTokens);
    const result = await privatePhoto({auth, data: {action: 'read', draftId: id, ...photo}});
    assert(Buffer.from(result.bytes, 'base64').length > 0);
    meta = (await uploaded.getMetadata())[0]; assert(!meta.metadata?.firebaseStorageDownloadTokens);
    await ref.update({coverImage: photo, articleImages: [], videoId: 'dQw4w9WgXcQ', videoStartSeconds: 12});
    assert.deepEqual(await publish(request(id)), await publish(request(id)));
    let live = (await liveRef.get()).data(); const approved = live.coverImage;
    assert.equal(live.videoStartSeconds, 12); assert.equal(live.articleRevision, 1);
    assert.match(approved.storagePath, /\/v1\//); assert.equal((await uploaded.exists())[0], false);
    assert(!(await bucket.file(approved.storagePath).getMetadata())[0].metadata?.firebaseStorageDownloadTokens);
    await liveRef.update({comments: ['keep'], rating: 5});
    const editId = `${id}_edit`; extraDrafts.push(editId);
    await db.collection('ResourceDrafts').doc(editId).set({...base, linkedResourceId: id, baseArticleRevision: 1,
      baseSkillTreeIds: [], skillTreeIdsDirty: false, coverImage: approved, articleImages: []});
    await publish(request(editId, 1));
    live = (await liveRef.get()).data(); assert.deepEqual(live.coverImage, approved); assert.deepEqual(live.comments, ['keep']);
    // Actual staging followed by forced Firestore transaction failure.
    const failId = `${id}_fail`; extraDrafts.push(failId);
    await db.collection('ResourceDrafts').doc(failId).set({...base, linkedResourceId: id, baseArticleRevision: 2, baseSkillTreeIds: [], skillTreeIdsDirty: false});
    const fresh = await privatePhoto({auth, data: {action: 'upload', draftId: failId, contentType: 'image/png', bytes: bytes.toString('base64')}});
    await db.collection('ResourceDrafts').doc(failId).update({coverImage: fresh});
    const failingDb = {collection: (...args) => db.collection(...args), runTransaction: async () => { throw Error('injected transaction failure'); }};
    await assert.rejects(publishResourceArticleHandler(failingDb, {bucket})(request(failId, 2)), /injected/);
    const staged = (await bucket.getFiles({prefix: `resources/articles/${id}/v3/` }))[0]; assert.equal(staged.length, 0);
    assert((await bucket.file(approved.storagePath).exists())[0]); assert((await bucket.file(fresh.storagePath).exists())[0]);
    await db.collection('ResourceDrafts').doc(failId).update({articleImages: [{...fresh, generation: '99999'}]});
    await assert.rejects(publish(request(failId, 2)));
    assert.equal((await bucket.getFiles({prefix: `resources/articles/${id}/v3/`}))[0].length, 0);
    assert((await bucket.file(approved.storagePath).exists())[0]);
    // An arbitrary public URL never becomes approved merely by being in a draft.
    await db.collection('ResourceDrafts').doc(failId).update({articleImages: [], coverImage: {...approved, url: 'https://evil.example/p.png'}});
    await assert.rejects(publish(request(failId, 2)), /Foreign/);
  } finally {
    for (const prefix of [`resources/articles/${id}/`, `resource_drafts/owner/${id}/`, ...extraDrafts.map((d) => `resource_drafts/owner/${d}/`)]) {
      const [files] = await bucket.getFiles({prefix}); await Promise.all(files.map((f) => f.delete()));
    }
    await Promise.all([ref.delete(), liveRef.delete(), ...extraDrafts.map((d) => db.collection('ResourceDrafts').doc(d).delete())]);
    await deleteApp(app);
  }
});
