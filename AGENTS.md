# Horse and Rider's Companion — Project Instructions

## Project Overview

Horse and Rider's Companion is a Flutter application for horse owners, riders, trainers, instructors, and equestrian communities.

The application supports Rider and Horse profiles, educational Resources, progress tracking, instructor verification, and Skill Tree 2.0.

**The application serves ALL equestrians**, including Western, English, recreational, trail, ranch, driving, therapeutic, competitive, and general horsemanship communities.

Do not assume the user practices dressage or Working Equitation.

## Project Environment

- Framework: Flutter / Dart
- Backend: Firebase Authentication, Cloud Firestore, Cloud Functions
- Development OS: Rocky Linux
- Repository: `Mfrenchy77/Horse-and-Rider-s-Companion`
- Main branch: `main`
- Production Firebase project: `horse-and-riders-compani-d2bd4`
- Production URL: `https://horse-and-riders-compani-d2bd4.web.app`

Inspect the current repository before assuming implementation details.

## Working With the Project Owner

The owner is an experienced professional horse trainer and Flutter application developer.

They prefer:

- Practical implementation over lengthy planning.
- Complete, working solutions rather than vague suggestions.
- Small, focused changes.
- Troubleshooting one step at a time.
- Clear explanations without unnecessary technical jargon.
- Brief updates after meaningful batches: what changed, why it helps, and whether it is live or still local.
- Minimal repeated audits and prolonged revision cycles.
- Proactive recommendations when they genuinely improve the application.

Do not turn a minor UI request into a large refactor.

Do not repeatedly request approval for routine local development.

### Current development pace

The owner confirmed on 2026-11-29 that the app is not actively used and wants to
move quickly, fixing issues as they appear. Prioritize useful working increments
and a short feedback loop.

- Make reasonable implementation choices and continue routine local work autonomously.
- Use focused checks appropriate to the change; move forward once they pass.
- Avoid repeated audits, speculative cleanup, and prolonged polishing before feedback.
- Prefer a small working improvement, a local commit, and a clear result over lengthy planning.
- Preserve curriculum identities, separate learner contexts, privacy, and permissions as development continues.
- Batch related curriculum additions across existing families and review/publish coherent groups rather than treating each skill as a separate project. Scope by distinct useful abilities, not an arbitrary skill-count quota.
- Include Dictionary coverage in curriculum work: explain technical horse terminology plainly, reuse existing meanings, and prepare missing meanings together. Only published meanings belong in live contextual links; keep editorial drafts private until publication.

## Git Workflow

For each completed development task:

1. Inspect the existing implementation.
2. Implement the requested change.
3. Run relevant tests and Flutter analysis.
4. Review the Git diff.
5. Stage only task-related files.
6. Create a descriptive local Git commit.
7. Report the commit hash and any outstanding issues.

**Never push to GitHub without explicit authorization.**

**Never deploy to Firebase or modify production data without explicit authorization.**

Do not commit secrets, credentials, generated build artifacts, or temporary debugging files.

Do not discard unrelated changes or rewrite existing Git history without approval.

## Skill Tree 2.0 Architecture

Skill Tree 2.0 is the production default.

Its hierarchy is:

Subject → Category → Skill Family → Skill → Difficulty Level

Subjects are Rider and Horse.

Rider and Horse assessments are independent and must remain associated with the correct profile.

Progress states include:

- Not Started
- Learning
- Proficient

Instructor verification is independent from self-assessment.

Skill Families organize skills but do not independently track completion.

Educational components, examples, and aliases support learning and search. They are not separate assessment checklists.

Each available difficulty level has its own assessment standards.

Do not create unnecessary micro-skills.

### Curriculum Philosophy

Skill Tree 2.0 tracks meaningful horsemanship competencies.

It emphasizes:

- Clear and humane communication.
- Equine behavior and learning theory.
- Safety and welfare.
- Rider and horse biomechanics.
- Progressive physical and mental development.
- Practical knowledge applicable across disciplines.

The Training Pyramid is included as a useful framework, not the only legitimate training philosophy.

Theory proficiency must be achievable regardless of riding discipline.

### Skill Name: Canonical Naming Convention

- Every skill must use one consistent, plain-language canonical display name shared across Rider, Horse, Mounted, and In-Hand contexts where the underlying movement is genuinely equivalent (e.g., **Turn on the Forehand**, **Turn on the Haunches**, **Shoulder-In**, **Leg Yield**, **Sidepass**, **Walk**, **Trot**, **Canter**, **Haunches-In**, **Half-Halt**).
- Do not append `(Rider)`, `(Horse)`, `(Under Saddle)`, `(In-Hand)`, difficulty tags, descriptive parentheticals, or bilingual AKA titles to skill names (use `Haunches-In`, `Half-Halt`, `Obstacles & Outings`, never `Haunches-In (Travers)`). Structured context and any **Also known as** text are displayed separately from the canonical title.
- Store alternative terminology, discipline/regional names, removed clarifiers (`Rebalancing`), and prior canonical titles in searchable `aliases[]`. The owner's preferred terms are **Haunches-In** and **Haunches-Out**, with **Travers** and **Renvers** as their respective searchable AKAs.
- For this teaching, state the reference: inward means toward the arena interior or the specified circle centre; outward means away. Keep that arena/circle reference distinct from the inside of the horse's bend. Naming and reference clarification do not create a Haunches-Out skill or merge Half-Pass; their classification remains separately scoped/deferred.
- Identical canonical names never imply identical identities: keep each record's stable ID, Subject, Category, Difficulty Levels, learning objectives, and assessment standards independent, and never merge skills by name alone or reuse published IDs.
- All Skill Tree search, Resource associations, recommendations, and curriculum navigation must present canonical titles while allowing lookup via validated aliases. See `docs/SKILL_TREE_CURRICULUM_GUIDE.md`.

### Curriculum Storage

The live curriculum is stored in Firestore:

- `SkillFamilies`
- `SkillsV2`

Progress and verification are stored separately:

- `SkillProgress`
- `SkillVerifications`

Version-controlled curriculum definitions live in `curriculum/v2/*.json`.

Flutter also bundles curriculum assets as a fallback.

Keep these representations synchronized when publishing curriculum changes.

Preserve stable skill IDs, legacy mappings, assessments, and instructor verifications.

Never reset existing progress when reorganizing curriculum categories or families.

### Curriculum Inventory and Historical Baseline

The Theory & Knowledge expansion was previously reported in production with:

- 32 Skill Families
- 72 Skills
- 149 difficulty-level standards
- 84 legacy skill mappings

These are historical release counts. A read-only production check verified active curriculum revision `rev_000015` at **33 Skill Families, 118 Skills, 242 difficulty-level standards, and 84 legacy mappings**, matching all 151 canonical source family/skill objects. Prior `rev_000014` had **33 / 118 / 238 / 84**, `rev_000013` had **33 / 118 / 233 / 84**, `rev_000012` had **33 / 113 / 225 / 84**, `rev_000011` had **33 / 104 / 215 / 84**, `rev_000010` had **33 / 96 / 205 / 84**, and Ambling Gaits/Jumping `rev_000009` had **33 / 88 / 195 / 84**.

**Historical Batch 03 release: published, deployed, and verified with explicit owner authorization.** Eight new records add ten standards for Spin, Canter Pirouette, Travel Preparation & Care, Equine Anatomy & Conformation, Preventive Care Planning, and Emergency Preparedness within existing families. Six family descriptions are clarified; category/family IDs and counts are unchanged. SDK checks confirm **136 published Dictionary meanings / catalogue version 7**, with **25 created, 0 updated, and all 111 previous documents preserved**, including timestamps, media, and attributions. New public projections exclude local editorial/private fields; the separate `curriculum/dictionary/batch_03_drafts.json` retains 25 private drafts, 13 with automatic contextual matching disabled. The original 84 source seed objects retain their unchanged generic starter metadata. All 96 earlier skill records are preserved. Validator, focused release checks, analysis, preservation comparison, and the matching WebAssembly/JavaScript build pass; all eight curriculum assets and the 136-meaning Dictionary asset match source, with private drafts excluded. Hosting `8ddcbb53ea1c9365` is verified by 22 public byte/hash checks across both domains and live review of new skills, Dictionary definitions, and read-only Horse browsing. No Functions, rules, or custom claims changed. See `docs/PROJECT_STATE.md` for checksum, release evidence, and rollback references. Local files and a Hosting deployment alone do not establish the published revision. Recount local files and recheck the active revision before new inventory or release claims.

**Batch 04 is published, deployed, and verified with explicit owner authorization.** Nine new records add ten standards for Pasture & Grazing Management, Rider Readiness & Responsibility, Riding with Others, Piaffe, Passage, and Sliding Stop. Five existing family descriptions are clarified; no families, categories, or existing IDs change. All 104 earlier skill records are deep-identical; legacy mappings and earlier Dictionary archives are unchanged. SDK checks confirm **161 published Dictionary meanings / catalogue version 8**, with **25 created, 0 updated, and all 136 prior documents preserved**, including timestamps, media, and attributions. The 25 new public projections exclude private fields and retain nine manual-only flags; their separate archive remains private/draft. Source skills are `8d31bfc` and the public seed is `fc4ba5a`. The 26 focused preparation checks, 41 Flutter Dictionary checks, 13 Node checks, analysis, and matching WebAssembly/JavaScript build pass; all eight curriculum assets and Dictionary 161 byte-match source, with private drafts excluded. Hosting `a26278617be73a75` released at `2026-11-29T23:57:47.277Z`; 26 public artifact checks across both domains and live review pass. Rider/Horse context, difficulty, and read-only Horse browsing are retained, with no progress writes. No Functions, rules, or custom claims changed; nothing was pushed. Riding with Others has no automatic Horse counterpart or duplicate Theory record. Rollback (the reining movement), Driving, and Renvers remain deferred. See `docs/PROJECT_STATE.md` for checksum, release evidence, and the saved revision-11 rollback baseline.

**Batch 05 is published, deployed, and verified with explicit owner authorization.** Five new records add Rider/Horse In-Hand Haunches-In and Half-Pass and Rider Managing Horse Introductions; Feeding and both Jumping records gain Advanced. Four `.travers` records display Haunches-In, with Travers as a separate AKA. All 113 prior IDs/progress identities and 225 full standards/versions are preserved. Dictionary is **188 meanings / catalogue version 10**: Admin published the stable `travers` meaning as Haunches-In revision 2 with private `Revisions/2`, then additive publication created 27 meanings and left all 161 post-revision documents unchanged. The other 160 baseline documents retain timestamps, media, and attributions; all 27 new public projections exclude editorial fields and retain ten manual-only flags. Private draft/proposal archives remain separate. Source preparation is `05f3599`, public seed `7855e81`, and Horse-chip icon correction `b445ae5`; V2 Horse chips use `HorseAndRiderIcons.horseIcon`. The 31 preparation checks, 38 Dictionary Dart checks, 13 Node checks, 22 icon/widget checks, focused analysis, and matching WebAssembly/JavaScript release build pass. All eight curriculum assets and Dictionary 188 byte-match source; private archives are excluded. Hosting `c8fc9731e0f1af67` released at `2026-11-30T01:28:56.059Z`; all 26 public artifact checks across both domains and live canonical search, definitions, and read-only Horse browsing pass. Horse-chip glyph verification uses widget tests, code audit, and build; the live account has no Horse profiles. No learner progress, Functions/rules/custom-claim changes, or push occurred. See `docs/PROJECT_STATE.md` for checksum, evidence, and the revision-12/Hosting rollback baseline. Driving, Haunches-Out classification, and Rollback remain deferred; no separate Clipping or Liberty records were added.

**Batch 06 is published, deployed, and verified with explicit owner authorization.** Source `cda198e` keeps **33 families, 118 skill IDs, and 84 legacy mappings**, with **238 standards** after five version-1 additions: Rider/Horse Mounted Walk Advanced, Rider/Horse In-Hand Shoulder-In Advanced, and Stable Care Intermediate. All 233 earlier standards/versions remain intact and 111 prior records are deep-identical. Grooming gains clipping aliases and optional teaching; Ethics enriches its Advanced exercise. Two Shoulder-In summaries and Rider safety are clarified. Stable Care exercise 2 and Ethics exercise 3 are the explicit guide-preservation exceptions, keeping each guide within three exercises. Active `rev_000014` is completed/immutable, publication is idle, the draft is cleared, and all 151 canonical objects match the fresh export. Dictionary is **214 meanings / catalogue version 11**: 26 created, 0 updated, all 188 prior production documents exact including timestamps/media/attributions. The 26 public projections exclude private fields, preserve eight manual-only flags, and have valid links; the archive stays private/draft. The 17 focused domain tests, all-118 highest-level guide smoke, 59 Dictionary tests, seven-file analysis, server validation, and matching JavaScript/WebAssembly build pass. All eight curriculum assets and Dictionary 214 byte-match source; private archives are excluded. Hosting `0575c693e9d77bce` from `cda198e` released at `2026-11-30T01:59:13.127Z`; all 26 public artifact checks across both domains and live review pass. Walk Advanced, read-only Horse browsing with difficulty retained, Extended Walk help, Stable Care Intermediate, Clipping guidance, and Scratches → Pastern Dermatitis lookup are verified. No progress/verification writes, Functions/rules/custom-claim changes, or push occurred. Revision 13, Dictionary 188/version 10, and Hosting `c8fc9731e0f1af67` remain backed up, including `pre-batch-06-20261129`. See `docs/PROJECT_STATE.md` for checksum, sources, combined/individual evidence, and rollback details. Driving, Haunches-Out classification, and Rollback remain deferred.

**Batch 07 is published, deployed, and verified with owner authorization.** Curriculum/content tests `498daad`, search UI `e3f8393`, and Dictionary `029255f` retain **33 families, 118 skill IDs, and 84 legacy mappings**, with **242 standards** after four version-1 additions: Rider/Horse Mounted Leg Yield Introductory and Turn on the Haunches Advanced. All 238 previous standards/versions and earlier guide exercises/fields remain intact; 114 earlier records are deep-identical, with families/mappings unchanged. Walk Pirouette is the collected-walk Advanced extension within Turn on the Haunches, not a separate skill; Canter Pirouette remains separate. Active `rev_000015` is completed/immutable, publication idle, draft cleared, and all 151 canonical source/export objects deeply match. Checksum is `34d2807f03dd7b8963580b49262c4a3ebfa29c8c35fa3cd008005074bdce2ef4`. Dictionary is **235 meanings/catalogue version 12**: 21 created, 0 updated, all 214 earlier complete production documents exact including timestamps/media/attributions. The 21 public projections retain 12 manual-only flags, expose no private fields, and have valid links; the unchanged archive remains private/draft. Verification passes 17 domain tests, one all-118/all-242 guide smoke, 24 V2 widget tests, and 64 Dictionary tests across 11 files, with clean curriculum/guide, UI, and six-file Dictionary analysis and server validation. Search family headers show an accent Category eyebrow and accessible label, preserving canonical names/filtering/progress/navigation. The JS/WASM build passes; all eight curriculum assets and seed 235 byte-match source, with private archives and Driving proposal excluded. Hosting `8f1d53009473a949` released at `2026-11-30T03:47:48.501Z`; all 26 public artifact checks across both domains and desktop/390×844 live review pass. Distinct search contexts, Leg Yield walk-only Introductory, Advanced Turn on the Haunches, Walk Pirouette help, and Horse counterpart Advanced/read-only recording controls are verified. Revision 14, Dictionary 214/version 11, and client `0575c693e9d77bce` in verified clone `pre-batch-07-20261129` are saved for rollback. No progress/verification writes, Functions/rules/custom-claim changes, or push occurred. See `docs/PROJECT_STATE.md` and `build/release/batch_07_release.json` for combined/individual evidence and rollback details.

**Current Driving status: verified locally and ready, not published or deployed.** The owner approved Driving as its own Category under both Rider and Horse, superseding earlier placement questions. The first mapped set is authored locally: **six families, 16 skills, and 31 version-1 standards**, bringing source totals to **39 families/134 skills/273 standards/84 legacy mappings** while preserving all published 33 families, 118 skills, and 242 standards. This includes Rider-only Road Driving Judgment, independent human/horse assessments, and canonical movement names. Existing In-Hand Ground Driving stays unchanged without an attached vehicle/load; drawing a vehicle/load belongs to Driving even when the person is on foot. Singles/pairs/teams describe evidence scope, never level labels or automatic certification across arrangements. Nine Dictionary meanings remain private drafts, six manual-only; public seed 235 is unchanged. Seven content tests, 11 category/authoring tests, five Dictionary tests, four-file Node checks, eight Resource recommendation tests, all eight category-redesign tests, all nine guide tests, all 27 V2 view tests, global curriculum validation, and all-134/all-273 guide rendering pass. Aggregate analysis of 37 task files is clean; the five Dictionary tests were rechecked after the private usage-evidence update. Mobile 390/desktop 1200 checks cover distinct Driving/Mounted same-name selection, direct read-only Horse Driving, and return to the actual Rider profile. The release JavaScript/WebAssembly build passes. All ten curriculum JSON assets and the unchanged public seed 235 byte-match source; JS/WASM/MJS/bootstrap outputs are nonempty and private archives plus the Driving proposal are excluded. Driving is verified locally and ready, not published or deployed. Local checksum is `9cdbcd5bc631fc073180a3cba6d8b60553b9759fe0bd1c89c27981f26ffeb78b`; the 760.3 KB bundle exceeds the 700 KB warning threshold but stays below the 900 KB maximum. New safety text was shortened for detail-panel focus without changing levels, guides, or older source records. See `docs/DRIVING_CATEGORY_PROPOSAL.md` and `build/curriculum/driving_import.json` / `driving_verification.json`; verification status is `verified_locally_not_published_or_deployed`. An older-client probe maps unknown Driving to Other: deploy the compatible client and affected curriculum/suggestion Functions before publishing Driving, and refresh old web sessions/update installed clients. A new release cannot retrofit the old binary; do not claim it is Driving-safe. Production remains Batch 07 above. Haunches-Out classification and Rollback remain deferred. There is no predefined remaining batch count and no Batch 08 queued.

**Local navigation fix `e725301`:** 11 regression tests and clean analysis verify same-Subject Related Skills in both areas, My Skills using the actual profile, a clear Back to Rider action, and app/system Back restoring the origin and difficulty level. This changes no skill metadata or progress and is not deployed yet.

### Existing Documentation

Consult relevant project documentation, including:

- `docs/SKILL_TREE_CURRICULUM_GUIDE.md`
- `docs/DRIVING_CATEGORY_PROPOSAL.md`
- `docs/skill_tree_v2_curriculum_audit.md`
- `docs/ADMINISTRATION_ARCHITECTURE_PROPOSAL.md`

## Navigation

Skill Tree 2.0 is the default interface.

Linked skills from Resources, profile skill lists, and associated-skill dialogs should open the corresponding skill in V2.

Legacy IDs must resolve through existing mappings.

Preserve Rider/Horse context and difficulty-level selection.

Both Related Skills areas show only the same Subject as the viewed skill. My Skills uses the actual Rider or Horse profile, independently of the browsing Subject. Back to Rider restores the actual Rider profile; app/system Back restores the originating context and difficulty level.

Horse skills must remain browsable from a Rider profile without a Horse recording target. Show **Browsing Horse Skills** in that context and keep recording disabled. Record Horse progress only from an explicit Horse profile with the appropriate permissions; browsing must never attach Horse progress to a Rider or silently select a horse as the recording target.

Newly selected skills should open at the top of their details.

Do not restore legacy Skill Tree navigation unless the V2 rollback flag is explicitly disabled.

## Administration and Permissions

Ordinary users can view skills, record authorized progress, and submit suggestions.

Moderators can triage community suggestions within their permissions.

Administrators can manage curriculum drafts and review suggestions.

Curriculum edits must be authorized server-side.

Resource editing follows established ownership/editor/administrator permissions.

Never assume a hidden button provides adequate security.

Do not expose privileged controls to ordinary users.

Production custom claims must not be altered without explicit approval.

## UI and UX Principles

The application uses a dark teal visual identity, coral accents, gradient surfaces, and frosted-glass dialogs.

The overall design should feel polished, welcoming, and uncluttered.

Driving imagery uses the existing monochrome silhouette style with a harnessed
horse and carriage. Use the shared Driving artwork across category cards,
families, profile skill rows, and Resource icons.

Prefer **progressive disclosure**:

- Content first.
- Primary interactions clearly visible.
- Secondary editing actions in overflow menus or expandable sections.
- Advanced administration controls shown only when requested.

Avoid duplicate actions.

Keep modal backgrounds consistent using the project's existing glass-dialog infrastructure.

Maintain responsive layouts for mobile, tablet, and desktop.

Do not sacrifice text contrast or accessibility for decorative effects.

### Resource Interface

- Associated-skill chips remain clickable.
- Edit Resource belongs in the Resource overflow menu.
- Associated Skills opens in compact read-only mode.
- Authorized users can select Manage Links inside the dialog.
- Do not reintroduce duplicate standalone editing buttons.

## Deferred Visual Follow-up: Double Gradient

Historical commit `18fca4c` introduced an optional `useDoubleGradient` treatment in `AppSurfaceCard`, enabled for Skill Tree 2.0 detail panels. The owner liked the older interface's double-gradient appearance, but its visibility in the V2 screen remained a follow-up.

**Canonical naming is established policy. The owner accepts reduced background blur for now.** Do not reopen cosmetic polishing without a concrete need or renewed direction.

If this follow-up is resumed, inspect the widgets that actually paint the larger teal background around the Skill Tree 2.0 content and reuse existing theme gradients.

**Do not replace or restore the legacy Skill Tree layout to achieve the gradient effect.**

Keep any fix limited to presentation and verify the result in the local preview.

## Testing and Release Safety

Run targeted tests first.

Do not repeatedly run large test suites when focused coverage is sufficient.

Fix relevant regressions, but avoid unrelated cleanup.

Never perform production writes during tests.

Use Firebase emulators for backend and security tests.

Before a production release:

- Confirm the target Firebase project.
- Preserve existing data.
- Validate rules and permissions.
- Verify the build.
- Prepare a rollback path.

Production deployment always requires explicit owner authorization.

## General Development Principle

Prioritize delivering a working, maintainable application over endlessly refining implementation details.

Make thoughtful improvements, test them, commit completed work locally, and move forward.

## Equestrian Dictionary

Follow docs/EQUESTRIAN_DICTIONARY_GUIDING_PRINCIPLES.md for Dictionary implementation and editorial work. Published meanings have stable IDs and slugs. Keep submissions, drafts, contributor identities, and review history private. Public recognition requires explicit consent.
