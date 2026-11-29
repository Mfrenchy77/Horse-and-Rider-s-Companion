const test = require('node:test');
const assert = require('node:assert/strict');
const {
  DEFAULT_TARGET_RESOURCE_IDS,
  assertOperatorEnvironment,
  looksLikeEmail,
  sanitizePublicName,
  parseArgs,
  applyResourcePrivacyRepairs,
  rollbackResourcePrivacyRepairs,
} = require('../../tool/repair_resource_contributor_privacy');

const DELETE_SENTINEL = Object.freeze({__deleteField: true});

function clone(value) {
  if (value === null || value === undefined || typeof value !== 'object') {
    return value;
  }
  return JSON.parse(JSON.stringify(value));
}

function createRepairFirestoreMock(entries) {
  const docs = new Map(entries.map(([k, v]) => [k, clone(v)]));

  function makeRef(colName, id) {
    const key = `${colName}/${id}`;
    return {
      id,
      path: key,
      async get() {
        const val = docs.get(key);
        return {
          id,
          exists: val !== undefined,
          ref: makeRef(colName, id),
          data: () => clone(val),
        };
      },
      async update(patch) {
        const current = clone(docs.get(key) || {});
        for (const [k, v] of Object.entries(patch || {})) {
          if (v && typeof v === 'object' && v.__deleteField === true) {
            delete current[k];
          } else {
            current[k] = clone(v);
          }
        }
        docs.set(key, current);
      },
    };
  }

  return {
    docs,
    collection(colName) {
      const prefix = `${colName}/`;
      const allInCollection = () =>
        Array.from(docs.entries())
            .filter(([k]) => {
              if (!k.startsWith(prefix)) return false;
              const rest = k.slice(prefix.length);
              return rest.length > 0 && !rest.includes('/');
            })
            .map(([k, v]) => {
              const id = k.slice(prefix.length);
              return {
                id,
                exists: true,
                ref: makeRef(colName, id),
                data: () => clone(v),
              };
            });

      return {
        doc(id) {
          return makeRef(colName, id);
        },
        where(field, op, val) {
          assert.equal(op, '==');
          const matches = allInCollection().filter((d) => d.data()?.[field] === val);
          return {
            limit(n) {
              return {
                async get() {
                  return {docs: matches.slice(0, n)};
                },
              };
            },
            async get() {
              return {docs: matches};
            },
          };
        },
        async get() {
          return {docs: allInCollection()};
        },
      };
    },
  };
}

test('repair utility plans, backups, applies, and reversibly rolls back the 5 production resource shapes without losing records', async () => {
  const mattEmail = 'mfrenchy77@gmail.com';
  const mattUid = 'uid-matt-verified';

  const db = createRepairFirestoreMock([
    ['Rider_Profile/uid-matt-verified', {
      ownerUid: mattUid,
      email: mattEmail,
      name: 'Matthew French',
    }],
    ['Resources/8P1lQH1CnAXU4umLzLnC', {
      id: '8P1lQH1CnAXU4umLzLnC',
      name: 'Shoulder-In Course',
      url: 'https://elizasydnordressage.com/project/shoulder-in-course/',
      description: 'Explains shoulder-in aids and common errors.',
      type: 'link',
      thumbnail: null,
      sourceName: null,
      authorUid: null,
      authorName: 'Matthew French',
      authorId: mattEmail,
      lastEditBy: mattEmail,
      rating: 4,
      numberOfRates: 1,
      comments: [{id: 'c1', comment: 'Helpful!'}],
      skillTreeIds: ['rider.mounted.shoulder_in', 'horse.mounted.shoulder_in'],
    }],
    ['Resources/28xhppSMan2WciZM3mETdzodWxW40Z', {
      id: '28xhppSMan2WciZM3mETdzodWxW40Z',
      name: '7 Easy steps to starting in hand work – Part 2 Turn on the Forehand',
      type: 'link',
      authorId: null,
      lastEditBy: mattEmail,
      rating: 2,
      skillTreeIds: ['horse.in_hand.turn_forehand'],
    }],
    ['Resources/287yPXfbIln5OZO7Y0pd8Bzol2m7Uo', {
      id: '287yPXfbIln5OZO7Y0pd8Bzol2m7Uo',
      name: 'Dressage Movements 101 – Advanced ',
      type: 'link',
      authorId: mattEmail,
      authorName: 'Matthew French',
      lastEditBy: 'Matthew French',
    }],
    ['Resources/ZHZZPyfivP4Nn4hjhR8o', {
      id: 'ZHZZPyfivP4Nn4hjhR8o',
      name: 'Safeguard Against Biting',
      type: 'link',
      authorId: mattEmail,
      authorName: 'Matthew French',
      lastEditBy: 'Matthew French',
    }],
    ['Resources/lMtQYyZoSn70mOV1kauL', {
      id: 'lMtQYyZoSn70mOV1kauL',
      name: 'Masters Dressage - 7/19/2025',
      type: 'link',
      authorId: mattEmail,
      authorName: 'Matthew French',
      lastEditBy: 'Matthew French',
    }],
    ['Resources/res-clean-already', {
      id: 'res-clean-already',
      name: 'Clean Guide',
      authorUid: 'uid-other',
      authorName: 'Jane Doe',
      lastEditBy: 'Jane Doe',
    }],
    ['Resources/res-unresolved-email', {
      id: 'res-unresolved-email',
      name: 'Orphan Legacy Resource',
      authorId: 'deleted-unknown@example.org',
      lastEditBy: 'deleted-unknown@example.org',
    }],
  ]);

  const auth = {
    async getUserByEmail(email) {
      if (email === mattEmail) return {uid: mattUid, displayName: 'Matthew French'};
      const err = new Error('not found');
      err.code = 'auth/user-not-found';
      throw err;
    },
  };

  let snapshotWrittenCount = 0;
  let capturedSnapshot = null;

  // 1. Dry-run writes nothing
  const dryRun = await applyResourcePrivacyRepairs({
    db,
    auth,
    deleteFieldValue: () => DELETE_SENTINEL,
    sourceNamesById: {'8P1lQH1CnAXU4umLzLnC': 'Eliza Sydnor Dressage'},
    dryRun: true,
    writeSnapshot: async (snap) => {
      snapshotWrittenCount += 1;
      capturedSnapshot = snap;
      return '/tmp/unused.json';
    },
  });
  assert.equal(dryRun.dryRun, true);
  assert.equal(dryRun.scanned, 7);
  assert.equal(dryRun.plannedCount, 5);
  assert.equal(dryRun.updated, 0);
  assert.equal(dryRun.cleanSkipped, 1);
  assert.equal(dryRun.unresolved.length, 1);
  assert.equal(dryRun.unresolved[0].docId, 'res-unresolved-email');
  assert.equal(snapshotWrittenCount, 0);
  assert.equal(db.docs.get('Resources/8P1lQH1CnAXU4umLzLnC').authorId, mattEmail);

  // 2. Apply writes snapshot BEFORE mutating Firestore
  const applyOrder = [];
  const applied = await applyResourcePrivacyRepairs({
    db,
    auth,
    deleteFieldValue: () => DELETE_SENTINEL,
    docIds: DEFAULT_TARGET_RESOURCE_IDS,
    sourceNamesById: {'8P1lQH1CnAXU4umLzLnC': 'Eliza Sydnor Dressage'},
    dryRun: false,
    writeSnapshot: async (snap) => {
      snapshotWrittenCount += 1;
      capturedSnapshot = clone(snap);
      applyOrder.push('snapshot');
      return '/tmp/resource_privacy_snapshot.json';
    },
  });
  assert.equal(applied.dryRun, false);
  assert.equal(applied.plannedCount, 5);
  assert.equal(applied.updated, 5);
  assert.equal(applied.snapshotPath, '/tmp/resource_privacy_snapshot.json');
  assert.equal(applyOrder[0], 'snapshot');
  assert.equal(capturedSnapshot.documents.length, 5);

  const shoulderIn = db.docs.get('Resources/8P1lQH1CnAXU4umLzLnC');
  assert.equal(shoulderIn.authorUid, mattUid);
  assert.equal(shoulderIn.authorName, 'Matthew French');
  assert.equal(shoulderIn.lastEditBy, 'Matthew French');
  assert.equal(shoulderIn.sourceName, 'Eliza Sydnor Dressage');
  assert.equal('authorId' in shoulderIn, false);
  assert.deepEqual(shoulderIn.skillTreeIds, ['rider.mounted.shoulder_in', 'horse.mounted.shoulder_in']);
  assert.equal(shoulderIn.comments.length, 1);
  assert.equal(shoulderIn.rating, 4);

  const forehand = db.docs.get('Resources/28xhppSMan2WciZM3mETdzodWxW40Z');
  assert.equal(forehand.authorUid, mattUid);
  assert.equal(forehand.authorName, 'Matthew French');
  assert.equal(forehand.lastEditBy, 'Matthew French');
  assert.equal('authorId' in forehand, false);

  for (const id of [
    '287yPXfbIln5OZO7Y0pd8Bzol2m7Uo',
    'ZHZZPyfivP4Nn4hjhR8o',
    'lMtQYyZoSn70mOV1kauL',
  ]) {
    const rec = db.docs.get(`Resources/${id}`);
    assert.equal(rec.authorUid, mattUid);
    assert.equal(rec.authorName, 'Matthew French');
    assert.equal(rec.lastEditBy, 'Matthew French');
    assert.equal('authorId' in rec, false);
  }

  // Unresolved email record remains untouched so its legacy identifier is never orphaned
  assert.equal(
      db.docs.get('Resources/res-unresolved-email').lastEditBy,
      'deleted-unknown@example.org',
  );

  // 3. Re-running apply is idempotent
  const rerun = await applyResourcePrivacyRepairs({
    db,
    auth,
    deleteFieldValue: () => DELETE_SENTINEL,
    docIds: DEFAULT_TARGET_RESOURCE_IDS,
    sourceNamesById: {'8P1lQH1CnAXU4umLzLnC': 'Eliza Sydnor Dressage'},
    dryRun: false,
  });
  assert.equal(rerun.plannedCount, 0);
  assert.equal(rerun.updated, 0);

  // 4. Simulate a post-repair comment & thumbnail update before rollback
  await db.collection('Resources').doc('8P1lQH1CnAXU4umLzLnC').update({
    comments: [{id: 'c1', comment: 'Helpful!'}, {id: 'c2', comment: 'Post-repair comment'}],
    rating: 5,
  });

  // Rollback dry-run makes no changes
  const rollbackDry = await rollbackResourcePrivacyRepairs({
    db,
    snapshot: capturedSnapshot,
    deleteFieldValue: () => DELETE_SENTINEL,
    dryRun: true,
  });
  assert.equal(rollbackDry.dryRun, true);
  assert.equal(rollbackDry.restored, 0);
  assert.equal(db.docs.get('Resources/8P1lQH1CnAXU4umLzLnC').lastEditBy, 'Matthew French');

  // Rollback confirm restores original fields while preserving post-repair comment & rating
  const rollbackDone = await rollbackResourcePrivacyRepairs({
    db,
    snapshot: capturedSnapshot,
    deleteFieldValue: () => DELETE_SENTINEL,
    dryRun: false,
  });
  assert.equal(rollbackDone.dryRun, false);
  assert.equal(rollbackDone.restored, 5);

  const rolledBackShoulderIn = db.docs.get('Resources/8P1lQH1CnAXU4umLzLnC');
  assert.equal(rolledBackShoulderIn.authorUid, null);
  assert.equal(rolledBackShoulderIn.authorId, mattEmail);
  assert.equal(rolledBackShoulderIn.lastEditBy, mattEmail);
  assert.equal(rolledBackShoulderIn.sourceName, null);
  assert.equal(rolledBackShoulderIn.comments.length, 2);
  assert.equal(rolledBackShoulderIn.rating, 5);

  const rolledBackForehand = db.docs.get('Resources/28xhppSMan2WciZM3mETdzodWxW40Z');
  assert.equal('authorUid' in rolledBackForehand, false);
  assert.equal('authorName' in rolledBackForehand, false);
  assert.equal(rolledBackForehand.lastEditBy, mattEmail);
  assert.equal(rolledBackForehand.authorId, null);
});

test('repair utility helpers, arg parsing, and runtime guards behave safely', () => {
  assert.equal(looksLikeEmail('mfrenchy77@gmail.com'), true);
  assert.equal(looksLikeEmail('Matthew French'), false);
  assert.equal(looksLikeEmail('deleted:u123'), false);
  assert.equal(sanitizePublicName('mfrenchy77@gmail.com'), null);
  assert.equal(sanitizePublicName(' Matthew French '), 'Matthew French');

  const parsed = parseArgs([
    '--target-audited',
    '--set-source',
    '8P1lQH1CnAXU4umLzLnC=Eliza Sydnor Dressage',
    '--apply',
  ]);
  assert.deepEqual(parsed.docIds, DEFAULT_TARGET_RESOURCE_IDS);
  assert.equal(parsed.sourceNamesById['8P1lQH1CnAXU4umLzLnC'], 'Eliza Sydnor Dressage');
  assert.equal(parsed.apply, true);
  assert.equal(parsed.allowProduction, false);

  assert.throws(
      () => assertOperatorEnvironment({FUNCTION_TARGET: 'previewMeta'}),
      /Refusing to run repair_resource_contributor_privacy\.js/,
  );
});
