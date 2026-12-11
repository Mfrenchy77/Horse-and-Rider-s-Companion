// Local-only transaction smoke; refuses to run against production.
const {test} = require('node:test');
const assert = require('node:assert/strict');
const functionsRequire = require('node:module').createRequire(require('node:path').resolve(__dirname, '../functions/package.json'));
const {initializeApp, deleteApp} = functionsRequire('firebase-admin/app');
const {getFirestore, FieldValue} = functionsRequire('firebase-admin/firestore');
const {publishResourceArticleHandler} = require('../functions/resource_articles');
test('real Firestore edit transaction preserves social fields and retries once', async () => {
  assert.match(process.env.FIRESTORE_EMULATOR_HOST || '', /^(127\.0\.0\.1|localhost):\d+$/);
  const app = initializeApp({projectId: 'demo-article-rules'}, 'slice2-smoke');
  const db = getFirestore(app);
  const id = `slice2_${Date.now()}`;
  const article = db.collection('Resources').doc(id);
  const draft = db.collection('ResourceDrafts').doc(`${id}_draft`);
  try {
    await article.set({id, type: 'article', status: 'published', authorUid: 'original',
      authorName: 'Original author', articleRevision: 1, skillTreeIds: ['walk'],
      comments: [{text: 'Keep this'}], rating: 4, numberOfRates: 2, additive: {keep: true}});
    await draft.set({draftOwnerUid: 'editor', status: 'editing', draftRevision: 1,
      linkedResourceId: id, baseArticleRevision: 1, baseSkillTreeIds: ['walk'],
      skillTreeIds: ['walk'], skillTreeIdsDirty: false, title: 'Updated lesson', summary: '',
      content: JSON.stringify([{insert: 'Safe text\n'}]), contentFormat: 'quill_delta_v1', contentSchemaVersion: 1});
    // An unrelated Manage Skills change must survive a body-only edit.
    await article.update({skillTreeIds: ['walk', 'trot']});
    const publish = publishResourceArticleHandler(db, {serverTimestamp: () => FieldValue.serverTimestamp()});
    const request = {auth: {uid: 'editor', token: {email_verified: true, editor: true, name: 'Editor'}},
      data: {draftId: draft.id, expectedDraftRevision: 1, expectedArticleRevision: 1, operationId: 'smoke'}};
    assert.deepEqual(await publish(request), {resourceId: id, articleRevision: 2});
    assert.deepEqual(await publish(request), {resourceId: id, articleRevision: 2});
    const live = (await article.get()).data();
    assert.equal(live.authorUid, 'original');
    assert.deepEqual(live.comments, [{text: 'Keep this'}]);
    assert.deepEqual(live.skillTreeIds, ['walk', 'trot']);
    assert.deepEqual(live.additive, {keep: true});
    assert.equal(live.rating, 4);
    assert.equal(live.articleRevision, 2);
    assert.ok(live.lastEditDate.toMillis() > 0);
  } finally {
    await Promise.all([article.delete(), draft.delete()]);
    await deleteApp(app);
  }
});
