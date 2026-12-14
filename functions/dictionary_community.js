'use strict';

const {randomUUID} = require('node:crypto');
const {HttpsError} = require('firebase-functions/v2/https');
const {safePublicContributorName} = require('./suggestions');
const {effectivePublishedRevision} = require('./dictionary');
const {
  createWordGroupsLoader,
  resolveWordGroupByEntryId,
  publishWordGroupsInTransaction,
} = require('./dictionary_groups');

const COMMUNITY_SCHEMA_VERSION = 1;
const DEFAULT_MIN_PRIMARY_VOTES = 5;
const FAST_PROMOTION_WINDOW_MS = 10 * 60 * 1000;
const INVALIDATE_BATCH_LIMIT = 25;

const POST_KINDS = new Set(['definition', 'additional_meaning', 'note', 'new_term']);
const TARGET_SCOPES = new Set(['meaning', 'group', 'new_term']);
const OVERRIDE_MODES = new Set(['auto', 'pin_baseline', 'pin_post']);
const REVIEW_STATUSES = new Set(['open', 'added_to_draft', 'incorporated', 'not_adopted', 'duplicate']);
const FINAL_REVIEW_STATUSES = new Set(['incorporated', 'not_adopted', 'duplicate']);
const REPORT_REASONS = new Set([
  'spam',
  'harassment',
  'unsafe_advice',
  'misinformation',
  'off_topic',
  'other',
]);
const REPORT_RESOLUTIONS = new Set(['reviewed', 'action_taken', 'dismissed']);
const SLUG_REGEX = /^[a-z0-9]+(?:-[a-z0-9]+)*$/;
const GROUP_ID_REGEX = /^grp_[a-z0-9_]{2,60}$/;
const DOC_ID_REGEX = /^[A-Za-z0-9._-]{4,120}$/;
const EMAIL_PATTERN = /[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}/i;

function text(value, max, field, required = false) {
  if (value == null && !required) return '';
  if (typeof value !== 'string' || value.trim().length > max || (required && !value.trim())) {
    throw new HttpsError('invalid-argument', `Invalid ${field}.`);
  }
  return value.trim();
}

function stringList(value, field, {maxItems = 12, maxLength = 240} = {}) {
  if (value == null) return [];
  if (!Array.isArray(value) || value.length > maxItems) {
    throw new HttpsError('invalid-argument', `Invalid ${field}.`);
  }
  return [...new Set(value.map((item) => text(item, maxLength, field, true)))];
}

function sourceLinksList(value) {
  const items = stringList(value, 'source links', {maxItems: 5, maxLength: 500});
  for (const rawUrl of items) {
    let parsed;
    try {
      parsed = new URL(rawUrl);
    } catch (_) {
      throw new HttpsError('invalid-argument', 'Source links must be valid HTTPS URLs.');
    }
    if (parsed.protocol !== 'https:') {
      throw new HttpsError('invalid-argument', 'Source links must use HTTPS.');
    }
  }
  return items;
}

function safeDisplayName(rawName, uid) {
  const safe = safePublicContributorName(rawName);
  if (!safe) return null;
  if (safe.toLowerCase() === 'guest') return null;
  if (uid && safe === uid) return null;
  if (EMAIL_PATTERN.test(safe)) return null;
  return safe;
}

function requireVerifiedAuth(request) {
  if (!request?.auth?.uid || request.auth.token?.email_verified !== true) {
    throw new HttpsError(
        'unauthenticated',
        'Sign in with a verified account to participate in the Dictionary community.',
    );
  }
  return request.auth.uid;
}

function requireConfirmedPublicName(request, rawDisplayName) {
  const uid = requireVerifiedAuth(request);
  const candidate = rawDisplayName != null ? rawDisplayName : request.auth.token?.name;
  const displayName = safeDisplayName(candidate, uid);
  if (!displayName) {
    throw new HttpsError(
        'invalid-argument',
        'Confirm a public display name (no email address or guest label) before participating.',
    );
  }
  return {uid, displayName};
}

function isVerifiedAdmin(request) {
  return Boolean(
      request?.auth?.uid &&
      request.auth.token?.email_verified === true &&
      request.auth.token?.admin === true,
  );
}

function isVerifiedModerator(request) {
  return Boolean(
      request?.auth?.uid &&
      request.auth.token?.email_verified === true &&
      (request.auth.token?.moderator === true || request.auth.token?.admin === true),
  );
}

function requireAdmin(request) {
  if (!isVerifiedAdmin(request)) {
    throw new HttpsError('permission-denied', 'A verified administrator is required.');
  }
  return request.auth.uid;
}

function requireModerator(request) {
  if (!isVerifiedModerator(request)) {
    throw new HttpsError('permission-denied', 'A verified moderator or administrator is required.');
  }
  return request.auth.uid;
}

function timestampToMillis(value) {
  if (value == null) return 0;
  if (typeof value === 'number') return value;
  if (value instanceof Date) return value.getTime();
  if (typeof value.toMillis === 'function') return value.toMillis();
  if (typeof value.toDate === 'function') return value.toDate().getTime();
  if (typeof value === 'string') {
    const parsed = Date.parse(value);
    return Number.isNaN(parsed) ? 0 : parsed;
  }
  return 0;
}

function normalizeCommunityConfig(snap) {
  const data = snap && snap.exists ? (snap.data() || {}) : {};
  const minPrimaryVotes = Number.isInteger(data.minPrimaryVotes) &&
    data.minPrimaryVotes >= 1 &&
    data.minPrimaryVotes <= 50 ?
    data.minPrimaryVotes :
    DEFAULT_MIN_PRIMARY_VOTES;
  return {
    schemaVersion: COMMUNITY_SCHEMA_VERSION,
    enabled: data.enabled === true,
    minPrimaryVotes,
  };
}

function assertCommunityEnabled(config) {
  if (!config.enabled) {
    throw new HttpsError(
        'failed-precondition',
        'Community Dictionary participation is not enabled yet.',
    );
  }
}

async function assertNotSuspendedInTx(tx, db, uid) {
  const modSnap = await tx.get(db.collection('DictionaryContributorModeration').doc(uid));
  if (modSnap.exists && modSnap.data()?.suspended === true) {
    throw new HttpsError(
        'permission-denied',
        'Your Dictionary community privileges are currently suspended.',
    );
  }
}

function validatePostContent(kind, raw) {
  const definition = text(raw.definition, 500, 'definition', kind === 'definition');
  const explanation = text(raw.explanation, 4000, 'explanation');
  const usage = text(raw.usage, 1500, 'usage');
  const regionalUsage = text(raw.regionalUsage, 1500, 'regional usage');
  const examples = stringList(raw.examples, 'examples', {maxItems: 8, maxLength: 240});
  const synonyms = stringList(raw.synonyms, 'synonyms', {maxItems: 15, maxLength: 120});
  const sourceLinks = sourceLinksList(raw.sourceLinks);
  const body = text(raw.body, 4000, 'body', kind === 'note');

  if ((kind === 'additional_meaning' || kind === 'new_term') && !definition && !body) {
    throw new HttpsError('invalid-argument', 'Provide a definition or explanation for your suggestion.');
  }

  const combined = {
    definition,
    explanation,
    usage,
    regionalUsage,
    examples,
    synonyms,
    sourceLinks,
    body,
  };
  if (EMAIL_PATTERN.test(JSON.stringify(combined))) {
    throw new HttpsError('invalid-argument', 'Public Dictionary contributions must not contain email addresses.');
  }
  return combined;
}

/*
 * Deterministic Model C primary selection for one published meaning.
 *
 * Precedence:
 * 1. Valid admin override (`pin_baseline` forces baseline; `pin_post` pins a
 *    visible matching-revision definition even below minPrimaryVotes; if a
 *    pinned post was hidden/withdrawn/mutated, falls back to baseline rather
 *    than resurrecting hidden content).
 * 2. Otherwise, visible `kind === 'definition'` posts for the exact `meaningId`
 *    with `helpfulCount >= minPrimaryVotes`, ordered by:
 *    - `helpfulCount` descending
 *    - immutable server `createdAt` ascending (earliest wins ties)
 *    - `postId` ascending
 * 3. If none qualify, returns `null` (HRC reviewed baseline).
 *
 * Note: `reviewStatus` (such as `not_adopted`) never disqualifies a visible
 * community definition from automatic ranking.
 */
function selectPrimaryCandidate({
  meaningId,
  candidates,
  minPrimaryVotes = DEFAULT_MIN_PRIMARY_VOTES,
  primaryOverride = null,
}) {
  const validCandidates = (candidates || []).filter((post) =>
    post &&
    post.meaningId === meaningId &&
    post.kind === 'definition' &&
    post.visibility === 'visible',
  );

  const override = primaryOverride && typeof primaryOverride === 'object' ?
    primaryOverride :
    {mode: 'auto', postId: null, postContentRevision: null, publicReason: null};

  if (override.mode === 'pin_baseline') {
    return {
      winner: null,
      effectiveOverride: {
        mode: 'pin_baseline',
        postId: null,
        postContentRevision: null,
        publicReason: override.publicReason || null,
        updatedAt: override.updatedAt || null,
      },
    };
  }

  if (override.mode === 'pin_post') {
    const pinned = validCandidates.find((post) =>
      post.postId === override.postId &&
      (override.postContentRevision == null ||
        post.contentRevision === override.postContentRevision),
    );
    if (pinned) {
      return {
        winner: pinned,
        effectiveOverride: {
          mode: 'pin_post',
          postId: pinned.postId,
          postContentRevision: pinned.contentRevision,
          publicReason: override.publicReason || null,
          updatedAt: override.updatedAt || null,
        },
      };
    }
    // Hidden/withdrawn/invalid pinned post always falls back to baseline; never resurrect.
    return {
      winner: null,
      effectiveOverride: {
        mode: 'auto',
        postId: null,
        postContentRevision: null,
        publicReason: null,
        updatedAt: override.updatedAt || null,
      },
      pinnedFallbackToBaseline: true,
    };
  }

  const qualifying = validCandidates.filter((post) => Number(post.helpfulCount || 0) >= minPrimaryVotes);
  qualifying.sort((a, b) => {
    const countDiff = Number(b.helpfulCount || 0) - Number(a.helpfulCount || 0);
    if (countDiff !== 0) return countDiff;
    const timeDiff = timestampToMillis(a.createdAt) - timestampToMillis(b.createdAt);
    if (timeDiff !== 0) return timeDiff;
    return String(a.postId || '').localeCompare(String(b.postId || ''));
  });

  return {
    winner: qualifying[0] || null,
    effectiveOverride: {
      mode: 'auto',
      postId: null,
      postContentRevision: null,
      publicReason: null,
      updatedAt: override.updatedAt || null,
    },
  };
}

/*
 * Computes and writes `DictionaryCommunitySummary/{meaningId}` inside an
 * existing transaction.
 *
 * Caller must supply all pre-read snapshots (reads before writes in Firestore
 * transactions!). `pendingPostOverrides` is a map of `postId -> updatedPostData`
 * reflecting mutations happening in the same transaction so the summary commits
 * atomically with the new post state.
 */
function writeMeaningSummaryInTx(tx, db, {
  meaningId,
  existingSummarySnap,
  entrySnap,
  candidateSnaps,
  pendingPostOverrides = new Map(),
  nextOverride = undefined,
  minPrimaryVotes = DEFAULT_MIN_PRIMARY_VOTES,
  at = new Date(),
}) {
  const existingSummary = existingSummarySnap?.exists ? (existingSummarySnap.data() || {}) : {};
  const override = nextOverride !== undefined ?
    nextOverride :
    (existingSummary.primaryOverride || {
      mode: 'auto',
      postId: null,
      postContentRevision: null,
      publicReason: null,
      updatedAt: null,
    });

  const mergedById = new Map();
  for (const snap of candidateSnaps || []) {
    if (!snap || !snap.exists) continue;
    const data = snap.data() || {};
    mergedById.set(data.postId || snap.id, {...data, postId: data.postId || snap.id});
  }
  for (const [postId, overrideData] of pendingPostOverrides.entries()) {
    if (overrideData == null) {
      mergedById.delete(postId);
    } else {
      mergedById.set(postId, {...overrideData, postId});
    }
  }

  const selection = selectPrimaryCandidate({
    meaningId,
    candidates: [...mergedById.values()],
    minPrimaryVotes,
    primaryOverride: override,
  });

  const winner = selection.winner;
  const nextSummaryRevision = Number(existingSummary.summaryRevision || 0) + 1;
  const baselineRevisionConsidered = entrySnap?.exists ? effectivePublishedRevision(entrySnap) : 0;

  // Public allowlist ONLY: zero UIDs, zero internal notes, zero duplicated hidden text.
  const summaryDoc = {
    schemaVersion: COMMUNITY_SCHEMA_VERSION,
    meaningId,
    summaryRevision: nextSummaryRevision,
    minPrimaryVotes,
    primaryOverride: selection.effectiveOverride,
    activePrimaryPostId: winner ? winner.postId : null,
    activePrimaryPostRevision: winner ? winner.contentRevision : null,
    activePrimaryHelpfulCount: winner ? Number(winner.helpfulCount || 0) : 0,
    baselineRevisionConsidered,
    updatedAt: at,
  };

  tx.set(db.collection('DictionaryCommunitySummary').doc(meaningId), summaryDoc);
  return {summaryDoc, winner, pinnedFallbackToBaseline: Boolean(selection.pinnedFallbackToBaseline)};
}

function publicPostProjection(post) {
  return {
    postId: post.postId,
    schemaVersion: COMMUNITY_SCHEMA_VERSION,
    targetScope: post.targetScope,
    meaningId: post.meaningId || null,
    groupId: post.groupId || null,
    conversationKey: post.conversationKey,
    proposedTerm: post.proposedTerm || null,
    kind: post.kind,
    definition: post.definition || '',
    explanation: post.explanation || '',
    usage: post.usage || '',
    regionalUsage: post.regionalUsage || '',
    examples: post.examples || [],
    synonyms: post.synonyms || [],
    sourceLinks: post.sourceLinks || [],
    body: post.body || '',
    authorDisplayName: post.authorDisplayName || '',
    creditConsent: post.creditConsent === true,
    basePublishedRevision: Number(post.basePublishedRevision || 0),
    contentRevision: Number(post.contentRevision || 1),
    contentLocked: post.contentLocked === true,
    firstEndorsedAt: post.firstEndorsedAt || null,
    supersedesPostId: post.supersedesPostId || null,
    helpfulCount: Number(post.helpfulCount || 0),
    replyCount: Number(post.replyCount || 0),
    visibility: post.visibility,
    reviewStatus: post.reviewStatus || 'open',
    incorporatedRevision: post.incorporatedRevision ?? null,
    linkedEntryId: post.linkedEntryId || null,
    resolutionNote: post.resolutionNote || null,
    createdAt: post.createdAt,
    updatedAt: post.updatedAt,
  };
}

function dictionaryCommunityHandler(db, {
  now = () => new Date(),
  groupsLoader = null,
} = {}) {
  const loadGroups = groupsLoader || createWordGroupsLoader({cacheTtlMs: 60 * 1000});

  return async (request) => {
    const raw = request?.data;
    if (!raw || typeof raw !== 'object' || Array.isArray(raw)) {
      throw new HttpsError('invalid-argument', 'Request payload required.');
    }
    const action = text(raw.action, 48, 'action', true);
    const at = now();

    // -----------------------------------------------------------------------
    // 1. create_post (includes atomic supersede of an existing active definition)
    // -----------------------------------------------------------------------
    if (action === 'create_post') {
      const {uid, displayName} = requireConfirmedPublicName(request, raw.displayName);
      const kind = text(raw.kind, 32, 'kind', true);
      if (!POST_KINDS.has(kind)) {
        throw new HttpsError('invalid-argument', 'Invalid contribution kind.');
      }
      const targetScope = text(raw.targetScope, 24, 'targetScope', true);
      if (!TARGET_SCOPES.has(targetScope)) {
        throw new HttpsError('invalid-argument', 'Invalid targetScope.');
      }
      if (kind === 'definition' && targetScope !== 'meaning') {
        throw new HttpsError('invalid-argument', 'Alternative definitions must target an exact published meaning.');
      }
      if (kind === 'new_term' && targetScope !== 'new_term') {
        throw new HttpsError('invalid-argument', 'Missing-term proposals must use targetScope "new_term".');
      }

      const meaningId = targetScope === 'meaning' ? text(raw.meaningId, 100, 'meaningId', true).toLowerCase() : null;
      if (meaningId && !SLUG_REGEX.test(meaningId)) {
        throw new HttpsError('invalid-argument', 'Invalid meaningId.');
      }
      let groupId = targetScope === 'group' ? text(raw.groupId, 80, 'groupId', true) : null;
      if (groupId && !GROUP_ID_REGEX.test(groupId)) {
        throw new HttpsError('invalid-argument', 'Invalid groupId.');
      }
      const proposedTerm = targetScope === 'new_term' ? text(raw.proposedTerm, 120, 'proposedTerm', true) : null;
      const content = validatePostContent(kind, raw);
      const creditConsent = raw.creditConsent === true;
      const supersedesPostId = raw.supersedesPostId ? text(raw.supersedesPostId, 120, 'supersedesPostId') : null;
      if (supersedesPostId && !DOC_ID_REGEX.test(supersedesPostId)) {
        throw new HttpsError('invalid-argument', 'Invalid supersedesPostId.');
      }
      if (supersedesPostId && kind !== 'definition') {
        throw new HttpsError('invalid-argument', 'Only alternative definitions may supersede a prior definition.');
      }

      const operationId = raw.operationId ? text(raw.operationId, 120, 'operationId') : '';
      if (operationId && !DOC_ID_REGEX.test(operationId)) {
        throw new HttpsError('invalid-argument', 'Invalid operationId.');
      }

      // Resolve current groupId for meaning-level or group-level targets before tx.
      const manifest = await loadGroups(db);
      if (targetScope === 'group') {
        const existsInManifest = (manifest.groups || []).some((g) => g.groupId === groupId);
        if (!existsInManifest) {
          throw new HttpsError('not-found', 'Target word group not found.');
        }
      } else if (targetScope === 'meaning' && meaningId) {
        const matchedGroup = resolveWordGroupByEntryId(manifest, meaningId);
        groupId = matchedGroup ? matchedGroup.groupId : null;
      }

      const postId = `cp_${randomUUID().replaceAll('-', '')}`;
      const conversationKey = targetScope === 'meaning' ?
        `meaning:${meaningId}` :
        targetScope === 'group' ?
          `group:${groupId}` :
          `new_term:${postId}`;

      const opRef = operationId ?
        db.collection('DictionaryCommunityMeta').doc(`op_${uid}_${operationId}`) :
        null;
      const activeSlotRef = (kind === 'definition' && meaningId) ?
        db.collection('DictionaryCommunityMeta').doc(`activeDef_${meaningId}_${uid}`) :
        null;

      return db.runTransaction(async (tx) => {
        if (opRef) {
          const existingOp = await tx.get(opRef);
          if (existingOp.exists) {
            return {
              postId: existingOp.data().postId,
              contentRevision: 1,
              idempotentReplay: true,
            };
          }
        }

        const configSnap = await tx.get(db.collection('DictionaryConfig').doc('community'));
        const config = normalizeCommunityConfig(configSnap);
        assertCommunityEnabled(config);
        await assertNotSuspendedInTx(tx, db, uid);

        let entrySnap = null;
        let basePublishedRevision = 0;
        if (meaningId) {
          entrySnap = await tx.get(db.collection('DictionaryEntries').doc(meaningId));
          if (!entrySnap.exists || entrySnap.data()?.status !== 'published') {
            throw new HttpsError('not-found', 'Published Dictionary meaning not found.');
          }
          basePublishedRevision = effectivePublishedRevision(entrySnap);
        }

        let activeSlotSnap = null;
        let oldPostSnap = null;
        let oldMetaSnap = null;
        let summarySnap = null;
        let candidateSnaps = [];
        if (activeSlotRef) {
          activeSlotSnap = await tx.get(activeSlotRef);
          if (activeSlotSnap.exists && activeSlotSnap.data()?.postId) {
            const existingPostId = activeSlotSnap.data().postId;
            if (!supersedesPostId || supersedesPostId !== existingPostId) {
              throw new HttpsError(
                  'already-exists',
                  'You already have an active alternative definition for this meaning. Withdraw or replace it instead.',
              );
            }
            oldPostSnap = await tx.get(db.collection('DictionaryCommunityPosts').doc(existingPostId));
            oldMetaSnap = await tx.get(db.collection('DictionaryCommunityMeta').doc(`post_${existingPostId}`));
            summarySnap = await tx.get(db.collection('DictionaryCommunitySummary').doc(meaningId));
            const candQuery = await tx.get(
                db.collection('DictionaryCommunityPosts').where('meaningId', '==', meaningId),
            );
            candidateSnaps = candQuery.docs || [];
          } else if (supersedesPostId) {
            throw new HttpsError('failed-precondition', 'Superseded definition is no longer active.');
          }
        }

        const newPost = publicPostProjection({
          postId,
          targetScope,
          meaningId,
          groupId,
          conversationKey,
          proposedTerm,
          kind,
          ...content,
          authorDisplayName: displayName,
          creditConsent,
          basePublishedRevision,
          contentRevision: 1,
          contentLocked: false,
          firstEndorsedAt: null,
          supersedesPostId: supersedesPostId || null,
          helpfulCount: 0,
          replyCount: 0,
          visibility: 'visible',
          reviewStatus: 'open',
          incorporatedRevision: null,
          linkedEntryId: null,
          resolutionNote: null,
          createdAt: at,
          updatedAt: at,
        });

        const pendingOverrides = new Map();
        if (supersedesPostId && oldPostSnap?.exists) {
          if (oldMetaSnap?.data()?.authorUid !== uid) {
            throw new HttpsError('permission-denied', 'You can only replace your own definition.');
          }
          const withdrawnOld = {
            ...oldPostSnap.data(),
            definition: '',
            explanation: '',
            usage: '',
            regionalUsage: '',
            examples: [],
            synonyms: [],
            sourceLinks: [],
            body: '',
            authorDisplayName: '',
            visibility: 'removed',
            updatedAt: at,
          };
          tx.set(db.collection('DictionaryCommunityPosts').doc(supersedesPostId), withdrawnOld);
          tx.set(
              db.collection('DictionaryMemberActivity').doc(uid).collection('Items').doc(`post_${supersedesPostId}`),
              {
                role: 'author',
                targetType: 'post',
                targetId: supersedesPostId,
                meaningId,
                groupId,
                kind: 'definition',
                visibility: 'removed',
                supersededByPostId: postId,
                updatedAt: at,
              },
              {merge: true},
          );
          pendingOverrides.set(supersedesPostId, withdrawnOld);
        }

        tx.set(db.collection('DictionaryCommunityPosts').doc(postId), newPost);
        tx.set(db.collection('DictionaryCommunityMeta').doc(`post_${postId}`), {
          type: 'post',
          postId,
          authorUid: uid,
          meaningId,
          groupId,
          kind,
          createdAt: at,
        });
        tx.set(
            db.collection('DictionaryMemberActivity').doc(uid).collection('Items').doc(`post_${postId}`),
            {
              role: 'author',
              targetType: 'post',
              targetId: postId,
              meaningId,
              groupId,
              kind,
              visibility: 'visible',
              reviewStatus: 'open',
              contentLocked: false,
              creditConsent,
              createdAt: at,
              updatedAt: at,
            },
        );
        if (activeSlotRef) {
          tx.set(activeSlotRef, {
            type: 'active_definition_slot',
            meaningId,
            authorUid: uid,
            postId,
            updatedAt: at,
          });
        }
        if (supersedesPostId && meaningId) {
          pendingOverrides.set(postId, newPost);
          writeMeaningSummaryInTx(tx, db, {
            meaningId,
            existingSummarySnap: summarySnap,
            entrySnap,
            candidateSnaps,
            pendingPostOverrides: pendingOverrides,
            minPrimaryVotes: config.minPrimaryVotes,
            at,
          });
        }
        if (opRef) {
          tx.create(opRef, {type: 'op', action: 'create_post', postId, uid, at});
        }
        return {postId, contentRevision: 1, idempotentReplay: false};
      });
    }

    // -----------------------------------------------------------------------
    // 2. edit_post (strictly blocked once contentLocked / firstEndorsedAt set)
    // -----------------------------------------------------------------------
    if (action === 'edit_post') {
      const uid = requireVerifiedAuth(request);
      const postId = text(raw.postId, 120, 'postId', true);
      if (!DOC_ID_REGEX.test(postId)) {
        throw new HttpsError('invalid-argument', 'Invalid postId.');
      }
      const expectedContentRevision = Number(raw.expectedContentRevision);
      if (!Number.isInteger(expectedContentRevision) || expectedContentRevision < 1) {
        throw new HttpsError('invalid-argument', 'expectedContentRevision is required.');
      }

      const postRef = db.collection('DictionaryCommunityPosts').doc(postId);
      const metaRef = db.collection('DictionaryCommunityMeta').doc(`post_${postId}`);

      return db.runTransaction(async (tx) => {
        const configSnap = await tx.get(db.collection('DictionaryConfig').doc('community'));
        assertCommunityEnabled(normalizeCommunityConfig(configSnap));
        await assertNotSuspendedInTx(tx, db, uid);

        const [postSnap, metaSnap] = await Promise.all([tx.get(postRef), tx.get(metaRef)]);
        if (!postSnap.exists || !metaSnap.exists) {
          throw new HttpsError('not-found', 'Community post not found.');
        }
        if (metaSnap.data()?.authorUid !== uid) {
          throw new HttpsError('permission-denied', 'You can only edit your own contribution.');
        }
        const post = postSnap.data();
        if (post.visibility !== 'visible') {
          throw new HttpsError('failed-precondition', 'Hidden or removed contributions cannot be edited.');
        }
        if (post.contentLocked === true || post.firstEndorsedAt != null) {
          throw new HttpsError(
              'failed-precondition',
              'This definition is permanently locked because members have already endorsed it. Submit a new replacement definition instead.',
          );
        }
        if (Number(post.contentRevision || 1) !== expectedContentRevision) {
          throw new HttpsError(
              'aborted',
              'This contribution changed before your edit was saved. Reload and try again.',
          );
        }

        const content = validatePostContent(post.kind, raw);
        const nextRevision = expectedContentRevision + 1;
        tx.update(postRef, {
          ...content,
          contentRevision: nextRevision,
          updatedAt: at,
        });
        tx.set(
            db.collection('DictionaryMemberActivity').doc(uid).collection('Items').doc(`post_${postId}`),
            {contentRevision: nextRevision, updatedAt: at},
            {merge: true},
        );
        return {postId, contentRevision: nextRevision};
      });
    }

    // -----------------------------------------------------------------------
    // 3. update_credit_consent (separate from content lock so credit can be toggled)
    // -----------------------------------------------------------------------
    if (action === 'update_credit_consent') {
      const uid = requireVerifiedAuth(request);
      const postId = text(raw.postId, 120, 'postId', true);
      if (!DOC_ID_REGEX.test(postId)) {
        throw new HttpsError('invalid-argument', 'Invalid postId.');
      }
      if (typeof raw.creditConsent !== 'boolean') {
        throw new HttpsError('invalid-argument', 'creditConsent boolean is required.');
      }
      const postRef = db.collection('DictionaryCommunityPosts').doc(postId);
      const metaRef = db.collection('DictionaryCommunityMeta').doc(`post_${postId}`);
      return db.runTransaction(async (tx) => {
        const [postSnap, metaSnap] = await Promise.all([tx.get(postRef), tx.get(metaRef)]);
        if (!postSnap.exists || !metaSnap.exists) {
          throw new HttpsError('not-found', 'Community post not found.');
        }
        if (metaSnap.data()?.authorUid !== uid) {
          throw new HttpsError('permission-denied', 'You can only update credit consent on your own contribution.');
        }
        tx.update(postRef, {creditConsent: raw.creditConsent, updatedAt: at});
        tx.set(
            db.collection('DictionaryMemberActivity').doc(uid).collection('Items').doc(`post_${postId}`),
            {creditConsent: raw.creditConsent, updatedAt: at},
            {merge: true},
        );
        return {postId, creditConsent: raw.creditConsent};
      });
    }

    // -----------------------------------------------------------------------
    // 4. withdraw_post (author-only; allowed even while suspended or incorporated)
    // -----------------------------------------------------------------------
    if (action === 'withdraw_post') {
      const uid = requireVerifiedAuth(request);
      const postId = text(raw.postId, 120, 'postId', true);
      if (!DOC_ID_REGEX.test(postId)) {
        throw new HttpsError('invalid-argument', 'Invalid postId.');
      }
      const postRef = db.collection('DictionaryCommunityPosts').doc(postId);
      const metaRef = db.collection('DictionaryCommunityMeta').doc(`post_${postId}`);

      return db.runTransaction(async (tx) => {
        const [configSnap, postSnap, metaSnap] = await Promise.all([
          tx.get(db.collection('DictionaryConfig').doc('community')),
          tx.get(postRef),
          tx.get(metaRef),
        ]);
        if (!postSnap.exists || !metaSnap.exists) {
          throw new HttpsError('not-found', 'Community post not found.');
        }
        if (metaSnap.data()?.authorUid !== uid) {
          throw new HttpsError('permission-denied', 'You can only withdraw your own contribution.');
        }
        const post = postSnap.data();
        if (post.visibility === 'removed') {
          return {postId, visibility: 'removed', idempotentReplay: true};
        }

        const config = normalizeCommunityConfig(configSnap);
        const meaningId = post.meaningId || null;
        const isDefinition = post.kind === 'definition' && Boolean(meaningId);
        let activeSlotSnap = null;
        let summarySnap = null;
        let entrySnap = null;
        let candidateSnaps = [];
        const activeSlotRef = isDefinition ?
          db.collection('DictionaryCommunityMeta').doc(`activeDef_${meaningId}_${uid}`) :
          null;

        if (isDefinition) {
          const [slotS, sumS, entS, candQ] = await Promise.all([
            tx.get(activeSlotRef),
            tx.get(db.collection('DictionaryCommunitySummary').doc(meaningId)),
            tx.get(db.collection('DictionaryEntries').doc(meaningId)),
            tx.get(db.collection('DictionaryCommunityPosts').where('meaningId', '==', meaningId)),
          ]);
          activeSlotSnap = slotS;
          summarySnap = sumS;
          entrySnap = entS;
          candidateSnaps = candQ.docs || [];
        }

        const removedPost = {
          ...post,
          definition: '',
          explanation: '',
          usage: '',
          regionalUsage: '',
          examples: [],
          synonyms: [],
          sourceLinks: [],
          body: '',
          authorDisplayName: '',
          visibility: 'removed',
          updatedAt: at,
        };
        tx.set(postRef, removedPost);
        tx.set(
            db.collection('DictionaryMemberActivity').doc(uid).collection('Items').doc(`post_${postId}`),
            {visibility: 'removed', updatedAt: at},
            {merge: true},
        );
        if (activeSlotSnap?.exists && activeSlotSnap.data()?.postId === postId) {
          tx.delete(activeSlotRef);
        }
        if (isDefinition) {
          const pending = new Map([[postId, removedPost]]);
          writeMeaningSummaryInTx(tx, db, {
            meaningId,
            existingSummarySnap: summarySnap,
            entrySnap,
            candidateSnaps,
            pendingPostOverrides: pending,
            minPrimaryVotes: config.minPrimaryVotes,
            at,
          });
        }
        return {postId, visibility: 'removed', idempotentReplay: false};
      });
    }

    // -----------------------------------------------------------------------
    // 5. create_reply (one-level reply under a visible post)
    // -----------------------------------------------------------------------
    if (action === 'create_reply') {
      const {uid, displayName} = requireConfirmedPublicName(request, raw.displayName);
      const postId = text(raw.postId, 120, 'postId', true);
      if (!DOC_ID_REGEX.test(postId)) {
        throw new HttpsError('invalid-argument', 'Invalid postId.');
      }
      const body = text(raw.body, 2000, 'reply body', true);
      if (EMAIL_PATTERN.test(body)) {
        throw new HttpsError('invalid-argument', 'Public replies must not contain email addresses.');
      }
      const operationId = raw.operationId ? text(raw.operationId, 120, 'operationId') : '';
      if (operationId && !DOC_ID_REGEX.test(operationId)) {
        throw new HttpsError('invalid-argument', 'Invalid operationId.');
      }

      const replyId = `cr_${randomUUID().replaceAll('-', '')}`;
      const postRef = db.collection('DictionaryCommunityPosts').doc(postId);
      const replyRef = postRef.collection('Replies').doc(replyId);
      const opRef = operationId ?
        db.collection('DictionaryCommunityMeta').doc(`op_${uid}_${operationId}`) :
        null;

      return db.runTransaction(async (tx) => {
        if (opRef) {
          const existingOp = await tx.get(opRef);
          if (existingOp.exists) {
            return {
              postId,
              replyId: existingOp.data().replyId,
              idempotentReplay: true,
            };
          }
        }
        const configSnap = await tx.get(db.collection('DictionaryConfig').doc('community'));
        assertCommunityEnabled(normalizeCommunityConfig(configSnap));
        await assertNotSuspendedInTx(tx, db, uid);

        const postSnap = await tx.get(postRef);
        if (!postSnap.exists || postSnap.data()?.visibility !== 'visible') {
          throw new HttpsError('not-found', 'Parent post is not available for replies.');
        }

        const nextReplyCount = Number(postSnap.data()?.replyCount || 0) + 1;
        tx.set(replyRef, {
          replyId,
          postId,
          schemaVersion: COMMUNITY_SCHEMA_VERSION,
          body,
          authorDisplayName: displayName,
          helpfulCount: 0,
          visibility: 'visible',
          createdAt: at,
          updatedAt: at,
        });
        tx.update(postRef, {replyCount: nextReplyCount, updatedAt: at});
        tx.set(db.collection('DictionaryCommunityMeta').doc(`reply_${postId}_${replyId}`), {
          type: 'reply',
          postId,
          replyId,
          authorUid: uid,
          createdAt: at,
        });
        tx.set(
            db.collection('DictionaryMemberActivity').doc(uid).collection('Items').doc(`reply_${postId}_${replyId}`),
            {
              role: 'author',
              targetType: 'reply',
              targetId: replyId,
              postId,
              meaningId: postSnap.data()?.meaningId || null,
              visibility: 'visible',
              createdAt: at,
              updatedAt: at,
            },
        );
        if (opRef) {
          tx.create(opRef, {type: 'op', action: 'create_reply', postId, replyId, uid, at});
        }
        return {postId, replyId, idempotentReplay: false};
      });
    }

    // -----------------------------------------------------------------------
    // 6. withdraw_reply (author-only; allowed even while suspended)
    // -----------------------------------------------------------------------
    if (action === 'withdraw_reply') {
      const uid = requireVerifiedAuth(request);
      const postId = text(raw.postId, 120, 'postId', true);
      const replyId = text(raw.replyId, 120, 'replyId', true);
      if (!DOC_ID_REGEX.test(postId) || !DOC_ID_REGEX.test(replyId)) {
        throw new HttpsError('invalid-argument', 'Invalid postId or replyId.');
      }
      const postRef = db.collection('DictionaryCommunityPosts').doc(postId);
      const replyRef = postRef.collection('Replies').doc(replyId);
      const metaRef = db.collection('DictionaryCommunityMeta').doc(`reply_${postId}_${replyId}`);

      return db.runTransaction(async (tx) => {
        const [postSnap, replySnap, metaSnap] = await Promise.all([
          tx.get(postRef),
          tx.get(replyRef),
          tx.get(metaRef),
        ]);
        if (!replySnap.exists || !metaSnap.exists) {
          throw new HttpsError('not-found', 'Reply not found.');
        }
        if (metaSnap.data()?.authorUid !== uid) {
          throw new HttpsError('permission-denied', 'You can only withdraw your own reply.');
        }
        if (replySnap.data()?.visibility === 'removed') {
          return {postId, replyId, visibility: 'removed', idempotentReplay: true};
        }
        const wasVisible = replySnap.data()?.visibility === 'visible';
        tx.update(replyRef, {
          body: '',
          authorDisplayName: '',
          visibility: 'removed',
          updatedAt: at,
        });
        if (wasVisible && postSnap.exists) {
          const nextCount = Math.max(0, Number(postSnap.data()?.replyCount || 0) - 1);
          tx.update(postRef, {replyCount: nextCount, updatedAt: at});
        }
        tx.set(
            db.collection('DictionaryMemberActivity').doc(uid).collection('Items').doc(`reply_${postId}_${replyId}`),
            {visibility: 'removed', updatedAt: at},
            {merge: true},
        );
        return {postId, replyId, visibility: 'removed', idempotentReplay: false};
      });
    }

    // -----------------------------------------------------------------------
    // 7. set_helpful (idempotent desired-state vote + sticky lock + atomic rank)
    // -----------------------------------------------------------------------
    if (action === 'set_helpful') {
      const {uid} = requireConfirmedPublicName(request, raw.displayName);
      const targetType = text(raw.targetType, 16, 'targetType', true);
      if (!['post', 'reply'].includes(targetType)) {
        throw new HttpsError('invalid-argument', 'targetType must be "post" or "reply".');
      }
      const targetId = text(raw.targetId, 120, 'targetId', true);
      if (!DOC_ID_REGEX.test(targetId)) {
        throw new HttpsError('invalid-argument', 'Invalid targetId.');
      }
      const postId = targetType === 'post' ? targetId : text(raw.postId, 120, 'postId', true);
      if (!DOC_ID_REGEX.test(postId)) {
        throw new HttpsError('invalid-argument', 'Invalid postId.');
      }
      if (typeof raw.helpful !== 'boolean') {
        throw new HttpsError('invalid-argument', 'helpful boolean is required.');
      }
      const expectedContentRevision = raw.expectedContentRevision == null ?
        null :
        Number(raw.expectedContentRevision);
      if (expectedContentRevision != null &&
          (!Number.isInteger(expectedContentRevision) || expectedContentRevision < 1)) {
        throw new HttpsError('invalid-argument', 'Invalid expectedContentRevision.');
      }

      const postRef = db.collection('DictionaryCommunityPosts').doc(postId);
      const replyRef = targetType === 'reply' ? postRef.collection('Replies').doc(targetId) : null;
      const metaRef = targetType === 'post' ?
        db.collection('DictionaryCommunityMeta').doc(`post_${postId}`) :
        db.collection('DictionaryCommunityMeta').doc(`reply_${postId}_${targetId}`);
      const voteKey = targetType === 'post' ?
        `post_${postId}_${uid}` :
        `reply_${postId}_${targetId}_${uid}`;
      const voteRef = db.collection('DictionaryCommunityVotes').doc(voteKey);
      const activityRef = db
          .collection('DictionaryMemberActivity')
          .doc(uid)
          .collection('Items')
          .doc(`vote_${targetType}_${targetType === 'reply' ? `${postId}_${targetId}` : postId}`);

      return db.runTransaction(async (tx) => {
        const configSnap = await tx.get(db.collection('DictionaryConfig').doc('community'));
        const config = normalizeCommunityConfig(configSnap);
        assertCommunityEnabled(config);
        await assertNotSuspendedInTx(tx, db, uid);

        const [postSnap, metaSnap, voteSnap, replySnap] = await Promise.all([
          tx.get(postRef),
          tx.get(metaRef),
          tx.get(voteRef),
          replyRef ? tx.get(replyRef) : Promise.resolve(null),
        ]);

        if (!postSnap.exists || !metaSnap.exists) {
          throw new HttpsError('not-found', 'Target contribution not found.');
        }
        const post = postSnap.data();
        if (post.visibility !== 'visible') {
          throw new HttpsError('failed-precondition', 'This contribution is no longer visible.');
        }
        if (targetType === 'reply') {
          if (!replySnap?.exists || replySnap.data()?.visibility !== 'visible') {
            throw new HttpsError('not-found', 'Target reply is not visible.');
          }
        }
        if (metaSnap.data()?.authorUid === uid) {
          throw new HttpsError('failed-precondition', 'You cannot mark your own contribution as Helpful.');
        }
        if (targetType === 'post' &&
            expectedContentRevision != null &&
            Number(post.contentRevision || 1) !== expectedContentRevision) {
          throw new HttpsError(
              'aborted',
              'This contribution was edited before your vote was saved. Reload and review before voting.',
          );
        }

        const existingVote = voteSnap.exists ? (voteSnap.data() || {}) : null;
        if (existingVote?.invalidated === true && raw.helpful === true) {
          throw new HttpsError('permission-denied', 'Your vote on this item was invalidated by moderation.');
        }

        const currentlyActive = existingVote?.active === true && existingVote?.invalidated !== true;
        if (currentlyActive === raw.helpful) {
          const currentCount = targetType === 'post' ?
            Number(post.helpfulCount || 0) :
            Number(replySnap.data()?.helpfulCount || 0);
          return {
            targetType,
            targetId,
            helpful: raw.helpful,
            helpfulCount: currentCount,
            contentLocked: targetType === 'post' ? post.contentLocked === true : false,
            idempotentReplay: true,
          };
        }

        const isDefinitionPost = targetType === 'post' &&
          post.kind === 'definition' &&
          Boolean(post.meaningId);
        let summarySnap = null;
        let entrySnap = null;
        let candidateSnaps = [];
        if (isDefinitionPost) {
          const [sumS, entS, candQ] = await Promise.all([
            tx.get(db.collection('DictionaryCommunitySummary').doc(post.meaningId)),
            tx.get(db.collection('DictionaryEntries').doc(post.meaningId)),
            tx.get(db.collection('DictionaryCommunityPosts').where('meaningId', '==', post.meaningId)),
          ]);
          summarySnap = sumS;
          entrySnap = entS;
          candidateSnaps = candQ.docs || [];
        }

        const delta = raw.helpful ? 1 : -1;
        let nextCount;
        let nextLocked = post.contentLocked === true;
        let nextFirstEndorsedAt = post.firstEndorsedAt || null;

        if (targetType === 'post') {
          nextCount = Math.max(0, Number(post.helpfulCount || 0) + delta);
          if (raw.helpful && post.kind === 'definition' && !nextLocked) {
            // Sticky permanent lock on first accepted endorsement; never unlocks.
            nextLocked = true;
            nextFirstEndorsedAt = at;
          }
          const updatedPost = {
            ...post,
            helpfulCount: nextCount,
            contentLocked: nextLocked,
            firstEndorsedAt: nextFirstEndorsedAt,
            updatedAt: at,
          };
          tx.update(postRef, {
            helpfulCount: nextCount,
            contentLocked: nextLocked,
            firstEndorsedAt: nextFirstEndorsedAt,
            updatedAt: at,
          });
          if (isDefinitionPost) {
            const pending = new Map([[postId, updatedPost]]);
            const {winner} = writeMeaningSummaryInTx(tx, db, {
              meaningId: post.meaningId,
              existingSummarySnap: summarySnap,
              entrySnap,
              candidateSnaps,
              pendingPostOverrides: pending,
              minPrimaryVotes: config.minPrimaryVotes,
              at,
            });
            // Non-blocking private moderation signal if a brand-new post reaches
            // primary very quickly (never auto-suppresses an innocent post).
            const postAgeMs = at.getTime() - timestampToMillis(post.createdAt);
            const previouslyPromoted = summarySnap?.exists &&
              summarySnap.data()?.activePrimaryPostId === postId;
            if (raw.helpful &&
                winner &&
                winner.postId === postId &&
                !previouslyPromoted &&
                postAgeMs >= 0 &&
                postAgeMs <= FAST_PROMOTION_WINDOW_MS) {
              tx.set(db.collection('DictionaryModerationEvents').doc(), {
                type: 'fast_promotion_signal',
                meaningId: post.meaningId,
                postId,
                helpfulCount: nextCount,
                elapsedMs: postAgeMs,
                at,
              });
            }
          }
        } else {
          nextCount = Math.max(0, Number(replySnap.data()?.helpfulCount || 0) + delta);
          tx.update(replyRef, {helpfulCount: nextCount, updatedAt: at});
        }

        tx.set(voteRef, {
          targetType,
          targetId,
          postId,
          meaningId: post.meaningId || null,
          voterUid: uid,
          active: raw.helpful,
          invalidated: false,
          endorsedContentRevision: targetType === 'post' ? Number(post.contentRevision || 1) : null,
          createdAt: existingVote?.createdAt || at,
          updatedAt: at,
        });
        tx.set(activityRef, {
          role: 'vote',
          targetType,
          targetId,
          postId,
          meaningId: post.meaningId || null,
          active: raw.helpful,
          updatedAt: at,
        });

        return {
          targetType,
          targetId,
          helpful: raw.helpful,
          helpfulCount: nextCount,
          contentLocked: targetType === 'post' ? nextLocked : false,
          idempotentReplay: false,
        };
      });
    }

    // -----------------------------------------------------------------------
    // 8. report_content (verified named account; allowed even while suspended)
    // -----------------------------------------------------------------------
    if (action === 'report_content') {
      const {uid} = requireConfirmedPublicName(request, raw.displayName);
      const targetType = text(raw.targetType, 16, 'targetType', true);
      if (!['post', 'reply'].includes(targetType)) {
        throw new HttpsError('invalid-argument', 'targetType must be "post" or "reply".');
      }
      const targetId = text(raw.targetId, 120, 'targetId', true);
      if (!DOC_ID_REGEX.test(targetId)) {
        throw new HttpsError('invalid-argument', 'Invalid targetId.');
      }
      const postId = targetType === 'post' ? targetId : text(raw.postId, 120, 'postId', true);
      if (!DOC_ID_REGEX.test(postId)) {
        throw new HttpsError('invalid-argument', 'Invalid postId.');
      }
      const reason = text(raw.reason, 32, 'reason', true);
      if (!REPORT_REASONS.has(reason)) {
        throw new HttpsError('invalid-argument', 'Invalid report reason.');
      }
      const details = text(raw.details, 500, 'details');

      const postRef = db.collection('DictionaryCommunityPosts').doc(postId);
      const replyRef = targetType === 'reply' ? postRef.collection('Replies').doc(targetId) : null;
      const reportId = targetType === 'post' ?
        `rep_post_${postId}_${uid}` :
        `rep_reply_${postId}_${targetId}_${uid}`;
      const reportRef = db.collection('DictionaryReports').doc(reportId);

      return db.runTransaction(async (tx) => {
        const configSnap = await tx.get(db.collection('DictionaryConfig').doc('community'));
        assertCommunityEnabled(normalizeCommunityConfig(configSnap));

        const [postSnap, replySnap, existingReportSnap] = await Promise.all([
          tx.get(postRef),
          replyRef ? tx.get(replyRef) : Promise.resolve(null),
          tx.get(reportRef),
        ]);
        if (!postSnap.exists) {
          throw new HttpsError('not-found', 'Reported post not found.');
        }
        if (targetType === 'reply' && !replySnap?.exists) {
          throw new HttpsError('not-found', 'Reported reply not found.');
        }
        if (existingReportSnap.exists && existingReportSnap.data()?.status === 'open') {
          return {reportId, status: 'open', idempotentReplay: true};
        }

        // Reports never auto-hide or auto-pin content; staff reviews them privately.
        tx.set(reportRef, {
          reportId,
          targetType,
          targetId,
          postId,
          meaningId: postSnap.data()?.meaningId || null,
          reporterUid: uid,
          reason,
          details,
          status: 'open',
          createdAt: at,
          updatedAt: at,
        });
        return {reportId, status: 'open', idempotentReplay: false};
      });
    }

    throw new HttpsError('invalid-argument', `Unsupported community action "${action}".`);
  };
}

function moderateDictionaryCommunityHandler(db, {now = () => new Date()} = {}) {
  return async (request) => {
    const raw = request?.data;
    if (!raw || typeof raw !== 'object' || Array.isArray(raw)) {
      throw new HttpsError('invalid-argument', 'Request payload required.');
    }
    const action = text(raw.action, 48, 'action', true);
    const at = now();

    // -----------------------------------------------------------------------
    // Admin-only: set_community_config (launch gate & threshold)
    // -----------------------------------------------------------------------
    if (action === 'set_community_config') {
      const actorUid = requireAdmin(request);
      if (typeof raw.enabled !== 'boolean') {
        throw new HttpsError('invalid-argument', 'enabled boolean is required.');
      }
      const minPrimaryVotes = raw.minPrimaryVotes == null ?
        DEFAULT_MIN_PRIMARY_VOTES :
        Number(raw.minPrimaryVotes);
      if (!Number.isInteger(minPrimaryVotes) || minPrimaryVotes < 1 || minPrimaryVotes > 50) {
        throw new HttpsError('invalid-argument', 'minPrimaryVotes must be an integer between 1 and 50.');
      }
      await db.collection('DictionaryConfig').doc('community').set({
        schemaVersion: COMMUNITY_SCHEMA_VERSION,
        enabled: raw.enabled,
        minPrimaryVotes,
        updatedAt: at,
      });
      await db.collection('DictionaryModerationEvents').doc().set({
        type: 'set_community_config',
        enabled: raw.enabled,
        minPrimaryVotes,
        actorUid,
        at,
      });
      return {enabled: raw.enabled, minPrimaryVotes};
    }

    // -----------------------------------------------------------------------
    // Admin-only: publish_groups (G2 server-published word-group manifest)
    // -----------------------------------------------------------------------
    if (action === 'publish_groups') {
      const actorUid = requireAdmin(request);
      return publishWordGroupsInTransaction(db, {
        groups: raw.groups,
        expectedManifestVersion: Number(raw.expectedManifestVersion),
        operationId: raw.operationId || '',
        minCatalogueVersion: raw.minCatalogueVersion == null ? null : Number(raw.minCatalogueVersion),
        note: raw.note || '',
        actorUid,
        at,
      });
    }

    // -----------------------------------------------------------------------
    // Admin-only: set_primary_override (Safety Pin: auto | pin_baseline | pin_post)
    // -----------------------------------------------------------------------
    if (action === 'set_primary_override') {
      const actorUid = requireAdmin(request);
      const meaningId = text(raw.meaningId, 100, 'meaningId', true).toLowerCase();
      if (!SLUG_REGEX.test(meaningId)) {
        throw new HttpsError('invalid-argument', 'Invalid meaningId.');
      }
      const mode = text(raw.mode, 24, 'mode', true);
      if (!OVERRIDE_MODES.has(mode)) {
        throw new HttpsError('invalid-argument', 'mode must be auto, pin_baseline, or pin_post.');
      }
      const publicReason = text(raw.publicReason, 240, 'publicReason', mode !== 'auto');
      if (EMAIL_PATTERN.test(publicReason)) {
        throw new HttpsError('invalid-argument', 'Public reason must not contain email addresses.');
      }
      const postId = mode === 'pin_post' ? text(raw.postId, 120, 'postId', true) : null;
      const expectedContentRevision = mode === 'pin_post' ?
        Number(raw.expectedContentRevision) :
        null;
      if (mode === 'pin_post' &&
          (!DOC_ID_REGEX.test(postId) ||
            !Number.isInteger(expectedContentRevision) ||
            expectedContentRevision < 1)) {
        throw new HttpsError('invalid-argument', 'pin_post requires valid postId and expectedContentRevision.');
      }

      return db.runTransaction(async (tx) => {
        const [configSnap, entrySnap, summarySnap, candQ] = await Promise.all([
          tx.get(db.collection('DictionaryConfig').doc('community')),
          tx.get(db.collection('DictionaryEntries').doc(meaningId)),
          tx.get(db.collection('DictionaryCommunitySummary').doc(meaningId)),
          tx.get(db.collection('DictionaryCommunityPosts').where('meaningId', '==', meaningId)),
        ]);
        if (!entrySnap.exists || entrySnap.data()?.status !== 'published') {
          throw new HttpsError('not-found', 'Published Dictionary meaning not found.');
        }

        const config = normalizeCommunityConfig(configSnap);
        const candidateSnaps = candQ.docs || [];
        if (mode === 'pin_post') {
          const targetSnap = candidateSnaps.find((s) => (s.data()?.postId || s.id) === postId);
          if (!targetSnap?.exists) {
            throw new HttpsError('not-found', 'Target definition post not found for this meaning.');
          }
          const target = targetSnap.data();
          if (target.kind !== 'definition' || target.visibility !== 'visible') {
            throw new HttpsError('failed-precondition', 'Only a visible alternative definition may be pinned.');
          }
          if (Number(target.contentRevision || 1) !== expectedContentRevision) {
            throw new HttpsError(
                'aborted',
                'Target definition changed since you reviewed it. Reload before pinning.',
            );
          }
        }

        const nextOverride = {
          mode,
          postId: mode === 'pin_post' ? postId : null,
          postContentRevision: mode === 'pin_post' ? expectedContentRevision : null,
          publicReason: mode === 'auto' ? null : publicReason,
          updatedAt: at,
        };
        const {summaryDoc} = writeMeaningSummaryInTx(tx, db, {
          meaningId,
          existingSummarySnap: summarySnap,
          entrySnap,
          candidateSnaps,
          nextOverride,
          minPrimaryVotes: config.minPrimaryVotes,
          at,
        });
        tx.set(db.collection('DictionaryModerationEvents').doc(), {
          type: 'set_primary_override',
          meaningId,
          mode,
          postId,
          publicReason: nextOverride.publicReason,
          actorUid,
          at,
        });
        return {
          meaningId,
          mode: summaryDoc.primaryOverride.mode,
          activePrimaryPostId: summaryDoc.activePrimaryPostId,
          summaryRevision: summaryDoc.summaryRevision,
        };
      });
    }

    // -----------------------------------------------------------------------
    // Admin-only: set_post_outcome (editorial loop, independent of Model C rank)
    // -----------------------------------------------------------------------
    if (action === 'set_post_outcome') {
      const actorUid = requireAdmin(request);
      const postId = text(raw.postId, 120, 'postId', true);
      if (!DOC_ID_REGEX.test(postId)) {
        throw new HttpsError('invalid-argument', 'Invalid postId.');
      }
      const reviewStatus = text(raw.reviewStatus, 32, 'reviewStatus', true);
      if (!REVIEW_STATUSES.has(reviewStatus)) {
        throw new HttpsError('invalid-argument', 'Invalid reviewStatus.');
      }
      const resolutionNote = text(
          raw.resolutionNote,
          500,
          'resolutionNote',
          FINAL_REVIEW_STATUSES.has(reviewStatus),
      );
      if (EMAIL_PATTERN.test(resolutionNote)) {
        throw new HttpsError('invalid-argument', 'Resolution notes must not contain email addresses.');
      }
      const linkedEntryId = raw.linkedEntryId ? text(raw.linkedEntryId, 100, 'linkedEntryId').toLowerCase() : null;
      if (linkedEntryId && !SLUG_REGEX.test(linkedEntryId)) {
        throw new HttpsError('invalid-argument', 'Invalid linkedEntryId.');
      }
      const incorporatedRevision = raw.incorporatedRevision == null ? null : Number(raw.incorporatedRevision);
      const expectedContentRevision = raw.expectedContentRevision == null ? null : Number(raw.expectedContentRevision);
      if (reviewStatus === 'incorporated') {
        if (!linkedEntryId ||
            !Number.isInteger(incorporatedRevision) ||
            incorporatedRevision < 1 ||
            !Number.isInteger(expectedContentRevision) ||
            expectedContentRevision < 1) {
          throw new HttpsError(
              'invalid-argument',
              'Incorporated outcomes require linkedEntryId, incorporatedRevision, and expectedContentRevision.',
          );
        }
      }
      if (reviewStatus === 'duplicate' && !linkedEntryId) {
        throw new HttpsError('invalid-argument', 'Duplicate outcomes require a linkedEntryId target.');
      }

      const postRef = db.collection('DictionaryCommunityPosts').doc(postId);
      const metaRef = db.collection('DictionaryCommunityMeta').doc(`post_${postId}`);

      return db.runTransaction(async (tx) => {
        const [postSnap, metaSnap, entrySnap] = await Promise.all([
          tx.get(postRef),
          tx.get(metaRef),
          linkedEntryId ? tx.get(db.collection('DictionaryEntries').doc(linkedEntryId)) : Promise.resolve(null),
        ]);
        if (!postSnap.exists || !metaSnap.exists) {
          throw new HttpsError('not-found', 'Community post not found.');
        }
        if (linkedEntryId && (!entrySnap?.exists || entrySnap.data()?.status !== 'published')) {
          throw new HttpsError('not-found', 'Linked published Dictionary entry not found.');
        }
        const post = postSnap.data();
        if (reviewStatus === 'incorporated' &&
            Number(post.contentRevision || 1) !== expectedContentRevision) {
          throw new HttpsError(
              'aborted',
              'Post content revision changed before incorporation was recorded. Reload and verify.',
          );
        }

        // Intentional Model C rule: reviewStatus never hides or demotes a visible definition.
        const patch = {
          reviewStatus,
          resolutionNote: resolutionNote || null,
          linkedEntryId: linkedEntryId || post.meaningId || null,
          incorporatedRevision: reviewStatus === 'incorporated' ? incorporatedRevision : null,
          updatedAt: at,
        };
        tx.update(postRef, patch);
        const authorUid = metaSnap.data()?.authorUid;
        if (authorUid) {
          tx.set(
              db.collection('DictionaryMemberActivity').doc(authorUid).collection('Items').doc(`post_${postId}`),
              patch,
              {merge: true},
          );
        }
        tx.set(db.collection('DictionaryModerationEvents').doc(), {
          type: 'set_post_outcome',
          postId,
          reviewStatus,
          linkedEntryId: patch.linkedEntryId,
          incorporatedRevision: patch.incorporatedRevision,
          actorUid,
          at,
        });
        return {postId, ...patch};
      });
    }

    // -----------------------------------------------------------------------
    // Moderator or Admin: hide_post / restore_post
    // -----------------------------------------------------------------------
    if (action === 'hide_post' || action === 'restore_post') {
      const actorUid = requireModerator(request);
      const postId = text(raw.postId, 120, 'postId', true);
      if (!DOC_ID_REGEX.test(postId)) {
        throw new HttpsError('invalid-argument', 'Invalid postId.');
      }
      const isHide = action === 'hide_post';
      const reason = text(raw.reason, 500, 'moderation reason', isHide);
      const postRef = db.collection('DictionaryCommunityPosts').doc(postId);
      const metaRef = db.collection('DictionaryCommunityMeta').doc(`post_${postId}`);

      return db.runTransaction(async (tx) => {
        const [configSnap, postSnap, metaSnap] = await Promise.all([
          tx.get(db.collection('DictionaryConfig').doc('community')),
          tx.get(postRef),
          tx.get(metaRef),
        ]);
        if (!postSnap.exists || !metaSnap.exists) {
          throw new HttpsError('not-found', 'Community post not found.');
        }
        const post = postSnap.data();
        if (post.visibility === 'removed') {
          throw new HttpsError('failed-precondition', 'Author-withdrawn posts cannot be restored by moderation.');
        }
        const targetVisibility = isHide ? 'hidden' : 'visible';
        if (post.visibility === targetVisibility) {
          return {postId, visibility: targetVisibility, idempotentReplay: true};
        }

        const config = normalizeCommunityConfig(configSnap);
        const meaningId = post.meaningId || null;
        const isDefinition = post.kind === 'definition' && Boolean(meaningId);
        let summarySnap = null;
        let entrySnap = null;
        let candidateSnaps = [];
        if (isDefinition) {
          const [sumS, entS, candQ] = await Promise.all([
            tx.get(db.collection('DictionaryCommunitySummary').doc(meaningId)),
            tx.get(db.collection('DictionaryEntries').doc(meaningId)),
            tx.get(db.collection('DictionaryCommunityPosts').where('meaningId', '==', meaningId)),
          ]);
          summarySnap = sumS;
          entrySnap = entS;
          candidateSnaps = candQ.docs || [];
        }

        const updatedPost = {...post, visibility: targetVisibility, updatedAt: at};
        tx.update(postRef, {visibility: targetVisibility, updatedAt: at});

        const authorUid = metaSnap.data()?.authorUid;
        if (authorUid) {
          tx.set(
              db.collection('DictionaryMemberActivity').doc(authorUid).collection('Items').doc(`post_${postId}`),
              {visibility: targetVisibility, updatedAt: at},
              {merge: true},
          );
        }

        let summaryResult = null;
        if (isDefinition) {
          const pending = new Map([[postId, updatedPost]]);
          summaryResult = writeMeaningSummaryInTx(tx, db, {
            meaningId,
            existingSummarySnap: summarySnap,
            entrySnap,
            candidateSnaps,
            pendingPostOverrides: pending,
            minPrimaryVotes: config.minPrimaryVotes,
            at,
          });
        }

        tx.set(db.collection('DictionaryModerationEvents').doc(), {
          type: action,
          postId,
          meaningId,
          reason,
          actorUid,
          at,
        });
        return {
          postId,
          visibility: targetVisibility,
          activePrimaryPostId: summaryResult ? summaryResult.summaryDoc.activePrimaryPostId : null,
          idempotentReplay: false,
        };
      });
    }

    // -----------------------------------------------------------------------
    // Moderator or Admin: hide_reply / restore_reply
    // -----------------------------------------------------------------------
    if (action === 'hide_reply' || action === 'restore_reply') {
      const actorUid = requireModerator(request);
      const postId = text(raw.postId, 120, 'postId', true);
      const replyId = text(raw.replyId, 120, 'replyId', true);
      if (!DOC_ID_REGEX.test(postId) || !DOC_ID_REGEX.test(replyId)) {
        throw new HttpsError('invalid-argument', 'Invalid postId or replyId.');
      }
      const isHide = action === 'hide_reply';
      const reason = text(raw.reason, 500, 'moderation reason', isHide);
      const postRef = db.collection('DictionaryCommunityPosts').doc(postId);
      const replyRef = postRef.collection('Replies').doc(replyId);
      const metaRef = db.collection('DictionaryCommunityMeta').doc(`reply_${postId}_${replyId}`);

      return db.runTransaction(async (tx) => {
        const [postSnap, replySnap, metaSnap] = await Promise.all([
          tx.get(postRef),
          tx.get(replyRef),
          tx.get(metaRef),
        ]);
        if (!replySnap.exists || !metaSnap.exists) {
          throw new HttpsError('not-found', 'Reply not found.');
        }
        const reply = replySnap.data();
        if (reply.visibility === 'removed') {
          throw new HttpsError('failed-precondition', 'Author-withdrawn replies cannot be restored.');
        }
        const targetVisibility = isHide ? 'hidden' : 'visible';
        if (reply.visibility === targetVisibility) {
          return {postId, replyId, visibility: targetVisibility, idempotentReplay: true};
        }

        tx.update(replyRef, {visibility: targetVisibility, updatedAt: at});
        if (postSnap.exists) {
          const delta = isHide ? -1 : 1;
          const nextCount = Math.max(0, Number(postSnap.data()?.replyCount || 0) + delta);
          tx.update(postRef, {replyCount: nextCount, updatedAt: at});
        }
        const authorUid = metaSnap.data()?.authorUid;
        if (authorUid) {
          tx.set(
              db.collection('DictionaryMemberActivity').doc(authorUid).collection('Items').doc(`reply_${postId}_${replyId}`),
              {visibility: targetVisibility, updatedAt: at},
              {merge: true},
          );
        }
        tx.set(db.collection('DictionaryModerationEvents').doc(), {
          type: action,
          postId,
          replyId,
          reason,
          actorUid,
          at,
        });
        return {postId, replyId, visibility: targetVisibility, idempotentReplay: false};
      });
    }

    // -----------------------------------------------------------------------
    // Moderator or Admin: resolve_report
    // -----------------------------------------------------------------------
    if (action === 'resolve_report') {
      const actorUid = requireModerator(request);
      const reportId = text(raw.reportId, 160, 'reportId', true);
      const resolution = text(raw.resolution, 32, 'resolution', true);
      if (!REPORT_RESOLUTIONS.has(resolution)) {
        throw new HttpsError('invalid-argument', 'Invalid report resolution.');
      }
      const note = text(raw.note, 500, 'note');
      const reportRef = db.collection('DictionaryReports').doc(reportId);
      return db.runTransaction(async (tx) => {
        const snap = await tx.get(reportRef);
        if (!snap.exists) throw new HttpsError('not-found', 'Report not found.');
        tx.update(reportRef, {
          status: resolution,
          resolvedByUid: actorUid,
          resolutionNote: note,
          resolvedAt: at,
          updatedAt: at,
        });
        tx.set(db.collection('DictionaryModerationEvents').doc(), {
          type: 'resolve_report',
          reportId,
          resolution,
          note,
          actorUid,
          at,
        });
        return {reportId, status: resolution};
      });
    }

    // -----------------------------------------------------------------------
    // Moderator or Admin: suspend_contributor / restore_contributor
    // (shared DictionaryContributorModeration/{uid} with private submissions)
    // -----------------------------------------------------------------------
    if (action === 'suspend_contributor' || action === 'restore_contributor') {
      const actorUid = requireModerator(request);
      const targetUid = text(raw.uid, 128, 'uid', true);
      const isSuspend = action === 'suspend_contributor';
      const reason = text(raw.reason, 500, 'moderation reason', isSuspend);
      const modRef = db.collection('DictionaryContributorModeration').doc(targetUid);
      await db.runTransaction(async (tx) => {
        const current = await tx.get(modRef);
        const existing = current.exists ? current.data() : {};
        tx.set(modRef, {
          uid: targetUid,
          suspended: isSuspend,
          status: isSuspend ? 'suspended' : 'active',
          reason,
          suspendedAt: isSuspend ? at : (existing.suspendedAt || null),
          suspendedByUid: isSuspend ? actorUid : (existing.suspendedByUid || null),
          restoredAt: isSuspend ? (existing.restoredAt || null) : at,
          restoredByUid: isSuspend ? (existing.restoredByUid || null) : actorUid,
          updatedAt: at,
          updatedByUid: actorUid,
        }, {merge: true});
        tx.create(modRef.collection('AuditEvents').doc(), {
          action: isSuspend ? 'suspend' : 'restore',
          suspended: isSuspend,
          reason,
          at,
          actorUid,
          targetUid,
        });
      });
      return {uid: targetUid, suspended: isSuspend};
    }

    // -----------------------------------------------------------------------
    // Moderator or Admin: invalidate_contributor_votes (bounded, idempotent)
    // -----------------------------------------------------------------------
    if (action === 'invalidate_contributor_votes') {
      const actorUid = requireModerator(request);
      const targetUid = text(raw.uid, 128, 'uid', true);
      const reason = text(raw.reason, 500, 'reason', true);
      const batchLimit = Math.min(
          INVALIDATE_BATCH_LIMIT,
          Math.max(1, Number.isInteger(raw.limit) ? raw.limit : INVALIDATE_BATCH_LIMIT),
      );

      // Query active non-invalidated votes for this UID (bounded batch for safe fan-out).
      const activeVotesQuery = await db
          .collection('DictionaryCommunityVotes')
          .where('voterUid', '==', targetUid)
          .where('active', '==', true)
          .limit(batchLimit + 1)
          .get();

      const allDocs = (activeVotesQuery.docs || []).filter((d) => d.data()?.invalidated !== true);
      const toProcess = allDocs.slice(0, batchLimit);
      const hasMore = allDocs.length > batchLimit;

      const affectedMeaningIds = new Set();
      let invalidatedCount = 0;

      for (const voteDoc of toProcess) {
        const voteRef = voteDoc.ref;
        await db.runTransaction(async (tx) => {
          const [configSnap, txVoteSnap] = await Promise.all([
            tx.get(db.collection('DictionaryConfig').doc('community')),
            tx.get(voteRef),
          ]);
          if (!txVoteSnap.exists) return;
          const vote = txVoteSnap.data();
          if (vote.active !== true || vote.invalidated === true) return;

          const config = normalizeCommunityConfig(configSnap);
          const postRef = db.collection('DictionaryCommunityPosts').doc(vote.postId);
          const replyRef = vote.targetType === 'reply' ?
            postRef.collection('Replies').doc(vote.targetId) :
            null;
          const [postSnap, replySnap] = await Promise.all([
            tx.get(postRef),
            replyRef ? tx.get(replyRef) : Promise.resolve(null),
          ]);

          const post = postSnap.exists ? postSnap.data() : null;
          const isDefinition = vote.targetType === 'post' &&
            post &&
            post.kind === 'definition' &&
            Boolean(post.meaningId);

          let summarySnap = null;
          let entrySnap = null;
          let candidateSnaps = [];
          if (isDefinition) {
            const [sumS, entS, candQ] = await Promise.all([
              tx.get(db.collection('DictionaryCommunitySummary').doc(post.meaningId)),
              tx.get(db.collection('DictionaryEntries').doc(post.meaningId)),
              tx.get(db.collection('DictionaryCommunityPosts').where('meaningId', '==', post.meaningId)),
            ]);
            summarySnap = sumS;
            entrySnap = entS;
            candidateSnaps = candQ.docs || [];
          }

          tx.update(voteRef, {
            active: false,
            invalidated: true,
            invalidatedReason: reason,
            invalidatedByUid: actorUid,
            invalidatedAt: at,
            updatedAt: at,
          });
          tx.set(
              db
                  .collection('DictionaryMemberActivity')
                  .doc(targetUid)
                  .collection('Items')
                  .doc(`vote_${vote.targetType}_${vote.targetType === 'reply' ? `${vote.postId}_${vote.targetId}` : vote.postId}`),
              {active: false, invalidated: true, updatedAt: at},
              {merge: true},
          );

          if (vote.targetType === 'post' && postSnap.exists) {
            const nextCount = Math.max(0, Number(post.helpfulCount || 0) - 1);
            // Content lock stays permanently set even when votes are invalidated.
            const updatedPost = {...post, helpfulCount: nextCount, updatedAt: at};
            tx.update(postRef, {helpfulCount: nextCount, updatedAt: at});
            if (isDefinition) {
              affectedMeaningIds.add(post.meaningId);
              writeMeaningSummaryInTx(tx, db, {
                meaningId: post.meaningId,
                existingSummarySnap: summarySnap,
                entrySnap,
                candidateSnaps,
                pendingPostOverrides: new Map([[vote.postId, updatedPost]]),
                minPrimaryVotes: config.minPrimaryVotes,
                at,
              });
            }
          } else if (vote.targetType === 'reply' && replySnap?.exists) {
            const nextCount = Math.max(0, Number(replySnap.data()?.helpfulCount || 0) - 1);
            tx.update(replyRef, {helpfulCount: nextCount, updatedAt: at});
          }

          invalidatedCount += 1;
        });
      }

      if (invalidatedCount > 0) {
        await db.collection('DictionaryModerationEvents').doc().set({
          type: 'invalidate_contributor_votes',
          targetUid,
          reason,
          invalidatedCount,
          affectedMeaningIds: [...affectedMeaningIds],
          incomplete: hasMore,
          actorUid,
          at,
        });
      }

      return {
        uid: targetUid,
        invalidatedCount,
        incomplete: hasMore,
        affectedMeaningIds: [...affectedMeaningIds],
      };
    }

    throw new HttpsError('invalid-argument', `Unsupported moderation action "${action}".`);
  };
}

module.exports = {
  COMMUNITY_SCHEMA_VERSION,
  DEFAULT_MIN_PRIMARY_VOTES,
  selectPrimaryCandidate,
  writeMeaningSummaryInTx,
  normalizeCommunityConfig,
  dictionaryCommunityHandler,
  moderateDictionaryCommunityHandler,
};
