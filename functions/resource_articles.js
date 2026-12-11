/* eslint-disable require-jsdoc, no-control-regex */
'use strict';
const {HttpsError} = require('firebase-functions/v2/https');
const MAX_BODY_BYTES = 100 * 1024;
const MAX_OPS = 2048;
function invalid(message) { throw new HttpsError('invalid-argument', message); }
function validateArticleDelta(content, {allowEmpty = false} = {}) {
  if (typeof content !== 'string' || Buffer.byteLength(content, 'utf8') > MAX_BODY_BYTES) {
    invalid('Article body must be at most 100 KiB.');
  }
  let ops;
  try { ops = JSON.parse(content); } catch { invalid('Invalid article JSON.'); }
  if (!Array.isArray(ops) || !ops.length || ops.length > MAX_OPS) invalid('Invalid article operations.');
  let text = '';
  for (const op of ops) {
    if (!op || typeof op !== 'object' || Array.isArray(op) ||
        Object.keys(op).some((k) => !['insert', 'attributes'].includes(k)) ||
        typeof op.insert !== 'string' || !op.insert.length) invalid('Only text inserts are supported.');
    if (/[\u0000-\u0008\u000b\u000c\u000e-\u001f]/u.test(op.insert) ||
        /<\/?[a-z][^>]*>/iu.test(op.insert)) invalid('HTML and control characters are not supported.');
    const attrs = op.attributes ?? {};
    if (!attrs || typeof attrs !== 'object' || Array.isArray(attrs)) invalid('Invalid attributes.');
    let blocks = 0;
    for (const [key, value] of Object.entries(attrs)) {
      if (['bold', 'italic'].includes(key)) {
        if (value !== true) invalid('Invalid inline style.');
      } else if (['header', 'list', 'blockquote'].includes(key)) {
        blocks++;
        if (!/^\n+$/u.test(op.insert) ||
          (key === 'header' && value !== 2) ||
          (key === 'list' && !['bullet', 'ordered'].includes(value)) ||
          (key === 'blockquote' && value !== true)) invalid('Invalid block style.');
      } else invalid('Unsupported style.');
    }
    if (blocks > 1) invalid('Choose one block style.');
    text += op.insert;
  }
  if ((text.match(/\n/gu) || []).length > 1024) invalid('Article has too many paragraphs.');
  if (!text.endsWith('\n') || (!allowEmpty && !text.trim())) invalid('Article needs text and a final newline.');
  return {ops, text};
}
function cleanText(value, name, max, required = false) {
  if (typeof value !== 'string' || value.length > max || (required && !value.trim())) invalid(`Invalid ${name}.`);
  return value.trim();
}
function publishResourceArticleHandler(db, {serverTimestamp = () => new Date()} = {}) {
  return async (request) => {
    if (!request.auth) throw new HttpsError('unauthenticated', 'Sign in to publish.');
    if (request.auth.token.email_verified !== true) throw new HttpsError('permission-denied', 'Verify your email first.');
    const uid = request.auth.uid;
    const data = request.data || {};
    const {draftId, operationId, expectedDraftRevision, expectedArticleRevision} = data;
    const validId = (v) => typeof v === 'string' && /^[A-Za-z0-9_-]{1,128}$/u.test(v);
    if (Object.keys(data).some((k) => !['draftId', 'operationId', 'expectedDraftRevision', 'expectedArticleRevision'].includes(k)) ||
        !validId(draftId) || !validId(operationId) || !Number.isInteger(expectedDraftRevision) ||
        expectedDraftRevision < 1 || expectedArticleRevision !== 0) invalid('Invalid publish request.');
    const draftRef = db.collection('ResourceDrafts').doc(draftId);
    // Stable destination across timeouts and retries; it is never supplied by the client.
    const articleRef = db.collection('Resources').doc(draftId);
    return db.runTransaction(async (tx) => {
      const snap = await tx.get(draftRef);
      if (!snap.exists) throw new HttpsError('not-found', 'Draft not found.');
      const d = snap.data();
      if (d.draftOwnerUid !== uid) throw new HttpsError('permission-denied', 'This draft belongs to someone else.');
      if (d.status === 'published' && d.lastPublishOperationId === operationId &&
          d.publishedDraftRevision === expectedDraftRevision) {
        return {resourceId: d.publishedResourceId, articleRevision: 1};
      }
      if (d.status !== 'editing' || d.draftRevision !== expectedDraftRevision) {
        throw new HttpsError('failed-precondition', 'draft_changed');
      }
      if (d.linkedResourceId != null || d.baseArticleRevision !== 0) {
        throw new HttpsError('failed-precondition', 'Published article editing is not available yet.');
      }
      const existing = await tx.get(articleRef);
      if (existing.exists) throw new HttpsError('already-exists', 'A resource already uses this ID.');
      if (d.contentFormat !== 'quill_delta_v1' || d.contentSchemaVersion !== 1) invalid('Unsupported article format.');
      const {text} = validateArticleDelta(d.content);
      const title = cleanText(d.title, 'title', 200, true);
      const summary = cleanText(d.summary, 'summary', 1000);
      if (!Array.isArray(d.skillTreeIds) || d.skillTreeIds.length > 50 ||
          new Set(d.skillTreeIds).size !== d.skillTreeIds.length ||
          d.skillTreeIds.some((s) => typeof s !== 'string' || !/^[a-zA-Z0-9_.-]{1,160}$/u.test(s))) invalid('Invalid skill links.');
      const rawName = request.auth.token.name;
      const name = typeof rawName === 'string' && !/\S+@\S+\.\S+/u.test(rawName) &&
          !rawName.startsWith('deleted_') ? rawName.trim().slice(0, 100) : '';
      const timestamp = serverTimestamp();
      const article = {
        id: draftId, type: 'article', status: 'published', name: title,
        description: summary || text.trim().replace(/\s+/gu, ' ').slice(0, 240),
        content: d.content, contentFormat: d.contentFormat, contentSchemaVersion: 1,
        articleRevision: 1, lastPublishOperationId: operationId,
        authorUid: uid, authorName: name || 'Community contributor',
        lastEditBy: name || 'Community contributor', lastEditByUid: uid,
        createdAt: timestamp, publishedAt: timestamp, lastEditDate: timestamp,
        skillTreeIds: d.skillTreeIds,
      };
      tx.create(articleRef, article);
      tx.update(draftRef, {status: 'published', publishedResourceId: draftId,
        publishedDraftRevision: expectedDraftRevision, lastPublishOperationId: operationId, updatedAt: timestamp});
      return {resourceId: draftId, articleRevision: 1};
    });
  };
}
module.exports = {validateArticleDelta, publishResourceArticleHandler};
