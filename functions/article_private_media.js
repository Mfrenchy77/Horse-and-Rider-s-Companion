/* eslint-disable max-len */
'use strict';
const {randomUUID} = require('node:crypto');
const {HttpsError} = require('firebase-functions/v2/https');
const {validatedImage} = require('./article_media');
function privateArticlePhotoHandler(db, bucket) {
  return async ({auth, data = {}}) => {
    if (!auth || auth.token.email_verified !== true) throw new HttpsError('permission-denied', 'Verify your account.');
    if (!data || typeof data !== 'object' || Array.isArray(data)) throw new HttpsError('invalid-argument', 'Invalid photo request.');
    const {draftId, action} = data;
    if (typeof draftId !== 'string' || !/^[A-Za-z0-9_-]{1,128}$/u.test(draftId)) throw new HttpsError('invalid-argument', 'Invalid draft.');
    const draft = (await db.collection('ResourceDrafts').doc(draftId).get()).data();
    if (!draft || draft.draftOwnerUid !== auth.uid || draft.status !== 'editing') throw new HttpsError('permission-denied', 'Private draft unavailable.');
    if (action === 'upload') {
      if (typeof data.bytes !== 'string' || data.bytes.length > 14 * 1024 * 1024 || !/^[A-Za-z0-9+/]*={0,2}$/u.test(data.bytes)) throw new HttpsError('invalid-argument', 'Invalid image bytes.');
      const safe = await validatedImage(Buffer.from(data.bytes, 'base64'), data.contentType);
      const path = `resource_drafts/${auth.uid}/${draftId}/${randomUUID()}.${safe.ext}`;
      const file = bucket.file(path);
      await file.save(safe.bytes, {resumable: false, preconditionOpts: {ifGenerationMatch: 0}, metadata: {contentType: safe.contentType, cacheControl: 'private, no-store', metadata: {}}});
      const [metadata] = await file.getMetadata();
      return {storagePath: path, generation: metadata.generation};
    }
    if (action === 'read') {
      const prefix = `resource_drafts/${auth.uid}/${draftId}/`;
      if (typeof data.storagePath !== 'string' || !data.storagePath.startsWith(prefix) || !/^[a-f0-9-]{36}\.(png|jpg|gif|webp)$/u.test(data.storagePath.slice(prefix.length)) || typeof data.generation !== 'string' || !/^\d+$/u.test(data.generation)) throw new HttpsError('invalid-argument', 'Invalid private photo.');
      const file = bucket.file(data.storagePath);
      let metadata;
      try {
        [metadata] = await file.getMetadata();
      } catch (e) {
        if (e?.code === 404 || e?.status === 404) {
          throw new HttpsError('not-found', 'Private photo not found.');
        }
        throw e;
      }
      if (metadata.generation !== data.generation || Number(metadata.size) > 10 * 1024 * 1024) throw new HttpsError('failed-precondition', 'Photo changed.');
      let bytes;
      try {
        [bytes] = await bucket.file(data.storagePath, {generation: data.generation}).download();
      } catch (e) {
        if (e?.code === 404 || e?.status === 404) {
          throw new HttpsError('not-found', 'Private photo not found.');
        }
        throw e;
      }
      return {bytes: bytes.toString('base64')};
    }
    throw new HttpsError('invalid-argument', 'Invalid photo action.');
  };
}
module.exports = {privateArticlePhotoHandler};
