# Project State

Last verified: 2026-11-29. Canonical naming is implemented locally and prepared
for publication; production is unchanged.

## Authority and settled decisions

- The owner's latest explicit decisions govern conflicting older examples. Read
  [AGENTS.md](../AGENTS.md) and the
  [Skill Tree Curriculum Guide](SKILL_TREE_CURRICULUM_GUIDE.md) before curriculum work.
- Preserve Subject → Category → Skill Family → Skill → Difficulty Level.
  `realm` is internal. Rider and Horse are independent learners; difficulty,
  self-assessment, and instructor verification remain separate.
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

## Ownership and implementation

The owner explicitly transferred the naming task from Antigravity to Codex after
initial orientation. Codex owns the integrated local implementation. Two scoped
Codex subagents contributed documentation and Resource label changes; the lead
reviewed the integrated code and visual captures. No direct Antigravity session
channel is available; coordinate before any concurrent resumed editing.

- Branch: `main`; pre-implementation baseline: `4ab9975`.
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

## Verified curriculum and publication preparation

- Local curriculum: **33 families, 84 skills, 187 standards, 84/84 legacy mappings**.
- Read-only production export verified active **rev_000005**, with the same counts
  and the pre-change checksum:
  `c5cbc979a56e4835e08a249911b6b35e06a0ed2c16760228df081443f03ca2b9`.
- Prepared bundle checksum:
  `e14916dc16064359eb3ab9e3453c93a5b8493d5e6302d3a62ea5eba058ee4d34`.
- Import bundle generated at `build/curriculum/skill_tree_v2_import.json`, not committed.
  Regenerate with `node tool/export_curriculum_v2.js --bundle --write`.
- [Publication review](CANONICAL_NAMING_PUBLICATION.md) lists all 29 renames,
  protected-field comparison, revision baseline, release notes, and approval boundary.
- Production data was only read. No draft import, publication, deployment, claims
  changes, or GitHub push was performed. Hosting version `2cf8b53600518bb4` remains
  a historical report; live Hosting was not independently verified.

After owner authorization, recheck the live revision/checksum, import into Admin
Draft, save, review differences, and publish through the existing versioned
workflow. Do not use the direct-upsert `tool/publish_curriculum_v2.js`. Coordinate
the client release so identical titles have visible context; Hosting alone does
not publish curriculum. See [administration Sections 13–14](ADMINISTRATION_ARCHITECTURE_PROPOSAL.md)
and the [release runbook](RELEASE_AND_ROLLBACK_RUNBOOK.md).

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
- Existing `.firebase/hosting.YnVpbGQvd2Vi.cache` modification was left untouched.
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

## Deferred questions

- Evaluate Contact/Connection later through the classification rules; no new skill
  or Rider/Horse pair is authorized by this naming task.
- Dictionary seed has 84 published meanings locally; the implementation document's
  initial 11 is historical. Principles promise guest suggestions, but current
  UI/server require signed-in, verified-email contributors. Recover the prior
  decision before changing policy or behavior; unrelated to naming.
- Instagram reliability and Iframely retention clarification remain reported follow-ups.
