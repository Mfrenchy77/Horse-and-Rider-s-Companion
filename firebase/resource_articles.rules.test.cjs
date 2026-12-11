'use strict';
const {readFileSync} = require('node:fs');
const {join} = require('node:path');
const {before, after, test} = require('node:test');
const assert = require('node:assert/strict');
const {initializeTestEnvironment, assertSucceeds, assertFails, doc, collection, query, where,
  getDoc, getDocs, setDoc, updateDoc, deleteDoc} = require('./rules_test_harness.cjs');
let env;
const claims = {email: 'owner@example.com', email_verified: true};
const context = (uid, extra = {}) => env.authenticatedContext(uid, {...claims, ...extra}).firestore();
before(async () => {
  env = await initializeTestEnvironment({projectId: 'demo-article-rules', firestore: {
    rules: readFileSync(join(__dirname, 'firestore.rules'), 'utf8')}});
  await env.withSecurityRulesDisabled(async ({firestore}) => {
    const db = firestore();
    await setDoc(doc(db, 'Resources/live'), {type: 'article', status: 'published', authorUid: 'owner',
      name: 'Live article', content: '[{"insert":"A halt\\n"}]', articleRevision: 1, comments: [], skillTreeIds: []});
    await setDoc(doc(db, 'Resources/link'), {authorUid: 'owner', url: 'https://example.com', skillTreeIds: []});
  });
});
after(async () => env?.cleanup());
function encode(v) {
  if (v instanceof Date) return {timestampValue: v.toISOString()};
  if (v === null) return {nullValue: null};
  if (Array.isArray(v)) return {arrayValue: {values: v.map(encode)}};
  if (typeof v === 'object') return {mapValue: {fields: Object.fromEntries(Object.entries(v).map(([k, value]) => [k, encode(value)]))}};
  if (typeof v === 'string') return {stringValue: v};
  if (typeof v === 'boolean') return {booleanValue: v};
  return {integerValue: `${v}`};
}
async function createDraft(db, id, changes = {}, update = false) {
  const data = {draftOwnerUid: 'owner', title: '', summary: '', content: '[{"insert":"\\n"}]',
    contentFormat: 'quill_delta_v1', contentSchemaVersion: 1, draftRevision: 1, skillTreeIds: [],
    linkedResourceId: null, baseArticleRevision: 0, baseSkillTreeIds: [], skillTreeIdsDirty: false,
    status: 'editing', ...changes};
  const fields = Object.fromEntries(Object.entries(data).map(([k, v]) => [k, encode(v)]));
  const response = await fetch(`http://${process.env.FIRESTORE_EMULATOR_HOST || '127.0.0.1:8080'}/v1/projects/${db._projectId}/databases/(default)/documents:commit`, {
    method: 'POST', headers: {'Content-Type': 'application/json', Authorization: `Bearer ${db._token}`},
    body: JSON.stringify({writes: [{update: {name: `projects/${db._projectId}/databases/(default)/documents/ResourceDrafts/${id}`, fields},
      updateTransforms: [...(update ? [] : [{fieldPath: 'createdAt', setToServerValue: 'REQUEST_TIME'}]), {fieldPath: 'updatedAt', setToServerValue: 'REQUEST_TIME'}],
      currentDocument: {exists: update}}]})});
  if (!response.ok) throw new Error(`${response.status} ${await response.text()}`);
}
test('private owner draft create/list/get, all other users and privileged users denied', async () => {
  const owner = context('owner');
  // Transactional first-save calls get() before create() on a not-yet-existing draftId.
  const missing = await assertSucceeds(getDoc(doc(owner, 'ResourceDrafts/draft')));
  assert.equal(missing.exists(), false);
  await assertFails(getDoc(doc(env.unauthenticatedContext().firestore(), 'ResourceDrafts/draft')));
  await assertFails(getDoc(doc(context('owner', {email_verified: false}), 'ResourceDrafts/draft')));
  await assertSucceeds(createDraft(owner, 'draft'));
  await assertSucceeds(getDoc(doc(owner, 'ResourceDrafts/draft')));
  await assertSucceeds(getDocs(query(collection(owner, 'ResourceDrafts'), where('draftOwnerUid', '==', 'owner'))));
  for (const db of [env.unauthenticatedContext().firestore(), context('other'),
    context('other', {admin: true}), context('owner', {email_verified: false})]) {
    await assertFails(getDoc(doc(db, 'ResourceDrafts/draft')));
    await assertFails(getDocs(collection(db, 'ResourceDrafts')));
    await assertFails(updateDoc(doc(db, 'ResourceDrafts/draft'), {title: 'stolen'}));
    await assertFails(deleteDoc(doc(db, 'ResourceDrafts/draft')));
  }
  await assertFails(createDraft(owner, 'spoof', {draftOwnerUid: 'other'}));
  await assertFails(createDraft(owner, 'fake-published', {status: 'published'}));
  await assertFails(createDraft(owner, 'fake-result', {publishedResourceId: 'x'}));
  await assertFails(updateDoc(doc(owner, 'ResourceDrafts/draft'), {lastPublishOperationId: 'fake'}));
  await assertFails(updateDoc(doc(owner, 'ResourceDrafts/draft'), {draftOwnerUid: 'other'}));
});
test('owner can save a new revision but cannot replay stale saves or mutate a published result', async () => {
  const db = context('owner');
  const before = (await getDoc(doc(db, 'ResourceDrafts/draft'))).data();
  await assertSucceeds(createDraft(db, 'draft', {...before, draftRevision: 2, title: 'Saved'}, true));
  await assertFails(createDraft(db, 'draft', {...before, draftRevision: 2, title: 'Stale'}, true));
  await env.withSecurityRulesDisabled(async ({firestore}) => {
    await updateDoc(doc(firestore(), 'ResourceDrafts/draft'), {status: 'published',
      publishedResourceId: 'draft', publishedDraftRevision: 2, lastPublishOperationId: 'op'});
  });
  await assertFails(deleteDoc(doc(db, 'ResourceDrafts/draft')));
  await assertFails(createDraft(db, 'draft', {...before, draftRevision: 3}, true));
});
test('no owner, verified editor or admin can directly create/convert/rewrite an article', async () => {
  for (const extra of [{}, {editor: true}, {admin: true}]) {
    const db = context('owner', extra);
    await assertFails(setDoc(doc(db, `Resources/create-${Object.keys(extra).join('') || 'owner'}`),
      {type: 'article', authorUid: 'owner', content: 'x'}));
    await assertFails(updateDoc(doc(db, 'Resources/link'), {type: 'article'}));
    await assertFails(setDoc(doc(db, 'Resources/mixed-case'), {type: 'Article', authorUid: 'owner'}));
    await assertFails(updateDoc(doc(db, 'Resources/live'), {type: 'link'}));
    for (const field of ['content', 'name', 'contentFormat', 'contentSchemaVersion', 'articleRevision',
      'publishedAt', 'authorUid', 'lastPublishOperationId', 'lastEditByUid']) {
      await assertFails(updateDoc(doc(db, 'Resources/live'), {[field]: 'forged'}));
    }
  }
});
test('legacy public reads and existing Link/PDF edits, comments, ratings and Manage Skills remain allowed', async () => {
  const db = context('owner');
  const guest = env.unauthenticatedContext().firestore();
  await assertSucceeds(getDocs(collection(guest, 'Resources')));
  for (const type of [null, 'link', 'video', 'pdf', 'other', 'externalArticle']) {
    await assertSucceeds(setDoc(doc(db, `Resources/${type}-new`), {type, authorUid: 'owner', url: 'https://example.com'}));
    await assertSucceeds(updateDoc(doc(db, `Resources/${type}-new`), {name: 'Updated'}));
  }
  await assertSucceeds(updateDoc(doc(context('other'), 'Resources/live'), {comments: []}));
  await assertSucceeds(updateDoc(doc(context('other'), 'Resources/live'), {
    rating: 1,
    numberOfRates: 1,
    usersWhoRated: [{id: 'other@example.com', isSelected: true, isCollapsed: false}],
  }));
  await assertSucceeds(updateDoc(doc(db, 'Resources/live'), {skillTreeIds: ['rider.mounted.walk']}));
  await assertFails(updateDoc(doc(context('other'), 'Resources/live'), {skillTreeIds: []}));
  assert.equal((await getDoc(doc(guest, 'Resources/live'))).data().articleRevision, 1);
});

test('author, verified editor and admin can create private edit snapshots but not read one another drafts', async () => {
  for (const [uid, extra] of [['owner', {}], ['editor', {editor: true}], ['admin', {admin: true}]]) {
    const db = context(uid, extra);
    const id = `edit-${uid}`;
    await assertSucceeds(getDoc(doc(db, `ResourceDrafts/${id}`)));
    await assertSucceeds(createDraft(db, id, {draftOwnerUid: uid, linkedResourceId: 'live',
      baseArticleRevision: 1, baseSkillTreeIds: ['rider.mounted.walk']}));
    await assertSucceeds(getDoc(doc(db, `ResourceDrafts/${id}`)));
    const before = (await getDoc(doc(db, `ResourceDrafts/${id}`))).data();
    await assertSucceeds(createDraft(db, id, {...before, draftRevision: 2, title: 'Private edit',
      skillTreeIdsDirty: true, skillTreeIds: ['rider.mounted.trot']}, true));
    await assertFails(createDraft(db, id, {...before, draftRevision: 3, baseArticleRevision: 2}, true));
    await assertFails(createDraft(db, id, {...before, draftRevision: 3, linkedResourceId: 'other'}, true));
    for (const other of ['owner', 'editor', 'admin']) {
      if (other === uid) continue;
      await assertFails(getDoc(doc(context(other, {admin: true}), `ResourceDrafts/${id}`)));
      await assertFails(deleteDoc(doc(context(other, {admin: true}), `ResourceDrafts/${id}`)));
    }
  }
  await assertFails(createDraft(context('stranger'), 'bad-edit', {draftOwnerUid: 'stranger', linkedResourceId: 'live', baseArticleRevision: 1}));
  await assertFails(createDraft(context('stranger', {instructor: true}), 'instructor-edit', {draftOwnerUid: 'stranger', linkedResourceId: 'live', baseArticleRevision: 1}));
  await assertFails(createDraft(context('owner'), 'stale-base', {linkedResourceId: 'live', baseArticleRevision: 2}));
  await assertFails(createDraft(context('owner'), 'missing-target', {linkedResourceId: 'does-not-exist', baseArticleRevision: 1}));
  await assertFails(createDraft(context('owner'), 'forged-links', {linkedResourceId: 'live', baseArticleRevision: 1, baseSkillTreeIds: ['forged']}));
  const liveBefore = (await getDoc(doc(context('owner'), 'Resources/live'))).data();
  await assertSucceeds(deleteDoc(doc(context('editor', {editor: true}), 'ResourceDrafts/edit-editor')));
  assert.deepEqual((await getDoc(doc(context('owner'), 'Resources/live'))).data(), liveBefore);
});

test('valid structured draft photos/video pass; excessive/unsafe snapshots and direct public media changes fail for all roles', async () => {
  const image = {storagePath: 'resource_drafts/owner/media/photo.png', generation: '1', caption: '', altText: '', anchor: 'end'};
  await createDraft(context('owner'), 'media-draft', {coverImage: image, articleImages: [image, image], videoId: 'dQw4w9WgXcQ', videoStartSeconds: 42});
  for (const [i, bad] of [{articleImages: [image, image, image]}, {videoId: 'invalid'}, {videoId: 'dQw4w9WgXcQ', videoStartSeconds: 86401},
    {articleImages: [{...image, anchor: 'arbitrary offset'}]}].entries()) {
    await assert.rejects(createDraft(context('owner'), `badmedia${i}`, bad));
  }
  for (const db of [context('owner'), context('editor', {editor: true}), context('admin', {admin: true})]) {
    for (const update of [{coverImageUrl: 'https://evil.example/image.png'}, {coverImage: image}, {articleImages: [image]}, {videoId: 'dQw4w9WgXcQ'}, {videoStartSeconds: 42}]) {
      await assertFails(updateDoc(doc(db, 'Resources/live'), update));
    }
    for (const field of [{coverImage: image}, {articleImages: [image]}, {videoId: 'dQw4w9WgXcQ'}, {videoStartSeconds: 42}]) {
      await assertFails(setDoc(doc(db, `Resources/link-media-${Object.keys(field)[0]}`), {type: 'link', authorUid: 'owner', url: 'https://example.com', ...field}));
      await assertFails(updateDoc(doc(db, 'Resources/link'), field));
    }
  }
});
