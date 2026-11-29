#!/usr/bin/env node
/**
 * Operator-only local Firebase Admin SDK utility for auditing, repairing, and
 * rolling back public contributor email exposure on `Resources` documents.
 *
 * Security & safety invariants:
 * - Dry-run by default: prints planned diffs and snapshot preview without
 *   writing unless `--apply` (or `--confirm`) is passed.
 * - Requires `--allow-production` in addition to `--apply`/`--confirm` when
 *   `FIRESTORE_EMULATOR_HOST` is not set.
 * - Refuses to run inside a Cloud Functions / Cloud Run runtime.
 * - Writes a pre-change field-level snapshot JSON BEFORE any Firestore mutation.
 * - Resolves authoritative `authorUid` via `auth.getUserByEmail(...)`; never
 *   hardcodes UIDs and skips ownership rewrites if an email cannot resolve.
 * - Rollback restores ONLY the recorded original fields per document so any
 *   comments, ratings, thumbnails, or skill links added later remain intact.
 *
 * Examples:
 *   # Dry-run across the 5 audited production documents
 *   node tool/repair_resource_contributor_privacy.js --target-audited \
 *     --set-source 8P1lQH1CnAXU4umLzLnC="Eliza Sydnor Dressage"
 *
 *   # Apply with backup snapshot (requires explicit authorization + credentials)
 *   GOOGLE_APPLICATION_CREDENTIALS=/path/to/sa.json \
 *     node tool/repair_resource_contributor_privacy.js --target-audited \
 *     --set-source 8P1lQH1CnAXU4umLzLnC="Eliza Sydnor Dressage" \
 *     --snapshot /tmp/resource_privacy_snapshot.json --apply --allow-production
 *
 *   # Roll back repaired fields from snapshot (dry-run first, then --confirm)
 *   node tool/repair_resource_contributor_privacy.js \
 *     --rollback /tmp/resource_privacy_snapshot.json --confirm --allow-production
 */

'use strict';

const fs = require('node:fs');
const path = require('node:path');

const DEFAULT_PROJECT_ID = 'horse-and-riders-compani-d2bd4';
const DEFAULT_FALLBACK_LABEL = 'Community contributor';
const DEFAULT_TARGET_RESOURCE_IDS = Object.freeze([
  '8P1lQH1CnAXU4umLzLnC',
  '28xhppSMan2WciZM3mETdzodWxW40Z',
  '287yPXfbIln5OZO7Y0pd8Bzol2m7Uo',
  'ZHZZPyfivP4Nn4hjhR8o',
  'lMtQYyZoSn70mOV1kauL',
]);
const MISSING_SENTINEL = Object.freeze({__missing: true});
const EMAIL_PATTERN = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;

function assertOperatorEnvironment(env = process.env) {
  if (
    env.FUNCTION_TARGET ||
    env.K_SERVICE ||
    env.FUNCTIONS_EMULATOR === 'true'
  ) {
    throw new Error(
        'Refusing to run repair_resource_contributor_privacy.js inside Cloud Functions / Cloud Run.',
    );
  }
}

function looksLikeEmail(value) {
  if (typeof value !== 'string') return false;
  const trimmed = value.trim();
  if (!trimmed || trimmed.startsWith('deleted:')) return false;
  return EMAIL_PATTERN.test(trimmed);
}

function sanitizePublicName(value) {
  if (typeof value !== 'string') return null;
  const trimmed = value.trim();
  if (!trimmed || looksLikeEmail(trimmed) || trimmed.startsWith('deleted:')) {
    return null;
  }
  return trimmed;
}

function hasOwn(obj, key) {
  return Object.prototype.hasOwnProperty.call(obj, key);
}

function cloneFieldSnapshot(data, field) {
  if (!hasOwn(data, field)) {
    return {__missing: true};
  }
  return data[field] === undefined ? {__missing: true} : data[field];
}

function deepEqual(a, b) {
  return JSON.stringify(a) === JSON.stringify(b);
}

function parseArgs(argv) {
  const args = {
    project: DEFAULT_PROJECT_ID,
    docIds: [],
    targetAudited: false,
    sourceNamesById: {},
    apply: false,
    allowProduction: false,
    snapshotPath: null,
    rollbackPath: null,
    help: false,
  };

  for (let i = 0; i < argv.length; i += 1) {
    const token = argv[i];
    if (token === '--help' || token === '-h') {
      args.help = true;
    } else if (token === '--apply' || token === '--confirm') {
      args.apply = true;
    } else if (token === '--allow-production') {
      args.allowProduction = true;
    } else if (token === '--target-audited') {
      args.targetAudited = true;
    } else if (token === '--project') {
      i += 1;
      args.project = argv[i] || DEFAULT_PROJECT_ID;
    } else if (token.startsWith('--project=')) {
      args.project = token.slice('--project='.length) || DEFAULT_PROJECT_ID;
    } else if (token === '--doc-ids') {
      i += 1;
      const csv = argv[i] || '';
      for (const id of csv.split(',').map((s) => s.trim()).filter(Boolean)) {
        args.docIds.push(id);
      }
    } else if (token.startsWith('--doc-ids=')) {
      const csv = token.slice('--doc-ids='.length);
      for (const id of csv.split(',').map((s) => s.trim()).filter(Boolean)) {
        args.docIds.push(id);
      }
    } else if (token === '--set-source') {
      i += 1;
      const spec = argv[i] || '';
      const eqIndex = spec.indexOf('=');
      if (eqIndex <= 0 || eqIndex === spec.length - 1) {
        throw new Error(
            `Invalid --set-source value "${spec}". Expected <docId>=<sourceName>.`,
        );
      }
      args.sourceNamesById[spec.slice(0, eqIndex).trim()] =
        spec.slice(eqIndex + 1).trim();
    } else if (token.startsWith('--set-source=')) {
      const spec = token.slice('--set-source='.length);
      const eqIndex = spec.indexOf('=');
      if (eqIndex <= 0 || eqIndex === spec.length - 1) {
        throw new Error(
            `Invalid --set-source value "${spec}". Expected <docId>=<sourceName>.`,
        );
      }
      args.sourceNamesById[spec.slice(0, eqIndex).trim()] =
        spec.slice(eqIndex + 1).trim();
    } else if (token === '--snapshot') {
      i += 1;
      args.snapshotPath = argv[i] || null;
    } else if (token.startsWith('--snapshot=')) {
      args.snapshotPath = token.slice('--snapshot='.length) || null;
    } else if (token === '--rollback') {
      i += 1;
      args.rollbackPath = argv[i] || null;
    } else if (token.startsWith('--rollback=')) {
      args.rollbackPath = token.slice('--rollback='.length) || null;
    } else {
      throw new Error(`Unknown argument: ${token}`);
    }
  }

  if (args.targetAudited && args.docIds.length === 0) {
    args.docIds = [...DEFAULT_TARGET_RESOURCE_IDS];
  } else {
    args.docIds = [...new Set(args.docIds)];
  }
  return args;
}

async function planResourcePrivacyRepairs({
  db,
  auth,
  deleteFieldValue = () => ({__deleteField: true}),
  docIds = null,
  sourceNamesById = {},
} = {}) {
  const emailToUidCache = new Map();
  const riderProfileByEmailCache = new Map();
  const riderProfileByUidCache = new Map();
  const authDisplayNameCache = new Map();

  async function resolveUidAndDisplayName(email) {
    if (!looksLikeEmail(email)) return {uid: null, displayName: null};
    const key = email.trim().toLowerCase();
    if (!emailToUidCache.has(key)) {
      try {
        const user = await auth.getUserByEmail(key);
        const uid = user && typeof user.uid === 'string' && user.uid
          ? user.uid
          : null;
        emailToUidCache.set(key, uid);
        authDisplayNameCache.set(key, sanitizePublicName(user?.displayName));
      } catch (_) {
        emailToUidCache.set(key, null);
        authDisplayNameCache.set(key, null);
      }
    }
    return {
      uid: emailToUidCache.get(key) || null,
      displayName: authDisplayNameCache.get(key) || null,
    };
  }

  async function resolveProfilePublicName({uid, email}) {
    if (uid) {
      if (!riderProfileByUidCache.has(uid)) {
        let name = null;
        try {
          const snap = await db.collection('Rider_Profile')
              .where('ownerUid', '==', uid)
              .limit(1)
              .get();
          const doc = snap.docs && snap.docs[0];
          const data = doc ? doc.data() : null;
          name = sanitizePublicName(data?.name);
        } catch (_) {
          name = null;
        }
        riderProfileByUidCache.set(uid, name);
      }
      if (riderProfileByUidCache.get(uid)) {
        return riderProfileByUidCache.get(uid);
      }
    }

    if (looksLikeEmail(email)) {
      const key = email.trim().toLowerCase();
      if (!riderProfileByEmailCache.has(key)) {
        let name = null;
        try {
          const direct = await db.collection('Rider_Profile').doc(key).get();
          if (direct.exists) {
            name = sanitizePublicName(direct.data()?.name);
          }
          if (!name) {
            const q = await db.collection('Rider_Profile')
                .where('email', '==', key)
                .limit(1)
                .get();
            const qDoc = q.docs && q.docs[0];
            if (qDoc) name = sanitizePublicName(qDoc.data()?.name);
          }
        } catch (_) {
          name = null;
        }
        riderProfileByEmailCache.set(key, name);
      }
      if (riderProfileByEmailCache.get(key)) {
        return riderProfileByEmailCache.get(key);
      }
    }
    return null;
  }

  const docs = [];
  if (Array.isArray(docIds) && docIds.length > 0) {
    for (const id of docIds) {
      const snap = await db.collection('Resources').doc(id).get();
      if (snap.exists) {
        docs.push(snap);
      }
    }
  } else {
    const snap = await db.collection('Resources').get();
    for (const doc of snap.docs || []) {
      docs.push(doc);
    }
  }

  const report = {
    scanned: docs.length,
    cleanSkipped: 0,
    plannedCount: 0,
    unresolved: [],
    plans: [],
  };

  for (const doc of docs) {
    const data = (typeof doc.data === 'function' ? doc.data() : doc.data) || {};
    const existingAuthorUid =
      typeof data.authorUid === 'string' && data.authorUid.trim()
        ? data.authorUid.trim()
        : null;
    const rawAuthorId = typeof data.authorId === 'string' ? data.authorId.trim() : '';
    const rawLastEditBy =
      typeof data.lastEditBy === 'string' ? data.lastEditBy.trim() : '';

    const authorIdIsEmail = looksLikeEmail(rawAuthorId);
    const lastEditByIsEmail = looksLikeEmail(rawLastEditBy);
    const hasEmailExposure = authorIdIsEmail || lastEditByIsEmail;
    const requestedSource =
      hasOwn(sourceNamesById, doc.id) &&
      typeof sourceNamesById[doc.id] === 'string' &&
      sourceNamesById[doc.id].trim()
        ? sourceNamesById[doc.id].trim()
        : null;
    const currentSource =
      typeof data.sourceName === 'string' ? data.sourceName.trim() : '';
    const needsSourcePatch = requestedSource !== null && currentSource.length === 0;

    if (!hasEmailExposure && !needsSourcePatch) {
      report.cleanSkipped += 1;
      continue;
    }

    const emailCandidate = authorIdIsEmail
      ? rawAuthorId
      : lastEditByIsEmail
        ? rawLastEditBy
        : null;

    let resolvedUid = existingAuthorUid;
    let authDisplayName = null;
    if (!resolvedUid && emailCandidate) {
      const resolved = await resolveUidAndDisplayName(emailCandidate);
      resolvedUid = resolved.uid;
      authDisplayName = resolved.displayName;
      if (!resolvedUid) {
        // Never remove legacy email identifiers when no UID can be verified,
        // otherwise the original owner could lose rule-enforced edit/delete access.
        report.unresolved.push({
          docId: doc.id,
          name: data.name || null,
          email: emailCandidate,
          reason: 'Could not resolve Firebase Auth UID for email; skipped ownership & email rewrite.',
        });
        continue;
      }
    } else if (emailCandidate) {
      const resolved = await resolveUidAndDisplayName(emailCandidate);
      authDisplayName = resolved.displayName;
    }

    const existingAuthorName = sanitizePublicName(data.authorName);
    const existingPublicLastEditBy = sanitizePublicName(rawLastEditBy);
    const resolvedProfileName = await resolveProfilePublicName({
      uid: resolvedUid,
      email: emailCandidate,
    });
    const publicName =
      existingAuthorName ||
      existingPublicLastEditBy ||
      resolvedProfileName ||
      authDisplayName ||
      DEFAULT_FALLBACK_LABEL;

    const patch = {};
    const serializePatchPreview = {};
    const beforeFields = {};

    const recordUpdate = (field, nextVal, previewVal = nextVal) => {
      beforeFields[field] = cloneFieldSnapshot(data, field);
      patch[field] = nextVal;
      serializePatchPreview[field] = previewVal;
    };

    if (resolvedUid && data.authorUid !== resolvedUid) {
      recordUpdate('authorUid', resolvedUid);
    }

    if (hasOwn(data, 'authorId') && (authorIdIsEmail || data.authorId !== undefined)) {
      if (authorIdIsEmail || (resolvedUid && !rawAuthorId)) {
        recordUpdate('authorId', deleteFieldValue(), {__deleteField: true});
      }
    }

    if (hasEmailExposure && data.authorName !== publicName) {
      recordUpdate('authorName', publicName);
    }

    if (lastEditByIsEmail) {
      recordUpdate('lastEditBy', publicName);
    }

    if (needsSourcePatch) {
      recordUpdate('sourceName', requestedSource);
    }

    if (Object.keys(patch).length === 0) {
      report.cleanSkipped += 1;
      continue;
    }

    report.plans.push({
      docId: doc.id,
      title: data.name || null,
      ref: doc.ref,
      beforeFields,
      patch,
      patchPreview: serializePatchPreview,
    });
  }

  report.plannedCount = report.plans.length;
  return report;
}

function buildSnapshotPayload({projectId, report, createdAt = new Date().toISOString()}) {
  return {
    schemaVersion: 1,
    createdAt,
    projectId,
    targetCollection: 'Resources',
    documents: report.plans.map((p) => ({
      docId: p.docId,
      title: p.title,
      beforeFields: p.beforeFields,
      appliedPatch: p.patchPreview,
    })),
  };
}

async function applyResourcePrivacyRepairs({
  db,
  auth,
  deleteFieldValue = () => ({__deleteField: true}),
  docIds = null,
  sourceNamesById = {},
  projectId = DEFAULT_PROJECT_ID,
  dryRun = true,
  writeSnapshot = null,
} = {}) {
  const report = await planResourcePrivacyRepairs({
    db,
    auth,
    deleteFieldValue,
    docIds,
    sourceNamesById,
  });
  const snapshot = buildSnapshotPayload({projectId, report});

  if (dryRun || report.plans.length === 0) {
    return {
      dryRun,
      scanned: report.scanned,
      cleanSkipped: report.cleanSkipped,
      plannedCount: report.plannedCount,
      updated: 0,
      unresolved: report.unresolved,
      snapshotPath: null,
      snapshot,
    };
  }

  let savedSnapshotLocation = null;
  if (typeof writeSnapshot === 'function') {
    savedSnapshotLocation = await writeSnapshot(snapshot);
  }

  let updated = 0;
  for (const plan of report.plans) {
    await plan.ref.update(plan.patch);
    updated += 1;
  }

  return {
    dryRun: false,
    scanned: report.scanned,
    cleanSkipped: report.cleanSkipped,
    plannedCount: report.plannedCount,
    updated,
    unresolved: report.unresolved,
    snapshotPath: savedSnapshotLocation,
    snapshot,
  };
}

async function rollbackResourcePrivacyRepairs({
  db,
  snapshot,
  deleteFieldValue = () => ({__deleteField: true}),
  dryRun = true,
} = {}) {
  if (!snapshot || !Array.isArray(snapshot.documents)) {
    throw new Error('Invalid rollback snapshot: missing documents array.');
  }

  const results = [];
  let restored = 0;
  for (const entry of snapshot.documents) {
    const ref = db.collection('Resources').doc(entry.docId);
    const snap = await ref.get();
    if (!snap.exists) {
      results.push({docId: entry.docId, status: 'missing_document'});
      continue;
    }
    const currentData = (typeof snap.data === 'function' ? snap.data() : snap.data) || {};
    const restorePatch = {};
    const previewPatch = {};

    for (const [field, originalVal] of Object.entries(entry.beforeFields || {})) {
      const isOriginalMissing =
        originalVal && typeof originalVal === 'object' && originalVal.__missing === true;
      if (isOriginalMissing) {
        if (hasOwn(currentData, field)) {
          restorePatch[field] = deleteFieldValue();
          previewPatch[field] = MISSING_SENTINEL;
        }
      } else if (!deepEqual(currentData[field], originalVal)) {
        restorePatch[field] = originalVal;
        previewPatch[field] = originalVal;
      }
    }

    if (Object.keys(restorePatch).length === 0) {
      results.push({docId: entry.docId, status: 'already_matches_snapshot'});
      continue;
    }

    if (!dryRun) {
      await ref.update(restorePatch);
      restored += 1;
    }
    results.push({
      docId: entry.docId,
      status: dryRun ? 'planned_restore' : 'restored',
      restoreFields: previewPatch,
    });
  }

  return {
    dryRun,
    documentsInSnapshot: snapshot.documents.length,
    restored,
    results,
  };
}

async function runCli(argv = process.argv.slice(2)) {
  assertOperatorEnvironment(process.env);
  const args = parseArgs(argv);
  if (args.help) {
    console.log(
        [
          'Usage: node tool/repair_resource_contributor_privacy.js [options]',
          '  --target-audited            Target the 5 audited production Resource doc IDs',
          '  --doc-ids <id1,id2>         Comma-separated Resource doc IDs (default: scan all)',
          '  --set-source <id>=<name>    Set sourceName when currently empty',
          '  --apply / --confirm         Apply changes (default is dry-run)',
          '  --allow-production          Required with --apply when not using emulator',
          '  --snapshot <path>           Snapshot JSON path written before applying',
          '  --rollback <snapshotPath>   Restore original fields from snapshot JSON',
        ].join('\n'),
    );
    return;
  }

  const emulator = Boolean(process.env.FIRESTORE_EMULATOR_HOST);
  if (args.apply && !emulator && !args.allowProduction) {
    throw new Error(
        'Refusing production write without --allow-production (set FIRESTORE_EMULATOR_HOST for emulator).',
    );
  }

  const admin = require(path.join(__dirname, '..', 'functions', 'node_modules', 'firebase-admin'));
  if (!admin.apps.length) {
    admin.initializeApp({projectId: args.project});
  }
  const db = admin.firestore();
  const auth = admin.auth();
  const deleteFieldValue = () => admin.firestore.FieldValue.delete();

  if (args.rollbackPath) {
    const raw = fs.readFileSync(path.resolve(args.rollbackPath), 'utf8');
    const snapshot = JSON.parse(raw);
    const rollbackReport = await rollbackResourcePrivacyRepairs({
      db,
      snapshot,
      deleteFieldValue,
      dryRun: !args.apply,
    });
    console.log(JSON.stringify(rollbackReport, null, 2));
    return;
  }

  const defaultSnapshotPath = path.join(
      '/tmp',
      `resource_privacy_snapshot_${Date.now()}.json`,
  );
  const targetSnapshotPath = path.resolve(args.snapshotPath || defaultSnapshotPath);

  const result = await applyResourcePrivacyRepairs({
    db,
    auth,
    deleteFieldValue,
    docIds: args.docIds.length > 0 ? args.docIds : null,
    sourceNamesById: args.sourceNamesById,
    projectId: args.project,
    dryRun: !args.apply,
    writeSnapshot: async (snapshotPayload) => {
      fs.writeFileSync(targetSnapshotPath, JSON.stringify(snapshotPayload, null, 2), 'utf8');
      return targetSnapshotPath;
    },
  });
  console.log(JSON.stringify(result, null, 2));
}

if (require.main === module) {
  runCli().then(() => {
    process.exit(0);
  }).catch((err) => {
    console.error(err);
    process.exit(1);
  });
}

module.exports = {
  DEFAULT_PROJECT_ID,
  DEFAULT_FALLBACK_LABEL,
  DEFAULT_TARGET_RESOURCE_IDS,
  MISSING_SENTINEL,
  assertOperatorEnvironment,
  looksLikeEmail,
  sanitizePublicName,
  parseArgs,
  planResourcePrivacyRepairs,
  applyResourcePrivacyRepairs,
  rollbackResourcePrivacyRepairs,
};
