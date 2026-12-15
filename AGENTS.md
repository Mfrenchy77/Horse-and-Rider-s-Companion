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

Use role names such as rider, handler, driver, owner, and instructor in public
copy, or address the reader directly. Follow [docs/APP_VOICE_AND_PLAIN_LANGUAGE.md](docs/APP_VOICE_AND_PLAIN_LANGUAGE.md)
for all Dictionary, Skill Tree, UI, email, and notification wording (everyday
US English around grades 7–9, concrete observable actions, natural barn
examples; never call people “learners” or “carers”).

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

For each completed Codex development task:

1. Inspect the existing implementation.
2. Implement the requested change.
3. Run relevant tests and Flutter analysis.
4. Review the Git diff.
5. Stage only task-related files.
6. Create a descriptive local Git commit.
7. Report the commit hash and any outstanding issues.
8. Prepare a reviewable Antigravity handoff identifying the local commits,
   prepared scope, checks, known findings, and release verification needed.

### Owner-Authorized Codex and Antigravity Workflow

The owner explicitly selected this workflow on 2026-11-29:

- **Codex prepares locally:** implement, test, review, and commit the work, then
  provide an Antigravity prompt to assess and release the prepared scope. Codex
  does not perform production writes by default; the owner can explicitly assign
  that work to Codex separately.
- **Antigravity reviews and releases:** assess the prepared work, fix findings
  within that scope, rerun relevant checks, publish the prepared curriculum or
  publishable Dictionary changes where included, and deploy the matching app to
  Firebase. This workflow is the owner's authorization for those scoped Firebase
  publication and deployment actions. Do not ask for redundant deployment
  confirmation when carrying out this authorized handoff.
- **"Live" means Firebase:** it does not authorize a GitHub push. Keep local
  preparation, review findings, and verified production results clearly separated
  in reports. All existing data-preservation, privacy, permission, build,
  verification, and rollback safeguards still apply.

**Never push to GitHub without separate, explicit owner authorization.**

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
- For this teaching, state the reference: inward means toward the arena interior or the specified circle centre; outward means away. Keep that arena/circle reference distinct from the inside of the horse's bend. Haunches-Out already has distinct Mounted Rider and Horse records (`rider.mounted.haunches_out`, `horse.mounted.haunches_out`, alongside published `haunches-out` and `rollback` Dictionary entries and `rider.mounted.rollback` / `horse.mounted.rollback`). Naming and reference clarification preserves those identities and does not merge them with Half-Pass; earlier release notes describing Haunches-Out or Rollback as deferred record historical batch status only.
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

These are historical release counts. Antigravity's user-supplied `build/release/driving_release.json` records active `rev_000016` at **39 Skill Families, 134 Skills, 273 difficulty-level standards, and 84 legacy mappings**, completed/immutable, publication idle, and draft cleared. Prior `rev_000015` had **33/118/242/84**, `rev_000014` had **33/118/238/84**, `rev_000013` had **33/118/233/84**, `rev_000012` had **33/113/225/84**, `rev_000011` had **33/104/215/84**, `rev_000010` had **33/96/205/84**, and `rev_000009` had **33/88/195/84**. Independent read-only evidence `build/curriculum/batch_08_live_baseline.json` confirms active revision 16/checksum **39/134/273/84** matches `15e4295`. Hosted fallback instead has **134 skills/277 standards**, with four unpublished Introductory levels in three files; seven other JSON files match. This discrepancy is outstanding and is not a full hosted/source asset match. Normal operation uses the active revision.

**Historical Batch 03 release: published, deployed, and verified with explicit owner authorization.** Eight new records add ten standards for Spin, Canter Pirouette, Travel Preparation & Care, Equine Anatomy & Conformation, Preventive Care Planning, and Emergency Preparedness within existing families. Six family descriptions are clarified; category/family IDs and counts are unchanged. SDK checks confirm **136 published Dictionary meanings / catalogue version 7**, with **25 created, 0 updated, and all 111 previous documents preserved**, including timestamps, media, and attributions. New public projections exclude local editorial/private fields; the separate `curriculum/dictionary/batch_03_drafts.json` retains 25 private drafts, 13 with automatic contextual matching disabled. The original 84 source seed objects retain their unchanged generic starter metadata. All 96 earlier skill records are preserved. Validator, focused release checks, analysis, preservation comparison, and the matching WebAssembly/JavaScript build pass; all eight curriculum assets and the 136-meaning Dictionary asset match source, with private drafts excluded. Hosting `8ddcbb53ea1c9365` is verified by 22 public byte/hash checks across both domains and live review of new skills, Dictionary definitions, and read-only Horse browsing. No Functions, rules, or custom claims changed. See `docs/PROJECT_STATE.md` for checksum, release evidence, and rollback references. Local files and a Hosting deployment alone do not establish the published revision. Recount local files and recheck the active revision before new inventory or release claims.

**Batch 04 is published, deployed, and verified with explicit owner authorization.** Nine new records add ten standards for Pasture & Grazing Management, Rider Readiness & Responsibility, Riding with Others, Piaffe, Passage, and Sliding Stop. Five existing family descriptions are clarified; no families, categories, or existing IDs change. All 104 earlier skill records are deep-identical; legacy mappings and earlier Dictionary archives are unchanged. SDK checks confirm **161 published Dictionary meanings / catalogue version 8**, with **25 created, 0 updated, and all 136 prior documents preserved**, including timestamps, media, and attributions. The 25 new public projections exclude private fields and retain nine manual-only flags; their separate archive remains private/draft. Source skills are `8d31bfc` and the public seed is `fc4ba5a`. The 26 focused preparation checks, 41 Flutter Dictionary checks, 13 Node checks, analysis, and matching WebAssembly/JavaScript build pass; all eight curriculum assets and Dictionary 161 byte-match source, with private drafts excluded. Hosting `a26278617be73a75` released at `2026-11-29T23:57:47.277Z`; 26 public artifact checks across both domains and live review pass. Rider/Horse context, difficulty, and read-only Horse browsing are retained, with no progress writes. No Functions, rules, or custom claims changed; nothing was pushed. Riding with Others has no automatic Horse counterpart or duplicate Theory record. Rollback (the reining movement), Driving, and Renvers remain deferred. See `docs/PROJECT_STATE.md` for checksum, release evidence, and the saved revision-11 rollback baseline.

**Batch 05 is published, deployed, and verified with explicit owner authorization.** Five new records add Rider/Horse In-Hand Haunches-In and Half-Pass and Rider Managing Horse Introductions; Feeding and both Jumping records gain Advanced. Four `.travers` records display Haunches-In, with Travers as a separate AKA. All 113 prior IDs/progress identities and 225 full standards/versions are preserved. Dictionary is **188 meanings / catalogue version 10**: Admin published the stable `travers` meaning as Haunches-In revision 2 with private `Revisions/2`, then additive publication created 27 meanings and left all 161 post-revision documents unchanged. The other 160 baseline documents retain timestamps, media, and attributions; all 27 new public projections exclude editorial fields and retain ten manual-only flags. Private draft/proposal archives remain separate. Source preparation is `05f3599`, public seed `7855e81`, and Horse-chip icon correction `b445ae5`; V2 Horse chips use `HorseAndRiderIcons.horseIcon`. The 31 preparation checks, 38 Dictionary Dart checks, 13 Node checks, 22 icon/widget checks, focused analysis, and matching WebAssembly/JavaScript release build pass. All eight curriculum assets and Dictionary 188 byte-match source; private archives are excluded. Hosting `c8fc9731e0f1af67` released at `2026-11-30T01:28:56.059Z`; all 26 public artifact checks across both domains and live canonical search, definitions, and read-only Horse browsing pass. Horse-chip glyph verification uses widget tests, code audit, and build; the live account has no Horse profiles. No learner progress, Functions/rules/custom-claim changes, or push occurred. See `docs/PROJECT_STATE.md` for checksum, evidence, and the revision-12/Hosting rollback baseline. Driving, Haunches-Out classification, and Rollback remain deferred; no separate Clipping or Liberty records were added.

**Batch 06 is published, deployed, and verified with explicit owner authorization.** Source `cda198e` keeps **33 families, 118 skill IDs, and 84 legacy mappings**, with **238 standards** after five version-1 additions: Rider/Horse Mounted Walk Advanced, Rider/Horse In-Hand Shoulder-In Advanced, and Stable Care Intermediate. All 233 earlier standards/versions remain intact and 111 prior records are deep-identical. Grooming gains clipping aliases and optional teaching; Ethics enriches its Advanced exercise. Two Shoulder-In summaries and Rider safety are clarified. Stable Care exercise 2 and Ethics exercise 3 are the explicit guide-preservation exceptions, keeping each guide within three exercises. Active `rev_000014` is completed/immutable, publication is idle, the draft is cleared, and all 151 canonical objects match the fresh export. Dictionary is **214 meanings / catalogue version 11**: 26 created, 0 updated, all 188 prior production documents exact including timestamps/media/attributions. The 26 public projections exclude private fields, preserve eight manual-only flags, and have valid links; the archive stays private/draft. The 17 focused domain tests, all-118 highest-level guide smoke, 59 Dictionary tests, seven-file analysis, server validation, and matching JavaScript/WebAssembly build pass. All eight curriculum assets and Dictionary 214 byte-match source; private archives are excluded. Hosting `0575c693e9d77bce` from `cda198e` released at `2026-11-30T01:59:13.127Z`; all 26 public artifact checks across both domains and live review pass. Walk Advanced, read-only Horse browsing with difficulty retained, Extended Walk help, Stable Care Intermediate, Clipping guidance, and Scratches → Pastern Dermatitis lookup are verified. No progress/verification writes, Functions/rules/custom-claim changes, or push occurred. Revision 13, Dictionary 188/version 10, and Hosting `c8fc9731e0f1af67` remain backed up, including `pre-batch-06-20261129`. See `docs/PROJECT_STATE.md` for checksum, sources, combined/individual evidence, and rollback details. Driving, Haunches-Out classification, and Rollback remain deferred.

**Batch 07 is published, deployed, and verified with owner authorization.** Curriculum/content tests `498daad`, search UI `e3f8393`, and Dictionary `029255f` retain **33 families, 118 skill IDs, and 84 legacy mappings**, with **242 standards** after four version-1 additions: Rider/Horse Mounted Leg Yield Introductory and Turn on the Haunches Advanced. All 238 previous standards/versions and earlier guide exercises/fields remain intact; 114 earlier records are deep-identical, with families/mappings unchanged. Walk Pirouette is the collected-walk Advanced extension within Turn on the Haunches, not a separate skill; Canter Pirouette remains separate. Active `rev_000015` is completed/immutable, publication idle, draft cleared, and all 151 canonical source/export objects deeply match. Checksum is `34d2807f03dd7b8963580b49262c4a3ebfa29c8c35fa3cd008005074bdce2ef4`. Dictionary is **235 meanings/catalogue version 12**: 21 created, 0 updated, all 214 earlier complete production documents exact including timestamps/media/attributions. The 21 public projections retain 12 manual-only flags, expose no private fields, and have valid links; the unchanged archive remains private/draft. Verification passes 17 domain tests, one all-118/all-242 guide smoke, 24 V2 widget tests, and 64 Dictionary tests across 11 files, with clean curriculum/guide, UI, and six-file Dictionary analysis and server validation. Search family headers show an accent Category eyebrow and accessible label, preserving canonical names/filtering/progress/navigation. The JS/WASM build passes; all eight curriculum assets and seed 235 byte-match source, with private archives and Driving proposal excluded. Hosting `8f1d53009473a949` released at `2026-11-30T03:47:48.501Z`; all 26 public artifact checks across both domains and desktop/390×844 live review pass. Distinct search contexts, Leg Yield walk-only Introductory, Advanced Turn on the Haunches, Walk Pirouette help, and Horse counterpart Advanced/read-only recording controls are verified. Revision 14, Dictionary 214/version 11, and client `0575c693e9d77bce` in verified clone `pre-batch-07-20261129` are saved for rollback. No progress/verification writes, Functions/rules/custom-claim changes, or push occurred. See `docs/PROJECT_STATE.md` and `build/release/batch_07_release.json` for combined/individual evidence and rollback details.

**Batch 08 local preparation—not published or deployed:** Baseline source `15e4295` is now the reported published Driving curriculum at **39 families/134 skills/273 standards/84 mappings** (`rev_000016`). Three new records add five standards: Equine Senses & Perception and Equine Sleep & Rest each at Introductory/Intermediate, and Disease Prevention Planning at Intermediate. Rider/Horse Mounted Sidepass, Rider Half-Halt, and Rider Trailer Loading each gain version-1 Introductory, for **three new records/nine standards** and full source totals **39/137/282/84**. Seven records are affected; 130 prior records, all 273 earlier standards/versions, all 39 families, and prior fields/exercises are preserved. Each modified guide receives one appended exercise within the three-exercise limit. Driving's 16 records and nine private Dictionary definitions are untouched; public seed remains 235. Batch 08 has 15 private Dictionary meanings, eight manual-only; all 15 drafts and public seed 235 pass server validation. All 30 core, seven practical, four knowledge, six Dictionary, 38 navigation regressions (27 V2 view/11 browse-return), and four-file Node checks pass. All five changed Dart test files analyze clean, and the local JS/WASM build passes. All ten curriculum assets, public seed 235, and four approved Antigravity SVGs match the local bundle; private archives/proposal are excluded. Evidence is saved at `build/curriculum/batch_08_verification.json`. The regenerated `build/curriculum/batch_08_import.json` includes active Driving and targets **39/137/282/84** against revision 16. The former filtered **33/121/251/84** bundle is archived as `batch_08_pre_driving_review_only.json` and **must not be published over revision 16**, where it could remove Driving. Main import checksum is `e656b5a2ef8282c541d2d14b150c0adebdb05dda2f2daf340cb2a8a0413981b7`; root owns final verification and any release action. This work changes no production data.

**Batch 09 local follow-on:** The owner accepted Sidepass, Leg Yield, and Half-Pass as distinct skills based on movement path and alignment; see Curriculum Guide Case Study C. One Advanced version-1 level extends the existing Rider Riding with Others skill to planning, briefing, and leading a small prepared group in a familiar controlled setting, with appropriate adult support. One third exercise and two aliases are appended; all 282 prior standards/versions, earlier exercises/fields, 39 families, 84 mappings, Driving, and 136 other skill records are preserved. Combined local source is **39/137/283/84**. Ten private Dictionary drafts, five manual-only, pass server validation alongside unchanged public seed 235. All 22 core checks, six Dictionary tests, three-file analysis, curriculum/export checks, and the initial content-only JS/WASM build pass. Import checksum is `b9386b74448e29e4a3b7c18817c41f913f0cc2f6a3e00f938a6f895ab00a7562`; it retains Driving and pending Batch 08 additions. Antigravity's supplied read-only audit supports the core design and identifies focused navigation/Category-label follow-ups fixed locally and verified; no audit live query or production release is claimed. No production writes or push.

**Current Driving status: published/deployed per Antigravity's user-supplied release report.** `build/release/driving_release.json` records source `15e4295`, active **`rev_000016` / 39 families / 134 skills / 273 standards / 84 mappings**, checksum `9cdbcd5bc631fc073180a3cba6d8b60553b9759fe0bd1c89c27981f26ffeb78b`, completed/immutable status, idle publication, and cleared draft. Six families, 16 records, and 31 standards were added without modifying earlier curriculum records/standards. Dictionary remains **235/catalogue 12**; the nine Driving definitions remain private/unpublished. Hosting is **`8557b88809fb0b89`**, released **`2026-11-30T05:19:32.027Z`**. The report records deployment of the six affected curriculum/suggestion Functions and 38 public artifact checks, with rollback channel `pre-driving-20261129` preserving `8f1d53009473a949`. Independent read-only evidence `build/curriculum/batch_08_live_baseline.json` confirms active revision 16 matches `15e4295` at **39/134/273/84**. Hosted fallback instead has **134 skills/277 standards**: Rider Mounted has new Introductory Half-Halt and Sidepass, Horse Mounted new Introductory Sidepass, and Rider In-Hand new Introductory Trailer Loading. These three files differ; seven others match. The four levels are not active curriculum standards, and normal operation uses the active revision. This concrete discrepancy remains outstanding; the full hosted/source asset-match claim is not supported. Independent Rider/Horse grading, unchanged In-Hand Ground Driving, singles/pairs/teams as evidence scope, and the owner-approved Antigravity artwork remain the design decisions. Older installed binaries map Driving to Other and still require refresh/update; new source cannot retrofit them. Production actions were performed by Antigravity, not this documentation pass; no push is recorded. Batch 07 remains historical, and Batch 08 remains local. Haunches-Out and Rollback remain deferred.

**Navigation fix `e725301` (included in reported source `15e4295`):** 11 regression tests and clean analysis verify same-Subject Related Skills in both areas, My Skills using the actual profile, a clear Back to Rider action, and app/system Back restoring the origin and difficulty level. This changes no skill metadata or progress; current hosted behavior is not rechecked by this documentation pass.

The current prepared review/release prompt is `docs/ANTIGRAVITY_REVIEW_AND_RELEASE_BATCH_08_09.md`. It includes Batch 08/09, the audit fixes, and the 34 pending Dictionary meanings (review candidate 269, source/public seed still 235). Use the commit containing that prompt and the final checks in `docs/PROJECT_STATE.md`; Antigravity owns review, corrections, publication, and deployment under the standing owner-authorized workflow.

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

Use the [eight shared UI guiding principles](docs/UI_GUIDING_PRINCIPLES.md)
when designing, implementing, and reviewing a screen.

The application uses a dark teal visual identity, coral accents, gradient surfaces, and frosted-glass dialogs.

The overall design should feel polished, welcoming, and uncluttered.

Driving imagery uses the existing monochrome silhouette style with a harnessed
horse and carriage. Use the shared Driving artwork across category cards,
families, profile skill rows, and Resource icons.

The owner approved Antigravity's replacement artwork and wants future artwork
tasks sent there. Prepare an Antigravity handoff prompt for new or replacement
artwork, then integrate its approved assets. Do not create substitute artwork
unless the owner explicitly changes this preference.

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

Production publication and deployment must stay within the owner-authorized
scope. The Antigravity workflow above supplies that authorization for its
prepared handoff; it does not require the owner to confirm the same release
again. It does not authorize unrelated production data changes or changes to
custom claims.

## General Development Principle

Prioritize delivering a working, maintainable application over endlessly refining implementation details.

Make thoughtful improvements, test them, commit completed work locally, and move forward.

## Equestrian Dictionary

Follow docs/EQUESTRIAN_DICTIONARY_GUIDING_PRINCIPLES.md for Dictionary implementation and editorial work. Published meanings have stable IDs and slugs. Keep submissions, drafts, contributor identities, and review history private. Public recognition requires explicit consent.
