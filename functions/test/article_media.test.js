'use strict';
const {test} = require('node:test');
const assert = require('node:assert/strict');
const sharp = require('sharp');
const {validatedImage, validateVideo, prepareArticleMedia} = require('../article_media');
const {privateArticlePhotoHandler} = require('../article_private_media');
const {publishResourceArticleHandler} = require('../resource_articles');
const photoPath = 'resource_drafts/owner/d/00000000-0000-4000-8000-000000000000.png';
const photo = {storagePath: photoPath, generation: '1', anchor: 'end', caption: 'Feet', altText: 'A balanced stance'};
function dbFake(d, target) {
  const docs = new Map([['ResourceDrafts/d', d], ...(target ? [['Resources/live', target]] : [])]);
  const ref = (path) => ({path, get: async () => ({exists: docs.has(path), data: () => docs.get(path)})});
  return {docs, collection: (c) => ({doc: (id) => ref(`${c}/${id}`)}), async runTransaction(fn) {
    const pending = [];
    const result = await fn({get: (r) => r.get(), create: (r, data) => pending.push([r.path, data]),
      update: (r, data) => pending.push([r.path, {...docs.get(r.path), ...data}])});
    if (this.conflict) throw Error('article_changed');
    for (const [path, data] of pending) docs.set(path, data);
    return result;
  }};
}
function bucketFake(bytes) {
  const files = new Map([[photoPath, {bytes, generation: '1', contentType: 'image/png'}]]);
  return {name: 'demo-article.test', files, file(path, options = {}) {
    return {async getMetadata() {
      if (!files.has(path)) throw Error('missing file');
      const m = files.get(path); return [{...m, size: `${m.bytes.length}`}];
    }, async download() { const m = files.get(path); assert.equal(options.generation, m.generation); return [m.bytes]; },
    async save(buffer, options) {
      files.set(path, {...options.metadata, bytes: buffer, generation: '2'});
    }, async delete() {
      const m = files.get(path); if (m && (!options.generation || m.generation === options.generation)) files.delete(path);
    }};
  }};
}
// Build a bucket with controllable staging failure, preserving its real methods.
function setupBucket(bytes) { return bucketFake(bytes); }
const draft = (extra = {}) => ({draftOwnerUid: 'owner', status: 'editing', draftRevision: 1,
  title: 'Halt', summary: '', content: '[{"insert":"Halt\\n"}]', contentFormat: 'quill_delta_v1', contentSchemaVersion: 1,
  linkedResourceId: null, baseArticleRevision: 0, skillTreeIds: [], coverImage: photo, articleImages: [], ...extra});
const req = {auth: {uid: 'owner', token: {email_verified: true}}, data: {draftId: 'd', expectedDraftRevision: 1, expectedArticleRevision: 0, operationId: 'op'}};
async function png() { return sharp({create: {width: 4, height: 3, channels: 3, background: 'red'}}).png().toBuffer(); }
test('validates actual PNG/JPEG/WebP/GIF decoding, dimensions, bytes and YouTube contract', async () => {
  for (const type of ['png', 'jpeg', 'webp', 'gif']) {
    const bytes = await sharp(await png()).toFormat(type).toBuffer();
    assert.equal((await validatedImage(bytes, `image/${type}`)).contentType, `image/${type}`);
  }
  for (const [bytes, type] of [[Buffer.from('not an image'), 'image/png'], [await png(), 'image/jpeg'],
    [Buffer.alloc(10 * 1024 * 1024 + 1), 'image/png'], [(await png()).subarray(0, 20), 'image/png'],
    [await sharp({create: {width: 1601, height: 1, channels: 3, background: 'red'}}).png().toBuffer(), 'image/png']]) {
    await assert.rejects(validatedImage(bytes, type));
  }
  for (const d of [{videoId: 'bad'}, {videoId: 'dQw4w9WgXcQ', videoStartSeconds: -1},
    {videoId: 'dQw4w9WgXcQ', videoStartSeconds: 86401}, {videoId: 'dQw4w9WgXcQ', videoStartSeconds: 1.5}]) assert.throws(() => validateVideo(d));
  assert.deepEqual(validateVideo({videoId: 'dQw4w9WgXcQ', videoStartSeconds: 86400}), {videoId: 'dQw4w9WgXcQ', videoStartSeconds: 86400});
});
test('stages clean versioned bytes, commits once, deletes private only after commit and retries without private files', async () => {
  const db = dbFake(draft()); const bucket = setupBucket(await png());
  const run = publishResourceArticleHandler(db, {bucket});
  const result = await run(req); assert.deepEqual(await run(req), result);
  const live = db.docs.get('Resources/d');
  assert.match(live.coverImage.storagePath, /^resources\/articles\/d\/v1\//);
  assert(!bucket.files.has(photoPath));
  const output = bucket.files.get(live.coverImage.storagePath);
  assert.equal(output.cacheControl, 'public, max-age=31536000');
  assert.deepEqual(output.metadata, {});
  assert(!live.coverImage.url.includes('token='));
  assert.equal(bucket.files.size, 1);
});
test('rejects foreign, arbitrary public, missing, generation-changed and excessive photos without changing live data', async () => {
  for (const extra of [{coverImage: {...photo, storagePath: photoPath.replace('/owner/', '/other/')}},
    {coverImage: {...photo, url: 'https://evil.example/photo.png'}},
    {coverImage: {...photo, generation: '9'}}, {coverImage: {...photo, storagePath: photoPath.replace('00000000-', '11111111-')}},
    {articleImages: [photo, photo, photo]}]) {
    const db = dbFake(draft(extra)); const bucket = setupBucket(await png());
    await assert.rejects(publishResourceArticleHandler(db, {bucket})(req));
    assert.equal(db.docs.size, 1); assert.equal(bucket.files.size, 1);
  }
});
test('retains only current approved public manifest and cleans staged files on conflict/partial failure', async () => {
  const approved = {...photo, storagePath: 'resources/articles/live/v1/existing.png', url: 'https://approved.example/photo.png'};
  const target = {type: 'article', status: 'published', authorUid: 'owner', articleRevision: 1, coverImage: approved, skillTreeIds: []};
  const editReq = {...req, data: {...req.data, expectedArticleRevision: 1}};
  const db = dbFake(draft({linkedResourceId: 'live', baseArticleRevision: 1, baseSkillTreeIds: [], skillTreeIdsDirty: false,
    coverImage: approved}), target);
  const bucket = setupBucket(await png());
  const media = await prepareArticleMedia(db, bucket, editReq);
  assert.deepEqual(media.fields.coverImage, approved);
  // First image stages; second fails. Existing public and private sources survive.
  db.docs.get('ResourceDrafts/d').coverImage = photo;
  db.docs.get('ResourceDrafts/d').articleImages = [{...photo, generation: '9'}];
  bucket.files.set(approved.storagePath, {bytes: await png(), generation: '1'});
  await assert.rejects(prepareArticleMedia(db, bucket, editReq));
  assert(bucket.files.has(approved.storagePath)); assert(bucket.files.has(photoPath)); assert.equal(bucket.files.size, 2);
  db.docs.get('ResourceDrafts/d').articleImages = [];
  db.conflict = true;
  await assert.rejects(publishResourceArticleHandler(db, {bucket})(editReq), /article_changed/);
  assert.deepEqual(db.docs.get('Resources/live'), target); assert.equal(bucket.files.size, 2);
});
test('lost staging acknowledgement cleans only this attempt; lost commit acknowledgement never deletes committed images', async () => {
  const db = dbFake(draft()); const bucket = setupBucket(await png());
  const file = bucket.file.bind(bucket);
  bucket.file = (path, options) => {
    const result = file(path, options);
    if (path.startsWith('resources/articles/')) {
      const save = result.save;
      result.save = async (...args) => { await save(...args); throw Error('lost stage reply'); };
    }
    return result;
  };
  await assert.rejects(publishResourceArticleHandler(db, {bucket})(req), /lost stage/);
  assert.equal(bucket.files.size, 1); assert(bucket.files.has(photoPath));
  bucket.file = file;
  const transaction = db.runTransaction.bind(db);
  db.runTransaction = async (fn) => { await transaction(fn); throw Error('lost commit reply'); };
  await assert.rejects(publishResourceArticleHandler(db, {bucket})(req), /lost commit/);
  const live = db.docs.get('Resources/d'); assert(bucket.files.has(live.coverImage.storagePath));
  db.runTransaction = transaction;
  assert.equal((await publishResourceArticleHandler(db, {bucket})(req)).articleRevision, 1);
  assert(bucket.files.has(live.coverImage.storagePath));
});
test('missing private photo returns structured HttpsError not-found on read and failed-precondition on publish', async () => {
  const db = dbFake(draft());
  const missingBucket = {
    name: 'demo-article.test',
    file() {
      const notFound = Object.assign(new Error('No such object'), {code: 404});
      return {
        async getMetadata() { throw notFound; },
        async download() { throw notFound; },
      };
    },
  };
  const readHandler = privateArticlePhotoHandler(db, missingBucket);
  await assert.rejects(
    readHandler({
      auth: req.auth,
      data: {draftId: 'd', action: 'read', storagePath: photoPath, generation: '1'},
    }),
    (err) => err?.code === 'not-found',
  );
  await assert.rejects(
    prepareArticleMedia(db, missingBucket, req),
    (err) => err?.code === 'failed-precondition',
  );
});

test('private photo callable rejects malformed request shapes and non-string draft IDs cleanly', async () => {
  const {privateArticlePhotoHandler} = require('../article_private_media');
  const handler = privateArticlePhotoHandler({collection() { throw Error('Invalid request reached persistence'); }}, {});
  for (const data of [null, [], 'text', {draftId: 42, action: 'read'}, {draftId: {}, action: 'upload'}]) {
    await assert.rejects(handler({auth: {uid: 'owner', token: {email_verified: true}}, data}), (e) => e.code === 'invalid-argument');
  }
});
