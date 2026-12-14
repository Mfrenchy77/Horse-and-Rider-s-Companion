'use strict';

const {HttpsError} = require('firebase-functions/v2/https');
const seed = require('./dictionary_seed.json');

const WORD_GROUPS_SCHEMA_VERSION = 1;
const GROUP_ID_REGEX = /^grp_[a-z0-9_]{2,60}$/;
const SLUG_REGEX = /^[a-z0-9]+(?:-[a-z0-9]+)*$/;
const EMAIL_PATTERN = /[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}/i;
const MAX_GROUPS = 200;
const MAX_SENSES_PER_GROUP = 12;
const MAX_LOOKUP_KEYS_PER_GROUP = 20;
const MAX_ROUTE_ALIASES_PER_GROUP = 20;
const MAX_MANIFEST_JSON_BYTES = 200 * 1024;
const DEFAULT_SERVER_GROUPS_CACHE_TTL_MS = 5 * 60 * 1000;

const DEFAULT_WORD_GROUPS = Object.freeze([
  Object.freeze({
    groupId: 'grp_pace',
    slug: 'pace',
    headword: 'Pace',
    lookupKeys: Object.freeze(['pace', 'pacing', 'paces']),
    routeAliases: Object.freeze([]),
    senses: Object.freeze([
      Object.freeze({entryId: 'pace-speed', label: 'Speed', order: 1}),
      Object.freeze({entryId: 'pace-gait', label: 'Gait', order: 2}),
    ]),
  }),
  Object.freeze({
    groupId: 'grp_optimum_time',
    slug: 'optimum-time',
    headword: 'Optimum Time',
    lookupKeys: Object.freeze(['optimum time', 'optimum-time']),
    routeAliases: Object.freeze([]),
    senses: Object.freeze([
      Object.freeze({entryId: 'optimum-time', label: 'Jumping', order: 1}),
      Object.freeze({entryId: 'optimum-time-eventing', label: 'Eventing', order: 2}),
    ]),
  }),
  Object.freeze({
    groupId: 'grp_barrel',
    slug: 'barrel',
    headword: 'Barrel',
    lookupKeys: Object.freeze(['barrel', 'barrels']),
    routeAliases: Object.freeze([]),
    senses: Object.freeze([
      Object.freeze({entryId: 'barrel-horse', label: 'Anatomy', order: 1}),
      Object.freeze({entryId: 'barrel-pattern-marker', label: 'Pattern Marker', order: 2}),
      Object.freeze({entryId: 'vaulting-barrel', label: 'Vaulting Apparatus', order: 3}),
    ]),
  }),
  Object.freeze({
    groupId: 'grp_right_of_way',
    slug: 'right-of-way',
    headword: 'Right of Way',
    lookupKeys: Object.freeze(['right of way', 'right-of-way']),
    routeAliases: Object.freeze([]),
    senses: Object.freeze([
      Object.freeze({entryId: 'right-of-way-trail', label: 'Trail', order: 1}),
      Object.freeze({entryId: 'right-of-way-polo', label: 'Polo', order: 2}),
    ]),
  }),
]);

const DEFAULT_WORD_GROUPS_MANIFEST = Object.freeze({
  schemaVersion: WORD_GROUPS_SCHEMA_VERSION,
  manifestVersion: 0,
  minCatalogueVersion: 0,
  updatedAt: null,
  groups: DEFAULT_WORD_GROUPS,
});

const SEED_MEANING_SLUGS = new Set(
    seed.map((entry) => String(entry?.slug || '').trim().toLowerCase()).filter(Boolean),
);

function normalizeLookupKey(raw) {
  return String(raw || '').trim().toLowerCase().replace(/\s+/g, ' ');
}

function validateWordGroupsList(rawGroups, {
  publishedEntryIds = null,
  historicalMeaningSlugs = null,
} = {}) {
  if (!Array.isArray(rawGroups)) {
    throw new HttpsError('invalid-argument', 'Word groups must be a list.');
  }
  if (rawGroups.length > MAX_GROUPS) {
    throw new HttpsError('invalid-argument', `At most ${MAX_GROUPS} word groups are supported.`);
  }

  const seenGroupIds = new Set();
  const seenSlugs = new Set();
  const seenRoutes = new Set();
  const seenLookupKeys = new Set();
  const seenSenseEntryIds = new Set();
  const normalizedGroups = [];

  for (const rawGroup of rawGroups) {
    if (!rawGroup || typeof rawGroup !== 'object' || Array.isArray(rawGroup)) {
      throw new HttpsError('invalid-argument', 'Each word group must be an object.');
    }
    const groupId = typeof rawGroup.groupId === 'string' ? rawGroup.groupId.trim() : '';
    const slug = typeof rawGroup.slug === 'string' ? rawGroup.slug.trim().toLowerCase() : '';
    const headword = typeof rawGroup.headword === 'string' ? rawGroup.headword.trim() : '';

    if (!GROUP_ID_REGEX.test(groupId)) {
      throw new HttpsError('invalid-argument', `Invalid groupId "${groupId}". Use grp_<lowercase_key>.`);
    }
    if (!SLUG_REGEX.test(slug) || slug.length > 100) {
      throw new HttpsError('invalid-argument', `Invalid group slug "${slug}".`);
    }
    if (!headword || headword.length > 120) {
      throw new HttpsError('invalid-argument', `Invalid group headword for "${groupId}".`);
    }
    if (seenGroupIds.has(groupId)) {
      throw new HttpsError('invalid-argument', `Duplicate groupId "${groupId}".`);
    }
    seenGroupIds.add(groupId);

    if (seenSlugs.has(slug) || seenRoutes.has(slug)) {
      throw new HttpsError('invalid-argument', `Duplicate group route slug "${slug}".`);
    }
    seenSlugs.add(slug);
    seenRoutes.add(slug);

    const rawAliases = rawGroup.routeAliases == null ? [] : rawGroup.routeAliases;
    if (!Array.isArray(rawAliases) || rawAliases.length > MAX_ROUTE_ALIASES_PER_GROUP) {
      throw new HttpsError('invalid-argument', `Invalid routeAliases for "${groupId}".`);
    }
    const routeAliases = [];
    for (const rawAlias of rawAliases) {
      const alias = typeof rawAlias === 'string' ? rawAlias.trim().toLowerCase() : '';
      if (!SLUG_REGEX.test(alias) || alias.length > 100) {
        throw new HttpsError('invalid-argument', `Invalid route alias "${alias}" for "${groupId}".`);
      }
      if (alias === slug) continue;
      if (seenRoutes.has(alias)) {
        throw new HttpsError('invalid-argument', `Duplicate route alias "${alias}".`);
      }
      seenRoutes.add(alias);
      routeAliases.push(alias);
    }

    const rawLookupKeys = rawGroup.lookupKeys == null ? [headword.toLowerCase(), slug] : rawGroup.lookupKeys;
    if (!Array.isArray(rawLookupKeys) ||
        rawLookupKeys.length === 0 ||
        rawLookupKeys.length > MAX_LOOKUP_KEYS_PER_GROUP) {
      throw new HttpsError('invalid-argument', `Invalid lookupKeys for "${groupId}".`);
    }
    const lookupKeys = [];
    const groupLocalKeys = new Set();
    for (const rawKey of rawLookupKeys) {
      const key = normalizeLookupKey(rawKey);
      if (!key || key.length > 120) {
        throw new HttpsError('invalid-argument', `Invalid lookup key in "${groupId}".`);
      }
      if (groupLocalKeys.has(key)) continue;
      if (seenLookupKeys.has(key)) {
        throw new HttpsError('invalid-argument', `Lookup key "${key}" is claimed by multiple groups.`);
      }
      groupLocalKeys.add(key);
      seenLookupKeys.add(key);
      lookupKeys.push(key);
    }

    const rawSenses = rawGroup.senses;
    if (!Array.isArray(rawSenses) ||
        rawSenses.length < 2 ||
        rawSenses.length > MAX_SENSES_PER_GROUP) {
      throw new HttpsError(
          'invalid-argument',
          `Word group "${groupId}" must have between 2 and ${MAX_SENSES_PER_GROUP} senses.`,
      );
    }
    const senses = [];
    const senseOrders = new Set();
    const groupSenseIds = new Set();
    for (const rawSense of rawSenses) {
      if (!rawSense || typeof rawSense !== 'object' || Array.isArray(rawSense)) {
        throw new HttpsError('invalid-argument', `Invalid sense entry in "${groupId}".`);
      }
      const entryId = typeof rawSense.entryId === 'string' ? rawSense.entryId.trim().toLowerCase() : '';
      const label = typeof rawSense.label === 'string' ? rawSense.label.trim() : '';
      const order = Number(rawSense.order);
      if (!SLUG_REGEX.test(entryId) || entryId.length > 100) {
        throw new HttpsError('invalid-argument', `Invalid sense entryId "${entryId}" in "${groupId}".`);
      }
      if (!label || label.length > 60) {
        throw new HttpsError('invalid-argument', `Invalid sense label for "${entryId}" in "${groupId}".`);
      }
      if (!Number.isInteger(order) || order < 1 || order > 100) {
        throw new HttpsError('invalid-argument', `Invalid sense order for "${entryId}" in "${groupId}".`);
      }
      if (senseOrders.has(order)) {
        throw new HttpsError('invalid-argument', `Duplicate sense order ${order} in "${groupId}".`);
      }
      if (seenSenseEntryIds.has(entryId)) {
        throw new HttpsError(
            'invalid-argument',
            `Entry "${entryId}" can belong to at most one word group.`,
        );
      }
      if (publishedEntryIds && !publishedEntryIds.has(entryId)) {
        throw new HttpsError(
            'failed-precondition',
            `Grouped meaning "${entryId}" must be a published Dictionary entry.`,
        );
      }
      senseOrders.add(order);
      seenSenseEntryIds.add(entryId);
      groupSenseIds.add(entryId);
      senses.push({entryId, label, order});
    }
    senses.sort((a, b) => a.order - b.order);

    // Group slug and route aliases must never hijack an unrelated historical meaning URL.
    // A group slug MAY match one of its own member senses (for example, optimum-time),
    // where direct meaning resolution still takes precedence for the exact historical entry.
    if (historicalMeaningSlugs) {
      for (const route of [slug, ...routeAliases]) {
        if (historicalMeaningSlugs.has(route) && !groupSenseIds.has(route)) {
          throw new HttpsError(
              'already-exists',
              `Group route "${route}" collides with an existing published meaning slug.`,
          );
        }
      }
    }

    normalizedGroups.push({
      groupId,
      slug,
      headword,
      lookupKeys,
      routeAliases,
      senses,
    });
  }

  const serialized = JSON.stringify(normalizedGroups);
  if (Buffer.byteLength(serialized, 'utf8') > MAX_MANIFEST_JSON_BYTES) {
    throw new HttpsError('invalid-argument', 'Word groups manifest exceeds maximum size limit.');
  }
  if (EMAIL_PATTERN.test(serialized)) {
    throw new HttpsError('invalid-argument', 'Word groups manifest must not contain email addresses.');
  }

  return normalizedGroups;
}

function parseWordGroupsManifest(raw) {
  if (!raw || typeof raw !== 'object' || Array.isArray(raw)) return null;
  if (raw.schemaVersion !== WORD_GROUPS_SCHEMA_VERSION) return null;
  const manifestVersion = Number(raw.manifestVersion);
  const minCatalogueVersion = raw.minCatalogueVersion == null ? 0 : Number(raw.minCatalogueVersion);
  if (!Number.isInteger(manifestVersion) || manifestVersion < 0) return null;
  if (!Number.isInteger(minCatalogueVersion) || minCatalogueVersion < 0) return null;
  try {
    const groups = validateWordGroupsList(raw.groups);
    return {
      schemaVersion: WORD_GROUPS_SCHEMA_VERSION,
      manifestVersion,
      minCatalogueVersion,
      updatedAt: raw.updatedAt || null,
      groups,
    };
  } catch (_) {
    return null;
  }
}

function resolveWordGroupBySlug(manifest, rawSlug) {
  const needle = normalizeLookupKey(rawSlug);
  if (!needle || !manifest || !Array.isArray(manifest.groups)) return null;
  for (const group of manifest.groups) {
    if (group.slug === needle) return group;
    if (Array.isArray(group.routeAliases) && group.routeAliases.includes(needle)) {
      return group;
    }
    if (group.headword && group.headword.toLowerCase() === needle) return group;
    if (Array.isArray(group.lookupKeys) && group.lookupKeys.includes(needle)) {
      return group;
    }
  }
  return null;
}

function resolveWordGroupByEntryId(manifest, entryId) {
  const needle = String(entryId || '').trim().toLowerCase();
  if (!needle || !manifest || !Array.isArray(manifest.groups)) return null;
  for (const group of manifest.groups) {
    if (Array.isArray(group.senses) && group.senses.some((s) => s.entryId === needle)) {
      return group;
    }
  }
  return null;
}

function createWordGroupsLoader({
  cacheTtlMs = DEFAULT_SERVER_GROUPS_CACHE_TTL_MS,
  now = () => Date.now(),
} = {}) {
  let cachedManifest = null;
  let expiresAt = 0;

  return async function loadPublishedWordGroups(db) {
    if (cacheTtlMs > 0 && cachedManifest && now() < expiresAt) {
      return cachedManifest;
    }
    try {
      const snap = await db.collection('DictionaryPublic').doc('groups').get();
      if (!snap.exists) {
        const fallback = cachedManifest || DEFAULT_WORD_GROUPS_MANIFEST;
        if (cacheTtlMs > 0) {
          cachedManifest = fallback;
          expiresAt = now() + cacheTtlMs;
        }
        return fallback;
      }
      const parsed = parseWordGroupsManifest(snap.data());
      if (parsed) {
        cachedManifest = parsed;
        if (cacheTtlMs > 0) expiresAt = now() + cacheTtlMs;
        return parsed;
      }
      // Malformed/unsupported server schema retains last-known-good or bundled fallback.
      return cachedManifest || DEFAULT_WORD_GROUPS_MANIFEST;
    } catch (_) {
      return cachedManifest || DEFAULT_WORD_GROUPS_MANIFEST;
    }
  };
}

function seedRegistryFromGroups(groups) {
  const groupsById = {};
  const slugOwners = {};
  for (const g of groups || []) {
    if (!g || !g.groupId) continue;
    const routes = [...new Set([g.slug, ...(g.routeAliases || [])].filter(Boolean))];
    groupsById[g.groupId] = {
      groupId: g.groupId,
      currentSlug: g.slug,
      historicalSlugs: routes,
      status: 'active',
      retiredAt: null,
    };
    for (const r of routes) slugOwners[r] = g.groupId;
  }
  return {groupsById, slugOwners};
}

async function publishWordGroupsInTransaction(db, {
  groups: rawGroups,
  expectedManifestVersion,
  operationId = '',
  minCatalogueVersion = null,
  retiredGroupIds = [],
  allowEmptyManifest = false,
  note = '',
  actorUid,
  at = new Date(),
}) {
  if (!Number.isInteger(expectedManifestVersion) || expectedManifestVersion < 0) {
    throw new HttpsError('invalid-argument', 'expectedManifestVersion must be a non-negative integer.');
  }
  const cleanOpId = typeof operationId === 'string' ? operationId.trim() : '';
  if (cleanOpId && !/^[A-Za-z0-9._-]{8,120}$/.test(cleanOpId)) {
    throw new HttpsError('invalid-argument', 'Invalid operationId.');
  }
  const cleanNote = typeof note === 'string' ? note.trim() : '';
  if (cleanNote.length > 500) {
    throw new HttpsError('invalid-argument', 'Note must be 500 characters or fewer.');
  }
  if (!Array.isArray(retiredGroupIds)) {
    throw new HttpsError('invalid-argument', 'retiredGroupIds must be a list.');
  }
  const explicitRetired = new Set(
      retiredGroupIds.map((id) => {
        const clean = typeof id === 'string' ? id.trim() : '';
        if (!GROUP_ID_REGEX.test(clean)) {
          throw new HttpsError('invalid-argument', `Invalid retired groupId "${clean}".`);
        }
        return clean;
      }),
  );

  // Pre-validate shape before opening the transaction.
  const preValidated = validateWordGroupsList(rawGroups);
  const referencedEntryIds = [
    ...new Set(preValidated.flatMap((g) => g.senses.map((s) => s.entryId))),
  ];
  const candidateRoutes = [
    ...new Set(preValidated.flatMap((g) => [g.slug, ...g.routeAliases])),
  ];

  const groupsRef = db.collection('DictionaryPublic').doc('groups');
  const registryRef = db.collection('DictionaryGroupsRegistry').doc('state');
  const catalogueRef = db.collection('DictionaryPublic').doc('catalogue');
  const opRef = cleanOpId ? db.collection('DictionaryCommunityMeta').doc(`op_groups_${cleanOpId}`) : null;

  return db.runTransaction(async (tx) => {
    if (opRef) {
      const existingOp = await tx.get(opRef);
      if (existingOp.exists) {
        const prev = existingOp.data() || {};
        return {
          manifestVersion: prev.manifestVersion,
          minCatalogueVersion: prev.minCatalogueVersion,
          groupCount: prev.groupCount,
          idempotentReplay: true,
        };
      }
    }

    const [currentGroupsSnap, registrySnap, catalogueSnap] = await Promise.all([
      tx.get(groupsRef),
      tx.get(registryRef),
      tx.get(catalogueRef),
    ]);
    const currentVersion = currentGroupsSnap.exists ?
      Number(currentGroupsSnap.data()?.manifestVersion || 0) :
      0;

    if (expectedManifestVersion !== currentVersion) {
      throw new HttpsError(
          'aborted',
          `Word groups manifest changed (expected ${expectedManifestVersion}, current ${currentVersion}). Reload before publishing.`,
      );
    }

    // Build prior group identity + historical route state.
    const priorGroups = currentGroupsSnap.exists && Array.isArray(currentGroupsSnap.data()?.groups) ?
      currentGroupsSnap.data().groups :
      [];
    const registry = registrySnap.exists ?
      {
        groupsById: {...(registrySnap.data()?.groupsById || {})},
        slugOwners: {...(registrySnap.data()?.slugOwners || {})},
      } :
      seedRegistryFromGroups(priorGroups);

    // Ensure every currently active group is present in the registry.
    for (const pg of priorGroups) {
      if (!registry.groupsById[pg.groupId]) {
        const routes = [...new Set([pg.slug, ...(pg.routeAliases || [])].filter(Boolean))];
        registry.groupsById[pg.groupId] = {
          groupId: pg.groupId,
          currentSlug: pg.slug,
          historicalSlugs: routes,
          status: 'active',
          retiredAt: null,
        };
        for (const r of routes) {
          if (!registry.slugOwners[r]) registry.slugOwners[r] = pg.groupId;
        }
      }
    }

    const incomingIds = new Set(preValidated.map((g) => g.groupId));
    const priorActiveIds = new Set(priorGroups.map((g) => g.groupId));

    // Check explicit retirement/ungrouping for any omitted active group.
    const omittedActive = [...priorActiveIds].filter((id) => !incomingIds.has(id));
    if (omittedActive.length > 0) {
      const intentionalEmpty = preValidated.length === 0 && allowEmptyManifest === true;
      if (!intentionalEmpty) {
        const unacknowledged = omittedActive.filter((id) => !explicitRetired.has(id));
        if (unacknowledged.length > 0) {
          throw new HttpsError(
              'failed-precondition',
              `Removing existing word group(s) (${unacknowledged.join(', ')}) requires listing them in retiredGroupIds (or allowEmptyManifest: true when intentionally ungrouping all).`,
          );
        }
      }
    }

    // Merge preserved historical routes on rename, and prevent groupId reuse/route hijacking.
    const mergedRawGroups = preValidated.map((group) => {
      const existingRecord = registry.groupsById[group.groupId];
      if (existingRecord && existingRecord.status === 'retired') {
        throw new HttpsError(
            'failed-precondition',
            `Group ID "${group.groupId}" was retired and cannot be reused silently.`,
        );
      }
      const preservedAliases = new Set(group.routeAliases);
      if (existingRecord) {
        for (const prevSlug of existingRecord.historicalSlugs || []) {
          if (prevSlug && prevSlug !== group.slug) {
            preservedAliases.add(prevSlug);
          }
        }
      }
      // Verify no route slug or alias hijacks a route historically owned by another groupId.
      for (const route of [group.slug, ...preservedAliases]) {
        const owner = registry.slugOwners[route];
        if (owner && owner !== group.groupId) {
          throw new HttpsError(
              'already-exists',
              `Group route "${route}" is historically reserved by group "${owner}".`,
          );
        }
      }
      return {
        ...group,
        routeAliases: [...preservedAliases],
      };
    });

    const entrySnaps = await Promise.all(
        referencedEntryIds.map((id) => tx.get(db.collection('DictionaryEntries').doc(id))),
    );
    const publishedEntryIds = new Set();
    for (let i = 0; i < referencedEntryIds.length; i++) {
      const snap = entrySnaps[i];
      if (snap.exists && snap.data()?.status === 'published') {
        publishedEntryIds.add(referencedEntryIds[i]);
      }
    }

    const allRoutesToCheck = [
      ...new Set([
        ...candidateRoutes,
        ...mergedRawGroups.flatMap((g) => [g.slug, ...g.routeAliases]),
      ]),
    ];
    const routeSnaps = await Promise.all(
        allRoutesToCheck.map((slug) => tx.get(db.collection('DictionaryEntries').doc(slug))),
    );
    const historicalMeaningSlugs = new Set(SEED_MEANING_SLUGS);
    for (let i = 0; i < allRoutesToCheck.length; i++) {
      const snap = routeSnaps[i];
      if (snap.exists && snap.data()?.status === 'published') {
        historicalMeaningSlugs.add(allRoutesToCheck[i]);
      }
    }

    const validatedGroups = validateWordGroupsList(mergedRawGroups, {
      publishedEntryIds,
      historicalMeaningSlugs,
    });

    // Update persistent group identity & historical route registry.
    for (const removedId of omittedActive) {
      if (registry.groupsById[removedId]) {
        registry.groupsById[removedId] = {
          ...registry.groupsById[removedId],
          status: 'retired',
          retiredAt: at,
        };
      }
    }
    for (const g of validatedGroups) {
      const priorHist = registry.groupsById[g.groupId]?.historicalSlugs || [];
      const nextHist = [...new Set([...priorHist, g.slug, ...g.routeAliases])];
      registry.groupsById[g.groupId] = {
        groupId: g.groupId,
        currentSlug: g.slug,
        historicalSlugs: nextHist,
        status: 'active',
        retiredAt: null,
      };
      for (const route of nextHist) {
        registry.slugOwners[route] = g.groupId;
      }
    }

    const catalogueVersion = Number(catalogueSnap.data()?.version || 0);
    const resolvedMinCatalogue = minCatalogueVersion == null ?
      catalogueVersion :
      Number(minCatalogueVersion);
    if (!Number.isInteger(resolvedMinCatalogue) || resolvedMinCatalogue < 0) {
      throw new HttpsError('invalid-argument', 'minCatalogueVersion must be a non-negative integer.');
    }

    const nextManifestVersion = currentVersion + 1;
    const publicDoc = {
      schemaVersion: WORD_GROUPS_SCHEMA_VERSION,
      manifestVersion: nextManifestVersion,
      minCatalogueVersion: resolvedMinCatalogue,
      updatedAt: at,
      groups: validatedGroups,
    };

    tx.set(groupsRef, publicDoc);
    tx.set(registryRef, {
      schemaVersion: WORD_GROUPS_SCHEMA_VERSION,
      manifestVersion: nextManifestVersion,
      updatedAt: at,
      groupsById: registry.groupsById,
      slugOwners: registry.slugOwners,
    });
    tx.set(catalogueRef, {
      groupsVersion: nextManifestVersion,
      updatedAt: at,
    }, {merge: true});
    tx.set(
        db.collection('DictionaryGroupsHistory').doc(String(nextManifestVersion)),
        {
          ...publicDoc,
          note: cleanNote,
          retiredGroupIds: omittedActive,
          publishedByUid: actorUid,
        },
    );
    if (opRef) {
      tx.create(opRef, {
        kind: 'publish_groups',
        manifestVersion: nextManifestVersion,
        minCatalogueVersion: resolvedMinCatalogue,
        groupCount: validatedGroups.length,
        actorUid,
        at,
      });
    }

    return {
      manifestVersion: nextManifestVersion,
      minCatalogueVersion: resolvedMinCatalogue,
      groupCount: validatedGroups.length,
      retiredGroupIds: omittedActive,
      idempotentReplay: false,
    };
  });
}

module.exports = {
  WORD_GROUPS_SCHEMA_VERSION,
  DEFAULT_WORD_GROUPS,
  DEFAULT_WORD_GROUPS_MANIFEST,
  DEFAULT_SERVER_GROUPS_CACHE_TTL_MS,
  validateWordGroupsList,
  parseWordGroupsManifest,
  resolveWordGroupBySlug,
  resolveWordGroupByEntryId,
  createWordGroupsLoader,
  publishWordGroupsInTransaction,
};
