/* eslint-disable require-jsdoc, max-len */
'use strict';
const {randomUUID} = require('node:crypto');
const sharp = require('sharp');
const {HttpsError} = require('firebase-functions/v2/https');
const MAX_BYTES = 10 * 1024 * 1024;
const fail = (message) => { throw new HttpsError('invalid-argument', message); };
function validateVideo(d) {
  if (d.videoId == null) {
    if (d.videoStartSeconds != null && d.videoStartSeconds !== 0) fail('Invalid YouTube start.');
    return {videoId: null, videoStartSeconds: null};
  }
  if (typeof d.videoId !== 'string' || !/^[A-Za-z0-9_-]{11}$/u.test(d.videoId) ||
      !Number.isInteger(d.videoStartSeconds ?? 0) || (d.videoStartSeconds ?? 0) < 0 ||
      (d.videoStartSeconds ?? 0) > 86400) fail('Invalid YouTube video.');
  return {videoId: d.videoId, videoStartSeconds: d.videoStartSeconds ?? 0};
}
function images(d) { return [...(d.coverImage ? [d.coverImage] : []), ...(d.articleImages ?? [])]; }
function validateMediaShape(d) {
  validateVideo(d);
  if (d.articleImages != null && (!Array.isArray(d.articleImages) || d.articleImages.length > 2)) fail('Use at most two teaching photos.');
  for (const image of images(d)) {
    if (!image || typeof image !== 'object' || Array.isArray(image) ||
        Object.keys(image).some((k) => !['storagePath', 'generation', 'url', 'caption', 'altText', 'anchor'].includes(k)) ||
        typeof image.storagePath !== 'string' || typeof image.generation !== 'string' ||
        !/^\d+$/u.test(image.generation) || image.storagePath.length > 512 ||
        (image.url != null && typeof image.url !== 'string') ||
        typeof (image.caption ?? '') !== 'string' || (image.caption ?? '').length > 500 ||
        typeof (image.altText ?? '') !== 'string' || (image.altText ?? '').length > 300 ||
        !/^(end|[a-f0-9]{64}:\d{1,4})$/u.test(image.anchor ?? 'end')) fail('Invalid article photo.');
  }
}
async function validatedImage(bytes, contentType) {
  if (!Buffer.isBuffer(bytes) || !bytes.length || bytes.length > MAX_BYTES) fail('Image must be 10 MiB or smaller.');
  const signature = bytes.subarray(0, 12);
  const type = signature.subarray(0, 8).equals(Buffer.from([137, 80, 78, 71, 13, 10, 26, 10])) ? 'png' :
    signature[0] === 255 && signature[1] === 216 && signature[2] === 255 ? 'jpeg' :
    ['GIF87a', 'GIF89a'].includes(signature.subarray(0, 6).toString()) ? 'gif' :
    signature.subarray(0, 4).toString() === 'RIFF' && signature.subarray(8, 12).toString() === 'WEBP' ? 'webp' : null;
  if (!type || contentType !== `image/${type}`) fail('Image bytes do not match the image type.');
  try {
    const decoder = sharp(bytes, {limitInputPixels: 1600 * 1600, failOn: 'warning'});
    const meta = await decoder.metadata();
    if (!meta.width || !meta.height || meta.width > 1600 || meta.height > 1600 ||
        (meta.pages ?? 1) > 200) fail('Photo dimensions must be at most 1600 pixels.');
    // Decode/re-encode the first frame: removes EXIF/GPS and trailing payloads.
    const output = await decoder.rotate().toFormat(type).toBuffer();
    if (output.length > MAX_BYTES) fail('Image is too large.');
    return {bytes: output, contentType: `image/${type}`, ext: type === 'jpeg' ? 'jpg' : type};
  } catch (e) {
    if (e instanceof HttpsError) throw e;
    fail('Image could not be decoded.');
  }
}
function publicUrl(bucket, path) {
  const host = process.env.STORAGE_EMULATOR_HOST;
  const origin = host ? (host.startsWith('http') ? host : `http://${host}`) : 'https://firebasestorage.googleapis.com';
  return `${origin}/v0/b/${bucket.name}/o/${encodeURIComponent(path)}?alt=media`;
}
async function prepareArticleMedia(db, bucket, request) {
  const {draftId, expectedDraftRevision, expectedArticleRevision} = request.data;
  const d = (await db.collection('ResourceDrafts').doc(draftId).get()).data();
  if (!d || d.draftOwnerUid !== request.auth.uid) throw new HttpsError('permission-denied', 'Private draft not available.');
  // A committed receipt must reach the transactional idempotency branch without re-reading deleted private files.
  if (d.status === 'published') return null;
  if (d.draftRevision !== expectedDraftRevision) throw new HttpsError('failed-precondition', 'draft_changed');
  validateMediaShape(d);
  const resourceId = d.linkedResourceId ?? draftId;
  const target = d.linkedResourceId ? (await db.collection('Resources').doc(resourceId).get()).data() : null;
  if (d.linkedResourceId) {
    if (!target) throw new HttpsError('not-found', 'target_deleted');
    if (!(target.authorUid === request.auth.uid || request.auth.token.editor === true || request.auth.token.admin === true)) {
      throw new HttpsError('permission-denied', 'You cannot edit this article.');
    }
    if (target.articleRevision !== expectedArticleRevision) throw new HttpsError('failed-precondition', 'article_changed');
  }
  const staged = [];
  const privateFiles = [];
  const approved = images(target ?? {});
  const mapped = new Map();
  const cleanup = async () => {
    // Read after an uncertain commit: never remove an object referenced by the live article.
    let current;
    try { current = (await db.collection('Resources').doc(resourceId).get()).data(); } catch { return; }
    const used = new Set(images(current ?? {}).map((i) => i.storagePath));
    await Promise.allSettled(staged.filter((i) => !used.has(i.storagePath)).map((i) =>
      bucket.file(i.storagePath, {generation: i.generation}).delete({ignoreNotFound: true})));
  };
  try {
    for (const image of images(d)) {
      const text = {caption: (image.caption ?? '').trim(), altText: (image.altText ?? '').trim(), anchor: image.anchor ?? 'end'};
      const retained = approved.find((i) => i.storagePath === image.storagePath && i.generation === image.generation && i.url === image.url);
      if (retained) { mapped.set(image, {...retained, ...text}); continue; }
      const prefix = `resource_drafts/${request.auth.uid}/${draftId}/`;
      if (!image.storagePath.startsWith(prefix) ||
          !/^[a-f0-9-]{36}\.(png|jpg|webp|gif)$/u.test(image.storagePath.slice(prefix.length)) || image.url != null) fail('Foreign or unapproved photo.');
      const file = bucket.file(image.storagePath);
      let metadata;
      let bytes;
      try {
        [metadata] = await file.getMetadata();
      } catch (e) {
        if (e?.code === 404 || e?.status === 404) {
          throw new HttpsError('failed-precondition', 'Photo missing. Upload it again.');
        }
        throw e;
      }
      if (metadata.generation !== image.generation || Number(metadata.size) > MAX_BYTES) fail('Photo changed. Upload it again.');
      try {
        [bytes] = await bucket.file(image.storagePath, {generation: image.generation}).download();
      } catch (e) {
        if (e?.code === 404 || e?.status === 404) {
          throw new HttpsError('failed-precondition', 'Photo missing. Upload it again.');
        }
        throw e;
      }
      const safe = await validatedImage(bytes, metadata.contentType);
      // Verify the current generation again after the byte read.
      let latestMeta;
      try {
        [latestMeta] = await file.getMetadata();
      } catch (e) {
        if (e?.code === 404 || e?.status === 404) {
          throw new HttpsError('failed-precondition', 'Photo missing. Upload it again.');
        }
        throw e;
      }
      if (latestMeta.generation !== image.generation) fail('Photo changed. Upload it again.');
      const path = `resources/articles/${resourceId}/v${expectedArticleRevision + 1}/${randomUUID()}.${safe.ext}`;
      const output = bucket.file(path);
      const pending = {storagePath: path};
      staged.push(pending);
      await output.save(safe.bytes, {resumable: false, preconditionOpts: {ifGenerationMatch: 0},
        metadata: {contentType: safe.contentType, cacheControl: 'public, max-age=31536000', metadata: {}}});
      const [result] = await output.getMetadata();
      const published = {...text, storagePath: path, generation: result.generation, url: publicUrl(bucket, path)};
      Object.assign(pending, published); mapped.set(image, published); privateFiles.push(image);
    }
    const coverImage = d.coverImage ? mapped.get(d.coverImage) : null;
    return {draftRevision: d.draftRevision, fields: {coverImage, coverImageUrl: coverImage?.url ?? null,
      articleImages: (d.articleImages ?? []).map((i) => mapped.get(i)), ...validateVideo(d)}, cleanup,
    async committed() {
      await cleanup();
      // No blanket folder deletes. Read the latest manifest before each cleanup pass.
      let current;
      try { current = (await db.collection('Resources').doc(resourceId).get()).data(); } catch { return; }
      const used = new Set(images(current ?? {}).map((i) => i.storagePath));
      const obsolete = approved.filter((i) => i.storagePath?.startsWith(`resources/articles/${resourceId}/`) && !used.has(i.storagePath));
      await Promise.allSettled([...privateFiles, ...obsolete].map((i) =>
        bucket.file(i.storagePath, {generation: i.generation}).delete({ignoreNotFound: true})));
    }};
  } catch (e) { await cleanup(); throw e; }
}
module.exports = {validateVideo, validateMediaShape, validatedImage, prepareArticleMedia};
