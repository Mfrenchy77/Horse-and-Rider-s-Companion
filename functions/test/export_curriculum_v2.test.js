/* eslint-disable require-jsdoc */
/* eslint max-len: ["error", {"code": 120}] */
'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const {
  DEFAULT_IMPORT_OUT_FILE,
  SKILL_FILE_MAP,
  cleanSkillForExport,
  buildExportFiles,
  diffExportFiles,
  loadLocalCurriculumV2,
  buildCanonicalImportPayload,
  bundleLocalCurriculumForImport,
} = require('../../tool/export_curriculum_v2');

function loadRepoCurriculum() {
  const v2Dir = path.resolve(__dirname, '../../curriculum/v2');
  const families = JSON.parse(fs.readFileSync(path.join(v2Dir, 'families.json'), 'utf8'));
  const skills = [];
  for (const spec of SKILL_FILE_MAP) {
    skills.push(...JSON.parse(fs.readFileSync(path.join(v2Dir, spec.file), 'utf8')));
  }
  return {families, skills};
}

test('buildExportFiles produces deterministic JSON matching curriculum/v2 file structure', () => {
  const {families, skills} = loadRepoCurriculum();
  const exportA = buildExportFiles({families, skills});
  const exportB = buildExportFiles({
    families: [...families].reverse(),
    skills: [...skills].reverse(),
  });

  assert.equal(exportA.familyCount, 39);
  assert.equal(exportA.skillCount, 142);
  assert.equal(exportA.totalLevels, 291);
  assert.equal(exportA.checksum, exportB.checksum);
  assert.equal(exportA.files.size, 9);

  for (const [fileName, contentA] of exportA.files.entries()) {
    assert.equal(contentA, exportB.files.get(fileName), `Deterministic output required for ${fileName}`);
    const parsed = JSON.parse(contentA);
    assert.ok(Array.isArray(parsed));
  }
});

test('diffExportFiles detects modified files in dry-run without touching unrelated files', () => {
  const {families, skills} = loadRepoCurriculum();
  const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), 'hrc-export-test-'));
  try {
    const unrelatedPath = path.join(tmpDir, 'UNRELATED.txt');
    fs.writeFileSync(unrelatedPath, 'keep-me', 'utf8');

    const built = buildExportFiles({families, skills});
    const firstDiff = diffExportFiles(built.files, tmpDir);
    assert.equal(firstDiff.filter((d) => d.changed).length, 9);

    // Write exported files, then re-diff -> 0 changed, unrelated file untouched.
    for (const [fileName, content] of built.files.entries()) {
      fs.writeFileSync(path.join(tmpDir, fileName), content, 'utf8');
    }
    const secondDiff = diffExportFiles(built.files, tmpDir);
    assert.equal(secondDiff.filter((d) => d.changed).length, 0);
    assert.equal(fs.readFileSync(unrelatedPath, 'utf8'), 'keep-me');
  } finally {
    fs.rmSync(tmpDir, {recursive: true, force: true});
  }
});

test('Driving survives file export and import with independent subject identities', () => {
  const curriculum = loadRepoCurriculum();
  const exported = buildExportFiles(curriculum);
  for (const subject of ['rider', 'horse']) {
    const file = `skills_${subject}_driving.json`;
    const records = JSON.parse(exported.files.get(file));
    assert.equal(records.length, subject === 'rider' ? 10 : 7);
    assert.ok(records.every((s) => s.subject === subject && s.realm === 'Driving'));
    assert.ok(records.some((s) => s.id === `${subject}.driving.walk` && s.name === 'Walk'));
    assert.ok(records.every((s) => !s.name.includes('(Driving)')));
  }
  const bundled = buildCanonicalImportPayload(curriculum);
  const driving = bundled.payload.skills.filter((s) => s.realm === 'Driving');
  assert.equal(driving.length, 17);
  assert.equal(new Set(driving.map((s) => s.id)).size, 17);
  const roundTrip = buildExportFiles(bundled.payload);
  assert.equal(roundTrip.checksum, exported.checksum);
  assert.equal(
      roundTrip.files.get('skills_horse_driving.json'),
      exported.files.get('skills_horse_driving.json'),
  );
});

test('bundleLocalCurriculumForImport builds validated canonical v2 JSON without touching unrelated files', () => {
  const {families, skills} = loadLocalCurriculumV2();
  const bundled = buildCanonicalImportPayload({families, skills});

  assert.equal(bundled.payload.schemaVersion, 2);
  assert.equal(bundled.familyCount, 39);
  assert.equal(bundled.skillCount, 142);
  assert.equal(bundled.totalLevels, 291);
  assert.ok(bundled.json.endsWith('\n'));
  assert.ok(
      DEFAULT_IMPORT_OUT_FILE.endsWith(
          path.join('build', 'curriculum', 'skill_tree_v2_import.json'),
      ),
  );

  const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), 'hrc-bundle-import-test-'));
  try {
    const outFile = path.join(tmpDir, 'nested', 'skill_tree_v2_import.json');
    const dryRun = bundleLocalCurriculumForImport({outFile, write: false});
    assert.equal(dryRun.wroteFile, false);
    assert.equal(fs.existsSync(outFile), false);

    const written = bundleLocalCurriculumForImport({outFile, write: true});
    assert.equal(written.wroteFile, true);
    assert.equal(fs.existsSync(outFile), true);
    const parsed = JSON.parse(fs.readFileSync(outFile, 'utf8'));
    assert.equal(parsed.schemaVersion, 2);
    assert.equal(parsed.families.length, 39);
    assert.equal(parsed.skills.length, 142);
    for (const skill of parsed.skills) {
      assert.ok(skill.learningGuide, `${skill.id} missing learningGuide`);
      assert.ok(skill.learningGuide.exercises.length >= 1, `${skill.id} missing exercises`);
    }
    const reinBack = parsed.skills.find((s) => s.id === 'rider.mounted.rein_back');
    assert.ok(reinBack.learningGuide);
    const grooming = parsed.skills.find((s) => s.id === 'rider.husbandry.grooming');
    assert.ok(grooming.learningGuide);

    // Optional learningGuide remains backward-compatible when omitted on legacy data.
    const guideLess = structuredClone(grooming);
    delete guideLess.learningGuide;
    const cleaned = cleanSkillForExport(guideLess);
    assert.equal('learningGuide' in cleaned, false);
  } finally {
    fs.rmSync(tmpDir, {recursive: true, force: true});
  }
});
