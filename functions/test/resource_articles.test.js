'use strict';
const {test} = require('node:test');
const assert = require('node:assert/strict');
const {validateArticleDelta, publishResourceArticleHandler} = require('../resource_articles');
const body = JSON.stringify([{insert: 'A balanced halt\n'}]);
function draft(overrides = {}) {
  return {draftOwnerUid: 'owner', draftRevision: 1, status: 'editing',
    title: 'Halt', summary: '', content: body, contentFormat: 'quill_delta_v1', contentSchemaVersion: 1,
    linkedResourceId: null, baseArticleRevision: 0, skillTreeIds: ['rider.mounted.walk'], ...overrides};
}
function fakeDb(initial) {
  const store = new Map(Object.entries(initial));
  return {store, collection: (name) => ({doc: (id) => ({path: `${name}/${id}`})}),
    async runTransaction(fn) {
      const next = structuredClone(store);
      const result = await fn({get: async (ref) => ({exists: next.has(ref.path), data: () => next.get(ref.path)}),
        create(ref, data) { assert(!next.has(ref.path)); next.set(ref.path, data); },
        update(ref, data) { assert(next.has(ref.path)); next.set(ref.path, {...next.get(ref.path), ...data}); }});
      store.clear(); for (const [k, v] of next) store.set(k, v);
      return result;
    }};
}
const request = (overrides = {}) => ({auth: {uid: 'owner', token: {email_verified: true, name: 'owner@example.com'}},
  data: {draftId: 'draft', expectedDraftRevision: 1, expectedArticleRevision: 0, operationId: 'op'}, ...overrides});
test('strict Delta rejects embeds, unsafe styles, malformed/block operations and caps', () => {
  for (const value of ['{}', '[]', 'null', '[{"retain":1}]', '[{"insert":{"image":"url"}}]',
    '[{"insert":"text"}]', JSON.stringify([{insert: '<script>x</script>\n'}]),
    JSON.stringify([{insert: 'x\n', attributes: {color: 'red'}}]),
    JSON.stringify([{insert: 'x', attributes: {header: 2}}, {insert: '\n'}]),
    JSON.stringify([{insert: '\n', attributes: {list: 'bullet', header: 2}}]),
    JSON.stringify([{insert: 'x'.repeat(102401) + '\n'}]),
    JSON.stringify(Array.from({length: 2049}, () => ({insert: '\n'})))]) {
    assert.throws(() => validateArticleDelta(value), undefined, value.slice(0, 80));
  }
  assert.equal(validateArticleDelta(body).text, 'A balanced halt\n');
  validateArticleDelta(JSON.stringify([{insert: 'Half-', attributes: {bold: true}}, {insert: 'halt'},
    {insert: '\n', attributes: {header: 2}}]));
});
test('requires verified auth, exact draft owner and current draft revision', async () => {
  const db = fakeDb({'ResourceDrafts/draft': draft()}); const run = publishResourceArticleHandler(db);
  for (const auth of [null, {uid: 'owner', token: {}}, {uid: 'stranger', token: {email_verified: true}},
    {uid: 'stranger', token: {email_verified: true, admin: true}}]) {
    await assert.rejects(run(request({auth}))); assert.equal(db.store.size, 1);
  }
  await assert.rejects(run(request({data: {...request().data, expectedDraftRevision: 2}})), /draft_changed/);
});
test('publishes once, retry returns stable ID, and public projection excludes draft/private input', async () => {
  const db = fakeDb({'ResourceDrafts/draft': draft({authorUid: 'spoof', comments: ['spoof'], privateNotes: 'secret'})});
  const run = publishResourceArticleHandler(db);
  const first = await run(request()); const second = await run(request());
  assert.deepEqual(first, second); assert.equal(db.store.size, 2);
  const pub = db.store.get('Resources/draft');
  assert.equal(pub.authorUid, 'owner'); assert.equal(pub.authorName, 'Community contributor');
  for (const k of ['comments', 'privateNotes', 'draftOwnerUid', 'email', 'linkedResourceId']) assert(!(k in pub));
  await assert.rejects(run(request({data: {...request().data, operationId: 'different'}})), /draft_changed/);
});
test('never overwrites a target resource or performs Slice 2 editing', async () => {
  const existing = {authorUid: 'other', comments: ['keep'], rating: 4, unknown: 'keep'};
  const db = fakeDb({'ResourceDrafts/draft': draft(), 'Resources/draft': existing});
  await assert.rejects(publishResourceArticleHandler(db)(request()));
  assert.deepEqual(db.store.get('Resources/draft'), existing);
  const editDb = fakeDb({'ResourceDrafts/draft': draft({linkedResourceId: 'existing'})});
  await assert.rejects(publishResourceArticleHandler(editDb)(request()), /target_deleted/);
});
test('rejects malformed payload, oversized metadata and unsupported draft without side effects', async () => {
  for (const overrides of [{title: ''}, {summary: 'x'.repeat(1001)}, {content: '[]'},
    {contentFormat: 'html'}, {skillTreeIds: ['bad/skill']}, {skillTreeIds: Array(51).fill('a')}]) {
    const db = fakeDb({'ResourceDrafts/draft': draft(overrides)});
    await assert.rejects(publishResourceArticleHandler(db)(request())); assert.equal(db.store.size, 1);
  }
  const run = publishResourceArticleHandler(fakeDb({}));
  await assert.rejects(run(request({data: {...request().data, authorUid: 'spoof'}})));
});

const original = () => ({id: 'live', type: 'article', status: 'published', articleRevision: 3,
  authorUid: 'author', authorId: 'legacy-author', authorName: 'Original author', authorPhoto: 'keep-photo',
  createdAt: 'original-date', publishedAt: 'first-date', comments: [{id: 'comment'}], rating: 4,
  numberOfRates: 2, usersWhoRated: [{id: 'rater'}], skillTreeIds: ['a'], unknown: {keep: true}, content: 'old'});
const editDraft = (overrides = {}) => draft({linkedResourceId: 'live', baseArticleRevision: 3,
  baseSkillTreeIds: ['a'], skillTreeIds: ['a'], skillTreeIdsDirty: false, ...overrides});
const editRequest = (token = {}, uid = 'owner') => request({auth: {uid, token: {email_verified: true, name: 'Editor', ...token}},
  data: {...request().data, expectedArticleRevision: 3}});
test('author, editor and admin publish updates without changing original identity or social data', async () => {
  for (const [uid, token] of [['author', {}], ['owner', {editor: true}], ['owner', {admin: true}]]) {
    const before = original();
    const db = fakeDb({'ResourceDrafts/draft': editDraft({draftOwnerUid: uid}), 'Resources/live': before});
    const run = publishResourceArticleHandler(db);
    const req = editRequest(token, uid);
    const result = await run(req);
    assert.deepEqual(result, {resourceId: 'live', articleRevision: 4});
    const after = db.store.get('Resources/live');
    for (const k of ['id', 'type', 'status', 'authorUid', 'authorId', 'authorName', 'authorPhoto',
      'createdAt', 'publishedAt', 'comments', 'rating', 'numberOfRates', 'usersWhoRated', 'unknown']) {
      assert.deepEqual(after[k], before[k], k);
    }
    assert.equal(after.lastEditByUid, uid);
    assert.equal(after.content, body);
    assert.deepEqual(await run(req), result);
    assert.equal(db.store.get('Resources/live').articleRevision, 4);
  }
});
test('instructor alone and revoked editor cannot update someone else; admins cannot publish another owner draft', async () => {
  for (const token of [{}, {instructor: true}]) {
    const db = fakeDb({'ResourceDrafts/draft': editDraft(), 'Resources/live': original()});
    await assert.rejects(publishResourceArticleHandler(db)(editRequest(token)), /cannot edit/);
    assert.equal(db.store.get('Resources/live').articleRevision, 3);
  }
  const db = fakeDb({'ResourceDrafts/draft': editDraft(), 'Resources/live': original()});
  await assert.rejects(publishResourceArticleHandler(db)(editRequest({admin: true}, 'other')), /someone else/);
});
test('article_changed, skills_changed and target_deleted leave both live article and draft untouched', async () => {
  for (const [target, draftValue, code] of [
    [{...original(), articleRevision: 4}, editDraft(), 'article_changed'],
    [{...original(), skillTreeIds: ['new']}, editDraft({skillTreeIdsDirty: true, skillTreeIds: ['wanted']}), 'skills_changed'],
    [null, editDraft(), 'target_deleted'],
  ]) {
    const initial = {'ResourceDrafts/draft': draftValue, ...(target ? {'Resources/live': target} : {})};
    const db = fakeDb(initial);
    await assert.rejects(publishResourceArticleHandler(db)(editRequest({editor: true})), new RegExp(code));
    assert.deepEqual(Object.fromEntries(db.store), initial);
  }
});
test('unchanged draft skill links preserve concurrent Manage Skills changes; intentional link edits succeed when base agrees', async () => {
  const db = fakeDb({'ResourceDrafts/draft': editDraft(), 'Resources/live': {...original(), skillTreeIds: ['concurrent']}});
  await publishResourceArticleHandler(db)(editRequest({editor: true}));
  assert.deepEqual(db.store.get('Resources/live').skillTreeIds, ['concurrent']);
  const linked = fakeDb({'ResourceDrafts/draft': editDraft({skillTreeIdsDirty: true, skillTreeIds: ['new']}), 'Resources/live': original()});
  await publishResourceArticleHandler(linked)(editRequest({editor: true}));
  assert.deepEqual(linked.store.get('Resources/live').skillTreeIds, ['new']);
});
