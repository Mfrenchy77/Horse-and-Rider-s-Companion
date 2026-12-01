/* eslint-disable require-jsdoc */
'use strict';

const {HttpsError} = require('firebase-functions/v2/https');
const {
  CHUNKS_SUBCOLLECTION,
  joinVerifiedChunks,
  sha256Hex,
  splitIntoChunks,
} = require('./curriculum_chunks');

const DRAFTS_COLLECTION = 'SkillTreeCurriculumDrafts';
const AUDIT_SUBCOLLECTION = 'AuditEvents';
const DEFAULT_DRAFT_ID = 'default';
const META_COLLECTION = 'SkillTreeCurriculumMeta';
const META_DOC_ID = 'current';
const CHUNKED_DRAFT_FORMAT = 'chunked-v1';

function curriculumDraftRef(db) {
  return db.collection(DRAFTS_COLLECTION).doc(DEFAULT_DRAFT_ID);
}

function parseDraftStorageVersion(value) {
  if (value == null) return null;
  if (value === 1) return value;
  throw new HttpsError('invalid-argument', 'Unsupported curriculum draft storage version.');
}

function isChunkedDraft(header) {
  return header?.storageFormat === CHUNKED_DRAFT_FORMAT;
}

function checkDraftFormat(header) {
  if (header?.storageFormat != null && !isChunkedDraft(header)) {
    throw new HttpsError('data-loss', 'The saved curriculum draft uses an unknown storage format.');
  }
}

function requireWritableDraftFormat(header, storageVersion) {
  checkDraftFormat(header);
  if (isChunkedDraft(header) && storageVersion !== 1) {
    throw new HttpsError(
        'failed-precondition',
        'Update or refresh the app before changing this curriculum draft.',
    );
  }
}

function encodeDraft(draft) {
  const {families, skills, ...metadata} = draft;
  const serialized = JSON.stringify({families, skills});
  const chunks = splitIntoChunks(serialized);
  return {
    header: {
      ...metadata,
      storageFormat: CHUNKED_DRAFT_FORMAT,
      chunkCount: chunks.length,
      checksum: sha256Hex(serialized),
      snapshotByteLength: Buffer.byteLength(serialized, 'utf8'),
      familyCount: families.length,
      skillCount: skills.length,
    },
    chunks,
  };
}

async function readDraftChunks(tx, draftRef) {
  const snap = await tx.get(draftRef.collection(CHUNKS_SUBCOLLECTION));
  return snap.docs;
}

async function readDraftPayload(tx, draftRef, header) {
  if (header == null) return null;
  checkDraftFormat(header);
  if (!isChunkedDraft(header)) return header;

  const docs = await readDraftChunks(tx, draftRef);
  const serialized = joinVerifiedChunks(header, docs.map((doc) => doc.data()), 'The curriculum draft');
  let payload;
  try {
    payload = JSON.parse(serialized);
  } catch (_) {
    throw new HttpsError('data-loss', 'The saved curriculum draft could not be decoded.');
  }
  if (Buffer.byteLength(serialized, 'utf8') !== header.snapshotByteLength ||
      !Array.isArray(payload?.families) || payload.families.length !== header.familyCount ||
      !Array.isArray(payload?.skills) || payload.skills.length !== header.skillCount) {
    throw new HttpsError('data-loss', 'The saved curriculum draft has invalid size or record counts.');
  }
  const {id, schemaVersion, updatedByUid, updatedByName, updatedAt, published} = header;
  return {
    id,
    schemaVersion,
    updatedByUid,
    updatedByName,
    updatedAt,
    published,
    families: payload.families,
    skills: payload.skills,
  };
}

async function readStoredDraft(db) {
  const draftRef = curriculumDraftRef(db);
  return db.runTransaction(async (tx) => {
    const snap = await tx.get(draftRef);
    return readDraftPayload(tx, draftRef, snap.data());
  }, {readOnly: true});
}

module.exports = {
  AUDIT_SUBCOLLECTION,
  CHUNKED_DRAFT_FORMAT,
  DEFAULT_DRAFT_ID,
  DRAFTS_COLLECTION,
  META_COLLECTION,
  META_DOC_ID,
  curriculumDraftRef,
  encodeDraft,
  isChunkedDraft,
  parseDraftStorageVersion,
  readDraftChunks,
  readDraftPayload,
  readStoredDraft,
  requireWritableDraftFormat,
};
