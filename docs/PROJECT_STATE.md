# Project State

Last verified: 2026-11-29. Contact/Connection is published as `rev_000007`; the
matching app is deployed as Hosting version `5f8d82cc82dd49f1` from `d9fcfaf`.
This includes the earlier canonical naming and UI readability improvements.
Disease-prevention teaching in Health Monitoring and Stable Care is implemented
locally; it has not been published or deployed.

## Current production release

- Production project: `horse-and-riders-compani-d2bd4`; app:
  [horseandriderscompanion.com](https://horseandriderscompanion.com).
- Curriculum: **33 families, 84 skills, 187 difficulty standards, 84 legacy mappings**.
  Active `rev_000007` checksum:
  `09dbcd1dee7fd3ee830451ca00d2e1cb0e89195d12e72fc4f2f389777fb76d56`.
- The owner explicitly authorized publication and deployment. The normal Admin
  Draft workflow published revision #7; read-back confirmed it is completed and
  immutable, compatibility collections match its checksum, publication state is
  idle, and the saved draft is cleared.
- Hosting `5f8d82cc82dd49f1` released at `2026-11-29T20:48:16.447Z`. Eight HTTP
  artifact checks matched the reviewed build on both production domains. Live
  browser review verified Contact search hints and the published explanation.
- Current rollback: curriculum `rev_000006`; Hosting `54ecb304e4beadd8`, preserved
  in `pre-contact-connection-20261129`. See [the release record](CONTACT_CONNECTION_UPDATE.md).
- The release preserves IDs, canonical titles, assessment requirements and versions,
  Horse records, progress, and verifications. No Functions, rules, or claims changed.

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
from friends who drive. Two existing Rider/Husbandry records changed:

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
- A validated import bundle is ready at
  `build/curriculum/disease_prevention_import.json`, checksum
  `8819404cf97b734e38a060a168efd97d3f37a17a805dc7ab06c4676f2d149e17`.
  Flutter bundles the source curriculum directly; no second asset copy was edited.
  No new release build, production draft import, publication, or deployment was
  performed for this local task. Production remains the last verified revision #7.

Editorial guidance checked on 2026-11-29:
[EDCC isolation and reporting](https://equinediseasecc.org/biosecurity/isolation),
[EDCC facility hygiene](https://www.equinediseasecc.org/biosecurity/facilities),
and [BHS disease prevention](https://www.bhs.org.uk/horse-care-and-welfare/health-care-management/horse-health/disease-prevention/).
The additions use general prevention principles and defer case-specific decisions
to the people responsible for care and their veterinarian.

## Deferred questions

- Driving category placement is open while the owner seeks feedback from friends
  who drive. Driving and Jumping have been discussed as families containing
  meaningful skills; no new records or category/schema changes are implemented.
- Contact/Connection has been reviewed through the classification rules; the
  existing-skill teaching route is published. No new Rider/Horse pair
  has been authored or published.
- Dictionary seed has 84 published meanings locally; the implementation document's
  initial 11 is historical. Principles promise guest suggestions, but current
  UI/server require signed-in, verified-email contributors. Recover the prior
  decision before changing policy or behavior; unrelated to naming.
- Instagram reliability and Iframely retention clarification remain reported follow-ups.
