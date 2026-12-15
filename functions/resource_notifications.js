/* eslint-disable require-jsdoc */
/* eslint max-len: ["error", { "code": 120, "ignoreUrls": true, "ignoreStrings": true, "ignoreTemplateLiterals": true, "ignoreComments": true }] */

'use strict';

const crypto = require('node:crypto');
const {FieldValue} = require('firebase-admin/firestore');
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
const WEEKLY_CLAIMS_COLLECTION = 'NewResourceWeeklyClaims';
const TOKEN_PARENTS_COLLECTION = 'RiderProfiles';
const RIDER_PROFILE_COLLECTION = 'Rider_Profile';
const HORSE_PROFILE_COLLECTION = 'Horse_Profile';
const SKILL_PROGRESS_SUBCOLLECTION = 'SkillProgress';
const SKILL_VERIFICATIONS_SUBCOLLECTION = 'SkillVerifications';

const STALE_TOKEN_ERROR_CODES = new Set([
  'messaging/registration-token-not-registered',
  'messaging/invalid-registration-token',
]);
const DELIVERY_CLAIM_LEASE_MS = 2 * 60 * 1000;
const WEEKLY_CLAIM_LEASE_MS = 5 * 60 * 1000;
const MAX_RETRY_EVENT_AGE_MS = 24 * 60 * 60 * 1000;
const SAVED_RESOURCE_PAGE_SIZE = 100;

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

function safeHttpUrl(rawUrl) {
  if (typeof rawUrl !== 'string' || !rawUrl.trim()) return '';
  try {
    const parsed = new URL(rawUrl.trim());
    if (parsed.protocol === 'https:' || parsed.protocol === 'http:') {
      return parsed.toString();
    }
    return '';
  } catch (_) {
    return '';
  }
}

function truncateText(raw, maxLen) {
  const collapsed = String(raw || '').replace(/\s+/g, ' ').trim();
  if (!collapsed || collapsed.length <= maxLen) return collapsed;
  return `${collapsed.slice(0, Math.max(0, maxLen - 1)).trimEnd()}…`;
}

// Inserts a zero-width break before dots so email clients do not turn plain
// source names such as `elizasydnordressage.com` into blue auto-links.
function escapeDomainDisplay(text) {
  return escapeHtml(text).replace(/\./g, '&#8203;.');
}

function renderBrandHeaderHtml(appOrigin) {
  const origin = String(appOrigin || DEFAULT_APP_ORIGIN).replace(/\/+$/, '');
  const homeUrl = `${origin}/`;
  const logoUrl = `${origin}/assets/assets/horse_logo.png`;
  const wordmarkUrl = `${origin}/assets/assets/horse_text.png`;
  return [
    `<a href="${escapeHtml(homeUrl)}" style="text-decoration:none;display:block;color:#F0F2EE;">`,
    '<table role="presentation" cellpadding="0" cellspacing="0" border="0" width="100%"><tr>',
    `<td width="40" valign="middle"><img src="${escapeHtml(logoUrl)}" width="40" height="40" alt="Horse &amp; Rider's Companion" style="display:block;width:40px;height:40px;border:0;"></td>`,
    `<td valign="middle" style="padding-left:12px;"><img src="${escapeHtml(wordmarkUrl)}" height="24" alt="Horse and Riders Companion" style="display:block;height:24px;width:auto;max-width:100%;border:0;font-family:Georgia,'Times New Roman',serif;font-size:18px;font-weight:700;color:#F0F2EE;"></td>`,
    '</tr></table>',
    '</a>',
  ].join('');
}

function renderAppDarkEmailShell({
  preheader = '',
  eyebrow,
  heading,
  introHtml = '',
  contentHtml,
  footerReason,
  footerSecondaryNote = 'Connection requests and account emails are managed separately.',
  unsubscribeLinkLabel = 'Unsubscribe from New Resource updates',
  unsubscribeUrl,
  appOrigin,
}) {
  const origin = String(appOrigin || DEFAULT_APP_ORIGIN).replace(/\/+$/, '');
  const settingsUrl = `${origin}/Profile/Settings`;
  const footerLine = footerSecondaryNote ?
    `${escapeHtml(footerReason)} ${escapeHtml(footerSecondaryNote)}` :
    escapeHtml(footerReason);

  return [
    '<!DOCTYPE html>',
    '<html lang="en">',
    '<head>',
    '<meta charset="utf-8">',
    '<meta name="viewport" content="width=device-width,initial-scale=1.0">',
    '<meta name="color-scheme" content="dark">',
    '</head>',
    '<body style="margin:0;padding:0;background-color:#0F1F24;color:#F0F2EE;font-family:-apple-system,BlinkMacSystemFont,\'Segoe UI\',Roboto,Helvetica,Arial,sans-serif;">',
    ...(preheader ?
      [
        `<div style="display:none;max-height:0;overflow:hidden;opacity:0;mso-hide:all;">${escapeHtml(preheader)}</div>`,
      ] :
      []),
    '<table role="presentation" cellpadding="0" cellspacing="0" border="0" width="100%" style="background-color:#0F1F24;padding:24px 12px;">',
    '<tr><td align="center">',
    '<table role="presentation" cellpadding="0" cellspacing="0" border="0" width="600" style="width:100%;max-width:600px;background-color:#14272D;border:1px solid #355057;border-radius:14px;overflow:hidden;">',
    // Header bar
    `<tr><td style="background-color:#1B3239;padding:16px 24px;border-bottom:2px solid #E4B66E;">${renderBrandHeaderHtml(origin)}</td></tr>`,
    // Main content
    '<tr><td style="padding:24px 24px 20px;">',
    `<div style="font-size:11px;font-weight:700;letter-spacing:1.4px;text-transform:uppercase;color:#E4B66E;margin:0 0 8px;">${escapeHtml(eyebrow)}</div>`,
    `<h1 style="margin:0 0 12px;font-size:22px;line-height:1.3;font-weight:700;color:#F0F2EE;">${escapeHtml(heading)}</h1>`,
    ...(introHtml ? [`<div style="margin:0 0 18px;font-size:14px;line-height:1.5;color:#B7C1C3;">${introHtml}</div>`] : []),
    contentHtml,
    '</td></tr>',
    // Footer
    '<tr><td style="background-color:#102126;padding:18px 24px;border-top:1px solid #2A434A;font-size:12px;line-height:1.6;color:#8FA1A6;">',
    `<p style="margin:0 0 8px;">${footerLine}</p>`,
    '<p style="margin:0;">',
    `<a href="${escapeHtml(unsubscribeUrl)}" style="color:#F29A81;text-decoration:underline;">${escapeHtml(unsubscribeLinkLabel)}</a>`,
    ' &nbsp;&middot;&nbsp; ',
    `<a href="${escapeHtml(settingsUrl)}" style="color:#F29A81;text-decoration:underline;">Manage notification settings</a>`,
    '</p>',
    '</td></tr>',
    '</table>',
    '</td></tr>',
    '</table>',
    '</body>',
    '</html>',
  ].join('');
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

function isOwnedRiderProfile(riderData, {uid, email}) {
  if (!riderData || typeof riderData !== 'object') return false;
  const ownerUid = typeof riderData.ownerUid === 'string' ? riderData.ownerUid.trim() : '';
  if (ownerUid) {
    return Boolean(uid && ownerUid === uid);
  }
  const profileEmail = normalizeEmail(riderData.email);
  const normalized = normalizeEmail(email);
  return Boolean(profileEmail && normalized && profileEmail === normalized);
}

async function resolveOwnedRiderProfileId(db, prefs, authUser) {
  const requestedId = typeof prefs.riderProfileId === 'string' ? prefs.riderProfileId.trim() : '';
  if (requestedId) {
    const snap = await db.collection(RIDER_PROFILE_COLLECTION).doc(requestedId).get();
    if (snap.exists && isOwnedRiderProfile(snap.data(), authUser)) {
      return snap.id;
    }
    return null;
  }

  const canonicalId = authUser.email ? profileIdForEmail(authUser.email) : '';
  if (canonicalId) {
    const snap = await db.collection(RIDER_PROFILE_COLLECTION).doc(canonicalId).get();
    if (snap.exists && isOwnedRiderProfile(snap.data(), authUser)) {
      return snap.id;
    }
  }

  if (authUser.uid) {
    const ownedSnap = await db
        .collection(RIDER_PROFILE_COLLECTION)
        .where('ownerUid', '==', authUser.uid)
        .get();
    for (const doc of ownedSnap.docs) {
      if (isOwnedRiderProfile(doc.data(), authUser)) {
        return doc.id;
      }
    }
  }

  return null;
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
    typeof docData.riderProfileId === 'string' ? docData.riderProfileId.trim() : '';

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
  const thumbnailUrl = safeHttpUrl(resourceData.thumbnail || resourceData.coverImageUrl);
  const descriptionSnippet = truncateText(resourceData.description, 200);

  const subject = `New Resource for ${primarySkill.name}`;
  const sourceSuffix = sourceLabel ? ` (${sourceLabel})` : '';
  const horseNames = matchedHorses.map((h) => h.name);
  const horseLine = horseNames.length > 0 ?
    `Selected horse${horseNames.length > 1 ? 's' : ''}: ${horseNames.join(', ')}` :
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

  const skillChipsHtml = skillNames
      .map(
          (name) =>
            '<span style="display:inline-block;margin:0 6px 6px 0;padding:4px 10px;' +
            'background-color:#2C4B53;border:1px solid #4E6D75;border-radius:999px;' +
            `font-size:12px;font-weight:600;color:#F29A81;">${escapeHtml(name)}</span>`,
      )
      .join('');

  const horseBadgeHtml = horseNames.length > 0 ?
    '<span style="display:inline-block;margin:0 6px 6px 0;padding:4px 10px;' +
    'background-color:#263D44;border:1px solid #594E36;border-radius:999px;' +
    `font-size:12px;font-weight:600;color:#E4B66E;">For ${escapeHtml(horseNames.join(', '))}</span>` :
    '';

  const cardHtml = [
    '<table role="presentation" cellpadding="0" cellspacing="0" border="0" width="100%" style="background-color:#203B42;border:1px solid #425A60;border-radius:12px;overflow:hidden;">',
    ...(thumbnailUrl ?
      [
        `<tr><td style="padding:0;"><a href="${escapeHtml(resourceLink)}" style="text-decoration:none;"><img src="${escapeHtml(thumbnailUrl)}" width="552" alt="${escapeHtml(resourceTitle)}" style="display:block;width:100%;max-height:240px;object-fit:cover;border-bottom:1px solid #355057;"></a></td></tr>`,
      ] :
      []),
    '<tr><td style="padding:20px;">',
    `<div style="margin:0 0 10px;">${skillChipsHtml}${horseBadgeHtml}</div>`,
    `<div style="margin:0 0 6px;font-size:19px;line-height:1.35;font-weight:700;color:#F0F2EE;">${escapeHtml(resourceTitle)}</div>`,
    ...(sourceLabel ?
      [
        `<div style="margin:0 0 12px;font-size:13px;color:#B7C1C3;">${escapeDomainDisplay(sourceLabel)}</div>`,
      ] :
      []),
    ...(descriptionSnippet ?
      [
        `<p style="margin:0 0 18px;font-size:14px;line-height:1.55;color:#D3DCDE;">${escapeHtml(descriptionSnippet)}</p>`,
      ] :
      ['<div style="height:10px;"></div>']),
    `<a href="${escapeHtml(resourceLink)}" style="display:inline-block;padding:12px 22px;background-color:#F29A81;color:#14272D;font-size:14px;font-weight:700;text-decoration:none;border-radius:8px;">Open Resource &rarr;</a>`,
    '</td></tr>',
    '</table>',
  ].join('');

  const html = renderAppDarkEmailShell({
    preheader: `${resourceTitle}${sourceLabel ? ` · ${sourceLabel}` : ''}`,
    eyebrow: 'NEW RESOURCE FOR YOUR SKILLS',
    heading: subject,
    introHtml: `Shared for ${skillNames.map((n) => `<strong style="color:#F0F2EE;">${escapeHtml(n)}</strong>`).join(', ')}.`,
    contentHtml: cardHtml,
    footerReason: 'You received this because "New Resources for skills I\'m learning" is turned on.',
    unsubscribeUrl,
    appOrigin,
  });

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
    const cardsHtml = [];
    for (const item of groupItems) {
      const resourceTitle =
        typeof item.resourceData.name === 'string' && item.resourceData.name.trim() ?
          item.resourceData.name.trim() :
          'Shared Resource';
      const sourceLabel =
        (typeof item.resourceData.sourceName === 'string' && item.resourceData.sourceName.trim()) ||
        hostFromUrl(item.resourceData.url);
      const link = resourceDeepLink(appOrigin, item.resourceId);
      const thumbnailUrl = safeHttpUrl(
          item.resourceData.thumbnail || item.resourceData.coverImageUrl,
      );
      const descriptionSnippet = truncateText(item.resourceData.description, 140);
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

      cardsHtml.push([
        '<table role="presentation" cellpadding="0" cellspacing="0" border="0" width="100%" style="background-color:#203B42;border:1px solid #425A60;border-radius:10px;margin:0 0 10px;">',
        '<tr>',
        ...(thumbnailUrl ?
          [
            `<td width="100" valign="top" style="padding:12px 0 12px 12px;"><a href="${escapeHtml(link)}" style="text-decoration:none;"><img src="${escapeHtml(thumbnailUrl)}" width="88" height="66" alt="${escapeHtml(resourceTitle)}" style="display:block;width:88px;height:66px;object-fit:cover;border-radius:6px;border:1px solid #355057;"></a></td>`,
          ] :
          []),
        '<td valign="top" style="padding:12px 14px;">',
        `<a href="${escapeHtml(link)}" style="font-size:15px;line-height:1.35;font-weight:700;color:#F0F2EE;text-decoration:none;">${escapeHtml(resourceTitle)}</a>`,
        ...(sourceLabel ?
          [
            `<div style="margin:3px 0 0;font-size:12px;color:#B7C1C3;">${escapeDomainDisplay(sourceLabel)}</div>`,
          ] :
          []),
        ...(descriptionSnippet ?
          [
            `<p style="margin:6px 0 0;font-size:13px;line-height:1.45;color:#D3DCDE;">${escapeHtml(descriptionSnippet)}</p>`,
          ] :
          []),
        ...(notes.length > 0 ?
          [
            `<div style="margin:6px 0 0;font-size:12px;font-weight:600;color:#E4B66E;">${escapeHtml(notes.join(' · '))}</div>`,
          ] :
          []),
        `<div style="margin:8px 0 0;"><a href="${escapeHtml(link)}" style="font-size:13px;font-weight:700;color:#F29A81;text-decoration:none;">Open &rarr;</a></div>`,
        '</td>',
        '</tr>',
        '</table>',
      ].join(''));
    }
    textLines.push('');
    htmlGroups.push([
      '<div style="margin:0 0 18px;">',
      `<div style="margin:0 0 10px;padding:0 0 6px;border-bottom:1px solid #355057;font-size:14px;font-weight:700;color:#F29A81;">${escapeHtml(skillName)}</div>`,
      cardsHtml.join(''),
      '</div>',
    ].join(''));
  }

  textLines.push(
      '---',
      'You received this weekly roundup for "New Resources for skills I\'m learning".',
      'Connection requests and account emails are managed separately.',
      `Unsubscribe from New Resource alerts: ${unsubscribeUrl}`,
  );

  const html = renderAppDarkEmailShell({
    preheader: `${totalCount} new Resource${totalCount === 1 ? '' : 's'} matching skills you're learning`,
    eyebrow: 'WEEKLY ROUNDUP',
    heading: 'Weekly Resource Roundup',
    introHtml: `Here ${totalCount === 1 ? 'is a new Resource' : `are ${totalCount} new Resources`} matching skills you&#39;re learning:`,
    contentHtml: htmlGroups.join(''),
    footerReason: 'You received this weekly roundup for "New Resources for skills I\'m learning".',
    unsubscribeUrl,
    appOrigin,
  });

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
  excludeTokens = [],
}) {
  if (!messaging || typeof messaging.sendEachForMulticast !== 'function') {
    return {
      sentCount: 0,
      failedCount: 0,
      tokenCount: 0,
      stalePruned: 0,
      sentTokens: [],
      failedTokens: [],
      skipped: true,
    };
  }
  const excludedSet = new Set(
      (Array.isArray(excludeTokens) ? excludeTokens : [])
          .filter((t) => typeof t === 'string' && t.trim())
          .map((t) => t.trim()),
  );
  const tokensCol = db
      .collection(TOKEN_PARENTS_COLLECTION)
      .doc(normalizeEmail(recipientEmail))
      .collection('tokens');
  const tokensSnap = await tokensCol.get();
  const entries = [];
  const seenTokens = new Set();
  for (const doc of tokensSnap.docs) {
    const token = (doc.data() && doc.data().token) || doc.id;
    if (typeof token !== 'string') continue;
    const trimmed = token.trim();
    if (!trimmed || seenTokens.has(trimmed) || excludedSet.has(trimmed)) continue;
    seenTokens.add(trimmed);
    entries.push({docId: doc.id, token: trimmed});
  }
  if (entries.length === 0) {
    return {
      sentCount: 0,
      failedCount: 0,
      tokenCount: 0,
      stalePruned: 0,
      sentTokens: [],
      failedTokens: [],
      skipped: true,
    };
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
  let failedCount = 0;
  const sentTokens = [];
  const failedTokens = [];
  const staleDocIds = [];
  const responses = Array.isArray(response?.responses) ? response.responses : [];
  responses.forEach((item, index) => {
    const entry = entries[index];
    if (item && item.success) {
      sentCount += 1;
      if (entry) sentTokens.push(entry.token);
    } else if (STALE_TOKEN_ERROR_CODES.has(item?.error?.code)) {
      if (entry) staleDocIds.push(entry.docId);
    } else {
      failedCount += 1;
      if (entry) failedTokens.push(entry.token);
    }
  });
  for (const docId of staleDocIds) {
    await tokensCol.doc(docId).delete().catch(() => {});
  }
  if (responses.length === 0 && typeof response?.successCount === 'number') {
    sentCount = response.successCount;
    if (typeof response?.failureCount === 'number') {
      failedCount = response.failureCount;
    }
    if (failedCount === 0 && sentCount === tokens.length) {
      sentTokens.push(...tokens);
    }
  }
  return {
    sentCount,
    failedCount,
    tokenCount: tokens.length,
    stalePruned: staleDocIds.length,
    sentTokens,
    failedTokens,
  };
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
    const riderProfileId = await resolveOwnedRiderProfileId(db, prefs, authUser);
    if (riderProfileId) {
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

function isDeliveryCompleted(docData) {
  if (!docData || typeof docData !== 'object') return false;
  if (docData.status === 'sent') return true;
  if (docData.status === 'failed' || docData.status === 'partial_failure' || docData.status === 'pending') {
    return false;
  }
  // Backward compatibility for historical delivery docs written without `status`.
  return toMillis(docData.sentAtMs) !== null;
}

function readSentChannels(docData) {
  if (!docData || typeof docData !== 'object') return [];
  const raw = Array.isArray(docData.sentChannels) ?
    docData.sentChannels :
    (Array.isArray(docData.channels) ? docData.channels : []);
  return Array.from(new Set(raw.filter((ch) => ch === 'email' || ch === 'push')));
}

async function claimOrResumeDeliveryRecord(db, deliveryId, requestedChannels, payload, nowFn) {
  const ref = db.collection(DELIVERIES_COLLECTION).doc(deliveryId);
  const runClaim = async (tx) => {
    const snap = tx ? await tx.get(ref) : await ref.get();
    const nowMs = nowFn();
    if (!snap.exists) {
      const nextDoc = {
        ...payload,
        status: 'pending',
        requestedChannels,
        sentChannels: [],
        sentPushTokens: [],
        failedPushTokens: [],
        failedChannels: [],
        channels: [],
        attemptCount: 1,
        claimedAtMs: nowMs,
        updatedAtMs: nowMs,
      };
      if (tx) {
        tx.set(ref, nextDoc);
      } else {
        await ref.set(nextDoc);
      }
      return {
        proceed: true,
        channelsToSend: [...requestedChannels],
        alreadySentChannels: [],
        alreadySentPushTokens: [],
        attemptCount: 1,
      };
    }

    const existing = snap.data() || {};
    if (isDeliveryCompleted(existing)) {
      return {proceed: false, reason: 'already_sent'};
    }

    const alreadySent = readSentChannels(existing);
    const alreadySentPushTokens = Array.from(
        new Set(
            (Array.isArray(existing.sentPushTokens) ? existing.sentPushTokens : [])
                .filter((t) => typeof t === 'string' && t.trim())
                .map((t) => t.trim()),
        ),
    );
    const alreadySentSet = new Set(alreadySent);
    const remaining = requestedChannels.filter((ch) => !alreadySentSet.has(ch));
    if (remaining.length === 0) {
      return {proceed: false, reason: 'already_sent'};
    }

    const claimedAtMs = toMillis(existing.claimedAtMs) || 0;
    if (existing.status === 'pending' && nowMs - claimedAtMs < DELIVERY_CLAIM_LEASE_MS) {
      return {proceed: false, reason: 'in_flight'};
    }

    const attemptCount = (typeof existing.attemptCount === 'number' ? existing.attemptCount : 0) + 1;
    const nextDoc = {
      ...existing,
      ...payload,
      status: 'pending',
      requestedChannels,
      sentChannels: alreadySent,
      sentPushTokens: alreadySentPushTokens,
      channels: alreadySent,
      failedChannels: remaining,
      attemptCount,
      claimedAtMs: nowMs,
      updatedAtMs: nowMs,
    };
    if (tx) {
      tx.set(ref, nextDoc);
    } else {
      await ref.set(nextDoc);
    }
    return {
      proceed: true,
      channelsToSend: remaining,
      alreadySentChannels: alreadySent,
      alreadySentPushTokens,
      attemptCount,
    };
  };

  if (typeof db.runTransaction === 'function') {
    return db.runTransaction(runClaim);
  }
  return runClaim(null);
}

// Pre-seeds `ResourceNotificationState/{resourceId}` for existing/repaired
// Resources so legacy backfills and historical repairs produce zero alerts.
async function seedResourceNotificationBaseline(db, resourceId, canonicalSkillIds = [], {
  reason = 'legacy_backfill',
  suppressDurationMs = 0,
  nowFn = Date.now,
} = {}) {
  const trimmedId = typeof resourceId === 'string' ? resourceId.trim() : '';
  if (!trimmedId) {
    throw new Error('resourceId is required to seed notification baseline');
  }
  const ref = db.collection(RESOURCE_STATE_COLLECTION).doc(trimmedId);
  const nowMs = nowFn();
  const normalizedSkills = Array.from(
      new Set(
          (Array.isArray(canonicalSkillIds) ? canonicalSkillIds : [])
              .filter((id) => typeof id === 'string' && id.trim())
              .map((id) => id.trim()),
      ),
  );

  const applySeed = async (tx) => {
    const snap = tx ? await tx.get(ref) : await ref.get();
    const prev = snap.exists ? snap.data() || {} : {};
    const prevKnown = Array.isArray(prev.knownSkillIds) ? prev.knownSkillIds : [];
    const prevPending = Array.isArray(prev.pendingSkillIds) ? prev.pendingSkillIds : [];
    const unionKnown = Array.from(new Set([...prevKnown, ...normalizedSkills]));
    const knownSet = new Set(unionKnown);
    const nextPending = prevPending.filter((id) => !knownSet.has(id));
    const nextState = {
      ...prev,
      resourceId: trimmedId,
      knownSkillIds: unionKnown,
      pendingSkillIds: nextPending,
      baselineSeededAtMs: nowMs,
      baselineReason: reason,
      updatedAtMs: nowMs,
      ...(suppressDurationMs > 0 ? {suppressUntilMs: nowMs + suppressDurationMs} : {}),
    };
    if (tx) {
      tx.set(ref, nextState);
    } else {
      await ref.set(nextState);
    }
    return nextState;
  };

  return typeof db.runTransaction === 'function' ?
    db.runTransaction(applySeed) :
    applySeed(null);
}

// Each committed page removes itself from the next query. Retrying a failed
// event picks up the remaining bookmarks. A delayed delete must never remove
// bookmarks for a newly created Resource that reused the same ID.
async function removeDeletedResourceFromSaved(db, resourceId) {
  const resource = db.collection('Resources').doc(resourceId);
  const saved = db.collection(RIDER_PROFILE_COLLECTION)
      .where('savedResourcesList', 'array-contains', resourceId)
      .limit(SAVED_RESOURCE_PAGE_SIZE)
      .select();
  let more;
  do {
    more = await db.runTransaction(async (tx) => {
      if ((await tx.get(resource)).exists) return false;
      const page = await tx.get(saved);
      for (const rider of page.docs) {
        tx.update(rider.ref, {savedResourcesList: FieldValue.arrayRemove(resourceId)});
      }
      return page.docs.length === SAVED_RESOURCE_PAGE_SIZE;
    });
  } while (more);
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
  throwOnRetryableFailure = false,
  maxRetryAgeMs = MAX_RETRY_EVENT_AGE_MS,
} = {}) {
  return async (event) => {
    const resourceId = event?.params?.resourceId;
    if (!resourceId) return {status: 'ignored', reason: 'missing_resource_id'};

    const afterSnap = event?.data?.after;
    if (!afterSnap || !afterSnap.exists) {
      if (afterSnap?.exists === false && event?.data?.before?.exists === true) {
        await removeDeletedResourceFromSaved(db, resourceId);
      }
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

    const beforeSnap = event?.data?.before;
    const beforeData = beforeSnap && beforeSnap.exists ? beforeSnap.data() || {} : null;
    const beforeVisibleCanonicalIds =
      beforeData && isResourceVisible(beforeData) ?
        resolveCanonicalSkillIds(beforeData.skillTreeIds, skillsIndex) :
        [];

    // Compute unfinished skills without marking them permanently completed
    // until all recipients succeed. Also seed unbaselined historical updates
    // from `before` and honor explicit repair suppression windows.
    const stateRef = db.collection(RESOURCE_STATE_COLLECTION).doc(resourceId);
    const prepareTransition = async (tx) => {
      const nowMs = nowFn();
      const stateSnap = tx ? await tx.get(stateRef) : await stateRef.get();
      const stateData = stateSnap.exists ? stateSnap.data() || {} : null;

      if (stateData) {
        const suppressUntilMs = toMillis(stateData.suppressUntilMs);
        if (suppressUntilMs !== null && nowMs <= suppressUntilMs) {
          const prevKnown = Array.isArray(stateData.knownSkillIds) ? stateData.knownSkillIds : [];
          const unionKnown = Array.from(new Set([...prevKnown, ...currentCanonicalIds]));
          const knownSet = new Set(unionKnown);
          const nextPending = (Array.isArray(stateData.pendingSkillIds) ? stateData.pendingSkillIds : [])
              .filter((id) => !knownSet.has(id));
          const nextState = {
            ...stateData,
            resourceId,
            knownSkillIds: unionKnown,
            pendingSkillIds: nextPending,
            updatedAtMs: nowMs,
          };
          if (tx) {
            tx.set(stateRef, nextState);
          } else {
            await stateRef.set(nextState);
          }
          return {suppressed: true, candidateSkillIds: []};
        }
      }

      const prevKnownList = stateData && Array.isArray(stateData.knownSkillIds) ?
        stateData.knownSkillIds.filter((id) => typeof id === 'string') :
        beforeVisibleCanonicalIds;
      const prevKnown = new Set(prevKnownList);
      const prevPending = new Set(
          stateData && Array.isArray(stateData.pendingSkillIds) ?
            stateData.pendingSkillIds.filter((id) => typeof id === 'string') :
            [],
      );

      const candidateSkillIds = currentCanonicalIds.filter((id) => !prevKnown.has(id));
      if (candidateSkillIds.length === 0) {
        if (!stateSnap.exists && prevKnownList.length > 0) {
          const baselineState = {
            resourceId,
            knownSkillIds: Array.from(prevKnown),
            pendingSkillIds: [],
            baselineSeededAtMs: nowMs,
            baselineReason: 'existing_visible_resource_edit',
            updatedAtMs: nowMs,
          };
          if (tx) {
            tx.set(stateRef, baselineState);
          } else {
            await stateRef.set(baselineState);
          }
        }
        return {suppressed: false, candidateSkillIds: []};
      }

      const nextPending = Array.from(new Set([...prevPending, ...candidateSkillIds]));
      const nextState = {
        ...(stateData || {}),
        resourceId,
        knownSkillIds: Array.from(prevKnown),
        pendingSkillIds: nextPending,
        updatedAtMs: nowMs,
      };
      if (tx) {
        tx.set(stateRef, nextState);
      } else {
        await stateRef.set(nextState);
      }
      return {suppressed: false, candidateSkillIds};
    };

    const transition = typeof db.runTransaction === 'function' ?
      await db.runTransaction(prepareTransition) :
      await prepareTransition(null);

    if (transition.suppressed) {
      return {status: 'ignored', reason: 'suppressed_for_repair'};
    }
    const newlyAddedSkillIds = transition.candidateSkillIds;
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
      failedDeliveries: 0,
    };
    let inFlightSkipped = 0;

    for (const prefDoc of prefsSnap.docs) {
      try {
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
          if (!prefs.emailEnabled) continue;
          const deliverySnap = await db.collection(DELIVERIES_COLLECTION).doc(deliveryId).get();
          if (deliverySnap.exists && isDeliveryCompleted(deliverySnap.data())) continue;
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

        const requestedChannels = [
          ...(prefs.pushEnabled ? ['push'] : []),
          ...(prefs.emailEnabled ? ['email'] : []),
        ];
        if (requestedChannels.length === 0) continue;

        const metadata = {
          uid: prefs.uid,
          riderEmail: authUser.email,
          resourceId,
          mode: 'instant',
          skillIds: match.matchedSkills.map((s) => s.id),
          skillNames: match.matchedSkills.map((s) => s.name),
          horseIds: match.matchedHorses.map((h) => h.id),
        };
        const claim = await claimOrResumeDeliveryRecord(
            db,
            deliveryId,
            requestedChannels,
            metadata,
            nowFn,
        );
        if (!claim.proceed) {
          if (claim.reason === 'in_flight') {
            inFlightSkipped += 1;
          }
          continue;
        }

        const sentChannels = new Set(claim.alreadySentChannels);
        const sentPushTokens = new Set(claim.alreadySentPushTokens || []);
        let failedPushTokens = [];
        const failedChannels = [];
        const errors = [];

        if (claim.channelsToSend.includes('push')) {
          try {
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
              excludeTokens: Array.from(sentPushTokens),
            });
            for (const tok of pushResult.sentTokens || []) {
              sentPushTokens.add(tok);
            }
            failedPushTokens = Array.isArray(pushResult.failedTokens) ? pushResult.failedTokens : [];
            if (pushResult.failedCount > 0) {
              failedChannels.push('push');
              errors.push(`push_partial_or_failed:${pushResult.failedCount}`);
            } else if (pushResult.sentCount > 0 || sentPushTokens.size > 0) {
              sentChannels.add('push');
            }
          } catch (err) {
            failedChannels.push('push');
            errors.push(`push:${err?.message || String(err)}`);
            logger.error('Instant push notification delivery failed', {
              uid: prefs.uid,
              resourceId,
              error: err?.message || String(err),
            });
          }
        }

        if (claim.channelsToSend.includes('email')) {
          if (typeof sendEmail !== 'function') {
            failedChannels.push('email');
            errors.push('email_sender_unavailable');
          } else {
            try {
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
              const emailResult = await sendEmail(authUser.email, {
                ...emailPayload,
                idempotencyKey: `instant-${deliveryId}`,
              });
              if (emailResult && emailResult.sent) {
                sentChannels.add('email');
              } else {
                failedChannels.push('email');
                errors.push(`email:${emailResult?.reason || 'not_sent'}`);
              }
            } catch (err) {
              failedChannels.push('email');
              errors.push(`email:${err?.message || String(err)}`);
              logger.error('Instant email notification delivery failed', {
                uid: prefs.uid,
                resourceId,
                error: err?.message || String(err),
              });
            }
          }
        }

        const sentList = Array.from(sentChannels);
        const sentPushTokenList = Array.from(sentPushTokens);
        const nowMs = nowFn();
        const hasPartialProgress = sentList.length > 0 || sentPushTokenList.length > 0;
        const deliveryStatus = failedChannels.length === 0 ?
          'sent' :
          (hasPartialProgress ? 'partial_failure' : 'failed');

        await db.collection(DELIVERIES_COLLECTION).doc(deliveryId).set({
          ...metadata,
          status: deliveryStatus,
          requestedChannels,
          sentChannels: sentList,
          sentPushTokens: sentPushTokenList,
          failedPushTokens,
          channels: sentList,
          failedChannels,
          attemptCount: claim.attemptCount,
          lastError: errors.length > 0 ? errors.join('; ') : null,
          updatedAtMs: nowMs,
          ...(deliveryStatus === 'sent' ? {sentAtMs: nowMs} : {}),
        });

        if (deliveryStatus === 'sent') {
          summary.instantDeliveries += 1;
        } else {
          summary.failedDeliveries += 1;
        }
      } catch (err) {
        summary.failedDeliveries += 1;
        logger.error('Unexpected error processing notification recipient', {
          prefDocId: prefDoc.id,
          resourceId,
          error: err?.message || String(err),
        });
      }
    }

    if (summary.failedDeliveries === 0 && inFlightSkipped === 0) {
      const finalizeState = async (tx) => {
        const nowMs = nowFn();
        const stateSnap = tx ? await tx.get(stateRef) : await stateRef.get();
        const prev = stateSnap.exists ? stateSnap.data() || {} : {};
        const prevKnown = Array.isArray(prev.knownSkillIds) ? prev.knownSkillIds : [];
        const prevPending = Array.isArray(prev.pendingSkillIds) ? prev.pendingSkillIds : [];
        const completedSet = new Set(newlyAddedSkillIds);
        const nextKnown = Array.from(new Set([...prevKnown, ...newlyAddedSkillIds]));
        const nextPending = prevPending.filter((id) => !completedSet.has(id));
        const nextState = {
          ...prev,
          resourceId,
          knownSkillIds: nextKnown,
          pendingSkillIds: nextPending,
          updatedAtMs: nowMs,
        };
        if (tx) {
          tx.set(stateRef, nextState);
        } else {
          await stateRef.set(nextState);
        }
      };
      if (typeof db.runTransaction === 'function') {
        await db.runTransaction(finalizeState);
      } else {
        await finalizeState(null);
      }
    } else {
      summary.status = 'partial_failure';
      if (throwOnRetryableFailure && summary.failedDeliveries > 0) {
        const eventAgeMs = Math.max(0, nowFn() - eventMs);
        if (eventAgeMs <= maxRetryAgeMs) {
          const retryErr = new Error(
              `Retryable notification delivery failure for Resource ${resourceId}: ` +
              `${summary.failedDeliveries} recipient(s) failed`,
          );
          retryErr.code = 'NOTIFICATION_DELIVERY_RETRYABLE';
          retryErr.summary = summary;
          throw retryErr;
        }
        logger.error('Dropping retry for expired notification event past maxRetryAgeMs', {
          resourceId,
          eventAgeMs,
          maxRetryAgeMs,
          failedDeliveries: summary.failedDeliveries,
        });
      }
    }

    return summary;
  };
}

function buildWeeklyClaimId(uid, resourceIds) {
  const sorted = Array.from(new Set(resourceIds)).sort();
  const digest = crypto
      .createHash('sha256')
      .update(`${uid}:${sorted.join(',')}`)
      .digest('hex')
      .slice(0, 24);
  return `${uid}__${digest}`;
}

async function claimWeeklyRoundupBatch(db, claimId, {uid, resourceIds}, nowFn) {
  const ref = db.collection(WEEKLY_CLAIMS_COLLECTION).doc(claimId);
  const runClaim = async (tx) => {
    const nowMs = nowFn();
    const snap = tx ? await tx.get(ref) : await ref.get();
    if (snap.exists) {
      const existing = snap.data() || {};
      if (existing.status === 'sent') {
        return {proceed: false, reason: 'already_sent'};
      }
      const claimedAtMs = toMillis(existing.claimedAtMs) || 0;
      if (existing.status === 'pending' && nowMs - claimedAtMs < WEEKLY_CLAIM_LEASE_MS) {
        return {proceed: false, reason: 'in_flight'};
      }
    }
    const attemptCount = (snap.exists && typeof snap.data()?.attemptCount === 'number' ?
      snap.data().attemptCount :
      0) + 1;
    const nextDoc = {
      claimId,
      uid,
      resourceIds,
      status: 'pending',
      attemptCount,
      claimedAtMs: nowMs,
      updatedAtMs: nowMs,
    };
    if (tx) {
      tx.set(ref, nextDoc);
    } else {
      await ref.set(nextDoc);
    }
    return {proceed: true, attemptCount};
  };

  return typeof db.runTransaction === 'function' ?
    db.runTransaction(runClaim) :
    runClaim(null);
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
    return {emailsSent: 0, recipientsProcessed: 0, itemsIncluded: 0, failedRecipients: 0};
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
  let failedRecipients = 0;

  for (const [uid, queueDocs] of byUid.entries()) {
    try {
      const prefSnap = await db.collection(PREFERENCES_COLLECTION).doc(uid).get();
      const prefs = prefSnap.exists ? normalizePreferencesDoc(prefSnap.data(), uid) : null;

      if (!prefs || prefs.mode !== 'weekly' || !prefs.emailEnabled) {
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
        if (existingDelivery.exists && isDeliveryCompleted(existingDelivery.data())) {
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

      const itemResourceIds = validItems.map((i) => i.resourceId).sort();
      const claimId = buildWeeklyClaimId(uid, itemResourceIds);
      const claim = await claimWeeklyRoundupBatch(
          db,
          claimId,
          {uid, resourceIds: itemResourceIds},
          nowFn,
      );
      if (!claim.proceed) {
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
      let lastError = null;
      if (typeof sendEmail === 'function') {
        try {
          const result = await sendEmail(authUser.email, {
            ...emailPayload,
            idempotencyKey: `weekly-${claimId}`,
          });
          sent = Boolean(result && result.sent);
          if (!sent) {
            lastError = result?.reason || 'not_sent';
          }
        } catch (err) {
          lastError = err?.message || String(err);
          logger.error('Weekly roundup email delivery failed', {
            uid,
            error: lastError,
          });
        }
      } else {
        lastError = 'email_sender_unavailable';
      }

      if (sent) {
        emailsSent += 1;
        itemsIncluded += validItems.length;
        const sentAtMs = nowFn();
        await db.collection(WEEKLY_CLAIMS_COLLECTION).doc(claimId).set({
          claimId,
          uid,
          resourceIds: itemResourceIds,
          status: 'sent',
          attemptCount: claim.attemptCount,
          sentAtMs,
          updatedAtMs: sentAtMs,
        }, {merge: true});
        for (const item of validItems) {
          await db.collection(DELIVERIES_COLLECTION).doc(item.deliveryId).set({
            uid,
            riderEmail: authUser.email,
            resourceId: item.resourceId,
            mode: 'weekly',
            status: 'sent',
            requestedChannels: ['email'],
            sentChannels: ['email'],
            channels: ['email'],
            failedChannels: [],
            skillIds: item.matchedSkills.map((s) => s.id),
            skillNames: item.matchedSkills.map((s) => s.name),
            horseIds: item.matchedHorses.map((h) => h.id),
            sentAtMs,
            updatedAtMs: sentAtMs,
          });
        }
        await markQueueDocs(includedDocs, 'sent', nowFn);
      } else {
        failedRecipients += 1;
        await db.collection(WEEKLY_CLAIMS_COLLECTION).doc(claimId).set({
          claimId,
          uid,
          resourceIds: itemResourceIds,
          status: 'failed',
          attemptCount: claim.attemptCount,
          lastError,
          updatedAtMs: nowFn(),
        }, {merge: true});
        await markQueueDocs(includedDocs, 'pending', nowFn, {lastError});
      }
    } catch (err) {
      failedRecipients += 1;
      logger.error('Unexpected error processing weekly roundup recipient', {
        uid,
        error: err?.message || String(err),
      });
    }
  }

  return {
    emailsSent,
    recipientsProcessed: byUid.size,
    itemsIncluded,
    failedRecipients,
  };
}

async function markQueueDocs(docs, status, nowFn, extraFields = {}) {
  for (const doc of docs) {
    await doc.ref.set(
        {
          ...(doc.data ? doc.data() : {}),
          ...extraFields,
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
          '<p style="margin:0;color:#B7C1C3;line-height:1.5;">Open <strong style="color:#F0F2EE;">Settings &rarr; Notifications</strong> in Horse &amp; Rider\'s Companion to update your alert preferences.</p>' +
          '</div></div></body></html>',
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

    const settingsUrl = `${origin}/Profile/Settings`;
    res.status(200).send(
        '<!DOCTYPE html><html><body style="margin:0;padding:32px 16px;background:#0F1F24;color:#F0F2EE;font-family:-apple-system,BlinkMacSystemFont,\'Segoe UI\',Roboto,sans-serif;">' +
        '<div style="max-width:540px;margin:0 auto;background:#14272D;border:1px solid #355057;border-radius:14px;overflow:hidden;">' +
        brandBar +
        '<div style="padding:24px;">' +
        '<h2 style="margin:0 0 10px;color:#F0F2EE;">Unsubscribed from New Resource updates</h2>' +
        '<p style="margin:0 0 16px;color:#B7C1C3;line-height:1.5;">You will no longer receive emails or push alerts for "New Resources for skills I\'m learning". Connection requests and account emails are unaffected.</p>' +
        `<p style="margin:0;"><a href="${escapeHtml(settingsUrl)}" style="color:#F29A81;font-weight:600;">Manage Notification Settings</a></p>` +
        '</div></div></body></html>',
    );
  };
}

module.exports = {
  DELIVERIES_COLLECTION,
  PREFERENCES_COLLECTION,
  RESOURCE_STATE_COLLECTION,
  STALE_TOKEN_ERROR_CODES,
  TOKEN_PARENTS_COLLECTION,
  WEEKLY_CLAIMS_COLLECTION,
  WEEKLY_QUEUE_COLLECTION,
  claimWeeklyRoundupBatch,
  escapeHtml,
  formatInstantEmail,
  formatPushPayload,
  formatWeeklyRoundupEmail,
  getLearningSkillIdsForProfile,
  isAuthorizedHorseReader,
  isDeliveryCompleted,
  isOwnedRiderProfile,
  isOwnResource,
  isResourceVisible,
  loadActiveSkillsIndex,
  normalizeEmail,
  normalizePreferencesDoc,
  onResourceWrittenHandler,
  profileIdForEmail,
  renderAppDarkEmailShell,
  renderBrandHeaderHtml,
  resolveCanonicalSkillIds,
  resolveOwnedRiderProfileId,
  resolveVerifiedRecipientAuth,
  runWeeklyResourceRoundup,
  seedResourceNotificationBaseline,
  toMillis,
  unsubscribeResourceNotificationsHandler,
};
