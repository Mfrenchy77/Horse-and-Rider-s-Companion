/* eslint-disable require-jsdoc */
/* eslint max-len: ["error", {"code": 120}] */
'use strict';

const assert = require('node:assert/strict');
const {randomUUID} = require('node:crypto');
const admin = require('firebase-admin');
const {loadActiveCurriculumReadOnly, loadLocalCurriculumV2} = require('../../tool/export_curriculum_v2');
const {validateCurriculum} = require('../curriculum_validator');
const {
  DRAFTS_COLLECTION,
  DEFAULT_DRAFT_ID,
  saveCurriculumDraftHandler,
  fetchCurriculumDraftHandler,
  discardCurriculumDraftHandler,
} = require('../curriculum_drafts');
const {
  REVISIONS_COLLECTION,
  CHUNKS_SUBCOLLECTION,
  META_COLLECTION,
  META_DOC_ID,
  PUBLIC_COLLECTION,
  PUBLIC_ACTIVE_DOC_ID,
  computeCurriculumChecksum,
  publishCurriculumDraftHandler,
  rollbackCurriculumRevisionHandler,
} = require('../curriculum_revisions');

const PROJECT_ID = process.env.GCLOUD_PROJECT || 'demo-hrc-chunked-drafts';
const DRAFT_VERSION = {draftStorageVersion: 1};
const MEBIBYTE = 1024 * 1024;
const TARGET_SKILL = 'rider.mounted.shoulder_in';

function localEmulatorHost(name) {
  const host = process.env[name] || '';
  assert.match(host, /^127\.0\.0\.1:[1-9][0-9]*$/, `${name} must point to a loopback emulator.`);
  return host;
}

function largeCopyOf(baseline) {
  const larger = structuredClone(baseline);
  const example = 'Synthetic local storage fixture 🐴. '.repeat(23).trim();
  for (const skill of larger.skills) {
    for (const level of Object.values(skill.levels)) {
      level.components.push(
          {title: 'Storage test example A', description: example},
          {title: 'Storage test example B', description: example},
      );
    }
  }
  const revisedStandard = larger.skills.find((skill) => skill.id === TARGET_SKILL).levels.intermediate;
  revisedStandard.proficient += ' Revised in the local lifecycle test.';
  revisedStandard.standardVersion += 1;
  return larger;
}

async function signInTestUser(auth, authHost, {claims = {}, verified = true} = {}) {
  const email = `test-${randomUUID()}@example.test`;
  const password = randomUUID();
  const user = await auth.createUser({email, password, emailVerified: verified});
  await auth.setCustomUserClaims(user.uid, claims);
  const signIn = await fetch(
      `http://${authHost}/identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=fake-key`,
      {
        method: 'POST',
        headers: {'Content-Type': 'application/json'},
        body: JSON.stringify({email, password, returnSecureToken: true}),
      },
  );
  assert.equal(signIn.status, 200);
  const {idToken} = await signIn.json();
  return {
    idToken,
    requestAuth: {
      uid: user.uid,
      token: await auth.verifyIdToken(idToken),
    },
  };
}

async function firestoreStatus(firestoreHost, docPath, token, method = 'GET') {
  const headers = token ? {Authorization: `Bearer ${token}`} : {};
  const options = method === 'GET' ? {headers} : {
    method,
    headers: {...headers, 'Content-Type': 'application/json'},
    body: JSON.stringify({fields: {payload: {stringValue: 'Unauthorised'}}}),
  };
  const response = await fetch(
      `http://${firestoreHost}/v1/projects/${PROJECT_ID}/databases/(default)/documents/${docPath}`,
      options,
  );
  await response.arrayBuffer();
  return response.status;
}

async function assertChunkedRoundTrip(draftRef, load, adminAuth, saved) {
  const header = (await draftRef.get()).data();
  assert.equal(header.storageFormat, 'chunked-v1');
  assert.equal(header.families, undefined);
  assert.equal(header.skills, undefined);
  const snapshot = await draftRef.collection(CHUNKS_SUBCOLLECTION).get();
  assert.equal(snapshot.size, header.chunkCount);
  assert.ok(snapshot.size > 1);
  let payloadBytes = 0;
  for (const doc of snapshot.docs) {
    const payloadSize = Buffer.byteLength(doc.data().payload, 'utf8');
    assert.ok(payloadSize <= 256 * 1024, 'Each chunk must fit comfortably in a Firestore document');
    payloadBytes += payloadSize;
  }
  assert.equal(payloadBytes, header.snapshotByteLength);
  assert.deepEqual(await load({auth: adminAuth}), {draft: saved.draft});
  return {chunkCount: header.chunkCount, payloadBytes};
}

async function main() {
  assert.match(PROJECT_ID, /^demo-[a-z0-9-]+$/, 'Only a demo Firebase project may run this test.');
  const firestoreHost = localEmulatorHost('FIRESTORE_EMULATOR_HOST');
  const authHost = localEmulatorHost('FIREBASE_AUTH_EMULATOR_HOST');
  const app = admin.initializeApp({projectId: PROJECT_ID});
  try {
    const db = app.firestore();
    const auth = app.auth();
    const draftRef = db.collection(DRAFTS_COLLECTION).doc(DEFAULT_DRAFT_ID);
    const chunks = draftRef.collection(CHUNKS_SUBCOLLECTION);
    const active = db.collection(PUBLIC_COLLECTION).doc(PUBLIC_ACTIVE_DOC_ID);
    const meta = db.collection(META_COLLECTION).doc(META_DOC_ID);
    assert.equal((await active.get()).exists, false, 'Start with a fresh Firestore emulator');
    assert.equal((await draftRef.get()).exists, false, 'Start with a fresh Firestore emulator');

    const baseline = loadLocalCurriculumV2();
    const larger = largeCopyOf(baseline);
    const validation = validateCurriculum({...baseline, requireFamilyDescription: true});
    assert.deepEqual(validation.errors, []);
    assert.equal(baseline.skills.flatMap((skill) => skill.legacyIds || []).length, 84);

    const adminUser = await signInTestUser(auth, authHost, {claims: {admin: true}});
    const rider = await signInTestUser(auth, authHost);
    const moderator = await signInTestUser(auth, authHost, {claims: {moderator: true}});
    const unverified = await signInTestUser(auth, authHost, {claims: {admin: true}, verified: false});
    const adminAuth = adminUser.requestAuth;
    const load = fetchCurriculumDraftHandler(db);
    const save = saveCurriculumDraftHandler(db);
    const discard = discardCurriculumDraftHandler(db);
    const publish = publishCurriculumDraftHandler(db, {publishingEnabled: true});
    const rollback = rollbackCurriculumRevisionHandler(db, {publishingEnabled: true});

    const fixtures = [
      ['Rider_Profile/emu-rider@example.test', TARGET_SKILL, 'rider'],
      ['Horse_Profile/emu-horse', 'horse.in_hand.standing_quietly', 'horse'],
    ].flatMap(([profile, skillId, subject]) => [
      [db.doc(`${profile}/SkillProgress/${skillId}`), {
        skillId,
        subject,
        schemaVersion: 2,
        levels: {intermediate: {state: 'PROFICIENT', updatedByUid: 'emu-owner'}},
      }],
      [db.doc(`${profile}/SkillVerifications/${skillId}`), {
        skillId,
        levels: {intermediate: {verifiedState: 'PROFICIENT', verifiedByName: 'Coach', standardVersion: 1}},
      }],
    ]);
    const seed = db.batch();
    for (const [ref, payload] of fixtures) seed.set(ref, payload);
    await seed.commit();

    const legacy = await save({auth: adminAuth, data: baseline});
    assert.ok(Array.isArray((await draftRef.get()).data().skills));
    assert.deepEqual(await load({auth: adminAuth}), {draft: legacy.draft});

    const largerSave = await save({auth: adminAuth, data: {...larger, ...DRAFT_VERSION}});
    const largerStats = await assertChunkedRoundTrip(draftRef, load, adminAuth, largerSave);
    assert.ok(largerStats.payloadBytes > MEBIBYTE, 'Large copy must exceed the former document size limit');
    assert.equal((await active.get()).exists, false, 'Saving cannot publish curriculum');
    assert.equal((await db.collection('SkillsV2').get()).size, 0);
    assert.equal((await db.collection('SkillFamilies').get()).size, 0);

    for (const [requestAuth, code] of [
      [null, 'unauthenticated'],
      [unverified.requestAuth, 'failed-precondition'],
      [rider.requestAuth, 'permission-denied'],
      [moderator.requestAuth, 'permission-denied'],
    ]) {
      await assert.rejects(() => load({auth: requestAuth}), (err) => err.code === code);
    }
    assert.equal(await firestoreStatus(firestoreHost, draftRef.path, adminUser.idToken), 200);
    assert.equal(await firestoreStatus(firestoreHost, draftRef.path, rider.idToken), 403);
    assert.equal(await firestoreStatus(firestoreHost, draftRef.path), 403);
    const firstChunk = chunks.doc('0000');
    assert.equal(await firestoreStatus(firestoreHost, firstChunk.path, rider.idToken), 403);
    assert.equal(await firestoreStatus(firestoreHost, firstChunk.path, adminUser.idToken), 403);
    assert.equal(await firestoreStatus(firestoreHost, firstChunk.path, adminUser.idToken, 'PATCH'), 403);
    for (const [handler, data] of [[save, baseline], [discard, {}], [publish, {}]]) {
      await assert.rejects(() => handler({auth: adminAuth, data}), (err) => err.code === 'failed-precondition');
    }
    assert.deepEqual(await load({auth: adminAuth}), {draft: largerSave.draft});

    const standardSave = await save({auth: adminAuth, data: {...baseline, ...DRAFT_VERSION}});
    const standardStats = await assertChunkedRoundTrip(draftRef, load, adminAuth, standardSave);
    assert.ok(standardStats.chunkCount < largerStats.chunkCount, 'Smaller replacement removes surplus chunks');
    assert.deepEqual(standardSave.draft.skills, legacy.draft.skills, 'Modern storage keeps all inline skill data');
    assert.deepEqual(standardSave.draft.families, legacy.draft.families);
    const originalChunk = (await firstChunk.get()).data();
    await firstChunk.set({payload: 'invalid'}, {merge: true});
    await assert.rejects(() => load({auth: adminAuth}), (err) => err.code === 'data-loss');
    await firstChunk.set(originalChunk);

    await discard({auth: adminAuth, data: DRAFT_VERSION});
    assert.deepEqual(await load({auth: adminAuth}), {draft: null});
    assert.equal((await chunks.get()).size, 0);
    await save({auth: adminAuth, data: {...baseline, ...DRAFT_VERSION}});

    const first = (await publish({auth: adminAuth, data: DRAFT_VERSION})).revision;
    const baseChecksum = computeCurriculumChecksum(baseline).checksum;
    assert.equal(first.checksum, baseChecksum);
    assert.equal(first.familyCount, baseline.families.length);
    assert.equal(first.skillCount, baseline.skills.length);
    assert.equal(first.totalLevels, validation.totalLevels);
    assert.deepEqual(await load({auth: adminAuth}), {draft: null});
    assert.equal((await chunks.get()).size, 0);
    const activeBaseline = (await active.get()).data();

    const nextSave = await save({auth: adminAuth, data: {...larger, ...DRAFT_VERSION}});
    const invalid = structuredClone(larger);
    invalid.skills[0].familyId = 'unknown.family';
    await assert.rejects(
        () => save({auth: adminAuth, data: {...invalid, ...DRAFT_VERSION}}),
        (err) => err.code === 'invalid-argument',
    );
    assert.deepEqual(await load({auth: adminAuth}), {draft: nextSave.draft});
    assert.deepEqual((await active.get()).data(), activeBaseline, 'Draft changes must stay private');

    let mutationGuardWasTested = false;
    const interruptedPublish = publishCurriculumDraftHandler(db, {
      publishingEnabled: true,
      commitBatch: async (batch, _index, _count, stage) => {
        if (stage === 'staging') {
          const isPublishing = (err) => ['aborted', 'failed-precondition'].includes(err.code);
          await assert.rejects(
              () => save({auth: adminAuth, data: {...baseline, ...DRAFT_VERSION}}),
              isPublishing,
          );
          await assert.rejects(() => discard({auth: adminAuth, data: DRAFT_VERSION}), isPublishing);
          mutationGuardWasTested = true;
          throw new Error('Simulated staging failure after checking the mutation guard');
        }
        await batch.commit();
      },
    });
    await assert.rejects(
        () => interruptedPublish({auth: adminAuth, data: DRAFT_VERSION}),
        (err) => err.code === 'internal' && err.message.includes('Simulated staging failure'),
    );
    assert.equal(mutationGuardWasTested, true);
    assert.deepEqual((await active.get()).data(), activeBaseline);
    assert.deepEqual(await load({auth: adminAuth}), {draft: nextSave.draft});

    const resumed = await publish({
      auth: adminAuth,
      data: {...DRAFT_VERSION, resumeFailedPublication: true},
    });
    assert.equal(resumed.resumed, true);
    assert.equal(resumed.revision.checksum, computeCurriculumChecksum(larger).checksum);
    assert.equal((await active.get()).data().activeRevisionId, resumed.revision.id);
    assert.equal((await meta.get()).data().publicationState, 'idle');
    assert.equal((await chunks.get()).size, 0);
    assert.deepEqual(await load({auth: adminAuth}), {draft: null});
    const largerRevision = await loadActiveCurriculumReadOnly(db);
    assert.equal(largerRevision.revisionId, resumed.revision.id);
    assert.equal(largerRevision.checksum, resumed.revision.checksum);
    assert.ok(computeCurriculumChecksum(largerRevision).byteLength > MEBIBYTE);

    const originalStandard = baseline.skills.find((skill) => skill.id === TARGET_SKILL).levels.intermediate;
    const restored = (await rollback({auth: adminAuth, data: {targetRevisionId: first.id}})).revision;
    assert.equal(restored.kind, 'rollback');
    assert.equal(restored.rollbackOfRevisionId, first.id);
    assert.equal((await active.get()).data().activeRevisionId, restored.id);
    assert.equal((await meta.get()).data().publicationState, 'idle');
    const mirrored = (await db.doc(`SkillsV2/${TARGET_SKILL}`).get()).data().levels.intermediate;
    assert.equal(mirrored.proficient, originalStandard.proficient);
    assert.equal(mirrored.standardVersion, originalStandard.standardVersion + 2);
    assert.deepEqual(mirrored.components, originalStandard.components);
    const baselineRevision = (await db.collection(REVISIONS_COLLECTION).doc(first.id).get()).data();
    assert.equal(baselineRevision.immutable, true);
    assert.equal(baselineRevision.checksum, baseChecksum);
    for (const [ref, payload] of fixtures) {
      assert.deepEqual((await ref.get()).data(), payload, `Preserved ${ref.path}`);
    }
    console.log(
        `Validated ${first.familyCount} families, ${first.skillCount} skills, ${first.totalLevels} standards ` +
        'and 84 legacy mappings under the current catalogue.',
    );
    console.log(`Current draft ${standardStats.payloadBytes} bytes across ${standardStats.chunkCount} chunks.`);
    console.log(`Larger draft ${largerStats.payloadBytes} bytes across ${largerStats.chunkCount} chunks.`);
    console.log(
        'Private reads, replacement, discard, publish, staging recovery, rollback and progress preservation passed.',
    );
  } finally {
    await app.delete();
  }
}

main().catch((err) => {
  console.error(err);
  process.exitCode = 1;
});
