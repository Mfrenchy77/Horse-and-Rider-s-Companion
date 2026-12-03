# Project State

Batch 12 everyday horse care Dictionary entries (`codex/batch-12` **`c872b2e`** / **`e894dc2`**, refined & promoted **`2ae8803`**) and the redesigned Guest Home (`1097e2e`, `802b56a`, personal Option 3 copy **`f65557c`**) are reviewed, published additively, and deployed to Firebase Hosting on `horse-and-riders-compani-d2bd4` from clean worktree **`2ae8803`**. Eight approved Dictionary meanings (**Breakaway Link**, **Manger**, **Waterer**, **Horse Blanket**, **Palpation** contextual; **Bit**, **Soundness (Horse)**, **Pawing** manual lookup) published additively into **`DictionaryEntries`** (**296 published meanings / catalogue version 41**, all **288** baseline documents exact; editorial notes remain private in `curriculum/dictionary/batch_12_drafts.json`). Matching Hosting **`6bdff87023ad9731`** (`2026-12-03T02:47:02.226Z`) passes **64/64** exact SHA-256 live artifact and HTTP `200` SSR route checks across both domains; active curriculum **`rev_000020`** (**39 families, 142 skills, 291 standards, 84 legacy mappings**), Cloud Functions, rules, and custom claims remain unchanged. Interactive Chrome DevTools verification could not run because `/home/matteo/.config/google-chrome/DevToolsActivePort` was unavailable.

## Current production release — Batch 12 & Guest Home

- Target: `horse-and-riders-compani-d2bd4`;
  [horseandriderscompanion.com](https://horseandriderscompanion.com) and
  [horse-and-riders-compani-d2bd4.web.app](https://horse-and-riders-compani-d2bd4.web.app).
- Authority & release evidence: `build/release/batch_12_release.json`, built from **`2ae8803`** (including Guest Home **`1097e2e`**, **`802b56a`**, **`f65557c`**, and merged Batch 12 **`c872b2e`** / **`e894dc2`**).
- Verification:
  - `node --test functions/test/dictionary.test.js`: **13/13 passed**.
  - `node tool/validate_curriculum_v2.js`: **39 families / 142 skills / 291 standards / 84 legacy mappings**, `823.5 KB`, **0** errors.
  - `flutter analyze --no-pub lib/MainPages/Profiles/Guest/guest_profile.dart test/widget/guest_welcome_test.dart test/domain/curriculum_batch11_practical_test.dart test/dictionary/`: `No issues found!`.
  - `flutter test --no-pub` across **13** targeted Guest Home, curriculum, and Dictionary suites (including `dictionary_batch_12_test.dart`): **87/87 passed**.
- Dictionary publication (additive): **296 published meanings / catalogue version 41** (`8` created: `breakaway-link`, `manger`, `waterer`, `horse-blanket`, `palpation` contextual; `bit`, `equine-soundness`, `pawing` manual lookup; `0` updated; **288** baseline entries verified exact; `functions/dictionary_seed.json` SHA-256 `2dcd2ef24f39c55000c29fe912f6a02a1034f01978a46c2be341b053ffcdaf97`).
- Unchanged curriculum baseline: **`rev_000020`** (`39/142/291/84`, `publicationState: "idle"`, checksum `69231456c6326636ff3dc5163024412a28815633f3c2b6f6ac350339c4c72f26`).
- Hosting: **`6bdff87023ad9731`**, released **`2026-12-03T02:47:02.226Z`** from clean worktree `2ae8803` (`firebase deploy --only hosting`). **64/64** live checks pass across both domains (`10` curriculum JSONs, `296` Dictionary seed, `4` Driving SVGs, `6` core web files, private `batch_12_drafts.json` absent, and `10` HTTP `200` SSR routes per domain: `/Guest`, `/SkillTree`, and all 8 `/Dictionary/<slug>` entries). Interactive Chrome browser rendering was blocked by missing `/home/matteo/.config/google-chrome/DevToolsActivePort`.
- Rollback: Hosting channel **`pre-batch-12-20261202`** preserves **`bdcc7d8f4f0214fc`**; Dictionary backup saved at `build/release/batch_12_dictionary_before.json`.
- Cloud Functions, Firestore rules, custom claims, user progress/verifications untouched; no GitHub push performed.

## Prior production release — Batch 11

- Target: `horse-and-riders-compani-d2bd4`;
  [horseandriderscompanion.com](https://horseandriderscompanion.com) and
  [horse-and-riders-compani-d2bd4.web.app](https://horse-and-riders-compani-d2bd4.web.app).
- Authority & release evidence: `build/release/batch_11_release.json`, recorded from `ff4189e` (`codex/batch-11`), handoff `be343a2`, and Dictionary promotion commit **`ac39c0b`**.
- Verification:
  - `node tool/validate_curriculum_v2.js`: **39 families / 142 skills / 291 standards / 84 legacy mappings**, `823.5 KB`, **0** errors.
  - `node --test functions/test/{dictionary,curriculum_validator,curriculum_revisions,curriculum_drafts,export_curriculum_v2,suggestions}.test.js`: **49/49 passed**.
  - `flutter analyze --no-pub test/domain/curriculum_batch11_practical_test.dart test/domain/curriculum_v2_validation_test.dart test/domain/driving_curriculum_content_test.dart test/widget/develop_this_skill_section_test.dart test/dictionary/`: `No issues found!`.
  - `flutter test --no-pub` across **15** curriculum, Driving, widget, and Dictionary suites: **111/111 passed** (3 older archive tests — `dictionary_batch_01_drafts_test.dart`, `dictionary_batch_06_drafts_test.dart`, `dictionary_batch_07_drafts_test.dart` — had pre-existing quote mismatches on `main` `d98f216`).
- Curriculum publication: **`rev_000020`** (`39/142/291/84`, `completed`, `immutable: true`, `publicationState: "idle"`, `draftCleared: true`, checksum `69231456c6326636ff3dc5163024412a28815633f3c2b6f6ac350339c4c72f26`), published through `chunked-v1` (4 private parts `<= 256 KiB` each), matching `SkillTreeCurriculumPublic/active` and compatibility collections.
- Dictionary publication (additive): **288 published meanings / catalogue version 40** (`5` created: `rollback`, `driving-turnout`, `footing`, `reins` contextual, `stride`; `0` updated; **283** baseline entries exact; `functions/dictionary_seed.json` SHA-256 `35d390a32cf62b132391224adf7b00112073dc12fd3b79fa37fb6744219b08b5`).
- Hosting: **`bdcc7d8f4f0214fc`**, released **`2026-12-01T03:41:16.145Z`** from clean worktree `ac39c0b` (`firebase deploy --only hosting`). **44/44** exact SHA-256 artifact parity checks pass across both domains (`10` curriculum JSONs, `288` Dictionary seed, `4` Driving SVGs, `6` core web files, and private `batch_11_drafts.json` absent); **6/6** HTTP `200` SSR route checks pass (`/SkillTree`, `/Dictionary/{rollback,driving-turnout,footing,reins,stride}`). Interactive Chrome browser rendering was blocked by missing `/home/matteo/.config/google-chrome/DevToolsActivePort`.
- Rollback: Hosting channel **`pre-batch-11-20261130`** preserves **`0bc17ba20c7f90d9`**; previous active revision **`rev_000019`** (`39/137/286/84`, checksum `dd2979cb6f8e553b5d4d66072a828bc597ff0bd4b0da8a80be6531abc99ad48a`) and backups (`build/release/batch_11_curriculum_before/`, `build/release/batch_11_dictionary_before.json`).
- Functions, Firestore rules, custom claims, user progress/verifications untouched; no GitHub push performed.

## Prior chunked curriculum drafts release

Chunked curriculum draft storage (`codex/chunked-curriculum-drafts` **`ab0f88a`**
and **`6e3dbc9`**) was reviewed, verified, and deployed to `horse-and-riders-compani-d2bd4`
from clean worktree **`6e3dbc9`**. Five scoped Cloud Functions
(`fetchSkillTreeCurriculumDraft`, `saveSkillTreeCurriculumDraft`,
`discardSkillTreeCurriculumDraft`, `publishSkillTreeCurriculumDraft`, and
`rollbackSkillTreeCurriculumRevision`) deployed first (`us-central1`,
`CURRICULUM_PUBLISHING_ENABLED=true` preserved), followed by matching Hosting
**`0bc17ba20c7f90d9`** (`2026-12-01T03:03:36.321Z`). Validated drafts up to **4 MiB**
now save atomically in private `SkillTreeCurriculumDrafts/default/Chunks` parts
(<= 256 KiB per part) behind strict verified-admin checks while preserving legacy
inline draft reads and blocking stale clients from overwriting/discarding/publishing
chunked drafts. Unauthenticated `fetchSkillTreeCurriculumDraft` returns HTTP `401`
(`UNAUTHENTICATED`). Active curriculum **`rev_000019`** (**39 families, 137 skills,
286 standards, 84 legacy mappings**) and Dictionary (**283 meanings / catalogue
version 39**) remain unchanged, and **42/42** exact artifact checks pass across
both domains. Prior Skill Tree landing, Scope Follow-Up, Dictionary wording, and
Batch history are retained below.

## Antigravity review and release handoff

The owner selected the standing workflow on November 29, 2026: **Codex prepares,
tests, reviews, and commits locally; Antigravity assesses the prepared work,
fixes scoped findings, publishes reviewed content, and deploys the matching
Firebase app.** That handoff carries the owner's release authorization without
another routine confirmation. GitHub pushes remain separately authorized.

The reviewed [chunked curriculum drafts update](ANTIGRAVITY_REVIEW_CHUNKED_CURRICULUM_DRAFTS.md)
(`ab0f88a`, handoff `6e3dbc9`) is now deployed (5 scoped Functions + Hosting
`0bc17ba20c7f90d9`). Administrators should refresh the app before working on a
chunked draft. Curriculum batches, Dictionary writes, Firestore rules, and custom
claims remain on hold / unchanged.

The ready-to-copy instructions are in
[Antigravity review and release — Batch 08/09](ANTIGRAVITY_REVIEW_AND_RELEASE_BATCH_08_09.md).
They include Batch 08 `6d94c32`, Batch 09 `8dfc6e6`, and the later audit-fix
commit containing the handoff. Use that committed source plus reviewed fixes
in a clean checkout/worktree. Do not deploy a cached build from a changing
shared working tree.

The local audit corrections cover desktop Horse-browse Back, repeated grid →
My Skills → Explore Back, stale My Skills return state after Category/search
changes, Category/level labels on profile chips/suggestions/rows, cross-Category
Related Skill labels, and precise Resource Driving context/filter order.
On-foot drawn-vehicle work remains Driving; unhitched Ground Driving and
ordinary non-equestrian phrases remain protected. Approved artwork is retained.

Verification passes **29 V2 view, 16 browse-return, 13 profile, and 25 Resource/
Category tests** (83 app checks), plus the 28 Batch 09 content/Dictionary checks.
All ten changed app/test files analyze clean. Mobile dark and desktop light
profile captures were inspected under `build/ui_review/audit_profile_categories/`.
The final local JS/WASM build passes. All ten curriculum assets, public seed
235, and four approved SVGs match source; private archives and the review
candidate are excluded. Final evidence is saved at
`build/curriculum/audit_followup_verification.json`.

The separate, non-bundled Dictionary review candidate is
`build/curriculum/dictionary_review_candidate_08_09.json`: **269 entries**,
including **34 new public-whitelist projections** (Driving 9/Batch 08 15/Batch 09
10), **19 new manual-only meanings**, and all **235 previous source objects
exact**. All 269 server validations and skill/meaning links pass; the summary
records input hashes and publisher caveats. New private editorial fields are
excluded; historical starter metadata on earlier source objects is preserved.
The source/bundled public seed stayed 235 in `2d31a81` pending Antigravity's
editorial review; Antigravity subsequently completed that review, promoted the
269-entry candidate into `functions/dictionary_seed.json` and updated tests in
`affeac5`, published **`rev_000017`** (**39/137/283/84**) and Dictionary **269 /
version 13**, and deployed Hosting **`41fd141492871e50`** from clean worktree
`affeac5` without pushing to GitHub.

## Prior chunked curriculum drafts release details

- Target: `horse-and-riders-compani-d2bd4`;
  [horseandriderscompanion.com](https://horseandriderscompanion.com) and
  [horse-and-riders-compani-d2bd4.web.app](https://horse-and-riders-compani-d2bd4.web.app).
- Authority & release evidence: `build/release/chunked_drafts_release.json`,
  recorded from local source commits **`ab0f88a`** (`codex/chunked-curriculum-drafts`)
  and **`6e3dbc9`** (handoff) on top of `8f83230`. Zero changes to `curriculum/`,
  `functions/dictionary_seed.json`, or `firebase/firestore.rules`.
- Verification:
  - `npm --prefix functions run lint`: passed (`eslint .`).
  - `node --test functions/test/{curriculum_drafts,curriculum_revisions,curriculum_validator,export_curriculum_v2}.test.js`: **30/30 passed**.
  - `node tool/validate_curriculum_v2.js`: **39 families / 137 skills / 286 standards / 84 legacy mappings**, `800.3 KB`, `0` errors.
  - `flutter analyze --no-pub` across all **6** changed Dart files: `No issues found!`.
  - `flutter test --no-pub` across all **5** draft/import/validator suites (`curriculum_import_validator_test`, `skill_tree_draft_cloud_store_test`, `skill_tree_curriculum_draft_test`, `skill_tree_curriculum_import_test`, `skill_tree_curriculum_revisions_test`): **27/27 passed**.
  - Local Auth & Firestore emulator workflow (`firebase emulators:exec --only firestore,auth --project demo-hrc-chunked-drafts 'node functions/test/curriculum_revisions_emulator.js'`): passed (current `819,542`-byte draft saved/reloaded in **4 chunks**, larger valid `1,348,679`-byte draft in **7 chunks**, Unicode surrogate preservation, private chunk read/write denial, legacy inline read + stale-client rejection, publish/resume/rollback, and progress/verification preservation).
- Scoped Cloud Functions deployed (`us-central1`, prior to Hosting):
  `fetchSkillTreeCurriculumDraft` (created), `saveSkillTreeCurriculumDraft`,
  `discardSkillTreeCurriculumDraft`, `publishSkillTreeCurriculumDraft`, and
  `rollbackSkillTreeCurriculumRevision` (`CURRICULUM_PUBLISHING_ENABLED=true`
  verified preserved post-deploy; unauthenticated POST to
  `fetchSkillTreeCurriculumDraft` returns HTTP `401` `UNAUTHENTICATED`).
- Hosting: **`0bc17ba20c7f90d9`**, released **`2026-12-01T03:03:36.321Z`**
  from clean worktree `6e3dbc9`. **42/42** exact build-to-live artifact parity
  checks pass across both live domains (`10` curriculum JSONs, `283` Dictionary
  seed, `4` Driving SVGs, and `6` web bundle files; private drafts and
  `docs/review/` excluded).
- Unchanged production content (verified pre- and post-deploy read-only): active
  curriculum **`rev_000019`** (**39 families / 137 skills / 286 standards / 84
  legacy mappings**, `completed`, `immutable: true`, `publicationState: "idle"`,
  `draftCleared: true`, checksum
  `dd2979cb6f8e553b5d4d66072a828bc597ff0bd4b0da8a80be6531abc99ad48a`); Dictionary
  **283 published meanings / catalogue version 39**; Firestore rules, custom
  claims, Rider/Horse progress, and verifications untouched.
- Rollback: Hosting channel **`pre-chunked-drafts-20261130`** preserves
  **`fdd2fb72bbfd9541`**; previous Functions source is commit **`8f83230`**
  (pre/post snapshots at `build/release/chunked_drafts_functions_before.json` and
  `chunked_drafts_functions_after.json`). Before reverting draft Functions,
  check for and back up any saved chunked draft via `fetchSkillTreeCurriculumDraft`.
- Live browser check (read-only Guest on `/SkillTree`): `"Where would you like to start?"` loads cleanly with **0** console errors.
- No GitHub push was performed.

## Prior Skill Tree landing release

- Target: `horse-and-riders-compani-d2bd4`;
  [horseandriderscompanion.com](https://horseandriderscompanion.com) and
  [horse-and-riders-compani-d2bd4.web.app](https://horse-and-riders-compani-d2bd4.web.app).
- Authority & release evidence:
  `build/release/skill_tree_landing_release.json` and
  `build/release/skill_tree_landing_toggle_release.json`, recorded from local
  source commits `737befc` (`codex/skill-tree-landing`), `48caf2a` (handoff),
  `21e224c` (review fixes synchronizing `suggestionRealmField`
  `initialValue`/`setState` and using `kOrderedDifficultyLevels.indexOf(highest)`
  in `_nextStep`), and **`2e9be76`** (tapping the active category banner
  deselects back to the overview and `_showAllCategories()` clears `?skillId=`
  back to `/SkillTree`).
- Verification: `flutter analyze --no-pub` passed across all modified Dart files
  (`No issues found!`); all **13** focused Flutter suites passed
  **117/117** checks (the separate legacy Phase 2C offline-fallback test expecting
  33/118 remains outside this release scope).
- Unchanged production content (verified pre- and post-deploy read-only): active
  curriculum **`rev_000019`** (**39 families / 137 skills / 286 standards / 84
  legacy mappings**, `completed`, `immutable: true`, `publicationState: "idle"`,
  `draftCleared: true`, checksum
  `dd2979cb6f8e553b5d4d66072a828bc597ff0bd4b0da8a80be6531abc99ad48a`); Dictionary
  **283 published meanings / catalogue version 39**.
- Hosting: **`fdd2fb72bbfd9541`**, released **`2026-11-30T20:43:21.662Z`**
  from clean worktree `2e9be76` (Hosting-only deploy). **42/42** exact
  build-to-live byte/hash artifact checks pass across both live domains (`10`
  curriculum JSONs, `283` Dictionary seed, `4` Driving SVGs, and `6` web bundle
  artifacts; private drafts and `docs/review/` remain excluded).
- Functions, Firestore rules, and custom claims: unchanged / not deployed in
  this Hosting-only release.
- Rollback: Hosting channel **`pre-skill-tree-toggle-20261130`** preserves
  **`e7a002d34114fa4d`**, and **`pre-skill-tree-landing-20261130`** preserves
  **`9251ed98c152ad31`**; active curriculum and Dictionary did not change.
- Live verification (read-only signed-out Guest browsing across desktop `1280×800`
  and mobile `390×844`): **0** console errors; verified `/SkillTree` opens with
  5 deselected Rider category tiles, search directly below, and `"Where would
  you like to start?"` (`Health Monitoring · Introductory`); verified clicking
  `Husbandry` opens its families and clicking the selected `Husbandry` banner
  again toggles cleanly back to `"Where would you like to start?"`; verified
  tapping the active `Mounted` banner on
  `/SkillTree?skillId=rider.mounted.trot&level=Intermediate` toggles back to
  `"Where would you like to start?"` and updates the URL to `/SkillTree`; also
  verified `"Already experienced"` + `"Show another"` cycling, opening `Health
  Monitoring Introductory`, `"All categories"` return, cross-category search
  `"Trot"` + `"Clear search"`, empty search suggestion sign-in modal, Horse
  deep-link read-only notice + `"Back to Rider skills"`, and `390×844` mobile
  layout.
- No GitHub push was performed.

## Prior Skill Tree scope follow-up release

- Target: `horse-and-riders-compani-d2bd4`;
  [horseandriderscompanion.com](https://horseandriderscompanion.com) and
  [horse-and-riders-compani-d2bd4.web.app](https://horse-and-riders-compani-d2bd4.web.app).
- Authority & release evidence: `build/release/scope_followup_release.json`,
  recorded from local source commits `20b67ca` (`codex/skill-tree-scope-followup`)
  and **`e400fc3`** (review test coverage for Horse-context empty-search
  suggestions and skill-level suggestion category defaults).
- Curriculum: active **`rev_000019`** (**39 families / 137 skills / 286
  standards / 84 legacy mappings**, `completed`, `immutable: true`,
  `publicationState: "idle"`, `draftCleared: true`, checksum
  `dd2979cb6f8e553b5d4d66072a828bc597ff0bd4b0da8a80be6531abc99ad48a`).
  Updates 1 family (`rider.theory.behavior`) and 7 skills with 6 revised
  standards (`rider.in_hand.trailer_loading` Intermediate `v2 -> v3`,
  `horse.in_hand.trailer_loading` Intermediate `v2 -> v3`, `rider.mounted.trot`
  Intermediate `v3 -> v4` and Advanced `v2 -> v3`, `horse.mounted.canter`
  Intermediate `v2 -> v3`, `horse.mounted.shoulder_in` Advanced `v2 -> v3`),
  plus two Advanced Longeing exercises (`rider.in_hand.longeing` and
  `horse.in_hand.longeing`); all 9 exported `curriculum/v2/*.json` files
  deep-match source.
- Dictionary: unchanged at **283 published meanings / catalogue version 39**.
- Hosting: **`9251ed98c152ad31`**, released **`2026-11-30T14:08:49.071Z`**
  from clean worktree `e400fc3`. **38/38** public byte/hash artifact checks pass
  across both live domains (`283` Dictionary seed, `137`/`286` curriculum
  assets, `4` Driving SVGs; private drafts and `docs/review/` artifacts
  excluded).
- Functions, Firestore rules, and custom claims: unchanged / not deployed in
  this Hosting-only release.
- Rollback: prior curriculum **`rev_000018`** (checksum
  `8fa9f5cff6df6abfa57d2beb9c42652b8122220a39962981ec93b9b257c73276`) exported to
  `build/release/scope_followup_curriculum_before`; Hosting channel
  **`pre-scope-followup-20261130`** preserves **`1ad199b9995aeae3`**.
- Live verification (read-only signed-out Guest browsing across desktop `1280×800`
  and mobile `390×844`): **0** console errors; verified
  `rider.in_hand.trailer_loading&level=Intermediate`, empty search `'Unlisted arena term'` -> `'Suggest a name or example'` -> `'Sign In Required'` modal,
  matching search `'Trot'` (`14 skills`, no empty-search suggestion CTA),
  `horse.in_hand.trailer_loading&level=Intermediate` (`Browsing Horse Skills`, read-only controls),
  `rider.mounted.trot&level=Intermediate`, `horse.mounted.shoulder_in&level=Advanced`,
  `rider.in_hand.longeing&level=Advanced` (`Choose, Observe, and Adapt a Short Longeing Session`),
  and `horse.in_hand.longeing&level=Advanced` (`Soft Responses Through Small Stride and Track Changes`, plus `390×844` mobile layout).
- No GitHub push was performed.

## Prior Dictionary wording revision release

- Target: `horse-and-riders-compani-d2bd4`;
  [horseandriderscompanion.com](https://horseandriderscompanion.com) and
  [horse-and-riders-compani-d2bd4.web.app](https://horse-and-riders-compani-d2bd4.web.app).
- Authority & release evidence: `build/release/dictionary_wording_release.json`,
  recorded from local source commits `6518fc0` (`codex/dictionary-example-copy`)
  and **`c0da56f`** (25-entry seed update, `AGENTS.md` plain-language role
  guideline, and aligned Dictionary tests).
- Dictionary: **283 published meanings / catalogue version 39**. All **25**
  proposed entries (**23** `examples` and **3** `explanation` updates) published
  via the versioned `editDictionary` Admin workflow to **`revision: 2`** with
  matching private `DictionaryDrafts/<id>` and `Revisions/2` history. All **258**
  unrevised entries match `build/release/dictionary_wording_before.json` with
  exact hash parity
  `4019f34ee3e42f739b5d7e5468eadd1c8c152c6ace77832a845cd78d279765f0`; **0**
  `"learner"` occurrences remain across all 283 entries.
- Curriculum: unchanged at active **`rev_000018`** (**39 families / 137 skills /
  286 standards / 84 legacy mappings**, checksum
  `8fa9f5cff6df6abfa57d2beb9c42652b8122220a39962981ec93b9b257c73276`).
- Hosting: **`1ad199b9995aeae3`**, released **`2026-11-30T06:58:29.131Z`**
  from clean worktree `c0da56f`. **38/38** public byte/hash artifact checks pass
  across both live domains (`283` Dictionary seed, `137`/`286` curriculum
  assets, `4` Driving SVGs; private drafts and `docs/review/` artifacts
  excluded).
- Functions, Firestore rules, and custom claims: unchanged / not deployed in
  this Hosting-only release.
- Rollback: prior Dictionary **283 / catalogue version 14** backed up at
  `build/release/dictionary_wording_before.json`; Hosting channel
  **`pre-dict-wording-20261130`** preserves **`43ef62c5fe3e9d56`**; active
  curriculum remains **`rev_000018`**.
- Live verification (read-only signed-out Guest browsing across desktop `1280×800`
  and mobile `390×844`): **0** console errors; verified `/Dictionary/body-clipping`,
  `/Dictionary/depth-perception`, `/Dictionary/hoof-nippers`,
  `/Dictionary/veterinary-triage`, `/Dictionary/stimulus-learning`,
  `/Dictionary/rider-pelvis`, and `/Dictionary/training-periodization`, plus
  mobile `/Dictionary/body-clipping` layout.
- No GitHub push was performed.

## Prior Batch 10 production release

- Target & evidence: `build/release/batch_10_release.json`, local commit **`88b2b07`**.
- Curriculum: active **`rev_000018`**, **39 families / 137 skills / 286
  standards / 84 legacy mappings**, checksum
  `8fa9f5cff6df6abfa57d2beb9c42652b8122220a39962981ec93b9b257c73276`.
- Dictionary: **283 published meanings / catalogue version 14** (**14** created,
  **0** updated, **269** baseline preserved).
- Hosting: **`43ef62c5fe3e9d56`**, released **`2026-11-30T06:46:46.308Z`**.
- Rollback archive: **`rev_000017`** at `build/release/batch_10_curriculum_before`,
  Dictionary **269 / version 13** at `build/release/batch_10_dictionary_before.json`,
  Hosting channel **`pre-batch-10-20261130`** (`41fd141492871e50`).

## Prior Batch 08/09 production release

- Authority & release evidence: `build/release/batch_08_09_release.json`,
  recorded from local source commits `6d94c32` (Batch 08), `8dfc6e6` (Batch 09),
  `2d31a81` (audit fixes & handoff), and **`affeac5`** (Dictionary promotion &
  publication-aware test alignment).
- Curriculum: active **`rev_000017`**, **39 families / 137 skills / 283
  standards / 84 legacy mappings**, checksum
  `b9386b74448e29e4a3b7c18817c41f913f0cc2f6a3e00f938a6f895ab00a7562`.
- Dictionary: **269 published meanings / catalogue version 13** (**34** created:
  9 Driving + 15 Batch 08 + 10 Batch 09; **0** updated; **235** preserved).
- Hosting: **`41fd141492871e50`**, released **`2026-11-30T06:19:15.717Z`**.
- Rollback archive: **`rev_000016`** at
  `build/release/batch_08_09_curriculum_before`, Dictionary **235 / version 12**
  at `build/release/batch_08_09_dictionary_before.json`, Hosting channel
  **`pre-batch-08-09-20261130`** (`8557b88809fb0b89`).

## Batch 09 local follow-on

**Status: local preparation; no publication or deployment.** This follows the
Batch 08 snapshot at `6d94c32`. The owner confirmed keeping Sidepass, Leg Yield,
and Half-Pass as distinct skills, with their path and alignment differences
recorded in [Curriculum Guide, Case Study C](SKILL_TREE_CURRICULUM_GUIDE.md#case-study-c-why-sidepass-leg-yield-and-half-pass-remain-separate).
The owner supplied Antigravity's read-only audit of the Driving/navigation
commits. It supports the curriculum and subject boundaries and identifies
focused navigation/Category-label follow-ups now fixed locally, as recorded in
the handoff above. Its
106 Flutter and 40 Node passes are reported audit results; it performed no live
Firebase query. The report's 282-standard count is its earlier snapshot, before
this follow-on's 283rd standard. The supplied report is retained at
`build/review/antigravity_driving_audit_2026_11_29.txt`.

The existing **Riding with Others** record gains **Advanced, version 1** for
planning, briefing, and leading a small prepared group in a familiar controlled
setting. Participation remains Introductory/Intermediate. Leadership adds
observing the whole group, clear signals, suitable adjustments, and safe pauses
or handovers, with appropriate adult support for children. This is one level
within the current Rider skill, with one appended guide exercise and two search
aliases; no Horse copy or new family is added. The
[BHS Riding Out syllabus](https://www.bhs.org.uk/bhs-professional-qualifications-and-careers/bhs-qualifications-and-stages/stage-2/stage-2-riding-out-syllabus/)
supports distinguishing group participation from leadership; this app standard
is independently written and does not reproduce its qualification requirements.

Combined local source is **39 families/137 skills/283 standards/84 mappings**.
All **282 prior standards/versions**, both earlier group-riding exercises, and
all other fields are preserved; **136 earlier skill records remain exact**.
Families, legacy mappings, Driving, public Dictionary seed 235, and earlier
Dictionary archives are unchanged. Ground Driving Introductory was considered
and excluded because its safe foundational work is already assessed at
Intermediate, with coached development represented by Learning. Ponying remains
a separate classification question, outside this follow-on.

The private archive `curriculum/dictionary/batch_09_drafts.json` contains ten
meanings: Bracing, Pivot, Bucking, Head-Shyness, Saddle Horn, Ribcage,
Biomechanics, Cross-Training, Feed Mash, and Overgrazing. Five are manual-only.
These fill vocabulary already used in earlier curriculum and do not depend on
the new leadership text. Server validation passes all ten drafts and public
seed 235. All 22 core checks (four leadership/nine global/nine guide, rendering
all 137 skills/all 283 levels) and six Dictionary checks pass; three-file
analysis and curriculum/export validation are clean. The initial content-only
JS/WASM build passes; the audit fixes and final client build are recorded in the
handoff above.
The full `build/curriculum/batch_09_import.json` preserves Driving and includes
Batch 08's pending additions, with checksum
`b9386b74448e29e4a3b7c18817c41f913f0cc2f6a3e00f938a6f895ab00a7562`.
Recheck the live baseline and align publication/assets at any later authorized
release. No production action or push is performed by this follow-on.

## Batch 08 local preparation

**Status: local snapshot at `6d94c32`; not published or deployed.** The baseline is local commit
`15e4295`, now reported published as **`rev_000016`** with Driving at **39
families/134 skills/273 standards/84 legacy mappings**. Batch 08 adds three records and nine standards in existing
non-Driving families, producing combined source totals of **39/137/282/84**.

| Record | Local addition | Coverage boundary |
|---|---|---|
| `rider.theory.senses_perception` — Equine Senses & Perception | Introductory + Intermediate | Understanding equine sensory experience and applying it to handling/training situations, rather than another practical movement or diagnostic checklist. |
| `rider.theory.sleep_rest` — Equine Sleep & Rest | Introductory + Intermediate | Understanding rest needs and evaluating an individual rest situation without diagnosing or prescribing treatment. |
| `rider.husbandry.disease_prevention_planning` — Disease Prevention Planning | Intermediate | Planning and reviewing coordinated disease-prevention arrangements, beyond noticing/reporting illness or carrying out routine cleaning. |
| `rider.mounted.sidepass`, `horse.mounted.sidepass` | Introductory | A recognizable whole-body sideways response followed by prompt release and forward recovery; developing coordination differs from reliable parallel travel in both directions at Intermediate. |
| `rider.mounted.half_halt` | Introductory | An initial momentary gather/release in straight walk while forward rhythm continues; Intermediate retains choosing/coordinating the request before figures and transitions. No Horse copy is added. |
| `rider.in_hand.trailer_loading` | Introductory | An experienced horse and familiar open parked trailer, with a competent helper responsible for complete vehicle checks and securing; the learner guides entry/pause/exit. This does not establish independent transport preparation. |

There are **seven affected records**: three additions and four additive
modifications. **130 earlier records remain exact**; all **273 earlier standard
objects/versions** and **39 families** are preserved. The four modified records
retain every earlier field and exercise; one focused Introductory exercise is
appended to each, reaching the three-exercise maximum. Active Driving's **16
records and nine private Dictionary drafts are untouched**. Public seed **235**
is unchanged. The Batch 08 archive contains **15 private meanings, eight manual-only**;
all 15 drafts and the unchanged public seed 235 pass server validation.

All **30 core checks pass**: nine global validation checks, four canonical
checks, eight Resource recommendation checks, and nine guide checks including
rendering **all 137 skills/all 282 levels**. The **seven practical, four knowledge,
and six Dictionary tests** pass, as do the four-file Node checks and server
validation of all 15 drafts/public seed 235. The local JavaScript/WebAssembly build passes and all five changed Dart test
files analyze clean. All 38 navigation regressions pass (27 V2 view and 11
browse-return). The local bundle matches all ten curriculum JSONs, the 235-entry
public Dictionary seed, and all four approved Antigravity SVGs. Private archives
and the Driving proposal are excluded. No UI code changed; this task performs
no Batch 08 publication or deployment.

### Full import required now that Driving is active

The regenerated **`build/curriculum/batch_08_import.json`** is compatible with
active revision 16 and contains **39 families/137 skills/282 standards/84
mappings**, retaining Driving. Checksum:
`e656b5a2ef8282c541d2d14b150c0adebdb05dda2f2daf340cb2a8a0413981b7`.
Final local verification is saved at
`build/curriculum/batch_08_verification.json`. Recheck the live baseline before
any later authorized publication.

The earlier filtered **33/121/251/84** bundle is archived at
`build/curriculum/batch_08_pre_driving_review_only.json`. It is **historical
review-only and must not be published over revision 16**, where it omits active
Driving. Root owns final verification and any release action.
Artwork review and server/older-client constraints remain with the Driving
release review. Batch 08 remains local, with production at **39/134/273/84,
Dictionary 235/version 12**.

## Driving release — reported by Antigravity

The owner approved Antigravity's replacement artwork in **`15e4295`**. Future
artwork work goes to Antigravity through a handoff prompt; Codex integrates
approved assets. The user-supplied release report now records this source as
published/deployed, superseding the prior local-only status. The original local
QA/build evidence at `build/curriculum/driving_verification.json` and
`build/ui_review/driving_icons/` remains a preparation snapshot, not proof of
current hosted asset alignment.

The first set adds **six families, 16 records (nine Rider/seven Horse), and 31
version-1 standards** to the revision-15 baseline, yielding **39/134/273/84**.
Rider-only Road Driving Judgment permits supervised simulated evidence. The
other 15 records offer Introductory/Intermediate. Independent profiles and
canonical names remain separate from configuration evidence. Ground Driving
stays In-Hand without an attached vehicle/load; drawing a vehicle/load belongs
to Driving even when the person is on foot. The nine Driving Dictionary meanings
remain private drafts, six manual-only, and public seed 235 is unchanged.

The report records active **`rev_000016`**, checksum
`9cdbcd5bc631fc073180a3cba6d8b60553b9759fe0bd1c89c27981f26ffeb78b`,
completed/immutable status, idle publication, cleared draft, six affected
Functions deployed, Hosting **`8557b88809fb0b89`** at
**`2026-11-30T05:19:32.027Z`**, and 38 public artifact checks. The saved rollback
channel is **`pre-driving-20261129`**, preserving **`8f1d53009473a949`**. The targeted
read found fallback **134/277** rather than active **134/273**, with four unpublished
Introductory levels in three hosted files; the other seven JSON files match.
The full hosted/source asset-match claim is not supported. See the outstanding
production discrepancy above and `build/curriculum/batch_08_live_baseline.json`.

Older clients map unknown Driving to **Other** and require web refresh or an
installed-client update. Deploying a new client cannot retrofit an old binary.
Future curriculum changes must retain active Driving and the compatible
client/Functions release boundary. This documentation pass performs no production
writes. Current local Batch 08 totals are **39/137/282/84**; there is no predefined
remaining batch count. The published Batch 07 record below is historical.

## Batch 07 release

**Status: published, deployed, and verified with explicit owner authorization.**
Sources are curriculum/content tests **`498daad`** (six files), independent
search UI **`e3f8393`**, and Dictionary public projections/tests **`029255f`**.
Published curriculum retains the same **33 families, 118 skill IDs, and 84 legacy
mappings**, adding four version-1 standards for **242 standards**:

| Existing records | Released addition | Boundary |
|---|---|---|
| `rider.mounted.leg_yield`, `horse.mounted.leg_yield` | Introductory | Simple forward-and-sideways steps at walk and a calm return to straight walking; trot is not required. Rider coordination and Horse response remain independently assessed. |
| `rider.mounted.turn_on_haunches`, `horse.mounted.turn_on_haunches` | Advanced | Walk Pirouette: collected four-beat walk through approach, turn, and exit, with active hind-foot stepping. This extends Turn on the Haunches rather than creating a new record; Canter Pirouette remains separate. |

All **238 earlier standard objects/versions and earlier guide exercises/fields
remain intact**, and **114 previous skill records are deep-identical**. No IDs,
families, or legacy mappings are added or renamed; family objects and mappings
are unchanged. Published canonical checksum:
`34d2807f03dd7b8963580b49262c4a3ebfa29c8c35fa3cd008005074bdce2ef4`.
SDK verification confirms active **`rev_000015`** is completed/immutable,
publication is idle, the draft is cleared, and all **151 canonical source
family/skill objects** deeply match a fresh production export.

Dictionary [Batch 07](../curriculum/dictionary/batch_07_drafts.json) remains an
unchanged archive of **21 private drafts, 12 manual-only**. Approved public-only
projections add **21 meanings** for **235 source meanings**, retaining all **214
prior source objects exactly**. Additive publication created 21, updated none,
and preserved all 214 earlier complete production documents, including
timestamps/media/attributions. SDK read-back verifies **235 meanings/version 12**;
the 21 public projections match source, preserve 12 manual-only flags, expose no
private fields, and have valid links to the active 118 skills.

Verification passes **17 domain tests**, **one guide widget smoke covering all
118 skills/all 242 levels**, and **64 Dictionary tests across 11 files**. Six
changed Dictionary test files analyze clean; server validation passes for all 21
archive drafts and 235 public entries. Search UI **`e3f8393`** passes **24 V2 widget
tests**, including 390-wide mobile and 1200-wide desktop layouts and selection
of the correct In-Hand/Mounted Haunches-In IDs/realms. Family search headers show
an accent Category eyebrow with an accessible Category label; canonical names,
filtering, progress, and navigation remain unchanged. The PNGs under
`build/ui_review/batch_07/` were inspected. Curriculum/guide analysis and the
two-file UI analysis are clean.

The JavaScript/WebAssembly release build passes. All **eight curriculum assets
and the 235-meaning public seed byte-match source**; private archives and the
Driving proposal are excluded. Preparation evidence is retained at
`build/curriculum/batch_07_import.json`,
`build/curriculum/batch_07_preservation.json`, and
`build/curriculum/batch_07_verification.json`.
These preparation-era records include the earlier seed-214/local checkpoint;
`build/release/batch_07_release.json` is authoritative for the completed release.

Hosting **`8f1d53009473a949`** released at **`2026-11-30T03:47:48.501Z`**.
All **26 public byte/hash checks across both domains** pass. Desktop and
**390×844** live review verifies distinct In-Hand/Mounted search labels and
same-name contexts; Mounted Leg Yield Introductory states walk only and “Trot is
not required.” Mounted Turn on the Haunches Advanced opens **Carry Collected
Walk Through a Shoulder Turn**, and its new Walk Pirouette definition opens.
The Horse counterpart retains Advanced, shows **Browsing Horse Skills**,
disables Learning and Proficient, and exposes no Log Practice. No learner
progress or verification was written.

The saved rollback baseline is curriculum **`rev_000014` / 118 skills / 238
standards** in `build/release/batch_07_curriculum_before/`, Dictionary
**214/version 11** in `build/release/batch_07_dictionary_before.json`, and client
**`0575c693e9d77bce`** in verified clone **`pre-batch-07-20261129`**. Combined and
individual release evidence is listed in the current checkpoint above. No
Functions/rules/custom-claim changes or push occurred.

### Driving placement and first local set

After feedback from driving friends, the owner approved **Driving as its own
Category under both Rider and Horse**. This supersedes the earlier category
question and “awaiting friends” statements preserved in historical records.
[The Driving map](DRIVING_CATEGORY_PROPOSAL.md) now has a local first set under
**Harness & Vehicle Preparation**, **Driving Control & Coordination**, and
**Terrain & Outings**, separately identified for each Subject. The 15 core
records and Rider-only Road Driving Judgment are authored locally with Category
support; they are not part of the published Batch 07 curriculum or deployed app.

Keep Rider/Horse assessments and progress independent. Equivalent movement names
remain canonical across Categories; Driver Position & Rein Handling is
Rider-only, and Horse cooperation is assessed separately from human equipment
checks. Existing In-Hand Ground Driving IDs, standards, and progress stay in
place, without an attached vehicle or load. Drawing a vehicle or load belongs
to Driving even when the person is on foot. Singles, pairs, and teams describe
the demonstrated configuration rather than difficulty; single-horse proficiency
does not establish team proficiency. Shared care and theory remain in Husbandry
and Theory & Knowledge. Haunches-Out classification and Rollback remain deferred.

There is **no predefined number of remaining batches**. Batch 08 is prepared
locally; current combined source is **39/137/282/84**. Driving is published in
revision 16 at **39/134/273/84**. Any later authorized release must preserve
Driving and align the published curriculum with its bundled fallback assets.

## Batch 06 release

**Status: published, deployed, and verified with explicit owner authorization.** Source commit **`cda198e`** contains the 15 task content/test files. Source and published curriculum contain **33 families, 118 skills, 238 standards, and 84 legacy mappings**. Five
new version-1 levels extend existing records. No skill IDs, display names,
families, or categories are added or renamed.

| Existing capability | Released addition | Coverage boundary |
|---|---|---|
| Rider/Horse Mounted Walk | Advanced on `rider.mounted.walk` and `horse.mounted.walk` | Collected and extended walk with four clear beats, distinct from Intermediate working/free walk. Rider coordination is assessed on a prepared horse; Horse balance and responsiveness use a capable rider. No fixed head shape, speed, or overtrack quota. |
| Rider/Horse In-Hand Shoulder-In | Advanced on `rider.in_hand.shoulder_in` and `horse.in_hand.shoulder_in` | Trot extends the unchanged Intermediate walk standard. Prepared partners, qualified specialist help, clear handler space, three-track alignment, and a willing straight/walk recovery take priority over angle or line length. |
| Stable Care | Intermediate on `rider.husbandry.stable_care` | Review and adapt housing, bedding, fresh air, water access, and daily routines to an individual horse and season, then check whether changes help. An actual or supplied case is valid. This goes beyond Introductory daily tasks while retaining Pasture, Preventive Care, and Emergency Preparedness boundaries. |
| Grooming | Clipping aliases and optional Intermediate teaching | Clipping remains within Grooming. Supplied examples are valid; actual clipping uses a prepared horse, experienced help, and a responsible adult for children. Pause, shorten, or skip for distress; leave ears and sensory whiskers unclipped. Existing assessment standards are unchanged. |
| Ethical Training Practices | Existing Advanced exercise enriched | Compare care/training advice, its support, uncertainty, and fit to the horse and situation; ask suitable experts and keep clear welfare stop rules. Existing assessment standards are unchanged. |

Preservation evidence confirms **111 of the 118 prior skill records are
deep-identical**, and **all 233 earlier level objects and standard versions remain
intact**. The seven changed records are the four Walk/Shoulder-In records above,
Stable Care, Grooming, and Ethical Training. The two In-Hand Shoulder-In summaries
now cover both gaits; Rider safety explicitly keeps Intermediate at walk and
requires specialist preparation for Advanced trot. To respect the maximum of
three guide exercises, only **Stable Care exercise 2 is replaced** with the
Intermediate review activity and **Ethics exercise 3 is enriched**. The other
existing exercises remain unchanged; low-dust cleaning, airflow, and water care
are retained in the Stable Care activity.

Published canonical checksum:
`83a456d64cbf0a1a0e9cd7b0f2d1c010af9aa95243614f5fd1e890f81802708c`.
The **17 focused domain checks pass**, and one highest-level guide widget smoke
renders all **118 skills**. All **59 Dictionary tests pass**; analysis of the two
curriculum/guide test files and five Dictionary files is clean. Server validation
passes for all **26 draft meanings and 214 public seed entries**. The matching
JavaScript/WebAssembly build passes: all eight curriculum assets and Dictionary
214 byte-match source, and private archives are excluded. Import and preservation evidence are retained
at `build/curriculum/batch_06_import.json` and
`build/curriculum/batch_06_preservation.json`. The private Dictionary archive retains **26
draft meanings** in
[Batch 06](../curriculum/dictionary/batch_06_drafts.json), eight manual-only, and a
public seed containing **214 meanings**. All 188 earlier source Dictionary
objects remain unchanged. Additive publication reported **26 created, 0 updated,
188 unchanged**. Production SDK verification confirms **214 meanings/catalogue
version 11**, all 188 old production documents exact including timestamps, media,
and attributions, and all 26 new public projections matching source. Eight new
manual-only flags are retained, no private fields are exposed, and all skill and
meaning links are valid. Private editorial sources remain outside public projections.

The curriculum Admin draft was saved/imported as **7 modified, 0 added,
0 removed, and 0 family changes**, then published through the normal versioned
workflow. SDK verification confirms active **`rev_000014`** is completed and
immutable, publication is idle, and the draft is cleared. All 151 canonical source
family/skill objects match a fresh production export.

The saved rollback baseline is the previous published curriculum
**`rev_000013`**, checksum
`140ccf6d392814eef86c1d6604038c7c88fb4eebc32282d2361fe3e9c4464887`,
exported to `build/release/batch_06_curriculum_before/`. Dictionary backup
`build/release/batch_06_dictionary_before.json` contains **188 meanings/version
10**. The verified Hosting clone **`pre-batch-06-20261129`** preserves the previous
client **`c8fc9731e0f1af67`**; channel evidence is retained at
`build/release/batch_06_hosting_channels_before.json`. Generated backups/evidence
remain outside Git. Hosting **`0575c693e9d77bce`** from `cda198e` released at
**`2026-11-30T01:59:13.127Z`**. All 26 public byte/hash comparisons across both
domains pass.

Live review confirms Rider Walk Advanced opens and its Horse counterpart retains
Advanced with **Browsing Horse Skills**, both progress checkboxes disabled, and
no Log Practice. Returning to Rider works. Extended Walk contextual help opens;
Stable Care Intermediate shows its new plan/scenario guidance; Clipping search
finds Grooming and its optional practice/adult-help text. Manual Scratches lookup
resolves Pastern Dermatitis and opens the correct full stable URL. No progress or
verification was recorded. No Functions/rules/custom-claim changes or push occurred.

Combined release evidence is retained at `build/release/batch_06_release.json`,
with individual curriculum, Dictionary, artifact, and Hosting evidence listed
in the current release checkpoint above.

Source rationale: [FEI walk explanations](https://www.fei.org/stories/lifestyle/horse-human/whats-difference-between-walks)
and the [FEI technical manual](https://inside.fei.org/sites/default/files/FEI%20Dressage%20Judging%20Manual%20-%20Effective%201%20January%202025.pdf)
distinguish collected and extended walk without imposing competition outline or
overtrack rules on these assessment standards. [FFE groundwork qualification material](https://metiers.ffe.com/wp-content/uploads/2019/03/REGLEMENT_BFE_ETP_NIV2.pdf)
includes optional shoulder-in at walk and trot, supporting the specialist
groundwork context; the app does not require a particular qualification or
equipment tradition. [Penn State stable ventilation](https://horses.extension.org/wp-content/uploads/2019/07/stable_ventilation.pdf)
supports fresh-air and moisture/dust management. [World Horse Welfare clipping
guidance](https://eu.worldhorsewelfare.org/advice/clipping-horses) and
[BHS preparation guidance](https://www.bhs.org.uk/media/gzdpv23w/ap-guidance-for-signing-skills-records-04-2023.pdf)
support appropriate preparation, equipment checks, experienced help, and stopping
before distress. [University of Minnesota winter care](https://extension.umn.edu/agriculture/animals-and-livestock/horse/caring-for-your-horse-in-the-winter)
supports individual coat/work/weather decisions and care after clipping.

Driving category placement, Haunches-Out skill classification, and the distinct
Rollback boundary remain deferred. This batch adds no separate Clipping or
Liberty skill and changes no Half-Pass identity or published assessment.

## Batch 05 release

**Status: published, deployed, and verified with explicit owner authorization.** Source and published curriculum contain
**33 families, 118 skills, 233 standards, and 84 legacy mappings**. Five new
records add Rider/Horse In-Hand Haunches-In and Half-Pass at Advanced and
`rider.husbandry.horse_introductions` (Managing Horse Introductions) at
Intermediate. Existing Feeding and both Jumping records gain Advanced rather
than duplicate skills, for eight additional standards overall. Only
`rider.husbandry.feeding_stable` has a family-description refinement.

The owner chose **Haunches-In** and **Haunches-Out** as the plain-language terms,
with **Travers** and **Renvers** as searchable AKAs shown separately from titles.
Four published display names change: `rider.mounted.travers`,
`horse.mounted.travers`, `rider.in_hand.travers`, and `horse.in_hand.travers`.
Their IDs, progress identity, and all 225 prior standards/versions stay unchanged.
This does not add a Haunches-Out skill or merge Half-Pass; classification review
is a separate, deferred decision.

The owner-specified reference for the teaching is toward the arena interior or
the centre of the specified circle for **in**, and away for **out**. State that
reference and the line of travel explicitly; distinguish it from the inside of
the horse's bend. Concise guide teaching explains the reference, while
Half-Pass prose describes a related form performed on a diagonal line without changing
published assessment identities.

Refreshed canonical validation reports zero errors at **654.7 KB**. Canonical
checksum: `140ccf6d392814eef86c1d6604038c7c88fb4eebc32282d2361fe3e9c4464887`.
Preservation proof confirms all 113 existing IDs and all 225 complete prior
standards/versions unchanged: **108 prior records are deep-identical**, three add
only Advanced and a third exercise, and the two existing Mounted `.travers`
records have only canonical-name, alias, and guide-prose edits. Legacy mappings
and archives 01–04 are byte-unchanged. The original 25 Batch 05
drafts are unchanged; exact usage evidence and the existing-meaning revision's
baseline hash checks pass.

All **31 unique focused checks** pass: 28 curriculum/naming/Dictionary checks and
three fallback/profile/all-118-guide rendering checks. Analysis of eight changed
test files is clean. The pre-publication WebAssembly/JavaScript build and asset
checks passed against curriculum and the then-current seed 161, with all private
drafts/proposal excluded. Updated preparation evidence is
retained at `build/curriculum/batch_05_review.json` and
`build/curriculum/batch_05_verification.json`. Public seed `7855e81` passes
**38 Dictionary Dart tests, 13 Node checks, and clean five-file analysis**. The
Horse-chip icon correction `b445ae5` passes **22 widget tests and clean two-file
analysis**. The final matching WebAssembly/JavaScript release build passes using
`flutter build web --release --wasm --no-pub --dart-define-from-file=web_build_config.json`.
All eight curriculum assets and public seed 188 byte-match source; private
archives/proposal are excluded. Source preparation is `05f3599`.

- In-Hand records assess bent haunch placement and bent diagonal travel from
  ground cues, independently from their Mounted equivalents. Rider standards
  use prepared horses; Horse standards use capable handlers. Walk is sufficient;
  safe spacing, clear exits, and freedom from forced crossing take priority over
  angles, distance, pace, or equipment style.
- Jumping Advanced adds stride/line preparation for related fences and a
  specialist-set combination beyond Intermediate's simple linked course. Rider
  planning and following balance remain separate from Horse footwork and
  responsiveness; no height, speed, or prescribed stride count is required.
- Managing Horse Introductions assesses a gradual, monitored plan with health
  clearance, experienced help, resource access, and safe alternatives; a supplied
  case is valid and no loose-horse mixing or entry into conflict is required.
  Feeding Advanced interprets supplied forage analyses and labels to review a
  professionally agreed ration and prepare monitoring/review questions, without
  prescribing supplements, treatment diets, or independently balanced rations.
- [Dictionary Batch 05](../curriculum/dictionary/batch_05_drafts.json) contains
  **27 new private draft meanings**, ten manual-only, including **Line of Travel**
  and **Haunches-Out**. The separate private
  [existing-meaning revision proposal](../curriculum/dictionary/batch_05_updates.json)
  renames the published `travers` meaning to Haunches-In while preserving its ID
  and slug. Draft references, aliases, usage, server validation, and revision
  baseline protection pass.
  Their approved public projections are published. The existing meaning update
  used Admin publication with expected-revision protection and private immutable
  `Revisions/2`; the 27 new meanings used default additive publication. SDK checks
  confirm **188 meanings/version 10**, with the other 160 prior documents exact,
  ten new manual-only flags retained, no new editorial/private fields exposed,
  and all new skill references valid. The archives remain private/draft; guide
  footers use published meanings only.
- No separate Clipping or Liberty records are selected: clipping belongs within
  Grooming, while liberty describes a working method/context. Driving, the
  Haunches-Out (AKA Renvers) skill classification,
  and Rollback remain deferred. The revision-12 rollback and backups are recorded
  above.
- Hosting `c8fc9731e0f1af67` from `b445ae5` released at
  `2026-11-30T01:28:56.059Z`. All 26 public byte/hash comparisons across both
  production domains pass; artifact evidence is retained at
  `build/release/batch_05_artifact_checks.json`.
- Live browser review passed: Travers search returns distinct Mounted and In-Hand
  Haunches-In results. New Rider In-Hand Advanced opens, and its Horse counterpart
  retains Advanced, shows **Browsing Horse Skills**, disables Learning/Proficient,
  and exposes no Log Practice. Contextual Line of Travel and Haunches-Out open the
  correct definitions; `/Dictionary/travers` shows canonical Haunches-In, Travers
  as a separate AKA, and the correct reference explanation. Feeding Advanced is
  visible after reload. No learner progress was written.
- The Horse-chip glyph correction has 22 passing widget tests, clean two-file
  analysis, code audit, and the matching build. The live account owns no horses,
  so this release record makes no claim of a live chip visual check. No Functions
  deployment, rules/custom-claim changes, or GitHub push were part of the release.

Batch 05 rollback baseline was curriculum `rev_000012`, checksum
`2e77f0a2406ccb0b83078a1c2311fb081211015e097118969bf791f974902a22`, and
Hosting `a26278617be73a75` in `pre-batch-05-20261129`. Its Dictionary backup is
`build/release/batch_05_dictionary_before.json` (161 entries/version 8), and its
curriculum backup is `build/release/batch_05_curriculum_before/` (113 records).

Combined verified release evidence is retained at
`build/release/batch_05_release.json`, alongside the individual artifact checks,
preparation evidence, and rollback backups recorded above. Generated evidence
and backups remain outside Git.

## Batch 04 release

**Status: published, deployed, and verified with explicit owner authorization.** Source and
published curriculum are **33 families, 113 skills, 225 standards, and 84 legacy
mappings**. Source skills are `8d31bfc`; the public Dictionary seed is `fc4ba5a`.
Its additive publisher reports **25 created, 0 updated, and 136 unchanged**,
confirmed by SDK at **161 meanings / catalogue version 8**.

| Capability | New records | Levels | Existing family |
|---|---|---|---|
| Pasture & Grazing Management | `rider.husbandry.pasture_grazing_management` | Intermediate | Husbandry → Feeding & Stable Management |
| Rider Readiness & Responsibility | `rider.theory.rider_readiness_responsibility` | Introductory | Theory & Knowledge → Rider Knowledge & Equipment |
| Riding with Others | `rider.mounted.riding_with_others` | Introductory, Intermediate | Mounted → Steering, Bend & Direction Changes |
| Piaffe | `rider.mounted.piaffe`, `horse.mounted.piaffe` | Advanced | Mounted → Gaits, Rhythm & Transitions |
| Passage | `rider.mounted.passage`, `horse.mounted.passage` | Advanced | Mounted → Gaits, Rhythm & Transitions |
| Sliding Stop | `rider.mounted.sliding_stop`, `horse.mounted.sliding_stop` | Advanced | Mounted → Gaits, Rhythm & Transitions |

- **Nine records / ten version-1 standards**, with five existing family-description
  clarifications. No family/category counts, existing IDs, or legacy mappings
  change. The automated preservation comparison confirms all 104 previous skill
  records are deep-identical, including standards and versions. The legacy
  mapping and draft archives 01–03 are unchanged. The public Dictionary seed
  preserves all 136 previous source entries and adds 25 public projections.
- Pasture assesses a whole land-use/recovery plan beyond Stable Care's daily
  hazards and Feeding's individual nutrition. A supplied site scenario is valid;
  no land ownership, universal acreage/height/timeline rule, chemical procedure,
  or independent veterinary nutrition decision is required. Readiness assesses
  human judgment, suitable protective kit, and adapted support choices rather
  than Mounting's horse/tack execution, fitness quotas, body size, or diagnosis.
- Riding with Others assesses actual human observation, communication, spacing,
  and coordinated riding beyond geometry. Introductory uses a quiet enclosure
  at walk; Intermediate adds planned passing, position/pace coordination, and
  decisions about optional gradual leaving/rejoining. Faster gaits, roads, a
  ride-leader role, and forced separation are not required. No duplicate Theory
  group record or automatic Horse counterpart was added; existing Horse responses
  can be assessed in group contexts without creating a context-only skill.
- Specialist records distinguish near-place diagonal Piaffe, forward suspended
  Passage, and hind-foot glide/front-leg stepping in Sliding Stop from ordinary
  shortened trot or halting. Rider standards use prepared horses; Horse standards
  use capable riders. Specialist support, brief efforts, recovery, and comfort
  boundaries apply without speed, distance, leg-height, or repetition quotas.
- Rollback remains deferred until its assessment boundary is distinguished from
  the compound of existing stopping, turning, and departure abilities. Driving
  category placement and the separate Renvers boundary remain deferred.
- [Dictionary Batch 04](../curriculum/dictionary/batch_04_drafts.json) contains
  **25 finalized private draft meanings**, **nine manual-only**, with draft schema
  and reference checks passed, including server validation of all 25. The
  approved public projections are published and SDK-verified at **161 meanings /
  catalogue version 8**. All 136 old documents are exact, including timestamps,
  media, and attributions. All 25 new projections match public source fields,
  preserve the nine manual-only flags, exclude private fields, and have valid
  references to the 113-skill curriculum. The archive remains private/draft. Guide footers use published slugs
  only. Canonical import checksum:
  `2e77f0a2406ccb0b83078a1c2311fb081211015e097118969bf791f974902a22`.
- All **26 unique focused curriculum/Dictionary checks** pass, including the
  three affected fallback/profile/all-113-guide rendering checks. The final three
  Dictionary tests passed again after the alias/wording refinement; this repeat
  does not increase the unique-test count. Focused Flutter analysis of all five
  changed test files reports no issues.
- Publication preparation also passed **41 Flutter Dictionary tests and 13 Node
  tests**, with five-file analysis clean, for the public seed from `fc4ba5a`.
- The release WebAssembly/JavaScript build passes. All eight bundled curriculum
  assets and the 161-meaning published Dictionary asset match source
  byte-for-byte; private Dictionary drafts are absent from public assets. The
  canonical checksum above was reconfirmed; it is not a raw-file SHA. Generated
  evidence is retained at `build/curriculum/batch_04_review.json` and
  `build/curriculum/batch_04_verification.json`. The normal Admin workflow
  published revision #12; SDK checks confirm completed/immutable status, idle
  publication state, cleared draft, and matching compatibility checksum. A fresh
  export of all 146 family/skill objects is deeply equal to source. Hosting
  `a26278617be73a75` from `fc4ba5a` released at `2026-11-29T23:57:47.277Z`;
  all 26 public artifact comparisons across both domains match the reviewed
  build. The revision-11/Hosting rollback and backups are recorded above.
- Live browser review on the custom domain passed new Rider Sliding Stop at
  Advanced, its contextual Dictionary popover, and the Horse counterpart with
  Advanced retained. Horse browsing showed **Browsing Horse Skills**, disabled
  Learning/Proficient, and exposed no Log Practice; returning to Rider restored
  the correct context. Pasture & Grazing Management opened in its family at
  Intermediate with the planning guide, and the screenshot was clear. Manual
  Dictionary Passage search opened the full entry and its canonical Rider
  Passage Advanced deep link. No learner progress was written.
- Generated release evidence is retained in `build/release/batch_04_release.json`,
  `batch_04_dictionary_verification.json`,
  `batch_04_hosting_verification.json`, and `batch_04_artifact_checks.json` under
  `build/release/`. These record publication, preservation, rollback, checks, and
  live review. No Functions deployment, rules or custom-claim changes, learner
  progress writes, or GitHub push were part of this release. Generated evidence
  and backups stay outside Git.

Sources: [UMN pasture management](https://extension.umn.edu/agriculture/animals-and-livestock/horse/managing-established-horse-pastures)
and [site planning](https://extension.umn.edu/agriculture/animals-and-livestock/horse/pasture-site-planning);
[BHS rider fitness](https://www.bhs.org.uk/go-riding-and-learn/stable-mates/rider-fitness/),
[helmet fit](https://www.bhs.org.uk/go-riding-and-learn/riding-out-hacking/what-to-wear/hats-and-helmets/),
[appropriate support/equipment](https://www.bhs.org.uk/media/sugngq1h/riding-centre-criteria-approved.pdf),
and [group-riding communication](https://www.bhs.org.uk/bhs-professional-qualifications-and-careers/bhs-qualifications-and-stages/stage-2/stage-2-riding-out-syllabus/);
[FEI advanced movement definitions](https://www.fei.org/node/36185) and
[NRHA 2026 maneuver definitions](https://nrha.com/wp-content/uploads/2026/05/2026-NRHA-Handbook.pdf).
Use definitions without importing competition quotas, regional land prescriptions,
or medical clearance requirements.

## Batch 03 release

**Status: published, deployed, and verified with explicit owner authorization.**
At this release, source and production curriculum were **33 families, 104 skills, 215 standards,
and 84 legacy mappings**. Dictionary is **136 published meanings / version 7**.

Pre-publication baseline was reconfirmed as `rev_000010` with checksum
`098abb51359e60947adb613c248460696949b706180bb52c81c9d6d9d7a8cea8`,
idle publication state, and no saved draft. The curriculum export is retained at
`/tmp/hrc-batch-03-release-baseline/`; Dictionary backup
`/tmp/hrc-batch-03-dictionary-before.json` contains 111 entries and catalogue
version 6. The Hosting baseline `d636297fdb34a803` was cloned successfully to
`pre-batch-03-20261129` and read back. Retained release backups are
`build/release/batch_03_curriculum_before/` and
`build/release/batch_03_dictionary_before.json`. Source skills: `b116faa`;
public Dictionary seed: `7c8fd11`.

| Capability | New records | Levels | Existing family |
|---|---|---|---|
| Spin | `rider.mounted.spin`, `horse.mounted.spin` | Advanced | Mounted → Pivots & Body Control |
| Canter Pirouette | `rider.mounted.canter_pirouette`, `horse.mounted.canter_pirouette` | Advanced | Mounted → Pivots & Body Control |
| Travel Preparation & Care | `rider.in_hand.travel_preparation_care` | Intermediate | In-Hand → Obstacles, Outings & Travel |
| Equine Anatomy & Conformation | `rider.theory.anatomy_conformation` | Introductory, Intermediate | Theory & Knowledge → Equine Biomechanics & Movement |
| Preventive Care Planning | `rider.husbandry.preventive_care_planning` | Intermediate | Husbandry → Health & First Aid |
| Emergency Preparedness | `rider.husbandry.emergency_preparedness` | Introductory, Intermediate | Husbandry → Safety & Handling |

- **Eight records / ten version-1 standards**, with separate Rider/Horse outcomes
  only where both subjects have a distinct capability. Six existing family
  descriptions are clarified; no family/category IDs, family counts, legacy
  mappings, Driving records, or existing assessment standards change. The scope
  retains all 96 previous skill records; an automated comparison against `7193572`
  confirmed they are identical, including standards, versions, links, and aliases.
  The legacy mapping file and earlier Dictionary draft archives are also
  unchanged. Dictionary publication preserved all 111 earlier documents in full.
- Spin assesses controlled crossing and a clear finish without fixing a hind hoof
  or imposing speed/rotation quotas. Canter Pirouette requires the forehand's
  larger arc around a smaller, actively stepping hindquarter area, collected
  canter, and clear entries/exits; an ordinary canter circle does not qualify.
  Neither specialist movement is compulsory for general horsemanship.
- Travel assesses journey care beyond loading, using parked transport and safe
  scenarios without requiring a road trip or vehicle operation. Anatomy connects
  structure to function and careful observation without diagnosing or scoring
  appearance. Preventive plans follow individual professional advice without
  fixed treatment calendars or doses. Emergency work uses safe assigned roles
  and pretend scenarios, never hazardous entry or technical rescue.
- Social behavior/daily needs, Rein Back, Simple Lead Changes, and emergency
  dismount/recovery were rejected as new records because current standards,
  components, aliases, or guides already cover them. See the
  [coverage review](SKILL_COVERAGE_REVIEW_2026_11_29.md#batch-03-coverage-and-release-snapshot)
  for the assessed boundaries.
- [Dictionary Batch 03](../curriculum/dictionary/batch_03_drafts.json) contains
  **25 private draft meanings**, including **13 with contextual matching disabled**.
  Their approved public projections were published additively: **25 created,
  0 updated, 111 unchanged**, verified by SDK at **136 meanings / version 7**.
  New documents contain public seed fields and server timestamps only; local
  editorial/private fields remain excluded. All 13 manual-only flags are retained.
  The archive stays private/draft and is not the public payload. New skill guide
  footers reference published meanings only.
- The shared validator reports zero errors and a **576.2 KB** payload. Canonical
  import bundle: `build/curriculum/batch_03_import.json` (generated, not committed),
  checksum `4efd3c517a995dedd693938e6dad3b512bfc3ca83d4ad88b047d72fe0bb8d47d`.
  Curriculum preparation passed **26 focused checks**; Dictionary publication
  preparation passed **41 Flutter Dictionary checks, 13 Node checks, and the
  isolated additive-publisher emulator**, with focused Dart analysis clean.
  Checks cover curriculum relationships,
  standards and legacy integrity, Dictionary draft privacy and lookup behavior,
  independent progress, offline fallback, and rendering all 104 guides.
  The final matching WebAssembly/JavaScript release build passed in **2.117 seconds**;
  all eight bundled curriculum assets and the 136-meaning public
  Dictionary asset match source, and the private Batch 03 archive is absent.
  Generated evidence is in `build/curriculum/batch_03_review.json` and
  `build/curriculum/batch_03_verification.json`. The normal Admin workflow
  published revision #11; SDK checks confirm completed/immutable status,
  idle publication state, cleared draft, and identical compatibility checksum.
  A fresh production export is deeply equal to source. Hosting `8ddcbb53ea1c9365`
  from `7c8fd11` released at `2026-11-29T22:35:02.508Z`; all 22 public artifact
  comparisons across both domains match the reviewed build.
- Live browser review after reloading the deployed client on the custom domain
  passed: Rider Canter Pirouette search opened the new Advanced Pivots & Body
  Control record, and its contextual popover showed the correct published
  definition, including the larger forehand arc, smaller hindquarter stepping
  area, and same canter lead. Following the Horse counterpart retained Advanced,
  showed **Browsing Horse Skills**, disabled Learning/Proficient, and exposed no
  Log Practice. Returning to Rider restored the Tester profile, Advanced, and
  normal Log Practice controls. Emergency Preparedness search opened the new
  Rider Husbandry → Safety & Handling record with Introductory/Intermediate and
  the safe **Say Your Role Before You Move** scenario. Live screenshots were
  inspected and clear; no assessment, known-term, or progress writes occurred.
- Combined evidence is retained at `build/release/batch_03_release.json`, including
  publication checks, backups, rollback references, 22 artifact comparisons, and
  live review. No Cloud Functions deployment, security-rule changes, or custom-claim
  changes were needed; no learner progress or verifications were written.
  Generated evidence and backups stay outside Git.

Authoring references for the new care/theory scope: [UMN anatomy](https://open.lib.umn.edu/largeanimalanatomy/chapter/distal-limb/),
[UGA conformation education](https://fieldreport.caes.uga.edu/publications/B1400/evaluating-horse-conformation/),
[AAEP vaccination principles](https://aaep.org/guidelines-resources/vaccination-guidelines/principles-of-vaccination/),
[AAEP parasite-control guidance](https://aaep.org/guidelines-resources/internal-parasite-control-guidelines/),
[UMN hoof care](https://extension.umn.edu/horse/caring-your-horses-hooves),
[BHS dental care](https://www.bhs.org.uk/horse-care-and-welfare/health-care-management/horse-health/teeth-and-equine-dentistry/),
and [UF/IFAS emergency planning](https://ask.ifas.ufl.edu/publication/VM252.pdf).
Mounted definitions use the [NRHA 2026 Handbook, pp. 146–147](https://nrha.com/wp-content/uploads/2026/05/2026-NRHA-Handbook.pdf),
[FEI 2025 Judging Manual, pp. 20–21](https://inside.fei.org/sites/default/files/FEI%20Dressage%20Judging%20Manual%20-%20Effective%201%20January%202025.pdf),
and [FEI's pirouette explanation](https://www.fei.org/node/36185), without importing
competition quotas. Travel boundaries use World Horse Welfare's
[fitness-to-travel guidance](https://int.worldhorsewelfare.org/advice/travelling-safely-is-your-horse-fit-to-travel)
and [journey-care planning](https://int.worldhorsewelfare.org/advice/travelling-your-horse-safely),
plus [BHS transport guidance](https://www.bhs.org.uk/go-riding-and-learn/riding-out-hacking/transporting-your-horse/).
Entry-specific Dictionary sources remain in the private draft archive.

## Larger curriculum and Dictionary batch release

**Status: published, deployed, and verified with explicit owner authorization.**
The owner requested larger coherent
batches across existing families and clearer definitions for horse terminology.
At this release, local and published curriculum inventory was **33 families, 96 skills, 205 standards,
and 84 legacy mappings**. Prior `rev_000009` was **33 / 88 / 195 / 84**.

| Capability | Independent new records | Available levels | Existing families |
|---|---|---|---|
| Half-Pass | `rider.mounted.half_pass`, `horse.mounted.half_pass` | Advanced | Mounted → Lateral Movements |
| Leg Yield | `rider.in_hand.leg_yield`, `horse.in_hand.leg_yield` | Introductory, Intermediate | In-Hand → Ground Control & Yielding |
| Shoulder-In | `rider.in_hand.shoulder_in`, `horse.in_hand.shoulder_in` | Intermediate | In-Hand → Ground Control & Yielding |
| Gallop | `rider.mounted.gallop`, `horse.mounted.gallop` | Advanced | Mounted → Gaits, Rhythm & Transitions |

- The batch adds **8 skill records and 10 standards at version 1**. Rider criteria
  assess human judgment, position, timing, and communication on prepared horses;
  Horse criteria assess the horse's movement and responses with capable partners.
  Ground work does not require trot; Half-Pass uses walk preparation and balanced
  trot without compulsory canter; Gallop assesses control and judgment without
  speed or distance quotas. Hand gallop is not treated as a universal Gallop alias.
- Exactly four existing family descriptions clarify the two In-Hand Ground Control
  & Yielding families and the two Mounted Gaits, Rhythm & Transitions families.
  All **88 pre-existing skill records are preserved**, including assessments,
  versions, aliases, links, and legacy mappings. No families, Driving records,
  category/schema changes, or Renvers records were added.
- Curriculum checksum:
  `098abb51359e60947adb613c248460696949b706180bb52c81c9d6d9d7a8cea8`.
- Import bundle: `build/curriculum/batch_02_import.json` (generated, not committed).
  The normal Admin Import → Save Draft → Publish workflow confirmed revision #10.
  SDK read-back verified completion, immutability, idle publication state, a cleared
  draft, and compatibility collections with the same canonical checksum. A fresh
  export matches all source records semantically; property ordering explains the
  byte-only export difference.
- The approved wording from [Dictionary batch 2](../curriculum/dictionary/batch_02_drafts.json)
  is now published through the existing additive publisher: **27 created, 0 updated,
  84 unchanged**. The seed from `c2c6ee9` contains **111 published meanings**.
  The 27 new public projections omit local editorial source/private fields; the
  original 84 seed objects retain their unchanged generic starter metadata. The
  27-entry archive retains `status: "draft"` and private editorial provenance; it
  is not the public payload. Existing meaning
  IDs/slugs and all 84 earlier public meanings remain unchanged. Skill guide footer
  links resolve to published meanings and all Dictionary skill associations resolve.
- SDK verification confirmed 111 published Dictionary meanings at catalogue
  version 6. All 27 new public documents contain only allowed public fields at
  revision 1; all 84 older documents are unchanged, including their timestamps,
  media, and attributions.
- Automatic contextual matching is disabled in six new meanings: Stifle, Frog (Hoof),
  Curb Bit, Suspension (Gait), Rack (Gait), and Fox Trot. Their ambiguous everyday
  or equipment/movement usage must not cause unsolicited inline highlighting.
- All **26 focused curriculum/Dictionary checks** passed, including the
  database-independence, offline-fallback, and all-96-guides rendering checks.
  The three Dictionary draft tests passed again after the final Hock/Stifle edits,
  and focused analysis of six files is clean. The web release build passed with
  WebAssembly and JavaScript output. All eight bundled curriculum JSON files
  match source byte-for-byte; private Dictionary drafts are absent from public
  assets. The final matching build passed in 59.2 seconds with the established
  production configuration, producing WebAssembly and JavaScript fallback.
  All eight curriculum assets and the 111-meaning Dictionary asset are byte-exact
  to source; the private draft archive is absent from public assets.
- Dictionary publication checks passed: 13 Node tests, focused Flutter Dictionary
  tests and analysis, and the isolated publisher emulator covering additive
  publication, complete existing-document preservation, backup, and restore.
- New owner decision: Horse skills are browsable from a Rider profile without a
  Horse recording target. The interface uses **Browsing Horse Skills**; recording
  stays disabled in that context. Horse progress may be recorded only from an
  explicit Horse profile with the appropriate permissions. Browsing or following
  a counterpart never implicitly assigns Horse progress to a Rider or selects a
  horse as a recording target. Commit `c831923` implements this behavior.
  All 22 V2 view tests passed, including phone/desktop browsing with and without a
  cached horse, direct links, Rider return, and explicit Horse-profile recording.
  Focused UI analysis is clean. The lead inspected both dark-theme preview
  captures; the notice is readable with no overflow. Captures use in-memory test
  data and are not evidence of a new production deployment.
- The release includes skills `487e1d8`, Rider-origin Horse browsing `c831923`,
  and public Dictionary seed `c2c6ee9`. Hosting `d636297fdb34a803` released at
  `2026-11-29T22:00:58.200Z`. Twenty HTTP byte/hash checks on both production
  domains verify bootstrap, JavaScript, WASM/module, the four changed skill assets,
  families, and Dictionary against the reviewed build. No Functions, rules, custom
  claims, progress, or verification writes were part of this release.
- Final live browser review after reloading the new client on the owner domain
  confirmed Appuyer search returns canonical Half-Pass at Advanced and its
  contextual popover opens the correct published definition. Rider Half-Pass →
  Horse Half-Pass retained Advanced and showed read-only Horse browsing.
  Horse Leg Yield search returned distinct In-Hand (Introductory/Intermediate)
  and Mounted (Intermediate) records. Selecting In-Hand Intermediate and following
  the Rider counterpart restored the original Rider context, retained Intermediate,
  and restored normal assessment controls and Log Practice. Following back to Horse
  retained Intermediate, showed the browsing notice, disabled Learning/Proficient,
  and exposed no Log Practice or verification action. Live screenshots were clear;
  no progress was recorded.
- Rollback baseline: curriculum `rev_000009` and Hosting `bbd56e801cd43c64`, with
  the client confirmed in `pre-batch-02-20261129`. Pre-publication Dictionary backup
  `build/release/batch_02_dictionary_before.json` contains 84 entries and manifest
  version 5, with its original retained at `/tmp/hrc-batch-02-dictionary-before.json`.
  The pre-publication curriculum export is retained in
  `build/release/batch_02_curriculum_before/`. Combined release evidence is in
  `build/release/batch_02_release.json`, including verification, twenty artifact
  hashes, rollback references, and live review. Keep these generated backups and
  evidence outside version control and use the established versioned curriculum
  workflow and release runbook for any authorized rollback.

Authoring references: [FEI movement geometry](https://inside.fei.org/system/files/FEI%20Dressage%20Judging%20Manual%20-%20Effective%201%20January%202024.pdf),
[FEI Half-Pass explanation](https://www.fei.org/stories/lifestyle/teach-me/perfect-half-pass-dressage),
[FEI in-hand lateral-work example](https://www.fei.org/node/35009), and
[University of Georgia gait distinctions](https://fieldreport.caes.uga.edu/publications/B1401/evaluating-common-equine-performance-classes/).
Use movement definitions without importing competition angles, equipment rules,
scoring, collection demands, or timed exercise prescriptions. Dictionary drafts
record entry-specific sources, including
[University of Minnesota limb anatomy](https://open.lib.umn.edu/largeanimalanatomy/chapter/distal-limb/),
[the current pelvic-limb source for Hock](https://pressbooks.umn.edu/largeanimalanatomy/chapter/pelvic-limb/),
[Oregon State tack education](https://extension.oregonstate.edu/sites/extd8/files/2023-07/pnw587-04.pdf),
[the equipment manufacturer's Sidepull explanation](https://incaequestrian.com/blogs/hub/sidepulls-explained),
[University of Florida gait genetics](https://ask.ifas.ufl.edu/publication/AN332), and
[University of Nebraska biosecurity](https://animalscience.unl.edu/biosecurity-horses/).
These references support the reviewed wording; future publications still require
owner authorization.

## Authority and settled decisions

- The owner's latest explicit decisions govern conflicting older examples. Read
  [AGENTS.md](../AGENTS.md) and the
  [Skill Tree Curriculum Guide](SKILL_TREE_CURRICULUM_GUIDE.md) before curriculum work.
- Preserve Subject → Category → Skill Family → Skill → Difficulty Level.
  `realm` is internal. Rider and Horse are independent learners; difficulty,
  self-assessment, and instructor verification remain separate.
- Browsing Horse skills from a Rider profile does not require a Horse recording
  target. Show **Browsing Horse Skills** and disable recording until an explicit
  Horse profile is the authorized progress target.
- Equivalent capabilities share canonical titles across existing contexts. Subject
  and Category appear separately. Complete previous titles and valid alternatives
  remain searchable through `aliases[]`. Equal names never imply equal identities.
- Naming-only changes preserve IDs, assessments, standard versions, legacy mappings,
  Resource associations, progress, and verifications. Do not invent counterparts.
- Apply Alias → Educational component → Variation/application → Difficulty level
  → New skill → Skill family before expanding curriculum. No compulsory paths,
  completion percentages, discipline assumptions, or single training doctrine.
- Dictionary `synonyms[]` and Skill Tree `aliases[]` remain separate. Preserve
  meaning IDs/slugs, private submissions/drafts/history, and recognition consent.
  See the [Dictionary principles](EQUESTRIAN_DICTIONARY_GUIDING_PRINCIPLES.md).
- The owner accepts reduced web background blur. Double-gradient polishing is deferred.
- Development pace (owner confirmed 2026-11-29): the app is not actively used.
  Move quickly through working increments, focused verification, and local
  commits; batch related curriculum and Dictionary additions coherently when the
  owner requests larger increments. Fix issues as they appear, continue routine
  local work autonomously, and avoid repeated audits or prolonged polishing before feedback.
- Communication preference (owner confirmed 2026-11-29): give brief updates after
  meaningful batches, explaining what changed, why it helps, and whether it is live
  or still local. Keep detailed release evidence in this record.

## Ownership and implementation

The owner explicitly transferred the naming task from Antigravity to Codex after
initial orientation. Codex owns the integrated local implementation. Two scoped
Codex subagents contributed documentation and Resource label changes; the lead
reviewed the integrated code and visual captures. No direct Antigravity session
channel is available; coordinate before any concurrent resumed editing.

- Branch: `main`; implementation commit: `d610f48`; pre-implementation baseline: `4ab9975`.
- 29 existing skill titles renamed. Includes Turn on the Forehand, Turn on the
  Haunches, Sidepass, Travers, Half-Halt, Leading, and Obstacles & Outings.
- All complete previous titles retained as aliases; no aliases removed. Every
  curriculum field other than `name` and `aliases` compared unchanged against both
  the Git baseline and the published curriculum, matching records by stable ID.
- Resource Selected/Recommended/Browse, preview, and clickable skill chips now
  share a two-line label: canonical title, then Subject · Category. Associated
  Skills uses readable Category labels; selection and navigation stay keyed by ID.
- Resource legacy name/alias fallback now requires matching Subject and Category.
  Explicit canonical/legacy ID mappings remain authoritative.
- Dictionary linked-skill labels show canonical titles and context before legacy
  labels; related-skill navigation in practical guidance also includes Category.
- Governing documents distinguish historical audit findings/inventories from current
  rules. Historical recommendations do not authorize new curriculum or standards.

## Canonical naming release history

- Local curriculum: **33 families, 84 skills, 187 standards, 84/84 legacy mappings**.
- Read-only pre-release export verified **rev_000005**, with the same counts
  and the previous checksum:
  `c5cbc979a56e4835e08a249911b6b35e06a0ed2c16760228df081443f03ca2b9`.
- Canonical naming published **rev_000006**, with the bundled checksum at that release:
  `e14916dc16064359eb3ab9e3453c93a5b8493d5e6302d3a62ea5eba058ee4d34`.
- Import bundle generated at `build/curriculum/skill_tree_v2_import.json`, not committed.
  Regenerate with `node tool/export_curriculum_v2.js --bundle --write`.
- [Publication review](CANONICAL_NAMING_PUBLICATION.md) lists all 29 renames,
  protected-field comparison, revision baseline, release notes, deployment evidence, and rollback references.
- The owner explicitly authorized publication and deployment. The existing verified
  administrator session used normal Import → Save Draft → Publish controls. Revision
  #6 is completed and immutable; compatibility collections match its checksum, the
  publication state is idle, and the draft is cleared.
- Hosting version `648c9883a6337856` deployed successfully. Six HTTP artifact checks
  match the build on both production domains; live alias search returns the canonical
  title with correct context. No Functions/rules/claims or profile-progress writes
  were part of this release. No GitHub push was performed.

Rollback references: curriculum `rev_000005`; Hosting `2cf8b53600518bb4`, also
preserved in channel `pre-canonical-naming-20261129`. Future publications still
require owner authorization. Use the versioned workflow, not the direct-upsert
publisher. Hosting alone does not publish curriculum. See
[administration Sections 13–14](ADMINISTRATION_ARCHITECTURE_PROPOSAL.md) and the
[release runbook](RELEASE_AND_ROLLBACK_RUNBOOK.md).

## Verification

- `node tool/validate_curriculum_v2.js`: no errors; all legacy mappings preserved.
- Focused tests cover canonical titles and previous-title search, independent
  identities, Category-safe legacy Resource lookup, recommendations, V2 navigation,
  progress/verification behavior, Resource associations, Quick Share, Edit Resource,
  and Dictionary linked-skill priority.
- Flutter analysis is clean; the release web build (WebAssembly and JavaScript fallback)
  passed using the established build configuration. Responsive Resource label previews were rendered and
  inspected in mobile/desktop, dark/light themes. PNGs are under
  `/tmp/hrc-canonical-naming/`, outside version control. Actual V2 detail screens
  were also rendered and inspected at 390×844 and 1200×900 for the Horse In-Hand
  Turn on the Forehand record, with its retained previous-title AKA visible.
- Quick Share tests scroll controls into view before tapping; canonical-name
  recommendation tests check Category and both learners instead of requiring an
  arbitrary Rider-first ranking.

## Environment and protected work

- Checkout: `/home/matteo/Pictures/Projects/Horse-and-Rider-s-Companion`.
- The pre-existing `.firebase/hosting.YnVpbGQvd2Vi.cache` modification was excluded
  from commits; the authorized deployment also updates this generated cache.
- Separate worktree `codex/personal-first-rebuild` at `efebfa1` was not changed;
  its current owner/activity is unverified.
- `AppTokens`, `AppGlassSurface`, and `AppGlassDialog` live in
  `lib/Theme/app_design_system.dart`; there is no `lib/Theme/app_tokens.dart`.
  `showAppGlassDialog` lives in `lib/Animations/app_dialog.dart`.
- Flutter bundles `curriculum/v2/` directly. Preserve shared Resource components,
  `SmartImage`'s external publisher HTML rendering, and the web glass treatment.
- `.firebaserc` targets `horse-and-riders-compani-d2bd4`. Owner's production domain:
  `https://horseandriderscompanion.com` (Firebase default domain also remains valid
  in configuration). Local Functions config enables Iframely with a 100-request
  monthly application budget; runtime configuration/usage was not queried.

## Follow-up work requested while the owner is away

The owner requested a review of missing skills and a UI review emphasizing a clear
main focus and plain, respectful vocabulary suitable for younger users without
simplifying away equestrian meaning. The owner subsequently approved the UI deployment and work on Contact/Connection
within the existing skills, then explicitly authorized publishing and deploying
the matching update. UI improvements and Contact teaching changes are **live**:

- [Skill coverage review](SKILL_COVERAGE_REVIEW_2026_11_29.md): Contact/Connection and
  disease-spread prevention were identified for clearer teaching/discovery within existing coverage;
  practical ambling gaits, jumping, and vehicle driving were identified as gaps.
  Ambling Gaits and Jumping were subsequently published in `rev_000009`; Driving
  placement remains open. The review itself changed no curriculum; the separate
  releases are recorded below.
- [UI readability review](UI_READABILITY_REVIEW_2026_11_29.md): Dictionary search
  comes first with optional category/alphabet browsing; Resource forms use plain
  labels; Skill Tree uses clear learning/progress headings and optional long alias
  lists. Canonical terms, all searchable aliases, progress, and verification remain.
- Focused tests passed for Dictionary search/filter/contributor flows, Resource
  share/edit/selection, and V2 alias reveal/reset/guidance/navigation. Mobile and
  desktop captures were inspected; local previews are under `/tmp/hrc-ui-readability/`
  and `/tmp/hrc-ui-wording/`. Whole-project Flutter analysis and the final local
  WebAssembly/JavaScript release build passed. The UI was then deployed as
  `54ecb304e4beadd8`; four HTTP artifact checks match the built client across both
  production domains, and live Dictionary lookup was verified. Rollback channel
  `pre-ui-readability-20261129` preserves `648c9883a6337856`.

The Contact/Connection teaching route is published as `rev_000007`, with no
new skills or assessment requirements. See [the update](CONTACT_CONNECTION_UPDATE.md)
for the four affected records, protected-field comparison, and publication bundle
(checksum `09dbcd1dee7fd3ee830451ca00d2e1cb0e89195d12e72fc4f2f389777fb76d56`).
All 187 assessment standards/versions, all IDs/names, and all Horse records are
unchanged. Search results add a small matching-component/alias explanation without
renaming the skill or changing search behavior. All 46 focused tests, whole-project
Flutter analysis, and the local WebAssembly/JavaScript build passed; the eight
bundled curriculum files match source.
Other capability expansions and further production publication require their own
review/authorization.

## Disease-prevention teaching update

The owner authorized strengthening the existing skills while awaiting feedback
from friends who drive, then explicitly authorized publication and deployment.
The update is live as `rev_000008` with matching app `7ad5c3c`. Two existing
Rider/Husbandry records changed:

- **Health Monitoring:** an Introductory “Keep germs from spreading: notice and
  report” component, a pretend group-outing scenario, and search aliases for
  biosecurity, preventing disease spread, and reporting illness.
- **Stable Care:** an Introductory “Keep germs from spreading: everyday hygiene”
  component, a pretend shared-equipment scenario, and aliases for biosecurity,
  preventing disease spread, equipment hygiene, and barn hygiene.
- The guides link to each other. Existing teaching, aliases, and links remain.
  Components explain biosecurity in plain language; handling concerns follows the
  established barn/veterinary plan. No isolation durations, disinfectant mixtures,
  treatment instructions, or new assessment requirements were added.
- Curriculum validation passed: **33 families, 84 skills, 187 standards, 84 legacy
  mappings**. Protected-field comparison against `95033ac` confirmed exactly two
  existing records changed, limited to aliases, additional educational components,
  scenarios, and guide links. All IDs/names, levels, assessment text/versions,
  safety notes, families, and Horse records remain unchanged.
- All **21 focused tests** passed, including three new cross-Category search and
  Rider/Horse separation tests. Flutter analysis of the new test is clean. No
  application Dart, Dictionary, backend, or permission changes were needed.
- The published import bundle is at
  `build/curriculum/disease_prevention_import.json`, checksum
  `8819404cf97b734e38a060a168efd97d3f37a17a805dc7ab06c4676f2d149e17`.
  Flutter bundles the source curriculum directly; all eight built curriculum
  assets byte-match the reviewed source and commit `7ad5c3c`.
- A fresh WebAssembly/JavaScript release build passed with the established
  production configuration. Import → Save Draft → Publish in the verified admin
  session showed exactly two modified skills and no additions, retirements,
  removals, or family changes. The preview's “standard” label includes the new
  educational components; assessment requirements and versions are unchanged.
- Read-only production checks confirmed active `rev_000008` is completed and
  immutable, its checksum and compatibility collections match the reviewed
  bundle, publication state is idle, and the draft is cleared.
- Hosting `8cbc233061cb75ae` released at `2026-11-29T21:13:41.468Z` to project
  `horse-and-riders-compani-d2bd4`. Six HTTP comparisons verified bootstrap,
  JavaScript, and the changed Husbandry asset against local build bytes on both
  production domains. Live browser review verified biosecurity discovery,
  both teaching sections/scenarios, and Health Monitoring → Stable Care navigation.
- Rollback: curriculum `rev_000007`, previous checksum
  `09dbcd1dee7fd3ee830451ca00d2e1cb0e89195d12e72fc4f2f389777fb76d56`;
  Hosting `5f8d82cc82dd49f1`, preserved in `pre-disease-prevention-20261129`.
  Follow the [release runbook](RELEASE_AND_ROLLBACK_RUNBOOK.md) and versioned
  curriculum workflow. Local release evidence is in
  `build/release/disease_prevention_release.json` (not committed). No Functions,
  rules, custom claims, progress, or verification writes were part of the release.

Editorial guidance checked on 2026-11-29:
[EDCC isolation and reporting](https://equinediseasecc.org/biosecurity/isolation),
[EDCC facility hygiene](https://www.equinediseasecc.org/biosecurity/facilities),
and [BHS disease prevention](https://www.bhs.org.uk/horse-care-and-welfare/health-care-management/horse-health/disease-prevention/).
The additions use general prevention principles and defer case-specific decisions
to the people responsible for care and their veterinarian.

## Deferred questions

- The owner authorized moving ahead with Ambling Gaits and Jumping locally, and
  confirmed **Mounted → Terrain & Obstacles → Jumping**, with jumping explicit
  in the family description. A sport's breadth alone does not require a family.
- Driving is now reported published/deployed by Antigravity as its own Category
  under both Subjects in revision 16. Batch 08 must retain its active records;
  the filtered revision-15 review is historical and cannot replace revision 16.
  Hosted fallback has 134 skills/277 standards, including four unpublished
  Introductory levels; active revision 16 remains 134/273. This mismatch is
  outstanding, with no corrective production action performed here.
- Contact/Connection has been reviewed through the classification rules; the
  existing-skill teaching route is published. No new Rider/Horse pair
  has been authored or published.
- Dictionary seed and verified live catalogue now have 111 published meanings;
  the implementation document's initial 11 is historical. Principles promise guest suggestions, but current
  UI/server require signed-in, verified-email contributors. Recover the prior
  decision before changing policy or behavior; unrelated to naming.
- Instagram reliability and Iframely retention clarification remain reported follow-ups.

## Mounted expansion release

The owner explicitly authorized publication and deployment of two capabilities
as four independent, canonically named records:

- **Ambling Gaits** (`rider.mounted.ambling_gaits`, `horse.mounted.ambling_gaits`)
  uses the existing Gaits, Rhythm & Transitions families. Introductory covers the
  applicable natural gait on simple lines and walk transitions; Intermediate
  adds broad curves and modest pace adjustment. Each horse's appropriate footfall
  pattern is assessed; no all-breed mastery, Trot prerequisite, fixed headset,
  collection, special shoeing, or action devices are required.
- **Jumping** (`rider.mounted.jumping`, `horse.mounted.jumping`) uses the existing
  Terrain & Obstacles families. Introductory covers an individual suitable
  schooling fence; Intermediate adds a short simple course and recovery between
  efforts. Assessment emphasizes coordination, following, confidence, and judgment
  rather than a height quota. Technical combinations and fixed cross-country
  fences require additional specialist preparation beyond this scope.
- Rider criteria evaluate the person's ability on a prepared horse; Horse criteria
  evaluate that horse's movement and responses with a capable rider. Each new
  skill has two levels at standard version 1, educational components, a concise
  practical guide, validated aliases, and optional relationships/Dictionary links.
- Exactly four existing family descriptions were clarified to include natural
  ambling gaits or jumping. All family IDs, names, categories, and ordering remain.
  All **84 pre-existing skill records** compare unchanged against `36c1cd1`,
  including standards, versions, links, aliases, and legacy mappings.
- Published totals: **33 families, 88 skills, 195 level standards, 84 legacy mappings**.
  Node validation passes. All **43 focused tests** passed for discovery, canonical
  identity, learner separation, progress/verification, draft/offline loading,
  navigation, and guide rendering. Analysis of the five new/updated test files is clean.
  The local WebAssembly/JavaScript release build passed, and all eight bundled
  curriculum assets byte-match source.
- Validated import bundle: `build/curriculum/mounted_expansion_import.json`,
  checksum `857f250ddac32dd1cec89ccfd3bb53f9dec3b10e7c9c1900cb181ede19df98dd`.
  Preservation evidence: `build/curriculum/mounted_expansion_review.json`.
  Generated artifacts are not committed.
- The normal Import → Save Draft → Publish workflow showed four additions, no
  modified/removed/retired skills, and four family-description changes. Read-only
  checks confirmed `rev_000009` is completed and immutable, compatibility
  collections match its checksum, publication state is idle, and the draft is cleared.
- Live checks exposed a pre-existing counterpart-link issue: only the V2 Subject
  changed, so AppCubit reset Horse navigation to Rider. Fix `de8bf7d` uses the
  existing context-sync path. All 19 V2 view tests passed, including mobile/desktop
  regressions for an absent Horse profile, retained difficulty, isolated progress,
  and disabled assessment; targeted analysis is clean.
- The corrected WebAssembly/JavaScript app build is Hosting `bbd56e801cd43c64`,
  released at `2026-11-29T21:41:29.731Z`. Fourteen HTTP checks verify bootstrap,
  JavaScript, WASM/module, and all three changed curriculum assets on both domains.
  Live review confirms Rider/Horse Jumping and Ambling Gaits, canonical titles,
  family placement, running-walk discovery, and the corrected counterpart link.
- Rollback: curriculum `rev_000008`, checksum
  `8819404cf97b734e38a060a168efd97d3f37a17a805dc7ab06c4676f2d149e17`;
  Hosting `8cbc233061cb75ae` in `pre-mounted-expansion-20261129`. Local release
  evidence is in `build/release/mounted_expansion_release.json`. No progress,
  verification, Functions, rules, or custom-claim writes were part of this release.

Editorial sources checked on 2026-11-29 include
[FEIF gait distinctions](https://www.feif.org/ride/),
[MFTHBA fox trot/running walk comparison](https://mfthba.com/education/fox-trot-or-running-walk/),
[TWHBEA natural gaits](https://twhbea.com/the-breed/gaits/),
[NAPHA breed overview](https://www.napha.net/about-the-peruvian-horse/),
and [FEIF welfare](https://www.feif.org/horse-welfare/).
Jumping scope uses [BHS coach guidance](https://www.bhs.org.uk/media/egufhctq/silver-about-the-rider-checklist-guidance-v2-08062020.pdf),
[USPC rider balance](https://blog.ponyclub.org/2022/09/09/developing-rider-position-through-pony-club-levels/),
[FEI following hands](https://www.fei.org/node/47234), and
[USHJA welfare and workload guidance](https://www.ushja.org/education/safe-sport-horse-welfare).
Their competition height/format requirements are not imported into these general standards.
