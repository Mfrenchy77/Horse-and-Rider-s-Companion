#!/usr/bin/env node
'use strict';

/**
 * Guarded, idempotent reconstruction of private immutable Dictionary revision
 * snapshots (DictionaryDrafts/{id}/Revisions/{rev}) for live entries updated
 * outside the Admin revision pipeline (e.g. Ranch Riding edits to draped-rein
 * and extended-canter).
 *
 * Defaults to READ-ONLY --dry-run. Never modifies DictionaryEntries/{id},
 * never invents timestamps, and never overwrites an existing Revision doc.
 */

const fs = require('fs');
const crypto = require('crypto');
const admin = require('../functions/node_modules/firebase-admin');

const DEFAULT_BACKUP_PATH =
  '/home/matteo/.gemini/antigravity/brain/9959963d-cf2a-4c61-946a-61af8edc96d7/scratch/dict_backup_pre_457_ranch_riding.json';
const EXPECTED_BACKUP_SHA256 =
  '6f18b5e7ba124c20900595188f9fae6d381f78b5dbd07ef0aeade6f3840c6d28';
const TARGET_IDS = ['draped-rein', 'extended-canter'];
const PROJECT_ID = 'horse-and-riders-compani-d2bd4';

const args = process.argv.slice(2);
const execute = args.includes('--execute');
const confirmed = args.includes(`--confirm-project=${PROJECT_ID}`);
const backupArg = args.find((a) => a.startsWith('--backup='));
const backupPath = backupArg ? backupArg.slice('--backup='.length) : DEFAULT_BACKUP_PATH;

if (execute && !confirmed) {
  console.error(
    `Refusing to write without explicit --confirm-project=${PROJECT_ID}`,
  );
  process.exit(1);
}

const backupBuf = fs.readFileSync(backupPath);
const actualSha = crypto.createHash('sha256').update(backupBuf).digest('hex');
if (actualSha !== EXPECTED_BACKUP_SHA256) {
  console.error(
    `Backup SHA-256 mismatch! Expected ${EXPECTED_BACKUP_SHA256}, got ${actualSha}`,
  );
  process.exit(1);
}

const backup = JSON.parse(backupBuf.toString('utf8'));
const backupById = new Map(
  (backup.entries || []).map((item) => [item.docId, item.data]),
);

admin.initializeApp({ projectId: PROJECT_ID });
const db = admin.firestore();

(async () => {
  console.log(
    JSON.stringify(
      {
        mode: execute ? 'EXECUTE' : 'DRY_RUN_READ_ONLY',
        projectId: PROJECT_ID,
        backupPath,
        backupSha256: actualSha,
        backupVerified: true,
        backedUpAt: backup.backedUpAt || null,
      },
      null,
      2,
    ),
  );

  for (const id of TARGET_IDS) {
    const rev1Source = backupById.get(id);
    if (!rev1Source) {
      throw new Error(`Missing pre-update snapshot for ${id} in backup!`);
    }
    if (rev1Source.revision !== 1) {
      throw new Error(
        `Expected backup revision=1 for ${id}, got ${rev1Source.revision}`,
      );
    }

    const pubRef = db.collection('DictionaryEntries').doc(id);
    const draftRef = db.collection('DictionaryDrafts').doc(id);
    const rev1Ref = draftRef.collection('Revisions').doc('1');
    const rev2Ref = draftRef.collection('Revisions').doc('2');

    const [pubSnap, rev1Snap, rev2Snap] = await Promise.all([
      pubRef.get(),
      rev1Ref.get(),
      rev2Ref.get(),
    ]);
    if (!pubSnap.exists) {
      throw new Error(`Live DictionaryEntries/${id} does not exist!`);
    }
    const liveData = pubSnap.data();
    if (liveData.revision !== 2) {
      throw new Error(
        `Expected live revision=2 for ${id}, got ${liveData.revision}`,
      );
    }

    const plan = {
      id,
      liveRevision: liveData.revision,
      rev1Exists: rev1Snap.exists,
      rev2Exists: rev2Snap.exists,
      rev1Action: rev1Snap.exists ? 'SKIP_EXISTS' : 'CREATE_FROM_VERIFIED_BACKUP',
      rev2Action: rev2Snap.exists ? 'SKIP_EXISTS' : 'CREATE_FROM_LIVE_REV2',
      liveEntryTouched: false,
    };

    if (execute) {
      await db.runTransaction(async (tx) => {
        const [txRev1, txRev2] = await Promise.all([
          tx.get(rev1Ref),
          tx.get(rev2Ref),
        ]);
        if (!txRev1.exists) {
          tx.create(rev1Ref, {
            ...rev1Source,
            reconstructedFromBackupSha256: actualSha,
            reconstructedAt: admin.firestore.FieldValue.serverTimestamp(),
            reconstructionNote:
              'Immutable historical snapshot reconstructed from verified pre-Ranch-Riding backup without altering original timestamps.',
          });
        }
        if (!txRev2.exists) {
          tx.create(rev2Ref, {
            ...liveData,
            reconstructedFromLiveRevision: 2,
            reconstructedAt: admin.firestore.FieldValue.serverTimestamp(),
            reconstructionNote:
              'Immutable revision-2 snapshot recorded from live DictionaryEntries document without altering live timestamps or media.',
          });
        }
      });
    }

    console.log(JSON.stringify(plan));
  }
  process.exit(0);
})().catch((err) => {
  console.error(err);
  process.exit(1);
});
