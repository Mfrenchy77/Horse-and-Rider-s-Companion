# Project State

Last verified: 2026-11-29. Ambling Gaits and Jumping are published as `rev_000009`
from curriculum commit `b2d7b70`. The matching app, including the counterpart
navigation fix `de8bf7d`, is deployed as Hosting `bbd56e801cd43c64`.
This includes the earlier canonical naming, UI readability, Contact/Connection,
and disease-prevention improvements.

## Current production release

- Production project: `horse-and-riders-compani-d2bd4`; app:
  [horseandriderscompanion.com](https://horseandriderscompanion.com).
- Curriculum: **33 families, 88 skills, 195 difficulty standards, 84 legacy mappings**.
  Active `rev_000009` checksum:
  `857f250ddac32dd1cec89ccfd3bb53f9dec3b10e7c9c1900cb181ede19df98dd`.
- The owner explicitly authorized publication and deployment. The normal Admin
  Draft workflow published revision #9; read-back confirmed it is completed and
  immutable, compatibility collections match its checksum, publication state is
  idle, and the saved draft is cleared.
- Hosting `bbd56e801cd43c64` released at `2026-11-29T21:41:29.731Z`. Fourteen HTTP
  artifact checks matched the reviewed build on both production domains. Live
  browser review verified both new skills for Rider and Horse, family placement,
  running-walk alias search, and counterpart navigation with difficulty retained.
- Current rollback: curriculum `rev_000008`; Hosting `8cbc233061cb75ae`, preserved
  in `pre-mounted-expansion-20261129`. See the Mounted release record below.
- The release preserves all pre-existing skill records, assessment requirements,
  progress, and verifications. No Functions, rules, or claims changed.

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
- Development pace (owner confirmed 2026-11-29): the app is not actively used.
  Move quickly through small working increments, focused verification, and local
  commits; fix issues as they appear. Continue routine local work autonomously
  and avoid repeated audits or prolonged polishing before feedback.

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
  practical ambling gaits, jumping, and vehicle driving have genuine gaps needing
  owner scope/meaning decisions. The review itself changed no curriculum; the
  separate Contact teaching release is recorded below.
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
- Driving category placement is open while the owner seeks feedback from friends
  who drive. No Driving records or category/schema changes are implemented.
- Contact/Connection has been reviewed through the classification rules; the
  existing-skill teaching route is published. No new Rider/Horse pair
  has been authored or published.
- Dictionary seed has 84 published meanings locally; the implementation document's
  initial 11 is historical. Principles promise guest suggestions, but current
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
