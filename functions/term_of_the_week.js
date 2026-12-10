/* eslint-disable require-jsdoc */
/* eslint max-len: ["error", { "code": 120, "ignoreUrls": true, "ignoreStrings": true, "ignoreTemplateLiterals": true, "ignoreComments": true }] */

'use strict';

const crypto = require('node:crypto');
const logger = require('firebase-functions/logger');
const {
  DEFAULT_APP_ORIGIN,
  buildUnsubscribeUrl,
  createUnsubscribeToken,
  verifyUnsubscribeToken,
} = require('./email_delivery');
const {
  PREFERENCES_COLLECTION,
  STALE_TOKEN_ERROR_CODES,
  TOKEN_PARENTS_COLLECTION,
  escapeHtml,
  normalizeEmail,
  renderAppDarkEmailShell,
  renderBrandHeaderHtml,
  resolveVerifiedRecipientAuth,
  toMillis,
} = require('./resource_notifications');

const TOTW_EDITIONS_COLLECTION = 'TermOfTheWeekEditions';
const TOTW_PUBLIC_COLLECTION = 'TermOfTheWeekPublic';
const TOTW_DELIVERIES_COLLECTION = 'TermOfTheWeekDeliveries';
const TOTW_DEVICES_SUBCOLLECTION = 'devices';
const TOTW_CATEGORIES_SUBCOLLECTION = 'categories';
const TOTW_CATEGORY_ID = 'termOfTheWeek';
const TOTW_UNSUBSCRIBE_PATH = '/notifications/unsubscribe-term-of-the-week';

const DEFAULT_LEASE_MS = 2 * 60 * 1000;
const DEFAULT_MAX_ATTEMPTS = 5;
const DEFAULT_RETRY_BACKOFF_MS = [
  5 * 60 * 1000,
  15 * 60 * 1000,
  60 * 60 * 1000,
  4 * 60 * 60 * 1000,
];
const DEFAULT_EDITION_TTL_MS = 7 * 24 * 60 * 60 * 1000;

function sha256Hex(input) {
  return crypto.createHash('sha256').update(String(input)).digest('hex');
}

// Deterministic delivery ID independent of consentVersion so toggling cannot
// generate a second job for the same edition, recipient, and channel.
function buildTermDeliveryId(editionId, uid, channel) {
  const e = String(editionId || '').trim();
  const u = String(uid || '').trim();
  const c = String(channel || '').trim().toLowerCase();
  if (!e || !u || (c !== 'email' && c !== 'push')) {
    throw new Error('editionId, uid, and valid channel (email|push) are required');
  }
  return sha256Hex(`${TOTW_CATEGORY_ID}|${e}|${u}|${c}`).slice(0, 40);
}

// Deterministic account-scoped opaque device key (stores no raw token).
function buildTermDeviceKey(uid, token) {
  const u = String(uid || '').trim();
  const t = String(token || '').trim();
  if (!u || !t) {
    throw new Error('uid and token are required to derive a device key');
  }
  return sha256Hex(`${u}|${t}`).slice(0, 40);
}

function normalizeTermCategoryPreferences(docData, fallbackUid = '') {
  if (!docData || typeof docData !== 'object') return null;
  if (docData.category && docData.category !== TOTW_CATEGORY_ID) return null;
  const uid =
    typeof docData.ownerUid === 'string' && docData.ownerUid.trim() ?
      docData.ownerUid.trim() :
      String(fallbackUid || '').trim();
  if (!uid) return null;

  const rawChannels =
    docData.channels && typeof docData.channels === 'object' ? docData.channels : {};
  const parseChannel = (raw) => {
    const map = raw && typeof raw === 'object' ? raw : {};
    const enabled = map.enabled === true;
    const enabledAtMs = enabled ? toMillis(map.enabledAt) : null;
    const consentVersion =
      typeof map.consentVersion === 'number' &&
      Number.isInteger(map.consentVersion) &&
      map.consentVersion >= 0 ?
        map.consentVersion :
        0;
    return {enabled, enabledAtMs, consentVersion};
  };

  return {
    schemaVersion: typeof docData.schemaVersion === 'number' ? docData.schemaVersion : 1,
    ownerUid: uid,
    category: TOTW_CATEGORY_ID,
    channels: {
      email: parseChannel(rawChannels.email),
      push: parseChannel(rawChannels.push),
    },
    updatedAtMs: toMillis(docData.updatedAt),
  };
}

function buildPublicProjection(edition, {publishedAtMs, expiresAtMs}) {
  const copy = edition.approvedCopy || {};
  const dict = edition.dictionary || {};
  const slug = String(dict.slug || dict.id || '').trim();
  const canonicalPath =
    typeof copy.canonicalPath === 'string' && copy.canonicalPath.trim().startsWith('/') ?
      copy.canonicalPath.trim() :
      `/Dictionary/${encodeURIComponent(slug)}`;

  const rawShareImagePath =
    typeof edition.shareImagePath === 'string' && edition.shareImagePath.trim() ?
      edition.shareImagePath.trim() :
      (typeof copy.shareImagePath === 'string' ? copy.shareImagePath.trim() : '');
  const shareImagePath =
    /^\/images\/term-of-the-week\/[A-Za-z0-9._-]+\.png$/.test(rawShareImagePath) ?
      rawShareImagePath :
      null;

  return {
    schemaVersion: 1,
    editionId: String(edition.editionId || '').trim(),
    dictionary: {
      id: String(dict.id || slug).trim(),
      slug,
      revision: Number(dict.revision || 1),
    },
    copyRevision: Number(edition.copyRevision || 1),
    term: String(copy.term || '').trim(),
    definition: String(copy.definition || '').trim(),
    alsoKnownAs:
      typeof copy.alsoKnownAs === 'string' && copy.alsoKnownAs.trim() ?
        copy.alsoKnownAs.trim() :
        null,
    noticeThis: String(copy.noticeThis || '').trim(),
    canonicalPath,
    shareCaption: String(copy.shareCaption || '').trim(),
    altText: String(copy.altText || '').trim(),
    ...(shareImagePath ? {shareImagePath} : {}),
    publishedAt: new Date(publishedAtMs),
    expiresAt: new Date(expiresAtMs),
  };
}

async function resolvePublishedDictionaryMeaning(db, slug) {
  const trimmedSlug = String(slug || '').trim();
  if (!trimmedSlug) return null;

  const entrySnap = await db.collection('DictionaryEntries').doc(trimmedSlug).get();
  if (entrySnap.exists) {
    const data = entrySnap.data() || {};
    if (data.status === 'published') {
      return {
        id: data.id || entrySnap.id,
        slug: data.slug || entrySnap.id,
        revision: typeof data.revision === 'number' ? data.revision : 1,
        status: 'published',
      };
    }
    return {
      id: data.id || entrySnap.id,
      slug: data.slug || entrySnap.id,
      revision: typeof data.revision === 'number' ? data.revision : 1,
      status: data.status || 'draft',
    };
  }

  const publicSnap = await db.collection('DictionaryPublic').doc(trimmedSlug).get();
  if (publicSnap.exists) {
    const data = publicSnap.data() || {};
    return {
      id: data.id || publicSnap.id,
      slug: data.slug || publicSnap.id,
      revision: typeof data.revision === 'number' ? data.revision : 1,
      status: data.status || 'published',
    };
  }

  return null;
}

// Validates that the referenced Dictionary meaning is published and still
// matches the reviewed revision, then atomically writes the whitelisted public
// projection and updates `TermOfTheWeekPublic/current`.
async function publishTermOfTheWeekEdition(db, editionId, {
  nowFn = Date.now,
  ttlMs = DEFAULT_EDITION_TTL_MS,
} = {}) {
  const trimmedId = String(editionId || '').trim();
  if (!trimmedId) {
    throw new Error('editionId is required');
  }

  const editionRef = db.collection(TOTW_EDITIONS_COLLECTION).doc(trimmedId);
  const editionSnap = await editionRef.get();
  if (!editionSnap.exists) {
    return {published: false, reason: 'edition_not_found'};
  }
  const edition = {editionId: trimmedId, ...(editionSnap.data() || {})};

  if (edition.state !== 'approved') {
    return {published: false, reason: `invalid_state:${edition.state || 'unknown'}`};
  }

  const copy = edition.approvedCopy;
  if (!copy || !copy.term || !copy.definition || !copy.noticeThis) {
    return {published: false, reason: 'missing_approved_copy'};
  }

  const dictSlug = String(edition.dictionary?.slug || edition.dictionary?.id || '').trim();
  const expectedRevision = Number(edition.dictionary?.revision || 0);
  const liveMeaning = await resolvePublishedDictionaryMeaning(db, dictSlug);
  if (!liveMeaning || liveMeaning.status !== 'published') {
    await editionRef.set({
      ...edition,
      state: 'held_unpublished_meaning',
      holdReason: 'Referenced Dictionary meaning is not published',
      updatedAt: new Date(nowFn()),
    }, {merge: true});
    return {published: false, reason: 'meaning_not_published'};
  }

  if (expectedRevision > 0 && liveMeaning.revision !== expectedRevision) {
    await editionRef.set({
      ...edition,
      state: 'held_revision_drift',
      holdReason: `Expected revision ${expectedRevision}, found ${liveMeaning.revision}`,
      updatedAt: new Date(nowFn()),
    }, {merge: true});
    return {
      published: false,
      reason: 'revision_drift',
      expectedRevision,
      actualRevision: liveMeaning.revision,
    };
  }

  const nowMs = nowFn();
  const publishedAtMs = nowMs;
  const expiresAtMs =
    toMillis(edition.expiresAt) !== null && toMillis(edition.expiresAt) > nowMs ?
      toMillis(edition.expiresAt) :
      nowMs + ttlMs;

  const publicDoc = buildPublicProjection(edition, {publishedAtMs, expiresAtMs});
  const publicRef = db.collection(TOTW_PUBLIC_COLLECTION).doc(trimmedId);
  const currentRef = db.collection(TOTW_PUBLIC_COLLECTION).doc('current');

  const commitPublish = async (tx) => {
    const currentPointer = {
      editionId: trimmedId,
      updatedAt: new Date(nowMs),
    };
    const nextEdition = {
      ...edition,
      state: 'published',
      publishedAt: new Date(publishedAtMs),
      expiresAt: new Date(expiresAtMs),
      holdReason: null,
      updatedAt: new Date(nowMs),
    };
    if (tx) {
      tx.set(publicRef, publicDoc);
      tx.set(currentRef, currentPointer);
      tx.set(editionRef, nextEdition);
    } else {
      await publicRef.set(publicDoc);
      await currentRef.set(currentPointer);
      await editionRef.set(nextEdition);
    }
  };

  if (typeof db.runTransaction === 'function') {
    await db.runTransaction(commitPublish);
  } else {
    await commitPublish(null);
  }

  return {
    published: true,
    editionId: trimmedId,
    publishedAtMs,
    expiresAtMs,
    publicDoc,
  };
}

// Applies a copy correction to an already-published edition without creating a
// new edition identity or re-sending accepted deliveries.
async function updatePublishedEditionCopy(db, editionId, copyPatch, {nowFn = Date.now} = {}) {
  const trimmedId = String(editionId || '').trim();
  const editionRef = db.collection(TOTW_EDITIONS_COLLECTION).doc(trimmedId);
  const publicRef = db.collection(TOTW_PUBLIC_COLLECTION).doc(trimmedId);
  const nowMs = nowFn();

  const applyCorrection = async (tx) => {
    const editionSnap = tx ? await tx.get(editionRef) : await editionRef.get();
    if (!editionSnap.exists) {
      return {updated: false, reason: 'edition_not_found'};
    }
    const edition = editionSnap.data() || {};
    if (edition.state !== 'published') {
      return {updated: false, reason: 'not_published'};
    }
    const nextCopyRevision = Number(edition.copyRevision || 1) + 1;
    const nextApprovedCopy = {
      ...(edition.approvedCopy || {}),
      ...(copyPatch || {}),
    };
    const publishedAtMs = toMillis(edition.publishedAt) || nowMs;
    const expiresAtMs = toMillis(edition.expiresAt) || (publishedAtMs + DEFAULT_EDITION_TTL_MS);
    const nextEdition = {
      ...edition,
      editionId: trimmedId,
      copyRevision: nextCopyRevision,
      approvedCopy: nextApprovedCopy,
      updatedAt: new Date(nowMs),
    };
    const nextPublic = buildPublicProjection(nextEdition, {publishedAtMs, expiresAtMs});
    if (tx) {
      tx.set(editionRef, nextEdition);
      tx.set(publicRef, nextPublic);
    } else {
      await editionRef.set(nextEdition);
      await publicRef.set(nextPublic);
    }
    return {updated: true, editionId: trimmedId, copyRevision: nextCopyRevision};
  };

  return typeof db.runTransaction === 'function' ?
    db.runTransaction(applyCorrection) :
    applyCorrection(null);
}

// Withdraws an edition atomically so `current` no longer points to it and any
// unsent deliveries are stopped.
async function withdrawTermOfTheWeekEdition(db, editionId, {nowFn = Date.now} = {}) {
  const trimmedId = String(editionId || '').trim();
  const editionRef = db.collection(TOTW_EDITIONS_COLLECTION).doc(trimmedId);
  const currentRef = db.collection(TOTW_PUBLIC_COLLECTION).doc('current');
  const nowMs = nowFn();

  const applyWithdraw = async (tx) => {
    const editionSnap = tx ? await tx.get(editionRef) : await editionRef.get();
    const currentSnap = tx ? await tx.get(currentRef) : await currentRef.get();
    if (!editionSnap.exists) {
      return {withdrawn: false, reason: 'edition_not_found'};
    }
    const nextEdition = {
      ...(editionSnap.data() || {}),
      state: 'withdrawn',
      withdrawnAt: new Date(nowMs),
      updatedAt: new Date(nowMs),
    };
    if (tx) {
      tx.set(editionRef, nextEdition);
      if (currentSnap.exists && currentSnap.data()?.editionId === trimmedId) {
        tx.set(currentRef, {editionId: null, updatedAt: new Date(nowMs)});
      }
    } else {
      await editionRef.set(nextEdition);
      if (currentSnap.exists && currentSnap.data()?.editionId === trimmedId) {
        await currentRef.set({editionId: null, updatedAt: new Date(nowMs)});
      }
    }
    return {withdrawn: true, editionId: trimmedId};
  };

  return typeof db.runTransaction === 'function' ?
    db.runTransaction(applyWithdraw) :
    applyWithdraw(null);
}

function formatTermOfTheWeekEmail({edition, unsubscribeUrl, appOrigin}) {
  const copy = edition.approvedCopy || {};
  const term = String(copy.term || '').trim();
  const alsoKnownAs =
    typeof copy.alsoKnownAs === 'string' && copy.alsoKnownAs.trim() ?
      copy.alsoKnownAs.trim() :
      '';
  const definition = String(copy.definition || '').trim();
  const noticeThis = String(copy.noticeThis || '').trim();
  const emailIntro =
    String(copy.emailIntro || '').trim() ||
    `Explore what ${term} means, then notice how it shows up in everyday work with horses.`;
  const subject =
    String(copy.emailSubject || '').trim() || `This week’s term: ${term}`;
  const origin = String(appOrigin || DEFAULT_APP_ORIGIN).replace(/\/+$/, '');
  const slug = String(edition.dictionary?.slug || edition.dictionary?.id || '').trim();
  const canonicalPath =
    typeof copy.canonicalPath === 'string' && copy.canonicalPath.trim().startsWith('/') ?
      copy.canonicalPath.trim() :
      `/Dictionary/${encodeURIComponent(slug)}`;
  const exploreUrl = `${origin}${canonicalPath}`;

  const textLines = [
    `TERM OF THE WEEK: ${term}`,
    ...(alsoKnownAs ? [`Also known as ${alsoKnownAs}`] : []),
    '',
    emailIntro,
    '',
    definition,
    '',
    'Notice this:',
    noticeThis,
    '',
    `Explore the term: ${exploreUrl}`,
    '',
    '---',
    'You’re receiving this because you chose Term of the Week emails.',
    `Unsubscribe from Term of the Week emails: ${unsubscribeUrl}`,
    `Manage notification settings: ${origin}/Profile/Settings`,
  ];

  const cardHtml = [
    '<table role="presentation" cellpadding="0" cellspacing="0" border="0" width="100%" style="background-color:#203B42;border:1px solid #425A60;border-radius:12px;overflow:hidden;">',
    '<tr><td style="padding:22px 20px;">',
    ...(alsoKnownAs ?
      [
        `<div style="margin:0 0 10px;font-size:13px;font-style:italic;color:#B7C1C3;">Also known as ${escapeHtml(alsoKnownAs)}</div>`,
      ] :
      []),
    `<p style="margin:0 0 18px;font-size:15px;line-height:1.6;color:#F0F2EE;">${escapeHtml(definition)}</p>`,
    '<div style="border-top:1px solid #355057;margin:0 0 16px;height:1px;"></div>',
    '<div style="font-size:11px;font-weight:700;letter-spacing:1.2px;text-transform:uppercase;color:#E4B66E;margin:0 0 6px;">Notice this</div>',
    `<p style="margin:0 0 20px;font-size:14px;line-height:1.55;color:#D3DCDE;">${escapeHtml(noticeThis)}</p>`,
    `<a href="${escapeHtml(exploreUrl)}" style="display:inline-block;padding:12px 22px;background-color:#F29A81;color:#14272D;font-size:14px;font-weight:700;text-decoration:none;border-radius:8px;">Explore the term &rarr;</a>`,
    '</td></tr>',
    '</table>',
  ].join('');

  const html = renderAppDarkEmailShell({
    preheader: noticeThis,
    eyebrow: 'TERM OF THE WEEK',
    heading: term,
    introHtml: escapeHtml(emailIntro),
    contentHtml: cardHtml,
    footerReason: 'You’re receiving this because you chose Term of the Week emails.',
    footerSecondaryNote: '',
    unsubscribeLinkLabel: 'Unsubscribe from Term of the Week emails',
    unsubscribeUrl,
    appOrigin: origin,
  });

  return {
    subject,
    text: textLines.join('\n'),
    html,
    unsubscribeUrl,
  };
}

function formatTermOfTheWeekPush({edition, appOrigin}) {
  const copy = edition.approvedCopy || {};
  const term = String(copy.term || '').trim();
  const slug = String(edition.dictionary?.slug || edition.dictionary?.id || '').trim();
  const canonicalPath =
    typeof copy.canonicalPath === 'string' && copy.canonicalPath.trim().startsWith('/') ?
      copy.canonicalPath.trim() :
      `/Dictionary/${encodeURIComponent(slug)}`;
  const origin = String(appOrigin || DEFAULT_APP_ORIGIN).replace(/\/+$/, '');
  const title =
    String(copy.pushTitle || '').trim() || `Term of the Week: ${term}`;
  const body =
    String(copy.pushBody || '').trim() || String(copy.noticeThis || '').trim();

  return {
    title,
    body,
    data: {
      type: 'term_of_the_week',
      editionId: String(edition.editionId || '').trim(),
      slug,
      route: canonicalPath,
    },
    webpush: {
      notification: {
        title,
        body,
        icon: '/icons/Icon-192.png',
      },
      fcmOptions: {
        link: `${origin}${canonicalPath}`,
      },
    },
  };
}

async function isAccountDeletingOrDeleted(db, uid) {
  const snap = await db.collection('DeletionJobs').doc(uid).get();
  if (!snap.exists) return false;
  const status = String(snap.data()?.status || '').trim().toLowerCase();
  return status === 'in_progress' || status === 'completed';
}

async function loadTermSubscriberDocs(db) {
  if (typeof db.collectionGroup === 'function') {
    const snap = await db
        .collectionGroup(TOTW_CATEGORIES_SUBCOLLECTION)
        .where('category', '==', TOTW_CATEGORY_ID)
        .get();
    return snap.docs;
  }

  // Fallback for lightweight unit-test Firestore mocks without collectionGroup.
  const out = [];
  if (typeof db._listCategoryDocs === 'function') {
    return db._listCategoryDocs(TOTW_CATEGORIES_SUBCOLLECTION, TOTW_CATEGORY_ID);
  }
  const prefsSnap = await db.collection(PREFERENCES_COLLECTION).get();
  for (const parentDoc of prefsSnap.docs) {
    const catRef = parentDoc.ref
        .collection(TOTW_CATEGORIES_SUBCOLLECTION)
        .doc(TOTW_CATEGORY_ID);
    const catSnap = await catRef.get();
    if (catSnap.exists) {
      out.push(catSnap);
    }
  }
  return out;
}

async function loadActiveRegistrationsByDeviceKey(db, uid, verifiedEmail) {
  const normalized = normalizeEmail(verifiedEmail);
  const byKey = new Map();
  if (!normalized) return byKey;

  const tokensCol = db
      .collection(TOKEN_PARENTS_COLLECTION)
      .doc(normalized)
      .collection('tokens');
  const snap = await tokensCol.get();
  for (const doc of snap.docs) {
    const data = doc.data() || {};
    const token =
      typeof data.token === 'string' && data.token.trim() ? data.token.trim() : doc.id;
    if (!token) continue;
    // If registration is explicitly bound to another UID (e.g. account switch),
    // treat it as ineligible for this recipient.
    const registeredUid = typeof data.uid === 'string' ? data.uid.trim() : '';
    if (registeredUid && registeredUid !== uid) continue;
    const deviceKey = buildTermDeviceKey(uid, token);
    byKey.set(deviceKey, {
      deviceKey,
      token,
      docRef: doc.ref,
      platform: typeof data.platform === 'string' ? data.platform : 'unknown',
    });
  }
  return byKey;
}

async function claimDeliveryLease(db, deliveryRef, {
  editionId,
  uid,
  channel,
  consentVersion,
  consentEnabledAtMs,
  copyRevision,
  expiresAtMs,
  workerId,
  leaseMs,
  maxAttempts,
  nowMs,
}) {
  const leaseToken = crypto.randomUUID();

  const runClaim = async (tx) => {
    const snap = tx ? await tx.get(deliveryRef) : await deliveryRef.get();
    const existing = snap.exists ? snap.data() || {} : null;

    if (existing) {
      const terminal = new Set(['accepted', 'permanent_failure', 'suppressed', 'expired']);
      if (terminal.has(existing.status)) {
        return {claimed: false, reason: existing.status, doc: existing};
      }
      if (nowMs >= (toMillis(existing.expiresAt) || expiresAtMs)) {
        const expiredDoc = {
          ...existing,
          status: 'expired',
          leaseOwner: null,
          leaseToken: null,
          leaseUntil: null,
          updatedAt: new Date(nowMs),
        };
        if (tx) tx.set(deliveryRef, expiredDoc);
        else await deliveryRef.set(expiredDoc);
        return {claimed: false, reason: 'expired', doc: expiredDoc};
      }

      // Active lease held by another worker?
      const existingLeaseUntil = toMillis(existing.leaseUntil) || 0;
      if (existing.status === 'in_flight' && existingLeaseUntil > nowMs) {
        return {claimed: false, reason: 'leased_by_other', doc: existing};
      }

      // Not yet due for retry?
      const nextAttemptAtMs = toMillis(existing.nextAttemptAt);
      if (
        existing.status === 'retryable_failure' &&
        nextAttemptAtMs !== null &&
        nextAttemptAtMs > nowMs
      ) {
        return {claimed: false, reason: 'backoff_not_due', doc: existing};
      }

      const prevAttempts = Number(existing.attempts || 0);
      if (prevAttempts >= maxAttempts) {
        const failedDoc = {
          ...existing,
          status: 'expired',
          lastError: existing.lastError || 'max_attempts_exceeded',
          leaseOwner: null,
          leaseToken: null,
          leaseUntil: null,
          updatedAt: new Date(nowMs),
        };
        if (tx) tx.set(deliveryRef, failedDoc);
        else await deliveryRef.set(failedDoc);
        return {claimed: false, reason: 'max_attempts_exceeded', doc: failedDoc};
      }

      const nextDoc = {
        ...existing,
        status: 'in_flight',
        attempts: prevAttempts + 1,
        leaseOwner: workerId,
        leaseToken,
        leaseUntil: new Date(nowMs + leaseMs),
        updatedAt: new Date(nowMs),
      };
      if (tx) tx.set(deliveryRef, nextDoc);
      else await deliveryRef.set(nextDoc);
      return {claimed: true, isNew: false, leaseToken, doc: nextDoc};
    }

    const deliveryId = deliveryRef.id;
    const newDoc = {
      schemaVersion: 1,
      category: TOTW_CATEGORY_ID,
      editionId,
      uid,
      channel,
      consentVersion,
      consentEnabledAt: new Date(consentEnabledAtMs),
      copyRevision,
      status: 'in_flight',
      attempts: 1,
      nextAttemptAt: null,
      leaseOwner: workerId,
      leaseToken,
      leaseUntil: new Date(nowMs + leaseMs),
      providerIdempotencyKey: `totw-${deliveryId}`,
      providerMessageId: null,
      acceptedAt: null,
      expiresAt: new Date(expiresAtMs),
      devicesSnapshotted: false,
      createdAt: new Date(nowMs),
      updatedAt: new Date(nowMs),
    };
    if (tx) tx.set(deliveryRef, newDoc);
    else await deliveryRef.set(newDoc);
    return {claimed: true, isNew: true, leaseToken, doc: newDoc};
  };

  return typeof db.runTransaction === 'function' ?
    db.runTransaction(runClaim) :
    runClaim(null);
}

// Writes delivery outcome ONLY if the fencing `leaseToken` still matches, so a
// stale worker resuming after lease expiry cannot overwrite a newer claim.
async function finalizeFencedDelivery(db, deliveryRef, leaseToken, patch, nowMs) {
  const apply = async (tx) => {
    const snap = tx ? await tx.get(deliveryRef) : await deliveryRef.get();
    if (!snap.exists) return {written: false, reason: 'missing'};
    const current = snap.data() || {};
    if (current.leaseToken !== leaseToken) {
      return {written: false, reason: 'fenced_out'};
    }
    const next = {
      ...current,
      ...patch,
      leaseOwner: null,
      leaseToken: null,
      leaseUntil: null,
      updatedAt: new Date(nowMs),
    };
    if (tx) tx.set(deliveryRef, next);
    else await deliveryRef.set(next);
    return {written: true, doc: next};
  };

  return typeof db.runTransaction === 'function' ?
    db.runTransaction(apply) :
    apply(null);
}

async function expireRemainingJobsForEdition(db, editionId, nowMs) {
  const snap = await db
      .collection(TOTW_DELIVERIES_COLLECTION)
      .where('editionId', '==', editionId)
      .get();
  let expired = 0;
  for (const doc of snap.docs) {
    const data = doc.data() || {};
    if (
      data.status === 'pending' ||
      data.status === 'retryable_failure' ||
      data.status === 'in_flight'
    ) {
      await doc.ref.set({
        ...data,
        status: 'expired',
        leaseOwner: null,
        leaseToken: null,
        leaseUntil: null,
        updatedAt: new Date(nowMs),
      });
      expired += 1;
    }
  }
  return expired;
}

// Dedicated Term of the Week durable dispatcher/retry worker.
// Safe no-op whenever no active published edition exists.
async function dispatchTermOfTheWeek(db, {
  auth = null,
  messaging = null,
  sendEmail = null,
  unsubscribeSecret = '',
  appOrigin = DEFAULT_APP_ORIGIN,
  nowFn = Date.now,
  workerId = `worker-${crypto.randomUUID().slice(0, 8)}`,
  leaseMs = DEFAULT_LEASE_MS,
  maxAttempts = DEFAULT_MAX_ATTEMPTS,
  retryBackoffMs = DEFAULT_RETRY_BACKOFF_MS,
} = {}) {
  const nowMs = nowFn();
  const stats = {
    status: 'ok',
    editionId: null,
    emailsAccepted: 0,
    pushesAccepted: 0,
    pushTargetsAccepted: 0,
    retryableFailures: 0,
    suppressed: 0,
    expired: 0,
    skipped: 0,
  };

  const currentSnap = await db.collection(TOTW_PUBLIC_COLLECTION).doc('current').get();
  const editionId = currentSnap.exists ?
    String(currentSnap.data()?.editionId || '').trim() :
    '';
  if (!editionId) {
    return {...stats, status: 'no_active_edition'};
  }
  stats.editionId = editionId;

  const editionSnap = await db.collection(TOTW_EDITIONS_COLLECTION).doc(editionId).get();
  if (!editionSnap.exists) {
    return {...stats, status: 'edition_not_found'};
  }
  const edition = {editionId, ...(editionSnap.data() || {})};
  const publishedAtMs = toMillis(edition.publishedAt);
  const expiresAtMs = toMillis(edition.expiresAt);

  if (
    edition.state !== 'published' ||
    publishedAtMs === null ||
    expiresAtMs === null ||
    nowMs >= expiresAtMs
  ) {
    stats.expired = await expireRemainingJobsForEdition(db, editionId, nowMs);
    return {
      ...stats,
      status: edition.state === 'withdrawn' ? 'withdrawn' : 'expired',
    };
  }

  // Collect candidate (uid, channel) pairs from both active category preferences
  // and any existing unfinished jobs for this edition (for retry/lease recovery).
  const subscriberDocs = await loadTermSubscriberDocs(db);
  const prefsByUid = new Map();
  for (const doc of subscriberDocs) {
    const parentUid = doc.ref?.parent?.parent?.id || '';
    const parsed = normalizeTermCategoryPreferences(doc.data(), parentUid);
    if (parsed) {
      prefsByUid.set(parsed.ownerUid, parsed);
    }
  }

  const candidatePairs = new Map();
  for (const [uid, prefs] of prefsByUid.entries()) {
    for (const channel of ['email', 'push']) {
      const ch = prefs.channels[channel];
      if (ch.enabled && ch.enabledAtMs !== null && ch.enabledAtMs <= publishedAtMs) {
        candidatePairs.set(`${uid}|${channel}`, {uid, channel, prefs});
      }
    }
  }

  const existingJobsSnap = await db
      .collection(TOTW_DELIVERIES_COLLECTION)
      .where('editionId', '==', editionId)
      .get();
  for (const jobDoc of existingJobsSnap.docs) {
    const job = jobDoc.data() || {};
    if (
      job.status === 'pending' ||
      job.status === 'retryable_failure' ||
      job.status === 'in_flight'
    ) {
      const key = `${job.uid}|${job.channel}`;
      if (!candidatePairs.has(key)) {
        candidatePairs.set(key, {
          uid: job.uid,
          channel: job.channel,
          prefs: prefsByUid.get(job.uid) || null,
        });
      }
    }
  }

  const nextBackoffFor = (attempts) => {
    const idx = Math.min(Math.max(0, attempts - 1), retryBackoffMs.length - 1);
    return retryBackoffMs[idx] || 5 * 60 * 1000;
  };

  for (const {uid, channel} of candidatePairs.values()) {
    const deliveryId = buildTermDeliveryId(editionId, uid, channel);
    const deliveryRef = db.collection(TOTW_DELIVERIES_COLLECTION).doc(deliveryId);

    try {
      // Live re-read of preferences before creating/claiming work.
      const catSnap = await db
          .collection(PREFERENCES_COLLECTION)
          .doc(uid)
          .collection(TOTW_CATEGORIES_SUBCOLLECTION)
          .doc(TOTW_CATEGORY_ID)
          .get();
      const livePrefs = catSnap.exists ?
        normalizeTermCategoryPreferences(catSnap.data(), uid) :
        null;
      const liveChannel = livePrefs ? livePrefs.channels[channel] : null;
      const deleting = await isAccountDeletingOrDeleted(db, uid);

      const preClaimExistingSnap = await deliveryRef.get();
      const preClaimExisting = preClaimExistingSnap.exists ?
        preClaimExistingSnap.data() || null :
        null;

      // If no job exists yet and user is ineligible, skip without creating noise.
      if (!preClaimExisting) {
        if (
          deleting ||
          !liveChannel ||
          !liveChannel.enabled ||
          liveChannel.enabledAtMs === null ||
          liveChannel.enabledAtMs > publishedAtMs
        ) {
          stats.skipped += 1;
          continue;
        }
      }

      const claim = await claimDeliveryLease(db, deliveryRef, {
        editionId,
        uid,
        channel,
        consentVersion: liveChannel ? liveChannel.consentVersion : 0,
        consentEnabledAtMs: liveChannel?.enabledAtMs ?? publishedAtMs,
        copyRevision: Number(edition.copyRevision || 1),
        expiresAtMs,
        workerId,
        leaseMs,
        maxAttempts,
        nowMs: nowFn(),
      });

      if (!claim.claimed) {
        if (claim.reason === 'expired' || claim.reason === 'max_attempts_exceeded') {
          stats.expired += 1;
        } else {
          stats.skipped += 1;
        }
        continue;
      }

      const job = claim.doc;
      const leaseToken = claim.leaseToken;

      // Re-verify active edition, active account, consent version, and timing
      // right before contacting any external provider.
      const freshEditionSnap = await db
          .collection(TOTW_EDITIONS_COLLECTION)
          .doc(editionId)
          .get();
      const freshEdition = freshEditionSnap.exists ? freshEditionSnap.data() || {} : null;
      const editionStillActive =
        Boolean(freshEdition) &&
        freshEdition.state === 'published' &&
        nowFn() < (toMillis(freshEdition.expiresAt) || expiresAtMs);

      if (!editionStillActive) {
        await finalizeFencedDelivery(
            db,
            deliveryRef,
            leaseToken,
            {status: freshEdition?.state === 'withdrawn' ? 'suppressed' : 'expired'},
            nowFn(),
        );
        if (freshEdition?.state === 'withdrawn') stats.suppressed += 1;
        else stats.expired += 1;
        continue;
      }

      const consentStillValid =
        !deleting &&
        Boolean(liveChannel) &&
        liveChannel.enabled === true &&
        liveChannel.consentVersion === job.consentVersion &&
        liveChannel.enabledAtMs !== null &&
        liveChannel.enabledAtMs <= publishedAtMs;

      if (!consentStillValid) {
        await finalizeFencedDelivery(
            db,
            deliveryRef,
            leaseToken,
            {status: 'suppressed', lastError: 'consent_or_account_changed'},
            nowFn(),
        );
        stats.suppressed += 1;
        continue;
      }

      const authUser = await resolveVerifiedRecipientAuth(auth, uid, '');
      if (!authUser || !authUser.email) {
        await finalizeFencedDelivery(
            db,
            deliveryRef,
            leaseToken,
            {status: 'suppressed', lastError: 'unverified_or_missing_account'},
            nowFn(),
        );
        stats.suppressed += 1;
        continue;
      }

      if (channel === 'email') {
        // Freeze email payload on first attempt so copy corrections never
        // mutate an ambiguous in-flight retry.
        let frozenEmail = job.frozenEmailPayload || null;
        if (!frozenEmail) {
          const token = createUnsubscribeToken(
              {
                uid,
                scope: TOTW_CATEGORY_ID,
                channel: 'email',
                version: job.consentVersion,
                nowFn,
              },
              {secret: unsubscribeSecret},
          );
          const unsubscribeUrl = buildUnsubscribeUrl(token, {
            appOrigin,
            path: TOTW_UNSUBSCRIBE_PATH,
          });
          frozenEmail = formatTermOfTheWeekEmail({
            edition,
            unsubscribeUrl,
            appOrigin,
          });
          await deliveryRef.set({frozenEmailPayload: frozenEmail}, {merge: true});
        }

        if (typeof sendEmail !== 'function') {
          await finalizeFencedDelivery(
              db,
              deliveryRef,
              leaseToken,
              {
                status: 'retryable_failure',
                lastError: 'email_sender_unavailable',
                nextAttemptAt: new Date(nowFn() + nextBackoffFor(job.attempts)),
              },
              nowFn(),
          );
          stats.retryableFailures += 1;
          continue;
        }

        try {
          const res = await sendEmail(authUser.email, {
            ...frozenEmail,
            idempotencyKey: job.providerIdempotencyKey,
          });
          if (res && res.sent) {
            const finalized = await finalizeFencedDelivery(
                db,
                deliveryRef,
                leaseToken,
                {
                  status: 'accepted',
                  providerMessageId: res.id || null,
                  acceptedAt: new Date(nowFn()),
                  lastError: null,
                  nextAttemptAt: null,
                },
                nowFn(),
            );
            if (finalized.written) {
              stats.emailsAccepted += 1;
            }
          } else {
            const retryAtMs = nowFn() + nextBackoffFor(job.attempts);
            const pastExpiry = retryAtMs >= expiresAtMs || job.attempts >= maxAttempts;
            await finalizeFencedDelivery(
                db,
                deliveryRef,
                leaseToken,
                {
                  status: pastExpiry ? 'expired' : 'retryable_failure',
                  lastError: res?.reason || 'email_not_sent',
                  nextAttemptAt: pastExpiry ? null : new Date(retryAtMs),
                },
                nowFn(),
            );
            if (pastExpiry) stats.expired += 1;
            else stats.retryableFailures += 1;
          }
        } catch (err) {
          const retryAtMs = nowFn() + nextBackoffFor(job.attempts);
          const pastExpiry = retryAtMs >= expiresAtMs || job.attempts >= maxAttempts;
          await finalizeFencedDelivery(
              db,
              deliveryRef,
              leaseToken,
              {
                status: pastExpiry ? 'expired' : 'retryable_failure',
                lastError: err?.message || String(err),
                nextAttemptAt: pastExpiry ? null : new Date(retryAtMs),
              },
              nowFn(),
          );
          if (pastExpiry) stats.expired += 1;
          else stats.retryableFailures += 1;
        }
        continue;
      }

      // Push channel: snapshot eligible registrations once at creation (as
      // opaque device keys, zero raw tokens stored in delivery docs), then send
      // and retry ONLY unfinished snapshotted devices.
      const devicesCol = deliveryRef.collection(TOTW_DEVICES_SUBCOLLECTION);
      const activeByKey = await loadActiveRegistrationsByDeviceKey(
          db,
          uid,
          authUser.email,
      );

      if (!job.devicesSnapshotted) {
        if (activeByKey.size === 0) {
          await finalizeFencedDelivery(
              db,
              deliveryRef,
              leaseToken,
              {
                status: 'suppressed',
                devicesSnapshotted: true,
                lastError: 'no_registered_devices',
              },
              nowFn(),
          );
          stats.suppressed += 1;
          continue;
        }
        for (const reg of activeByKey.values()) {
          await devicesCol.doc(reg.deviceKey).set({
            deviceKey: reg.deviceKey,
            platform: reg.platform,
            status: 'pending',
            attempts: 0,
            providerMessageId: null,
            acceptedAt: null,
            lastError: null,
            updatedAt: new Date(nowFn()),
          });
        }
        await deliveryRef.set({devicesSnapshotted: true}, {merge: true});
      }

      const deviceSnaps = await devicesCol.get();
      const targetsToSend = [];
      let allResolved = true;

      for (const devDoc of deviceSnaps.docs) {
        const dev = devDoc.data() || {};
        if (dev.status === 'accepted' || dev.status === 'suppressed') {
          continue;
        }
        const liveReg = activeByKey.get(dev.deviceKey || devDoc.id);
        if (!liveReg) {
          // Device token was removed, rotated, or switched to another account.
          await devDoc.ref.set({
            ...dev,
            status: 'suppressed',
            lastError: 'registration_inactive_or_rotated',
            updatedAt: new Date(nowFn()),
          });
          continue;
        }
        targetsToSend.push({devDoc, dev, liveReg});
      }

      if (targetsToSend.length === 0) {
        const anyAccepted = deviceSnaps.docs.some((d) => d.data()?.status === 'accepted');
        const finalized = await finalizeFencedDelivery(
            db,
            deliveryRef,
            leaseToken,
            {
              status: anyAccepted ? 'accepted' : 'suppressed',
              acceptedAt: anyAccepted ? new Date(nowFn()) : null,
              nextAttemptAt: null,
            },
            nowFn(),
        );
        if (finalized.written) {
          if (anyAccepted) stats.pushesAccepted += 1;
          else stats.suppressed += 1;
        }
        continue;
      }

      if (!messaging || typeof messaging.sendEachForMulticast !== 'function') {
        const retryAtMs = nowFn() + nextBackoffFor(job.attempts);
        await finalizeFencedDelivery(
            db,
            deliveryRef,
            leaseToken,
            {
              status: 'retryable_failure',
              lastError: 'messaging_unavailable',
              nextAttemptAt: new Date(retryAtMs),
            },
            nowFn(),
        );
        stats.retryableFailures += 1;
        continue;
      }

      const pushPayload = formatTermOfTheWeekPush({edition, appOrigin});
      let retryableTargetCount = 0;
      let newlyAcceptedCount = 0;

      try {
        const response = await messaging.sendEachForMulticast({
          tokens: targetsToSend.map((t) => t.liveReg.token),
          notification: {
            title: pushPayload.title,
            body: pushPayload.body,
          },
          data: pushPayload.data,
          webpush: pushPayload.webpush,
        });
        const responses = Array.isArray(response?.responses) ? response.responses : [];
        for (let i = 0; i < targetsToSend.length; i += 1) {
          const {devDoc, dev, liveReg} = targetsToSend[i];
          const r = responses[i];
          const nextAttempts = Number(dev.attempts || 0) + 1;
          if (r && r.success) {
            newlyAcceptedCount += 1;
            await devDoc.ref.set({
              ...dev,
              status: 'accepted',
              attempts: nextAttempts,
              providerMessageId: r.messageId || null,
              acceptedAt: new Date(nowFn()),
              lastError: null,
              updatedAt: new Date(nowFn()),
            });
          } else {
            const errCode = r?.error?.code || 'messaging/send-error';
            if (STALE_TOKEN_ERROR_CODES.has(errCode)) {
              try {
                await liveReg.docRef.delete();
              } catch (_) {
                // Best-effort stale token cleanup.
              }
              await devDoc.ref.set({
                ...dev,
                status: 'suppressed',
                attempts: nextAttempts,
                lastError: errCode,
                updatedAt: new Date(nowFn()),
              });
            } else {
              retryableTargetCount += 1;
              allResolved = false;
              await devDoc.ref.set({
                ...dev,
                status: 'retryable_failure',
                attempts: nextAttempts,
                lastError: errCode,
                updatedAt: new Date(nowFn()),
              });
            }
          }
        }
      } catch (err) {
        retryableTargetCount = targetsToSend.length;
        allResolved = false;
        for (const {devDoc, dev} of targetsToSend) {
          await devDoc.ref.set({
            ...dev,
            status: 'retryable_failure',
            attempts: Number(dev.attempts || 0) + 1,
            lastError: err?.message || 'messaging_throw',
            updatedAt: new Date(nowFn()),
          });
        }
      }

      stats.pushTargetsAccepted += newlyAcceptedCount;

      if (allResolved && retryableTargetCount === 0) {
        const latestDevs = await devicesCol.get();
        const anyAccepted = latestDevs.docs.some((d) => d.data()?.status === 'accepted');
        const finalized = await finalizeFencedDelivery(
            db,
            deliveryRef,
            leaseToken,
            {
              status: anyAccepted ? 'accepted' : 'suppressed',
              acceptedAt: anyAccepted ? new Date(nowFn()) : null,
              lastError: null,
              nextAttemptAt: null,
            },
            nowFn(),
        );
        if (finalized.written) {
          if (anyAccepted) stats.pushesAccepted += 1;
          else stats.suppressed += 1;
        }
      } else {
        const retryAtMs = nowFn() + nextBackoffFor(job.attempts);
        const pastExpiry = retryAtMs >= expiresAtMs || job.attempts >= maxAttempts;
        await finalizeFencedDelivery(
            db,
            deliveryRef,
            leaseToken,
            {
              status: pastExpiry ? 'expired' : 'retryable_failure',
              lastError: `${retryableTargetCount}_targets_retryable`,
              nextAttemptAt: pastExpiry ? null : new Date(retryAtMs),
            },
            nowFn(),
        );
        if (pastExpiry) stats.expired += 1;
        else stats.retryableFailures += 1;
      }
    } catch (err) {
      stats.retryableFailures += 1;
      logger.error('Unexpected error dispatching Term of the Week recipient', {
        editionId,
        uid,
        channel,
        error: err?.message || String(err),
      });
    }
  }

  return stats;
}

// Scoped one-click/GET unsubscribe endpoint strictly for Term of the Week
// emails. Disables ONLY `channels.email` on
// `NotificationPreferences/{uid}/categories/termOfTheWeek`, preserving push,
// Resource alerts, registered devices, and account emails.
function unsubscribeTermOfTheWeekHandler(db, {
  unsubscribeSecret = '',
  appOrigin = DEFAULT_APP_ORIGIN,
  nowFn = Date.now,
} = {}) {
  return async (req, res) => {
    const token =
      (req.query && typeof req.query.token === 'string' && req.query.token) ||
      (req.body && typeof req.body.token === 'string' && req.body.token) ||
      '';
    const verified = verifyUnsubscribeToken(token, {
      secret: unsubscribeSecret,
      nowFn,
      expectedScope: TOTW_CATEGORY_ID,
      expectedChannel: 'email',
    });
    const origin = String(appOrigin || DEFAULT_APP_ORIGIN).replace(/\/+$/, '');
    const brandBar =
      `<div style="padding:16px 24px;background-color:#1B3239;border-bottom:2px solid #E4B66E;">${renderBrandHeaderHtml(origin)}</div>`;

    if (!verified.valid) {
      res.status(400).send(
          '<!DOCTYPE html><html><body style="margin:0;padding:32px 16px;background:#0F1F24;color:#F0F2EE;font-family:-apple-system,BlinkMacSystemFont,\'Segoe UI\',Roboto,sans-serif;">' +
          '<div style="max-width:540px;margin:0 auto;background:#14272D;border:1px solid #355057;border-radius:14px;overflow:hidden;">' +
          brandBar +
          '<div style="padding:24px;">' +
          '<h2 style="margin:0 0 10px;color:#F0F2EE;">Invalid or expired unsubscribe link</h2>' +
          '<p style="margin:0;color:#B7C1C3;line-height:1.5;">Open <strong style="color:#F0F2EE;">Settings &rarr; Notifications</strong> in Horse &amp; Rider\'s Companion to update your Term of the Week preferences.</p>' +
          '</div></div></body></html>',
      );
      return;
    }

    const catRef = db
        .collection(PREFERENCES_COLLECTION)
        .doc(verified.uid)
        .collection(TOTW_CATEGORIES_SUBCOLLECTION)
        .doc(TOTW_CATEGORY_ID);

    const nowMs = nowFn();
    const applyUnsubscribe = async (tx) => {
      const snap = tx ? await tx.get(catRef) : await catRef.get();
      if (!snap.exists) {
        // Missing category doc or deleted account: idempotent confirmation
        // without creating a subscription document.
        return {changed: false, existed: false};
      }
      const existing = snap.data() || {};
      const parsed = normalizeTermCategoryPreferences(existing, verified.uid);
      if (!parsed || !parsed.channels.email.enabled) {
        return {changed: false, existed: true};
      }
      const nextEmailVersion = parsed.channels.email.consentVersion + 1;
      const updatePatch = {
        'channels.email.enabled': false,
        'channels.email.enabledAt': null,
        'channels.email.consentVersion': nextEmailVersion,
        'updatedAt': new Date(nowMs),
      };
      if (tx && typeof tx.update === 'function') {
        tx.update(catRef, updatePatch);
      } else if (typeof catRef.update === 'function') {
        await catRef.update(updatePatch);
      } else {
        await catRef.set({
          ...existing,
          channels: {
            ...(existing.channels || {}),
            email: {
              enabled: false,
              enabledAt: null,
              consentVersion: nextEmailVersion,
            },
          },
          updatedAt: new Date(nowMs),
        });
      }
      return {changed: true, existed: true, consentVersion: nextEmailVersion};
    };

    if (typeof db.runTransaction === 'function') {
      await db.runTransaction(applyUnsubscribe);
    } else {
      await applyUnsubscribe(null);
    }

    if (String(req.method || 'GET').toUpperCase() === 'POST') {
      res.status(200).json({
        unsubscribed: true,
        scope: TOTW_CATEGORY_ID,
        channel: 'email',
        uid: verified.uid,
      });
      return;
    }

    const settingsUrl = `${origin}/Profile/Settings`;
    res.status(200).send(
        '<!DOCTYPE html><html><body style="margin:0;padding:32px 16px;background:#0F1F24;color:#F0F2EE;font-family:-apple-system,BlinkMacSystemFont,\'Segoe UI\',Roboto,sans-serif;">' +
        '<div style="max-width:540px;margin:0 auto;background:#14272D;border:1px solid #355057;border-radius:14px;overflow:hidden;">' +
        brandBar +
        '<div style="padding:24px;">' +
        '<h2 style="margin:0 0 10px;color:#F0F2EE;">Unsubscribed from Term of the Week emails</h2>' +
        '<p style="margin:0 0 16px;color:#B7C1C3;line-height:1.5;">You will no longer receive Term of the Week emails. Term of the Week push alerts, New Resource updates, connection requests, and account emails are unaffected.</p>' +
        `<p style="margin:0;"><a href="${escapeHtml(settingsUrl)}" style="color:#F29A81;font-weight:600;">Manage notification settings</a></p>` +
        '</div></div></body></html>',
    );
  };
}

module.exports = {
  TOTW_CATEGORIES_SUBCOLLECTION,
  TOTW_CATEGORY_ID,
  TOTW_DELIVERIES_COLLECTION,
  TOTW_DEVICES_SUBCOLLECTION,
  TOTW_EDITIONS_COLLECTION,
  TOTW_PUBLIC_COLLECTION,
  TOTW_UNSUBSCRIBE_PATH,
  buildPublicProjection,
  buildTermDeliveryId,
  buildTermDeviceKey,
  dispatchTermOfTheWeek,
  formatTermOfTheWeekEmail,
  formatTermOfTheWeekPush,
  normalizeTermCategoryPreferences,
  publishTermOfTheWeekEdition,
  unsubscribeTermOfTheWeekHandler,
  updatePublishedEditionCopy,
  withdrawTermOfTheWeekEdition,
};
