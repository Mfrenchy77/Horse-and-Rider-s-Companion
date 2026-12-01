/* eslint-disable require-jsdoc */
/* eslint max-len: ["error", {"code": 120}] */
'use strict';

const {randomUUID} = require('node:crypto');
const {HttpsError} = require('firebase-functions/v2/https');
const {
  MAX_DRAFT_DOC_BYTES,
  MAX_FAMILIES,
  MAX_SKILLS,
  validateCurriculum,
} = require('./curriculum_validator');

const {CHUNKS_SUBCOLLECTION} = require('./curriculum_chunks');
const {
  AUDIT_SUBCOLLECTION,
  DRAFTS_COLLECTION,
  DEFAULT_DRAFT_ID,
  META_COLLECTION,
  META_DOC_ID,
  curriculumDraftRef,
  encodeDraft,
  isChunkedDraft,
  parseDraftStorageVersion,
  readDraftChunks,
  readStoredDraft,
  requireWritableDraftFormat,
} = require('./curriculum_draft_storage');

function requireVerifiedAdmin(request) {
  const auth = request && request.auth;
  if (!auth || !auth.uid) {
    throw new HttpsError('unauthenticated', 'Authentication is required.');
  }
  const token = auth.token || {};
  if (token.email_verified !== true) {
    throw new HttpsError(
        'failed-precondition',
        'A verified email address is required.',
    );
  }
  if (token.admin !== true) {
    throw new HttpsError(
        'permission-denied',
        'Administrator privileges are required.',
    );
  }
  return {uid: auth.uid, token};
}

function optionalString(value, maxLen, label) {
  if (value == null) return '';
  if (typeof value !== 'string') {
    throw new HttpsError('invalid-argument', `${label} must be a string.`);
  }
  const trimmed = value.trim();
  if (trimmed.length > maxLen) {
    throw new HttpsError(
        'invalid-argument',
        `${label} must be ${maxLen} characters or fewer.`,
    );
  }
  return trimmed;
}

async function readDraftForMutation(db, tx, draftRef, storageVersion) {
  const metaSnap = await tx.get(db.collection(META_COLLECTION).doc(META_DOC_ID));
  if ((metaSnap.data()?.publicationState || 'idle') !== 'idle') {
    throw new HttpsError(
        'failed-precondition',
        'Finish or recover the curriculum publication before changing its draft.',
    );
  }
  const draftSnap = await tx.get(draftRef);
  const header = draftSnap.data();
  requireWritableDraftFormat(header, storageVersion);
  return isChunkedDraft(header) ? readDraftChunks(tx, draftRef) : [];
}

function actorNameFromToken(token) {
  if (typeof token.name === 'string' && token.name.trim()) return token.name.trim();
  if (typeof token.email === 'string' && token.email.trim()) return token.email.trim();
  return 'Administrator';
}

function saveCurriculumDraftHandler(
    db,
    {now = () => new Date(), uuid = randomUUID} = {},
) {
  return async (request) => {
    const {uid, token} = requireVerifiedAdmin(request);
    const data = request.data || {};
    const storageVersion = parseDraftStorageVersion(data.draftStorageVersion);

    if (!Array.isArray(data.families) || data.families.length > MAX_FAMILIES) {
      throw new HttpsError(
          'invalid-argument',
          `families must be an array of at most ${MAX_FAMILIES} entries.`,
      );
    }
    if (!Array.isArray(data.skills) || data.skills.length > MAX_SKILLS) {
      throw new HttpsError(
          'invalid-argument',
          `skills must be an array of at most ${MAX_SKILLS} entries.`,
      );
    }

    const note = optionalString(data.note, 500, 'note');
    const actorName = actorNameFromToken(token);
    const current = now();
    const draftRef = curriculumDraftRef(db);
    const chunksRef = draftRef.collection(CHUNKS_SUBCOLLECTION);
    const auditRef = draftRef.collection(AUDIT_SUBCOLLECTION).doc(uuid());

    return db.runTransaction(async (tx) => {
      const previousChunks = await readDraftForMutation(db, tx, draftRef, storageVersion);
      const [familiesSnap, skillsSnap] = await Promise.all([
        tx.get(db.collection('SkillFamilies')),
        tx.get(db.collection('SkillsV2')),
      ]);
      const validation = validateCurriculum({
        families: data.families,
        skills: data.skills,
        publishedFamilies: familiesSnap.docs.map((doc) => ({id: doc.id, ...doc.data()})),
        publishedSkills: skillsSnap.docs.map((doc) => ({id: doc.id, ...doc.data()})),
        requireFamilyDescription: false,
        enforceSizeLimit: true,
        maxPayloadBytes: storageVersion == null ? MAX_DRAFT_DOC_BYTES : undefined,
      });

      if (!validation.ok) {
        throw new HttpsError('invalid-argument', validation.errors.slice(0, 5).join(' '), {
          errors: validation.errors,
        });
      }

      const draftDoc = {
        id: DEFAULT_DRAFT_ID,
        schemaVersion: 2,
        families: validation.families,
        skills: validation.skills,
        updatedByUid: uid,
        updatedByName: actorName,
        updatedAt: current,
        published: false,
      };
      const {header, chunks} = storageVersion === 1 ?
        encodeDraft(draftDoc) : {header: draftDoc, chunks: []};
      const nextIds = new Set(chunks.map((chunk) => chunk.id));

      for (const chunk of previousChunks) {
        if (!nextIds.has(chunk.id)) tx.delete(chunksRef.doc(chunk.id));
      }
      for (const chunk of chunks) tx.set(chunksRef.doc(chunk.id), chunk);
      tx.set(draftRef, header);
      tx.set(auditRef, {
        id: auditRef.id,
        type: 'draft_saved',
        actorUid: uid,
        actorName,
        at: current,
        familyCount: validation.families.length,
        skillCount: validation.skills.length,
        draftSizeBytes: validation.sizeBytes,
        note: note || null,
      });

      return {
        draft: {...draftDoc, updatedAt: current.toISOString()},
        warnings: validation.warnings,
        sizeBytes: validation.sizeBytes,
      };
    });
  };
}

function discardCurriculumDraftHandler(
    db,
    {now = () => new Date(), uuid = randomUUID} = {},
) {
  return async (request) => {
    const {uid, token} = requireVerifiedAdmin(request);
    const storageVersion = parseDraftStorageVersion(request.data?.draftStorageVersion);
    const actorName = actorNameFromToken(token);
    const current = now();
    const draftRef = curriculumDraftRef(db);
    const auditRef = draftRef.collection(AUDIT_SUBCOLLECTION).doc(uuid());

    await db.runTransaction(async (tx) => {
      const chunks = await readDraftForMutation(db, tx, draftRef, storageVersion);
      for (const chunk of chunks) {
        tx.delete(draftRef.collection(CHUNKS_SUBCOLLECTION).doc(chunk.id));
      }
      tx.delete(draftRef);
      tx.set(auditRef, {
        id: auditRef.id,
        type: 'draft_discarded',
        actorUid: uid,
        actorName,
        at: current,
      });
    });

    return {discarded: true};
  };
}

function fetchCurriculumDraftHandler(db) {
  return async (request) => {
    requireVerifiedAdmin(request);
    const draft = await readStoredDraft(db);
    if (draft == null) return {draft: null};
    const savedAt = draft.updatedAt;
    const updatedAt = typeof savedAt?.toDate === 'function' ? savedAt.toDate() : savedAt;
    return {
      draft: {
        ...draft,
        updatedAt: updatedAt instanceof Date ? updatedAt.toISOString() : updatedAt ?? null,
      },
    };
  };
}

module.exports = {
  DRAFTS_COLLECTION,
  DEFAULT_DRAFT_ID,
  fetchCurriculumDraftHandler,
  saveCurriculumDraftHandler,
  discardCurriculumDraftHandler,
};
