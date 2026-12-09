/* eslint-disable require-jsdoc */
/* eslint max-len: ["error", { "code": 120, "ignoreUrls": true, "ignoreStrings": true, "ignoreTemplateLiterals": true, "ignoreComments": true }] */

'use strict';

const logger = require('firebase-functions/logger');
const {reassembleAndVerifySnapshot} = require('./curriculum_revisions');
const {CHUNKS_SUBCOLLECTION} = require('./curriculum_chunks');
const {
  DEFAULT_APP_ORIGIN,
  buildUnsubscribeUrl,
  createUnsubscribeToken,
  verifyUnsubscribeToken,
} = require('./email_delivery');

const PREFERENCES_COLLECTION = 'NotificationPreferences';
const RESOURCE_STATE_COLLECTION = 'ResourceNotificationState';
const DELIVERIES_COLLECTION = 'NewResourceNotificationDeliveries';
const WEEKLY_QUEUE_COLLECTION = 'NewResourceWeeklyQueue';
const TOKEN_PARENTS_COLLECTION = 'RiderProfiles';
const RIDER_PROFILE_COLLECTION = 'Rider_Profile';
const HORSE_PROFILE_COLLECTION = 'Horse_Profile';
const SKILL_PROGRESS_SUBCOLLECTION = 'SkillProgress';
const SKILL_VERIFICATIONS_SUBCOLLECTION = 'SkillVerifications';

const STALE_TOKEN_ERROR_CODES = new Set([
  'messaging/registration-token-not-registered',
  'messaging/invalid-registration-token',
]);

function normalizeEmail(value) {
  return typeof value === 'string' ? value.trim().toLowerCase() : '';
}

function profileIdForEmail(email) {
  return normalizeEmail(email)
      .replaceAll('.', '666')
      .replaceAll('@', '999')
      .replaceAll('f', '5')
      .replaceAll('e', '1')
      .replaceAll('g', '2')
      .replaceAll('m', '')
      .replaceAll('a', 'p')
      .replaceAll('i', 'a')
      .replaceAll('co', 'l');
}

function escapeHtml(value) {
  return String(value || '')
      .replace(/&/g, '&amp;')
      .replace(/</g, '&lt;')
      .replace(/>/g, '&gt;')
      .replace(/"/g, '&quot;')
      .replace(/'/g, '&#39;');
}

function toMillis(value) {
  if (value === null || value === undefined) return null;
  if (typeof value === 'number' && Number.isFinite(value)) return value;
  if (value instanceof Date) return value.getTime();
  if (typeof value.toMillis === 'function') return value.toMillis();
  if (typeof value.toDate === 'function') return value.toDate().getTime();
  if (typeof value === 'string') {
    const parsed = Date.parse(value);
    return Number.isNaN(parsed) ? null : parsed;
  }
  return null;
}

function isResourceVisible(data) {
  if (!data || typeof data !== 'object') return false;
  const status = typeof data.status === 'string' ? data.status.trim().toLowerCase() : '';
  return status !== 'pending' && status !== 'rejected';
}

function isOwnResource(resourceData, {uid, email}) {
  if (!resourceData || typeof resourceData !== 'object') return false;
  const authorUid = typeof resourceData.authorUid === 'string' ? resourceData.authorUid.trim() : '';
  if (uid && authorUid && authorUid === uid) return true;
  const normalized = normalizeEmail(email);
  if (!normalized) return false;
  const authorId = normalizeEmail(resourceData.authorId);
  const lastEditBy = normalizeEmail(resourceData.lastEditBy);
  return authorId === normalized || lastEditBy === normalized;
}

function isAuthorizedHorseReader(horseData, {uid, email, isAdmin = false}) {
  if (!horseData || typeof horseData !== 'object') return false;
  if (isAdmin) return true;
  const ownerUid = typeof horseData.ownerUid === 'string' ? horseData.ownerUid.trim() : '';
  if (ownerUid) {
    if (uid && ownerUid === uid) return true;
  } else {
    const ownerEmail = normalizeEmail(horseData.currentOwnerId);
    if (email && ownerEmail && ownerEmail === normalizeEmail(email)) return true;
  }
  const instructors = Array.isArray(horseData.instructorUids) ? horseData.instructorUids : [];
  return Boolean(uid && instructors.includes(uid));
}

function normalizePreferencesDoc(docData, fallbackUid = '') {
  if (!docData || typeof docData !== 'object') return null;
  const section = docData.newResources && typeof docData.newResources === 'object' ?
    docData.newResources :
    null;
  if (!section) return null;
  const mode = typeof section.mode === 'string' ? section.mode.trim().toLowerCase() : 'off';
  if (mode !== 'weekly' && mode !== 'instant') return null;
  const channels = section.channels && typeof section.channels === 'object' ? section.channels : {};
  const emailEnabled = typeof channels.email === 'boolean' ? channels.email : true;
  const pushEnabled = typeof channels.push === 'boolean' ? channels.push : false;
  const includeMyLearningSkills =
    typeof section.includeMyLearningSkills === 'boolean' ? section.includeMyLearningSkills : true;
  const selectedHorseIds = Array.from(
      new Set(
          (Array.isArray(section.selectedHorseIds) ? section.selectedHorseIds : [])
              .filter((id) => typeof id === 'string')
              .map((id) => id.trim())
              .filter(Boolean),
      ),
  );
  const enabledAtMs = toMillis(section.enabledAt);
  const ownerUid = typeof docData.ownerUid === 'string' && docData.ownerUid.trim() ?
    docData.ownerUid.trim() :
    fallbackUid;
  const riderEmail = normalizeEmail(docData.riderEmail);
  const riderProfileId =
    typeof docData.riderProfileId === 'string' && docData.riderProfileId.trim() ?
      docData.riderProfileId.trim() :
      (riderEmail ? profileIdForEmail(riderEmail) : '');

  return {
    uid: ownerUid,
    riderEmail,
    riderProfileId,
    mode,
    emailEnabled,
    pushEnabled,
    includeMyLearningSkills,
    selectedHorseIds,
    enabledAtMs,
  };
}

// Loads active V2 curriculum skills from the atomic published snapshot first,
// falling back to `SkillsV2` when no snapshot pointer exists yet.
async function loadActiveSkillsIndex(db) {
  let rawSkills = [];

  try {
    const activeSnap = await db.collection('SkillTreeCurriculumPublic').doc('active').get();
    if (activeSnap.exists) {
      const activeId = activeSnap.data()?.activeRevisionId;
      if (typeof activeId === 'string' && activeId.trim()) {
        const revRef = db.collection('SkillTreeCurriculumRevisions').doc(activeId.trim());
        const [revSnap, chunksSnap] = await Promise.all([
          revRef.get(),
          revRef.collection(CHUNKS_SUBCOLLECTION).get(),
        ]);
        if (revSnap.exists) {
          const snapshot = reassembleAndVerifySnapshot(
              {id: revSnap.id, ...revSnap.data()},
              chunksSnap.docs.map((d) => d.data()),
          );
          rawSkills = snapshot.skills || [];
        }
      }
    }
  } catch (err) {
    logger.warn('Falling back to SkillsV2 collection for notification skill index', {
      error: err?.message || String(err),
    });
    rawSkills = [];
  }

  if (rawSkills.length === 0) {
    const skillsSnap = await db.collection('SkillsV2').get();
    rawSkills = skillsSnap.docs.map((d) => ({id: d.id, ...d.data()}));
  }

  const byId = new Map();
  const lookupIdToCanonicalId = new Map();

  for (const skill of rawSkills) {
    if (!skill || typeof skill !== 'object') continue;
    if ((skill.status || 'active') !== 'active') continue;
    const id = typeof skill.id === 'string' ? skill.id.trim() : '';
    const name = typeof skill.name === 'string' ? skill.name.trim() : '';
    const subject = typeof skill.subject === 'string' ? skill.subject.trim().toLowerCase() : '';
    if (!id || !name || (subject !== 'rider' && subject !== 'horse')) continue;
    const availableLevels = Array.isArray(skill.availableLevels) ?
      skill.availableLevels
          .filter((lvl) => typeof lvl === 'string')
          .map((lvl) => lvl.trim().toLowerCase())
          .filter(Boolean) :
      [];
    byId.set(id, {id, name, subject, availableLevels});
    lookupIdToCanonicalId.set(id, id);
    if (Array.isArray(skill.legacyIds)) {
      for (const legacyId of skill.legacyIds) {
        if (typeof legacyId === 'string' && legacyId.trim()) {
          lookupIdToCanonicalId.set(legacyId.trim(), id);
        }
      }
    }
  }

  return {byId, lookupIdToCanonicalId};
}

function resolveCanonicalSkillIds(rawIds, skillsIndex) {
  const out = [];
  const seen = new Set();
  for (const raw of Array.isArray(rawIds) ? rawIds : []) {
    if (typeof raw !== 'string') continue;
    const trimmed = raw.trim();
    if (!trimmed) continue;
    const canonicalId = skillsIndex.lookupIdToCanonicalId.get(trimmed);
    if (!canonicalId || !skillsIndex.byId.has(canonicalId) || seen.has(canonicalId)) {
      continue;
    }
    seen.add(canonicalId);
    out.push(canonicalId);
  }
  return out;
}

// Matches the Skill Tree V2 page definition of "Learning": a skill has at
// least one active difficulty level where self progress is `LEARNING` and that
// difficulty level does NOT have an instructor verification.
async function getLearningSkillIdsForProfile(
    db,
    collectionName,
    profileDocId,
    expectedSubject,
    skillsIndex,
) {
  const trimmedId = typeof profileDocId === 'string' ? profileDocId.trim() : '';
  if (!trimmedId) return new Set();

  const profileRef = db.collection(collectionName).doc(trimmedId);
  const [progressSnap, verificationsSnap] = await Promise.all([
    profileRef.collection(SKILL_PROGRESS_SUBCOLLECTION).get(),
    profileRef.collection(SKILL_VERIFICATIONS_SUBCOLLECTION).get(),
  ]);

  const verifiedLevelsBySkill = new Map();
  for (const doc of verificationsSnap.docs) {
    const data = doc.data() || {};
    const skillId = typeof data.skillId === 'string' && data.skillId.trim() ?
      data.skillId.trim() :
      doc.id;
    const levelsObj = data.levels && typeof data.levels === 'object' ? data.levels : {};
    const verifiedSet = new Set(
        Object.keys(levelsObj).map((k) => k.trim().toLowerCase()),
    );
    verifiedLevelsBySkill.set(skillId, verifiedSet);
  }

  const learningIds = new Set();
  for (const doc of progressSnap.docs) {
    const data = doc.data() || {};
    const rawSkillId = typeof data.skillId === 'string' && data.skillId.trim() ?
      data.skillId.trim() :
      doc.id;
    const canonicalId = skillsIndex.lookupIdToCanonicalId.get(rawSkillId) || rawSkillId;
    const skillMeta = skillsIndex.byId.get(canonicalId);
    if (!skillMeta || skillMeta.subject !== expectedSubject) continue;

    const levelsObj = data.levels && typeof data.levels === 'object' ? data.levels : {};
    const verifiedSet = verifiedLevelsBySkill.get(canonicalId) || new Set();
    const candidateLevels = skillMeta.availableLevels.length > 0 ?
      skillMeta.availableLevels :
      Object.keys(levelsObj).map((k) => k.trim().toLowerCase());

    const hasUnverifiedLearningLevel = candidateLevels.some((levelKey) => {
      if (verifiedSet.has(levelKey)) return false;
      const entry = levelsObj[levelKey];
      const selfState =
        typeof entry?.state === 'string' ? entry.state.trim().toUpperCase() : '';
      return selfState === 'LEARNING';
    });

    if (hasUnverifiedLearningLevel) {
      learningIds.add(canonicalId);
    }
  }

  return learningIds;
}

async function resolveVerifiedRecipientAuth(auth, uid, fallbackEmail) {
  if (!auth || typeof auth.getUser !== 'function') {
    const email = normalizeEmail(fallbackEmail);
    return email ? {uid, email, isAdmin: false} : null;
  }
  try {
    const user = await auth.getUser(uid);
    if (!user || user.disabled === true || user.emailVerified !== true) {
      return null;
    }
    const email = normalizeEmail(user.email);
    if (!email) return null;
    const isAdmin = Boolean(user.customClaims && user.customClaims.admin === true);
    return {uid: user.uid || uid, email, isAdmin};
  } catch (err) {
    if (err?.code === 'auth/user-not-found') return null;
    throw err;
  }
}

function hostFromUrl(rawUrl) {
  if (typeof rawUrl !== 'string' || !rawUrl.trim()) return '';
  try {
    return new URL(rawUrl.trim()).hostname.replace(/^www\./i, '');
  } catch (_) {
    return '';
  }
}

function resourceDeepLink(appOrigin, resourceId) {
  const origin = String(appOrigin || DEFAULT_APP_ORIGIN).replace(/\/+$/, '');
  return `${origin}/Resources/Comments/${encodeURIComponent(resourceId)}`;
}

function formatPushPayload({
  resourceId,
  resourceData,
  matchedSkills,
  matchedHorses,
  appOrigin,
}) {
  const primarySkill = matchedSkills[0];
  const resourceTitle =
    typeof resourceData.name === 'string' && resourceData.name.trim() ?
      resourceData.name.trim() :
      'Shared Resource';
  const sourceLabel =
    (typeof resourceData.sourceName === 'string' && resourceData.sourceName.trim()) ||
    hostFromUrl(resourceData.url);

  const title = `New Resource for ${primarySkill.name}`;
  const baseBody = sourceLabel ? `${resourceTitle} · ${sourceLabel}` : resourceTitle;
  const matchedViaRider = matchedSkills.some((s) => s.subject === 'rider');
  const body =
    !matchedViaRider && matchedHorses.length > 0 ?
      `${baseBody} (${matchedHorses.map((h) => h.name).join(', ')})` :
      baseBody;

  const route = `/Resources/Comments/${encodeURIComponent(resourceId)}`;
  return {
    title,
    body,
    data: {
      type: 'new_resource',
      resourceId,
      route,
      skillId: primarySkill.id,
      skillName: primarySkill.name,
    },
    webpush: {
      notification: {
        title,
        body,
        icon: '/icons/Icon-192.png',
      },
      fcmOptions: {
        link: resourceDeepLink(appOrigin, resourceId),
      },
    },
  };
}

function formatInstantEmail({
  resourceId,
  resourceData,
  matchedSkills,
  matchedHorses,
  unsubscribeUrl,
  appOrigin,
}) {
  const primarySkill = matchedSkills[0];
  const skillNames = Array.from(new Set(matchedSkills.map((s) => s.name)));
  const resourceTitle =
    typeof resourceData.name === 'string' && resourceData.name.trim() ?
      resourceData.name.trim() :
      'Shared Resource';
  const sourceLabel =
    (typeof resourceData.sourceName === 'string' && resourceData.sourceName.trim()) ||
    hostFromUrl(resourceData.url);
  const resourceLink = resourceDeepLink(appOrigin, resourceId);

  const subject = `New Resource for ${primarySkill.name}`;
  const sourceSuffix = sourceLabel ? ` (${sourceLabel})` : '';
  const horseLine = matchedHorses.length > 0 ?
    `Selected horse${matchedHorses.length > 1 ? 's' : ''}: ${matchedHorses.map((h) => h.name).join(', ')}` :
    '';

  const textLines = [
    `A new Resource matching ${skillNames.join(', ')} was shared on Horse & Rider's Companion.`,
    '',
    `${resourceTitle}${sourceSuffix}`,
    ...(horseLine ? [horseLine] : []),
    `Open Resource: ${resourceLink}`,
    '',
    '---',
    'You received this because "New Resources for skills I\'m learning" is turned on.',
    'This preference is separate from connection requests and account emails.',
    `Unsubscribe from New Resource alerts: ${unsubscribeUrl}`,
  ];

  const html = [
    '<div style="font-family:system-ui,-apple-system,sans-serif;color:#1b262c;line-height:1.5;max-width:600px;">',
    `<h2 style="margin:0 0 12px;font-size:20px;">${escapeHtml(subject)}</h2>`,
    `<p style="margin:0 0 12px;">Matched skill${skillNames.length > 1 ? 's' : ''}: <strong>${escapeHtml(skillNames.join(', '))}</strong></p>`,
    ...(horseLine ? [`<p style="margin:0 0 12px;color:#4a5a63;">${escapeHtml(horseLine)}</p>`] : []),
    `<p style="margin:0 0 16px;"><strong>${escapeHtml(resourceTitle)}</strong>${sourceLabel ? ` &middot; ${escapeHtml(sourceLabel)}` : ''}</p>`,
    `<p style="margin:0 0 24px;"><a href="${escapeHtml(resourceLink)}" style="display:inline-block;padding:10px 16px;background:#b86b52;color:#ffffff;text-decoration:none;border-radius:6px;">Open Resource</a></p>`,
    '<hr style="border:none;border-top:1px solid #d8e1e6;margin:20px 0;">',
    '<p style="font-size:12px;color:#5a6972;margin:0;">',
    'You received this because "New Resources for skills I\'m learning" is turned on. ',
    'Connection requests and account emails are managed separately.<br>',
    `<a href="${escapeHtml(unsubscribeUrl)}">Unsubscribe from New Resource updates</a>`,
    '</p>',
    '</div>',
  ].join('');

  return {
    subject,
    text: textLines.join('\n'),
    html,
    unsubscribeUrl,
  };
}

function formatWeeklyRoundupEmail({items, unsubscribeUrl, appOrigin}) {
  // Group each unique Resource once under its primary matched skill name.
  const groups = new Map();
  for (const item of items) {
    const groupName = item.matchedSkills[0].name;
    if (!groups.has(groupName)) groups.set(groupName, []);
    groups.get(groupName).push(item);
  }

  const totalCount = items.length;
  const subject = `Weekly Roundup: ${totalCount} new Resource${totalCount === 1 ? '' : 's'} for skills you're learning`;

  const textLines = [
    `Here ${totalCount === 1 ? 'is a new Resource' : `are ${totalCount} new Resources`} for skills you're learning:`,
    '',
  ];
  const htmlGroups = [];

  for (const [skillName, groupItems] of groups.entries()) {
    textLines.push(`${skillName}`);
    const listHtml = [];
    for (const item of groupItems) {
      const resourceTitle =
        typeof item.resourceData.name === 'string' && item.resourceData.name.trim() ?
          item.resourceData.name.trim() :
          'Shared Resource';
      const sourceLabel =
        (typeof item.resourceData.sourceName === 'string' && item.resourceData.sourceName.trim()) ||
        hostFromUrl(item.resourceData.url);
      const link = resourceDeepLink(appOrigin, item.resourceId);
      const extraSkills = item.matchedSkills.slice(1).map((s) => s.name);
      const horseNames = item.matchedHorses.map((h) => h.name);
      const notes = [
        ...(extraSkills.length > 0 ? [`also matches ${extraSkills.join(', ')}`] : []),
        ...(horseNames.length > 0 ? [`for ${horseNames.join(', ')}`] : []),
      ];
      const suffix = [
        sourceLabel ? ` · ${sourceLabel}` : '',
        notes.length > 0 ? ` (${notes.join('; ')})` : '',
      ].join('');
      textLines.push(`  - ${resourceTitle}${suffix}: ${link}`);
      listHtml.push(
          `<li style="margin:0 0 8px;"><a href="${escapeHtml(link)}"><strong>${escapeHtml(resourceTitle)}</strong></a>${escapeHtml(suffix)}</li>`,
      );
    }
    textLines.push('');
    htmlGroups.push(
        `<h3 style="margin:18px 0 8px;font-size:16px;">${escapeHtml(skillName)}</h3>` +
        `<ul style="margin:0 0 12px;padding-left:20px;">${listHtml.join('')}</ul>`,
    );
  }

  textLines.push(
      '---',
      'You received this weekly roundup for "New Resources for skills I\'m learning".',
      'Connection requests and account emails are managed separately.',
      `Unsubscribe from New Resource alerts: ${unsubscribeUrl}`,
  );

  const html = [
    '<div style="font-family:system-ui,-apple-system,sans-serif;color:#1b262c;line-height:1.5;max-width:600px;">',
    '<h2 style="margin:0 0 12px;font-size:20px;">Weekly Resource Roundup</h2>',
    `<p style="margin:0 0 12px;">${escapeHtml(`New Resources matching skills you're learning:`)}</p>`,
    htmlGroups.join(''),
    '<hr style="border:none;border-top:1px solid #d8e1e6;margin:20px 0;">',
    '<p style="font-size:12px;color:#5a6972;margin:0;">',
    'You received this weekly roundup for "New Resources for skills I\'m learning". ',
    'Connection requests and account emails are managed separately.<br>',
    `<a href="${escapeHtml(unsubscribeUrl)}">Unsubscribe from New Resource updates</a>`,
    '</p>',
    '</div>',
  ].join('');

  return {
    subject,
    text: textLines.join('\n'),
    html,
    unsubscribeUrl,
  };
}

async function sendMulticastWithTokenCleanup({
  db,
  messaging,
  recipientEmail,
  payload,
}) {
  if (!messaging || typeof messaging.sendEachForMulticast !== 'function') {
    return {sentCount: 0, tokenCount: 0, skipped: true};
  }
  const tokensCol = db
      .collection(TOKEN_PARENTS_COLLECTION)
      .doc(normalizeEmail(recipientEmail))
      .collection('tokens');
  const tokensSnap = await tokensCol.get();
  const entries = [];
  const seenTokens = new Set();
  for (const doc of tokensSnap.docs) {
    const token = (doc.data() && doc.data().token) || doc.id;
    if (typeof token !== 'string' || !token.trim() || seenTokens.has(token.trim())) continue;
    seenTokens.add(token.trim());
    entries.push({docId: doc.id, token: token.trim()});
  }
  if (entries.length === 0) {
    return {sentCount: 0, tokenCount: 0, skipped: true};
  }

  const tokens = entries.map((e) => e.token);
  const message = {
    notification: {title: payload.title, body: payload.body},
    data: Object.fromEntries(
        Object.entries(payload.data || {}).map(([k, v]) => [String(k), String(v)]),
    ),
    webpush: payload.webpush,
    tokens,
  };
  const response = await messaging.sendEachForMulticast(message);
  let sentCount = 0;
  const staleDocIds = [];
  const responses = Array.isArray(response?.responses) ? response.responses : [];
  responses.forEach((item, index) => {
    if (item && item.success) {
      sentCount += 1;
    } else if (STALE_TOKEN_ERROR_CODES.has(item?.error?.code)) {
      staleDocIds.push(entries[index].docId);
    }
  });
  for (const docId of staleDocIds) {
    await tokensCol.doc(docId).delete().catch(() => {});
  }
  if (responses.length === 0 && typeof response?.successCount === 'number') {
    sentCount = response.successCount;
  }
  return {sentCount, tokenCount: tokens.length, stalePruned: staleDocIds.length};
}

async function findRecipientMatchesForResource({
  db,
  prefs,
  authUser,
  resourceData,
  candidateSkillIds,
  skillsIndex,
}) {
  if (isOwnResource(resourceData, {uid: prefs.uid, email: authUser.email})) {
    return null;
  }

  const matchedSkillMap = new Map();
  if (prefs.includeMyLearningSkills) {
    const riderProfileId = prefs.riderProfileId || profileIdForEmail(authUser.email);
    const riderLearning = await getLearningSkillIdsForProfile(
        db,
        RIDER_PROFILE_COLLECTION,
        riderProfileId,
        'rider',
        skillsIndex,
    );
    for (const skillId of candidateSkillIds) {
      if (riderLearning.has(skillId)) {
        matchedSkillMap.set(skillId, skillsIndex.byId.get(skillId));
      }
    }
  }

  const matchedHorses = [];
  for (const horseId of prefs.selectedHorseIds) {
    const horseSnap = await db.collection(HORSE_PROFILE_COLLECTION).doc(horseId).get();
    if (!horseSnap.exists) continue;
    const horseData = horseSnap.data() || {};
    if (!isAuthorizedHorseReader(horseData, authUser)) continue;

    const horseLearning = await getLearningSkillIdsForProfile(
        db,
        HORSE_PROFILE_COLLECTION,
        horseId,
        'horse',
        skillsIndex,
    );
    let horseMatched = false;
    for (const skillId of candidateSkillIds) {
      if (horseLearning.has(skillId)) {
        matchedSkillMap.set(skillId, skillsIndex.byId.get(skillId));
        horseMatched = true;
      }
    }
    if (horseMatched) {
      const horseName =
        typeof horseData.name === 'string' && horseData.name.trim() ?
          horseData.name.trim() :
          horseId;
      matchedHorses.push({id: horseId, name: horseName});
    }
  }

  const matchedSkills = Array.from(matchedSkillMap.values()).filter(Boolean);
  if (matchedSkills.length === 0) return null;
  return {matchedSkills, matchedHorses};
}

async function claimDeliveryRecord(db, deliveryId, payload, nowFn) {
  const ref = db.collection(DELIVERIES_COLLECTION).doc(deliveryId);
  if (typeof db.runTransaction === 'function') {
    return db.runTransaction(async (tx) => {
      const snap = await tx.get(ref);
      if (snap.exists) return false;
      tx.set(ref, {...payload, claimedAtMs: nowFn()});
      return true;
    });
  }
  const snap = await ref.get();
  if (snap.exists) return false;
  await ref.set({...payload, claimedAtMs: nowFn()});
  return true;
}

// Computes newly added canonical skill IDs for a visible Resource write and
// dispatches instant notifications or queues weekly roundup entries.
function onResourceWrittenHandler(db, {
  auth = null,
  messaging = null,
  sendEmail = null,
  unsubscribeSecret = '',
  appOrigin = DEFAULT_APP_ORIGIN,
  nowFn = Date.now,
} = {}) {
  return async (event) => {
    const resourceId = event?.params?.resourceId;
    if (!resourceId) return {status: 'ignored', reason: 'missing_resource_id'};

    const afterSnap = event?.data?.after;
    if (!afterSnap || !afterSnap.exists) {
      return {status: 'ignored', reason: 'deleted'};
    }
    const resourceData = afterSnap.data() || {};
    if (!isResourceVisible(resourceData)) {
      return {status: 'ignored', reason: 'not_visible'};
    }

    const skillsIndex = await loadActiveSkillsIndex(db);
    const currentCanonicalIds = resolveCanonicalSkillIds(resourceData.skillTreeIds, skillsIndex);
    if (currentCanonicalIds.length === 0) {
      return {status: 'ignored', reason: 'no_confirmed_skills'};
    }

    // Atomically compute only skills never previously confirmed on this Resource
    // so title edits, thumbnail refreshes, retries, and remove+re-add never re-alert.
    const stateRef = db.collection(RESOURCE_STATE_COLLECTION).doc(resourceId);
    const computeTransition = async (tx) => {
      const stateSnap = tx ? await tx.get(stateRef) : await stateRef.get();
      const prevKnown = new Set(
          stateSnap.exists && Array.isArray(stateSnap.data()?.knownSkillIds) ?
            stateSnap.data().knownSkillIds.filter((id) => typeof id === 'string') :
            [],
      );
      const newlyAddedSkillIds = currentCanonicalIds.filter((id) => !prevKnown.has(id));
      if (newlyAddedSkillIds.length === 0) {
        return [];
      }
      const unionKnown = Array.from(new Set([...prevKnown, ...currentCanonicalIds]));
      const nextState = {
        resourceId,
        knownSkillIds: unionKnown,
        updatedAtMs: nowFn(),
      };
      if (tx) {
        tx.set(stateRef, nextState);
      } else {
        await stateRef.set(nextState);
      }
      return newlyAddedSkillIds;
    };

    const newlyAddedSkillIds = typeof db.runTransaction === 'function' ?
      await db.runTransaction(computeTransition) :
      await computeTransition(null);

    if (newlyAddedSkillIds.length === 0) {
      return {status: 'ignored', reason: 'no_new_skills'};
    }

    const eventMs =
      toMillis(afterSnap.updateTime) ||
      toMillis(afterSnap.createTime) ||
      toMillis(resourceData.lastEditDate) ||
      toMillis(resourceData.createdAt) ||
      nowFn();

    const prefsQuery = db
        .collection(PREFERENCES_COLLECTION)
        .where('newResources.mode', 'in', ['instant', 'weekly']);
    const prefsSnap = await prefsQuery.get();

    const summary = {
      status: 'processed',
      resourceId,
      newlyAddedSkillIds,
      instantDeliveries: 0,
      weeklyQueued: 0,
    };

    for (const prefDoc of prefsSnap.docs) {
      const prefs = normalizePreferencesDoc(prefDoc.data(), prefDoc.id);
      if (!prefs || !prefs.uid) continue;
      if (prefs.enabledAtMs !== null && eventMs < prefs.enabledAtMs) continue;
      if (!prefs.includeMyLearningSkills && prefs.selectedHorseIds.length === 0) continue;

      const authUser = await resolveVerifiedRecipientAuth(auth, prefs.uid, prefs.riderEmail);
      if (!authUser) continue;

      const match = await findRecipientMatchesForResource({
        db,
        prefs,
        authUser,
        resourceData,
        candidateSkillIds: newlyAddedSkillIds,
        skillsIndex,
      });
      if (!match) continue;

      const deliveryId = `${prefs.uid}__${resourceId}`;

      if (prefs.mode === 'weekly') {
        const deliverySnap = await db.collection(DELIVERIES_COLLECTION).doc(deliveryId).get();
        if (deliverySnap.exists) continue;
        await db.collection(WEEKLY_QUEUE_COLLECTION).doc(deliveryId).set({
          uid: prefs.uid,
          riderEmail: authUser.email,
          resourceId,
          triggeredAtMs: eventMs,
          status: 'pending',
          updatedAtMs: nowFn(),
        });
        summary.weeklyQueued += 1;
        continue;
      }

      if (!prefs.emailEnabled && !prefs.pushEnabled) continue;

      const claimed = await claimDeliveryRecord(
          db,
          deliveryId,
          {
            uid: prefs.uid,
            riderEmail: authUser.email,
            resourceId,
            mode: 'instant',
            skillIds: match.matchedSkills.map((s) => s.id),
            skillNames: match.matchedSkills.map((s) => s.name),
            horseIds: match.matchedHorses.map((h) => h.id),
            channels: [],
          },
          nowFn,
      );
      if (!claimed) continue;

      const deliveredChannels = [];
      if (prefs.pushEnabled) {
        const pushPayload = formatPushPayload({
          resourceId,
          resourceData,
          matchedSkills: match.matchedSkills,
          matchedHorses: match.matchedHorses,
          appOrigin,
        });
        const pushResult = await sendMulticastWithTokenCleanup({
          db,
          messaging,
          recipientEmail: authUser.email,
          payload: pushPayload,
        });
        if (pushResult.sentCount > 0) {
          deliveredChannels.push('push');
        }
      }

      if (prefs.emailEnabled && typeof sendEmail === 'function') {
        const unsubToken = createUnsubscribeToken(
            {uid: prefs.uid, nowFn},
            {secret: unsubscribeSecret},
        );
        const unsubscribeUrl = buildUnsubscribeUrl(unsubToken, {appOrigin});
        const emailPayload = formatInstantEmail({
          resourceId,
          resourceData,
          matchedSkills: match.matchedSkills,
          matchedHorses: match.matchedHorses,
          unsubscribeUrl,
          appOrigin,
        });
        const emailResult = await sendEmail(authUser.email, emailPayload);
        if (emailResult && emailResult.sent) {
          deliveredChannels.push('email');
        }
      }

      await db.collection(DELIVERIES_COLLECTION).doc(deliveryId).set({
        uid: prefs.uid,
        riderEmail: authUser.email,
        resourceId,
        mode: 'instant',
        skillIds: match.matchedSkills.map((s) => s.id),
        skillNames: match.matchedSkills.map((s) => s.name),
        horseIds: match.matchedHorses.map((h) => h.id),
        channels: deliveredChannels,
        sentAtMs: nowFn(),
      });
      summary.instantDeliveries += 1;
    }

    return summary;
  };
}

// Sends one weekly roundup email per subscribed rider, grouping valid matches
// by canonical skill title after live re-checking preferences, Learning status,
// horse authorization, and Resource visibility. Skips weeks with 0 matches.
async function runWeeklyResourceRoundup(db, {
  auth = null,
  sendEmail = null,
  unsubscribeSecret = '',
  appOrigin = DEFAULT_APP_ORIGIN,
  nowFn = Date.now,
} = {}) {
  const pendingSnap = await db
      .collection(WEEKLY_QUEUE_COLLECTION)
      .where('status', '==', 'pending')
      .get();
  if (pendingSnap.empty) {
    return {emailsSent: 0, recipientsProcessed: 0, itemsIncluded: 0};
  }

  const byUid = new Map();
  for (const doc of pendingSnap.docs) {
    const data = doc.data() || {};
    const uid = typeof data.uid === 'string' ? data.uid.trim() : '';
    if (!uid) continue;
    if (!byUid.has(uid)) byUid.set(uid, []);
    byUid.get(uid).push(doc);
  }

  const skillsIndex = await loadActiveSkillsIndex(db);
  let emailsSent = 0;
  let itemsIncluded = 0;

  for (const [uid, queueDocs] of byUid.entries()) {
    const prefSnap = await db.collection(PREFERENCES_COLLECTION).doc(uid).get();
    const prefs = prefSnap.exists ? normalizePreferencesDoc(prefSnap.data(), uid) : null;

    if (!prefs || prefs.mode !== 'weekly') {
      await markQueueDocs(queueDocs, 'skipped_opt_out', nowFn);
      continue;
    }

    const authUser = await resolveVerifiedRecipientAuth(auth, uid, prefs.riderEmail);
    if (!authUser) {
      await markQueueDocs(queueDocs, 'skipped_unverified', nowFn);
      continue;
    }

    const validItems = [];
    const invalidDocs = [];
    const includedDocs = [];
    const seenResourceIds = new Set();

    for (const qDoc of queueDocs) {
      const qData = qDoc.data() || {};
      const resourceId = typeof qData.resourceId === 'string' ? qData.resourceId.trim() : '';
      const triggeredAtMs = toMillis(qData.triggeredAtMs);
      if (
        !resourceId ||
        seenResourceIds.has(resourceId) ||
        (prefs.enabledAtMs !== null && triggeredAtMs !== null && triggeredAtMs < prefs.enabledAtMs)
      ) {
        invalidDocs.push(qDoc);
        continue;
      }
      seenResourceIds.add(resourceId);

      const deliveryId = `${uid}__${resourceId}`;
      const existingDelivery = await db.collection(DELIVERIES_COLLECTION).doc(deliveryId).get();
      if (existingDelivery.exists) {
        invalidDocs.push(qDoc);
        continue;
      }

      const resSnap = await db.collection('Resources').doc(resourceId).get();
      if (!resSnap.exists) {
        invalidDocs.push(qDoc);
        continue;
      }
      const resourceData = resSnap.data() || {};
      if (!isResourceVisible(resourceData)) {
        invalidDocs.push(qDoc);
        continue;
      }

      const canonicalIds = resolveCanonicalSkillIds(resourceData.skillTreeIds, skillsIndex);
      if (canonicalIds.length === 0) {
        invalidDocs.push(qDoc);
        continue;
      }

      const match = await findRecipientMatchesForResource({
        db,
        prefs,
        authUser,
        resourceData,
        candidateSkillIds: canonicalIds,
        skillsIndex,
      });
      if (!match) {
        invalidDocs.push(qDoc);
        continue;
      }

      validItems.push({
        resourceId,
        resourceData,
        matchedSkills: match.matchedSkills,
        matchedHorses: match.matchedHorses,
        deliveryId,
      });
      includedDocs.push(qDoc);
    }

    if (invalidDocs.length > 0) {
      await markQueueDocs(invalidDocs, 'skipped_ineligible', nowFn);
    }

    if (validItems.length === 0) {
      continue;
    }

    const unsubToken = createUnsubscribeToken(
        {uid, nowFn},
        {secret: unsubscribeSecret},
    );
    const unsubscribeUrl = buildUnsubscribeUrl(unsubToken, {appOrigin});
    const emailPayload = formatWeeklyRoundupEmail({
      items: validItems,
      unsubscribeUrl,
      appOrigin,
    });

    let sent = false;
    if (typeof sendEmail === 'function') {
      const result = await sendEmail(authUser.email, emailPayload);
      sent = Boolean(result && result.sent);
    }

    if (sent) {
      emailsSent += 1;
      itemsIncluded += validItems.length;
      for (const item of validItems) {
        await db.collection(DELIVERIES_COLLECTION).doc(item.deliveryId).set({
          uid,
          riderEmail: authUser.email,
          resourceId: item.resourceId,
          mode: 'weekly',
          skillIds: item.matchedSkills.map((s) => s.id),
          skillNames: item.matchedSkills.map((s) => s.name),
          horseIds: item.matchedHorses.map((h) => h.id),
          channels: ['email'],
          sentAtMs: nowFn(),
        });
      }
      await markQueueDocs(includedDocs, 'sent', nowFn);
    }
  }

  return {
    emailsSent,
    recipientsProcessed: byUid.size,
    itemsIncluded,
  };
}

async function markQueueDocs(docs, status, nowFn) {
  for (const doc of docs) {
    await doc.ref.set(
        {
          ...(doc.data ? doc.data() : {}),
          status,
          processedAtMs: nowFn(),
        },
        {merge: true},
    );
  }
}

// Signed one-click/GET unsubscribe endpoint strictly for "New Resources for
// skills I'm learning". Leaves connection requests, account emails, and
// registered device push tokens untouched.
function unsubscribeResourceNotificationsHandler(db, {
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
    });
    if (!verified.valid) {
      res.status(400).send(
          '<!DOCTYPE html><html><body style="font-family:system-ui,sans-serif;padding:24px;">' +
          '<h2>Invalid or expired unsubscribe link</h2>' +
          '<p>Open <strong>Settings &rarr; Notifications</strong> in Horse &amp; Rider\'s Companion to update your alert preferences.</p>' +
          '</body></html>',
      );
      return;
    }

    const prefRef = db.collection(PREFERENCES_COLLECTION).doc(verified.uid);
    const snap = await prefRef.get();
    const existing = snap.exists ? snap.data() || {} : {};
    const prevSection =
      existing.newResources && typeof existing.newResources === 'object' ?
        existing.newResources :
        {};

    const nowMs = nowFn();
    await prefRef.set({
      ...existing,
      ownerUid: verified.uid,
      newResources: {
        ...prevSection,
        mode: 'off',
        enabledAt: null,
        updatedAt: new Date(nowMs),
      },
      updatedAt: new Date(nowMs),
    });

    if (String(req.method || 'GET').toUpperCase() === 'POST') {
      res.status(200).json({unsubscribed: true, scope: 'newResources', uid: verified.uid});
      return;
    }

    const settingsUrl = `${String(appOrigin || DEFAULT_APP_ORIGIN).replace(/\/+$/, '')}/Profile/Settings`;
    res.status(200).send(
        '<!DOCTYPE html><html><body style="font-family:system-ui,sans-serif;padding:24px;max-width:540px;">' +
        '<h2>Unsubscribed from New Resource updates</h2>' +
        '<p>You will no longer receive emails or push alerts for "New Resources for skills I\'m learning". Connection requests and account emails are unaffected.</p>' +
        `<p><a href="${escapeHtml(settingsUrl)}">Manage Notification Settings</a></p>` +
        '</body></html>',
    );
  };
}

module.exports = {
  DELIVERIES_COLLECTION,
  PREFERENCES_COLLECTION,
  RESOURCE_STATE_COLLECTION,
  WEEKLY_QUEUE_COLLECTION,
  formatInstantEmail,
  formatPushPayload,
  formatWeeklyRoundupEmail,
  getLearningSkillIdsForProfile,
  isAuthorizedHorseReader,
  isOwnResource,
  isResourceVisible,
  loadActiveSkillsIndex,
  normalizePreferencesDoc,
  onResourceWrittenHandler,
  profileIdForEmail,
  resolveCanonicalSkillIds,
  runWeeklyResourceRoundup,
  unsubscribeResourceNotificationsHandler,
};
