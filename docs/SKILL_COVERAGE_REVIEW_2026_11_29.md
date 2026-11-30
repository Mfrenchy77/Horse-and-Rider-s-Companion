# Skill coverage review — 2026-11-29

**Earlier review outcomes:** Contact/Connection was published as `rev_000007` and disease-prevention teaching as `rev_000008`. Ambling Gaits and Jumping were published as `rev_000009`, with curriculum `b2d7b70` and matching app/navigation fix `de8bf7d`. Jumping belongs in the existing Terrain & Obstacles family. See [Project State](PROJECT_STATE.md#mounted-expansion-release) for the verified release and rollback record. Driving category placement awaits feedback from the owner's driving friends. This review itself changed no curriculum records or progress.

**Current production release:** Antigravity's user-supplied `build/release/driving_release.json` records active **`rev_000016` / 39 families / 134 skills / 273 standards / 84 mappings**, source `15e4295`, checksum `9cdbcd5bc631fc073180a3cba6d8b60553b9759fe0bd1c89c27981f26ffeb78b`, completed/immutable status, idle publication, and cleared draft. Dictionary remains **235/version 12**; nine Driving drafts remain unpublished. Hosting **`8557b88809fb0b89`** released at **`2026-11-30T05:19:32.027Z`**; six affected curriculum/suggestion Functions and 38 public checks are recorded. Rollback channel `pre-driving-20261129` preserves `8f1d53009473a949`. Independent read-only evidence `build/curriculum/batch_08_live_baseline.json` confirms active revision 16/checksum **39/134/273/84** matches `15e4295`. Hosted fallback instead contains **134 skills/277 standards**, with new Introductory Rider Mounted Sidepass/Half-Halt, Horse Mounted Sidepass, and Rider In-Hand Trailer Loading. These three JSON files differ; the other seven match. The four levels are not active curriculum standards; normal operation uses the active revision. The discrepancy is outstanding, so a full hosted/source asset-match claim is not supported. See [the reconciled production record](PROJECT_STATE.md#current-production-release). Batch 07 and earlier snapshots below remain historical.

## Batch 09 local follow-on

The owner confirmed that Sidepass, Leg Yield, and Half-Pass remain separate
skills. The movement-path and alignment rationale is recorded in
[Curriculum Guide, Case Study C](SKILL_TREE_CURRICULUM_GUIDE.md#case-study-c-why-sidepass-leg-yield-and-half-pass-remain-separate).
The owner has supplied Antigravity's read-only audit. It supports the curriculum
and subject separation and identifies focused client navigation/Category-label
follow-ups now fixed locally; it did not query live Firebase in that pass.

One distinct progression is added locally: **Riding with Others Advanced**,
covering planning, briefing, and leading a small prepared group while monitoring
all participants and adapting the plan in a familiar controlled setting.
Existing participation standards remain intact. One third guide exercise and
two leadership search aliases are appended; no new skill, Horse counterpart,
or family is created. All **282 earlier standards/versions**, **136 unchanged
earlier records**, families, mappings, Driving, and earlier Dictionary files are
preserved. Combined local inventory is **39/137/283/84**. Ground Driving entry
would repeat existing foundational assessment/coached Learning, so is excluded;
Ponying requires a separate family-boundary decision.

Ten private Dictionary drafts fill current vocabulary gaps: Bracing, Pivot,
Bucking, Head-Shyness, Saddle Horn, Ribcage, Biomechanics, Cross-Training, Feed
Mash, and Overgrazing. Five are manual-only; all ten drafts and public seed 235
pass server validation. All 22 core checks (leadership/global/all-137/all-283
guide rendering), six Dictionary tests, three-file analysis, and curriculum/export
validation pass. The initial content-only JS/WASM build passes; the final client
checks and release handoff are recorded in Project State. This follow-on is local only; the published
revision and hosted fallback discrepancy described above are unchanged.

## Batch 08 local coverage preparation

**Local only; not published/deployed.** From baseline `15e4295`, three new records
add five standards: Equine Senses & Perception and Equine Sleep & Rest at
Introductory/Intermediate, and Disease Prevention Planning at Intermediate.
Rider/Horse Mounted Sidepass, Rider Half-Halt, and Rider Trailer Loading each gain
Introductory, for **nine added standards across seven affected records**.

Combined source is **39 families/137 skills/282 standards/84 mappings**, including
active Driving. **130 earlier records, all 273 earlier standards/versions, all
39 families, and prior exercises/fields are preserved**. Sidepass entry assesses
the first recognizable whole-body sideways response and forward recovery;
Half-Halt entry isolates gather/release in straight walk; Trailer Loading entry
keeps complete vehicle checks and securing with a competent helper. Existing
Intermediate criteria are unchanged. Each modified guide receives one appended
exercise within the three-exercise maximum. No new Horse Half-Halt is added.

Active Driving's 16 records and nine private Dictionary meanings are untouched; public
seed 235 is unchanged. Batch 08 has **15 private Dictionary meanings, eight manual-only**. All **30
core checks** pass (nine global/four canonical/eight Resource/nine guide, including
all 137 skills/all 282 levels), along with seven practical, four knowledge, six
Dictionary, and four-file Node checks. Server validation passes for all 15 drafts
and public seed 235. The local JS/WASM build passes and all five changed Dart test files analyze clean. All 38 navigation regressions pass (27 V2 view/11 browse-return). The local bundle matches all ten curriculum JSONs, public seed 235, and four approved Antigravity SVGs; private archives/proposal are excluded. Final evidence is saved at `build/curriculum/batch_08_verification.json`. No UI code changed.

Driving is active in revision 16. The regenerated
`build/curriculum/batch_08_import.json` retains it and targets **39/137/282/84**,
checksum `e656b5a2ef8282c541d2d14b150c0adebdb05dda2f2daf340cb2a8a0413981b7`.
The filtered **33/121/251/84** bundle is archived as
`batch_08_pre_driving_review_only.json`: **historical review-only, never publish
over revision 16**. Root owns final verification and any release action. See
[the Batch 08 local record](PROJECT_STATE.md#batch-08-local-preparation).

**Current Driving status:** the Category and first set are reported published
and deployed by Antigravity from `15e4295`: **39/134/273/84**, Dictionary
235/version 12 unchanged, nine private Driving definitions unpublished, Hosting
`8557b88809fb0b89`, and six affected Functions deployed. This supersedes the
previous local-only status. The original local validation/build remains a
preparation snapshot. Targeted public fallback checks found **134/277** versus
active **134/273**, with the four unpublished Introductory additions in three
files and the other seven JSON files matching. This is an outstanding hosted
fallback discrepancy, not a full source-artifact match. Older clients still require
refresh/update. Batch 08 remains local at **39/137/282/84** and must preserve
active Driving. Its publication is not performed by this documentation pass.

## Batch 07 coverage and release snapshot

**Published, deployed, and verified with owner authorization.** The same **33 families / 118 skill IDs /
84 legacy mappings** now have **242 standards** after four version-1
additions. All **238 previous standards/versions and earlier guide
exercises/fields remain intact**, **114 earlier skill records are deep-identical**,
and families/legacy mappings are unchanged. Production remains the verified
Batch 07 release checkpoint above.

Content/tests are committed as `498daad`, the separate search UI as `e3f8393`,
and Dictionary public projections/tests as `029255f`. Revision 15, Dictionary version 12, and Hosting `8f1d53009473a949` are verified.

| Selected extension | Classification and boundary |
|---|---|
| Rider/Horse Mounted Leg Yield Introductory | A lower entry level within the existing records: simple forward-and-sideways walk steps, near-straight alignment, and calm straightening. Trot is not required. Rider aids and Horse response remain independently graded. |
| Rider/Horse Mounted Turn on the Haunches Advanced | Collected-walk Walk Pirouette extends the same capability through preparation, turn, and exit, with active hind-foot stepping. It is an added level rather than another skill; Canter Pirouette remains separate. |

Dictionary [Batch 07](../curriculum/dictionary/batch_07_drafts.json) contains **21
private drafts, 12 manual-only**, with the archive unchanged. Source seed **235**
contains their 21 approved public-only projections; all 214 prior source objects
are unchanged. Final Dictionary verification passes **64 tests across 11 files**,
six changed test files analyze clean, and server validation passes for **21
drafts and 235 public entries**. Prior **17 domain tests, one all-118/all-242 guide
smoke, and 24 V2 widget tests** pass, with clean curriculum/guide and UI analysis.
UI commit `e3f8393` adds
an accent Category eyebrow and accessible Category label to search family
headers; canonical names, filtering, progress, and navigation remain unchanged.
Mobile 390/desktop 1200 tests select the correct In-Hand/Mounted Haunches-In
IDs/realms; captures under `build/ui_review/batch_07/` were inspected.

The JavaScript/WebAssembly build passes. All eight curriculum assets and seed
235 byte-match source; private archives and the Driving proposal are excluded. Canonical checksum is
`34d2807f03dd7b8963580b49262c4a3ebfa29c8c35fa3cd008005074bdce2ef4`.
Import, preservation, and verification evidence is retained in
`build/curriculum/batch_07_import.json`, `batch_07_preservation.json`, and
`batch_07_verification.json`. The saved release baseline is revision 14 in
`build/release/batch_07_curriculum_before/`, Dictionary 214/version 11 in
`build/release/batch_07_dictionary_before.json`, and Hosting
`0575c693e9d77bce`. Clone `pre-batch-07-20261129` is read-back verified. SDK
checks establish published revision 15 and Dictionary 235/version 12. Hosting
`8f1d53009473a949` released at `2026-11-30T03:47:48.501Z`; all 26 public byte/hash
checks across both domains pass (`build/release/batch_07_artifact_checks.json`).
Desktop and 390×844 live review verifies distinct In-Hand/Mounted search labels
and same-name contexts, walk-only Leg Yield Introductory, Advanced Turn on the
Haunches, and the new Walk Pirouette popup. Horse counterpart browsing retains
Advanced, shows Browsing Horse Skills, disables Learning/Proficient, and has no
Log Practice. Combined evidence is `build/release/batch_07_release.json`.
The combined release record is authoritative; the `build/curriculum/` evidence
above retains its preparation-era seed-214/local checkpoint.
No progress/verification writes, Functions/rules/custom-claim changes, or push
occurred.

The Driving map proposes **three families per Subject**—Harness & Vehicle
Preparation, Driving Control & Coordination, and Terrain & Outings—with **15 core
candidate records plus optional Rider-only Road Driving Judgment**. Keep
independent human/horse grading and existing In-Hand Ground Driving identities.
Ground Driving has no attached vehicle or load; drawing a vehicle or load
belongs to Driving even when the person is on foot.
Singles, pairs, and teams identify the demonstrated configuration; horse count
does not define difficulty, and single-horse proficiency does not certify teams.
The map and app implementation remain separate from this level release. There
is no predefined remaining batch count. Batch 08 is prepared locally;
Driving is now published as revision 16.

## Batch 06 coverage and release snapshot

**Published, deployed, and verified from source `cda198e`:** the same **33
families / 118 skill IDs / 84 legacy mappings**, with **238 standards** after five
added version-1 levels. All 233
prior standards/versions are intact, 111 earlier records are deep-identical, and
the seven changed records retain their IDs and canonical names.

| Selected extension | Classification and boundary |
|---|---|
| Rider/Horse Mounted Walk Advanced | Collected and extended walk extend the existing working/free-walk progression. Preserve four clear beats and independent Rider/Horse grading; do not impose head-shape, speed, or hoofprint quotas. |
| Rider/Horse In-Hand Shoulder-In Advanced | Trot extends Intermediate walk within the same records. Require prepared partners, specialist help, safe following space, three-track alignment, and clear recovery. Both summaries and the Rider safety wording now cover the two gait-specific levels. |
| Stable Care Intermediate | Evaluate and adapt an individual stable/shelter routine and review its effect. This extends daily cleaning/hazard checks without duplicating pasture land-use, clinical-care calendars, or emergency plans. Supplied cases support participation without facility ownership. |
| Grooming clipping guidance | Add searchable clipping names and optional Intermediate planning/practice within Grooming. Preserve all existing standards; use prepared horses, experienced/adult help, welfare stop choices, and no ear or sensory-whisker clipping. |
| Ethical Training Advanced guidance | Enrich the existing exercise with claim/evidence/uncertainty/context checks, appropriate expert help, and welfare stop rules. Preserve the assessment standard. |

Guides remain limited to three exercises. The explicit preservation exceptions
are replacing **Stable Care exercise 2** with the Intermediate review exercise
(retaining low-dust cleaning, airflow, and water care) and enriching **Ethics
exercise 3**. All other earlier exercises remain intact. The **17 focused domain
checks**, one highest-level guide widget smoke for **all 118 skills**, and **59
Dictionary tests** pass, with seven-file analysis clean. Server validation covers
all 26 drafts and the 214-meaning seed. The JavaScript/WebAssembly build passes;
all eight curriculum assets and Dictionary 214 byte-match source, with private
archives excluded.

Dictionary Batch 06 contains 26 private drafts, eight manual-only, with approved
public projections in the 214-meaning source seed. All 188 previous source objects
are unchanged. Additive publication reports **26 created / 0 updated / 188
unchanged**, verified by SDK at **214/version 11** with all old production documents
exact, including timestamps, media, and attributions. All 26 new public projections
match source, preserve eight manual-only flags, exclude private fields, and have
valid links. Curriculum Admin published exactly seven modifications, with no
additions, removals, or family changes. Active **`rev_000014`** is completed and
immutable, publication is idle, and the draft is cleared; all 151 canonical objects
match a fresh export.

Published checksum:
`83a456d64cbf0a1a0e9cd7b0f2d1c010af9aa95243614f5fd1e890f81802708c`.
Revision 13, Dictionary 188/version 10, and Hosting `c8fc9731e0f1af67` are saved as
the rollback baseline, including `pre-batch-06-20261129`. See
[Project State](PROJECT_STATE.md#batch-06-release) for source rationale,
preservation evidence, backups, and combined/individual release evidence. Driving,
Haunches-Out classification, and Rollback remain deferred.

Hosting **`0575c693e9d77bce`** released at **`2026-11-30T01:59:13.127Z`** from
`cda198e`; all 26 public artifact comparisons across both domains pass. Live review
confirms Walk Advanced and its Horse counterpart retain Advanced; Horse browsing
shows the notice, disables both progress checkboxes, and has no Log Practice.
Return to Rider, Extended Walk contextual help, Stable Care Intermediate guidance,
Clipping alias/optional adult-help text, and Scratches → Pastern Dermatitis manual
lookup/full stable URL all work. No progress or verification writes,
Functions/rules/custom-claim changes, or push occurred.

## Batch 05 coverage and release snapshot

**Published, deployed, and verified:** **33 families / 118 skills /
233 standards / 84 legacy mappings**. Five new records and three added Advanced
levels contribute eight standards; only the Feeding & Stable Management family
description changes. The owner now selects Haunches-In/Haunches-Out as the
plain-language terms, with Travers/Renvers as separately shown searchable AKAs.
Four `.travers` display names change (two existing Mounted, two new In-Hand),
while all 113 prior IDs/progress and 225 complete standards/versions stay intact.
Refreshed validation, preservation proof, all 31 unique focused checks, eight-file
analysis pass. Public seed `7855e81` passes 38 Dictionary Dart checks, 13 Node
checks, and five-file analysis. The Horse-chip icon correction `b445ae5` passes
22 widget checks and two-file analysis. The matching WebAssembly/JavaScript build
passes; all eight curriculum assets and seed 188 byte-match source, with private
archives excluded. All 26 public artifact checks and live review pass. Source
preparation is `05f3599`.

| Selected capability | Subject/context and level | Classification boundary |
|---|---|---|
| Haunches-In | Rider and Horse, In-Hand, Advanced | Haunch placement is explained toward the arena interior or specified circle centre relative to the line of travel; identify bend separately. Travers remains a searchable AKA, not part of the title. |
| Half-Pass | Rider and Horse, In-Hand, Advanced | Teaching describes a related form of Haunches-In performed on a diagonal line, retaining existing independent assessment identities. Ground-cue outcomes remain independent of Mounted records; any classification review is separate/deferred. |
| Managing Horse Introductions | Rider, Husbandry, Intermediate | Plan gradual introductions, health clearance, resource access, monitoring, and safe alternatives beyond routine turnout or daily checks. A supplied case is valid; no mixing horses or entering conflict is required. |
| Feeding | Existing Rider Husbandry record, added Advanced | Interpret supplied forage analyses and labels, review a professionally agreed whole ration, and prepare monitoring/review questions without prescribing supplements, treatment diets, or independent ration balancing. |
| Jumping | Existing Rider and Horse Mounted records, added Advanced | Related-distance stride/line preparation and consecutive efforts in a specialist-set combination extend the simple linked-fence Intermediate standard. |

Rider In-Hand standards use prepared horses; Horse standards use capable handlers.
Walk is sufficient, with no fixed angle, distance, pace, or equipment method.
Earlier standards and identities are preserved. Clipping stays within
Grooming; liberty is a method/context rather than a blanket assessment. Driving,
Haunches-Out skill classification, and Rollback remain deferred. No new
Haunches-Out skill or Half-Pass merger is included. The guide reference toward
the arena interior/circle centre is distinct from inside as defined by bend;
neither should be left implicit when the wording could be ambiguous.

The private Dictionary archive contains 27 new drafts, ten manual-only, including
Line of Travel and Haunches-Out. A separate private revision proposal changes the
existing `travers` display to Haunches-In without changing its ID/slug. The original
25 new drafts are unchanged; exact usage, reference/alias, server-validation, and
revision-baseline checks pass. The approved `travers` revision used the scoped
Admin workflow with expected-revision protection and private immutable history;
the 27 new meanings used default additive publication. SDK checks confirm
188/version 10, all 160 other baseline documents exact, ten new manual-only flags
retained, no new editorial/private fields, and valid references to 118 skills.
The archives remain private/draft. Preservation proof confirms 108 earlier records
deep-identical, three Advanced/exercise additions, and two Mounted name/alias/guide
edits, while all 225 prior standards/versions remain unchanged. Live review confirms
Travers search finds both Haunches-In contexts, new In-Hand Advanced navigation,
correct contextual definitions and the stable `/Dictionary/travers` entry, Feeding
Advanced, and read-only Horse browsing with difficulty retained. No progress was
recorded. The Horse-chip glyph has widget/code/build verification; the live account
has no Horse profiles for a chip visual check. See
[the canonical checksum and publication evidence](PROJECT_STATE.md#batch-05-release).

## Batch 04 coverage and release snapshot

**Published, deployed, and verified:** **33 families / 113 skills /
225 standards / 84 legacy mappings**, adding nine records and ten version-1
standards within existing families. Five family descriptions are clarified.
Preservation checks confirm all 104 prior records are deep-identical, and legacy
mappings and prior Dictionary archives are unchanged. The public seed preserves
the 136 earlier source entries and adds 25 public projections.

| New capability | Subject/context and levels | Classification boundary |
|---|---|---|
| Pasture & Grazing Management | Rider, Husbandry, Intermediate | A whole grazing/rest/recovery plan differs from Stable Care's daily hazard checks and Feeding's individual diet. Site scenarios avoid requiring land ownership or universal regional prescriptions. |
| Rider Readiness & Responsibility | Rider, Theory & Knowledge, Introductory | Personal participation judgment, protective equipment, and suitable support differ from Mounting's horse/tack execution and Seat & Balance's physical performance. No fitness, size, or disability quota. |
| Riding with Others | Rider, Mounted, Introductory + Intermediate | Human communication and coordinated movement with companions go beyond steering geometry. Assess actual controlled riding; no separate Theory duplicate, compulsory faster gait, road outing, leadership role, or forced separation. |
| Piaffe | Rider and Horse, Mounted, Advanced | Highly collected alternating diagonal steps nearly in place are distinct from ordinary shortened trot or holding still. |
| Passage | Rider and Horse, Mounted, Advanced | Forward collected diagonal movement with prolonged suspension differs from slow trot, front-leg elevation alone, and near-place Piaffe. |
| Sliding Stop | Rider and Horse, Mounted, Advanced | Hind-foot glide with continuing front steps differs from ordinary canter (lope)-to-halt. Prepared partners, specialist support, footing, and comfort take priority over slide length or speed. |

**Deferred/excluded:** a Horse group record is not created automatically for
context variations of existing equine responses. Social needs, body condition,
feeding checks, and the Batch 03 anatomy/preventive/emergency/travel abilities
remain covered. Rollback needs a distinct assessment boundary beyond a compound
stop, turn, and departure. Driving and Renvers remain deferred.

The [Batch 04 Dictionary archive](../curriculum/dictionary/batch_04_drafts.json)
contains 25 finalized private drafts, nine manual-only, with schema/reference
checks passed, including server validation. Its approved public projections are
published additively; SDK checks confirm 161 meanings/version 8, with 25 created,
0 updated, and all 136 prior documents exact. The 25 new public projections match
source, retain all nine manual-only flags, exclude private fields, and have valid
skill references. The 26 focused preparation checks, 41 Flutter
Dictionary checks, 13 Node checks, analysis, and matching WebAssembly/JavaScript
build pass. All eight curriculum assets and Dictionary 161 byte-match source;
private drafts are excluded. The canonical import checksum is confirmed. See
[Project State](PROJECT_STATE.md#batch-04-release) for sources, publication proof,
and retained rollback backups. Matching Hosting and all 26 public artifact checks
pass. Live review verified Sliding Stop and its contextual definition, the Pasture
planning guide, manual Passage lookup and the canonical Advanced skill deep link,
and read-only Horse browsing with level and Rider-return context retained. No
progress was recorded.

## Batch 03 coverage and release snapshot

**Published, deployed, and verified:** **33 families / 104 skills /
215 standards / 84 legacy mappings**, adding eight records and ten version-1
standards to the 96-record production baseline. Six existing family descriptions
are clarified without new families, categories, IDs for existing records, or
Driving scope. The automated comparison against `7193572` confirms all 96 earlier
records are identical, and the legacy mapping file is byte-identical. Additive
Dictionary publication preserves all 111 earlier public documents.

| New assessed capability | Subject/context and levels | Why a separate skill is justified |
|---|---|---|
| Spin | Rider and Horse, Mounted, Advanced | Specialized continuous front-leg crossing around compact hindquarters differs from an ordinary forward walk turn; assess control and a clear finish, not fixed feet, speed, or rotation counts. |
| Canter Pirouette | Rider and Horse, Mounted, Advanced | Collected canter with the forehand on a larger arc and hindquarters stepping in a smaller area requires distinct coordination; a normal canter circle or walk turn cannot satisfy it. |
| Travel Preparation & Care | Rider, In-Hand, Intermediate | `rider.in_hand.trailer_loading` assesses loading/unloading; this adds journey readiness, safe monitoring, arrival care, and changed-plan decisions without assessing vehicle operation or requiring a road trip. |
| Equine Anatomy & Conformation | Rider, Theory & Knowledge, Introductory + Intermediate | `gaits_footfalls`, `balance_weight`, and `tack_fit_function` apply anatomy to their own tasks; the new ability explains structure/function and compares build without confusing posture or condition with structure, or diagnosing from appearance. |
| Preventive Care Planning | Rider, Husbandry, Intermediate | `health_monitoring` assesses daily checks/reporting and `medications` safe administration/logging; coordinating individual, professionally agreed care and shared responsibilities is a separate planning outcome. |
| Emergency Preparedness | Rider, Husbandry, Introductory + Intermediate | `first_aid` covers supplies, contacts, and immediate care; `stable_care` routine hazards. This adds assigned safe roles and tested evacuation/shelter options, responsibilities, and backups through safe scenarios. |

**Covered candidates rejected:** `equine_body_language` Advanced explicitly
includes herd/social dynamics and its guide observes pasture interactions;
`ethical_training` Introductory/Intermediate covers social contact, movement,
forage, shelter, and Five Domains, while `stress_fear_confidence` Advanced includes
herd/management stressors. Social Behavior & Daily Needs therefore needs no new
record. Rein Back, Simple Lead Changes, and emergency dismount/recovery also have
current assessed or component coverage and are not revived from historical gaps.

[Dictionary Batch 03](../curriculum/dictionary/batch_03_drafts.json) retains
**25 private drafts**, 13 with automatic contextual matching disabled. Their
approved public projections are published; SDK checks confirm **136 meanings /
version 7**, with all 111 older documents preserved. New skill footers use
published slugs only. Validator, focused release checks, analysis, preservation
comparison, and the matching WebAssembly/JavaScript build pass. All eight
curriculum assets and the 136-meaning Dictionary asset match source; private
drafts are excluded. See [Project State](PROJECT_STATE.md#batch-03-release) for
sources, checksum, publication proof, and retained rollback backups. The private
archive remains separate from its public projections. Matching Hosting is
deployed with 22 public artifact checks passed. Live review confirmed the new
Canter Pirouette record and contextual meaning, Emergency Preparedness and its
safe scenario, and read-only Horse browsing with level retained; no assessment,
known-term, or progress writes occurred.

The original review below used the version-controlled curriculum at `d610f48`: 33 families, 84 skills, 187 difficulty-level standards, and 84 legacy mappings. It enumerated all skill records and compared the candidates with the full relevant standards, components, and `learningGuide` content. That historical review does not establish production publication status or provide veterinary or specialist training protocols; the later release checkpoints above are separate.

The governing order is [Curriculum Guide, Section 3](SKILL_TREE_CURRICULUM_GUIDE.md): **alias → educational component → variation/application → difficulty level → new skill → family**. Rider and Horse remain separate learners. No counterpart is added just to fill a gap in a table, and no discipline becomes compulsory.

## Larger batch: publication after the original review

A bounded pass against the 88 then-published records found the following missing
assessed capabilities. The authorized batch added eight records and ten version-1
standards within existing families:

| Capability and context | Independent records | Levels | Existing coverage boundary |
|---|---|---|---|
| Mounted Half-Pass | `rider.mounted.half_pass`, `horse.mounted.half_pass` | Advanced | Bent diagonal movement is distinct from the current nearly straight Leg Yield, shoulder placement in Shoulder-In, and Travers on a track. |
| In-Hand Leg Yield | `rider.in_hand.leg_yield`, `horse.in_hand.leg_yield` | Introductory, Intermediate | Existing In-Hand Sidepass is sideways without the deliberate forward diagonal; Leading does not assess that coordinated lateral movement. |
| In-Hand Shoulder-In | `rider.in_hand.shoulder_in`, `horse.in_hand.shoulder_in` | Intermediate | Forward body bend and shoulder placement differ from stationary forequarter turns or sideways yielding. |
| Mounted Gallop | `rider.mounted.gallop`, `horse.mounted.gallop` | Advanced | Existing Canter standards remain explicitly three-beat; four-beat Gallop previously appeared only in gait theory. |

Each subject has its own outcomes, with prepared-horse/capable-partner context.
Exactly four existing family descriptions were clarified; all 88 previous skill
records are preserved. No new families or Driving records were added. Renvers
remains deferred pending a precise distinction from the existing Travers scope.
Simple Lead Changes remain inside Canter Intermediate, where both subjects
already have explicit assessment, component, alias, and guide coverage.

The approved vocabulary publication adds 27 meanings for anatomy, equipment,
movement, and care terms, bringing the public seed to 111. The archive retains
27 private drafts and entry-specific sources; the 27 new public records omit
local editorial source/private fields. The earlier 84 seed objects retain their
unchanged generic starter metadata. Existing canonical IDs/slugs and all 84 earlier meanings remain intact,
and guide-footer and skill-association links resolve. Stifle, Frog (Hoof), Curb Bit,
Suspension (Gait), Rack (Gait), and Fox Trot keep automatic contextual matching
disabled because of ambiguity.

## Recommended focus

The original first priority, **making Contact/Connection easier to find and learn**, is now published within existing skills. The next small teaching update, **preventing disease spread**, is also published within Health Monitoring and Stable Care. Neither needed a new skill or additional assessment requirements.

The evidence below records the original backlog. Contact, disease prevention, Ambling Gaits, and Jumping are published. Vehicle driving remains deferred for the owner's category decision.

| Priority | Candidate | Existing coverage | Recommended classification |
|---|---|---|---|
| 1 | Contact/Connection | Theory, hand independence, following hands, soft rein feel, release, and rebalancing are distributed across existing skills. | Improve validated search aliases, an educational component, and learning-guide links first. Decide separately whether independent contact assessment is wanted. |
| 2 | Preventing disease spread | Hand/tool hygiene and separating a sick horse are already safety guidance in Health Monitoring. | Expand the existing Health Monitoring/Stable Care teaching, with suitable veterinary review; no new skill yet. |
| 3 | Practical ambling gaits | Theory and Dictionary explain gaited movement; current Trot assessments remain about two-beat diagonal movement. | A genuinely different practical capability; propose a small new-skill scope in existing gait families after owner review. |
| 4 | Jumping | Ground poles, terrain, light seat, and canter are covered. Deliberate jumping approach, flight, and landing are not explicitly assessed. | A genuinely different capability; propose Jumping with clear safety and family boundaries. |
| 5 | Driving a vehicle | Ground Driving covers working on foot with two lines. Harness theory exists, but vehicle work is not assessed. | A real coverage gap requiring a separate scope and Category decision, not a rename or an Advanced Ground Driving level. |

## 1. Contact/Connection: teach and connect what exists

Evidence from [Rider Mounted](../curriculum/v2/skills_rider_mounted.json):

- `rider.mounted.seat_balance` explicitly includes **hand independence**. Its Introductory component allows “light contact, loose rein, or gentle neck/grab-strap support.” Its learning guide asks whether hands follow softly while elbows absorb motion.
- `rider.mounted.walk`, Introductory proficiency: “soft, non-restrictive reins (whether on light contact or a loose rein).” Its Intermediate standard and guide cover free walk and returning to working walk while re-gathering contact or drape.
- `rider.mounted.half_halt` covers a brief coordinated request and immediate release, with the proficiency boundary “without … holding continuous backward pressure.” This is not an assessment of maintaining continuous contact.

Evidence from [Rider Theory](../curriculum/v2/skills_rider_theory.json):

- `rider.theory.training_pyramid` already teaches contact/connection; its Introductory component says “true connection does not require heavy rein pressure.”
- `rider.theory.understanding_rider_aids`, Intermediate proficiency, explicitly covers coordination “across loose-rein and contact styles” and recognizing conflicting aids.

`horse.mounted.walk` and `horse.mounted.transitions` in [Horse Mounted](../curriculum/v2/skills_horse_mounted.json) already assess relaxed movement, stretching, willingness, rebalancing, and freedom from brace. The [Dictionary seed](../functions/dictionary_seed.json) has stable meaning `rein-contact`, explaining elastic contact and legitimate draped-rein styles, linked to existing skills.

**Proposed first addition:** a clearly named **Following Hands & Soft Rein Feel** educational component/guide section under the existing Rider seat/balance skill, with discovery links from Walk, Rider Aids, and the Dictionary. Teach following movement, taking up and giving rein smoothly, and recognizing accidental pulling in plain language. Use illustrations or explanation before adding more assessment text. Validate aliases against the actual scope: *rein contact*, *following hands*, and *soft rein feel* can guide discovery; the broad word *connection* should not imply that emotional trust and rein contact are interchangeable.

**Owner decision:** Is the goal easier learning/discovery, or a separately recorded practical competency for establishing and adapting contact? Recommend the former first. If the latter is wanted, define its distinct human coordination and equine response outcomes before deciding whether either subject needs a new skill. Sustained contact, a fixed head position, particular tack, and a single riding tradition must not become universal requirements. Any change to what Proficient requires follows standard versioning; the educational proposal is not permission to change standards.

## 2. Preventing disease spread: expand an existing teaching point

`rider.husbandry.health_monitoring` in [Rider Husbandry](../curriculum/v2/skills_rider_husbandry.json) already says “Sanitize thermometers and wash hands between horses.” Its learning-guide welfare note covers separating sick or feverish horses from shared water and washing hands/tools. Its proficiency standards chiefly assess daily observation, vital signs, and clear reporting. `rider.husbandry.stable_care` covers clean water containers, bedding, airflow, and facility hazards.

**Proposed addition:** a short, reviewed component or practical scenario connecting those existing responsibilities: recognizing when shared equipment, visiting horses, or a sick horse call for a barn's disease-prevention plan; knowing who to notify; and following the veterinarian/barn manager's instructions. Child-friendly heading: **Keep Germs From Spreading**, with *biosecurity* explained as the technical term.

**Classification:** educational component/application first. Separate Health Monitoring (notice and report illness) from Stable Care (carry out the established cleaning routine), without duplicating checklists. Do not invent isolation durations, disinfectant recipes, vaccination requirements, or treatment advice. A separate skill would require a broader owner-approved competency, such as planning and managing a whole facility's infection control; that is beyond this review.

**Published in revision #8:** each existing skill now has one additional Introductory
component and one pretend scenario, with searchable disease-prevention aliases
and guide links between the two. Existing content and all assessment standards
are preserved. The content was checked against published EDCC and BHS guidance;
the scenario does not require exposure to sick horses or handling chemicals.
The owner explicitly authorized the versioned publication and matching app deployment.

## 3. Ambling gaits: knowledge exists, practical progress does not

`rider.theory.gaits_footfalls` in [Rider Theory](../curriculum/v2/skills_rider_theory.json) explicitly includes running walk, rack, tölt, and paso examples, with a full gaited observation exercise. This is existing coverage, not a missing theory skill.

In contrast, `horse.mounted.trot` defines a “symmetrical two-beat diagonal trot or jog,” and `rider.mounted.trot` assesses riding that movement, with posting diagonals at Intermediate. Adding *tölt* or *running walk* as aliases on Trot would misrepresent those standards. General seat/balance and gait theory do not provide a place to record performing the additional gait itself.

**Published scope:** **Ambling Gaits** in the existing Rider/Horse `*.mounted.gaits_rhythm_transitions` families, whose descriptions now explicitly include applicable natural ambling gaits. Human assessment covers balanced following, cues, and judgment on an experienced gaited horse. Horse assessment covers recognizable, comfortable movement and responsiveness with a capable rider. Walk, Trot, and Canter records and standards remain unchanged.

**Bounded first increment:** one applicable natural gait is sufficient; gait-specific footfall patterns are respected. Introductory covers simple lines and walk transitions; Intermediate adds broad curves and modest pace adjustments. Additional gaits, speed, and collection are not requirements. Primary breed/education sources support these distinctions; these are optional practical capabilities rather than a universal progression requirement.

## 4. Jumping: beyond existing ground-pole applications

`rider.mounted.terrain_obstacles` and `horse.mounted.terrain_obstacles` explicitly describe ground poles, bridges, tarps, water, slopes, and varied terrain. Their full standards and guides cover walk crossings, trot ground-pole lines, and appropriate canter terrain work. `rider.mounted.seat_balance` teaches light/two-point seat. None explicitly assesses a prepared jumping approach, following flight, and balanced landing as a complete capability.

The [Curriculum Guide, Section 3.2](SKILL_TREE_CURRICULUM_GUIDE.md) already identifies “Jumping / Over Fences” as a possible genuinely distinct skill. This supports a proposal; it does not authorize publication.

**Published scope:** **Jumping**, with separate Rider/Horse outcomes. Rider: maintain an appropriate approach, independent balance and following hands, and a controlled ride away on a prepared horse. Horse: approach, jump, land, and recover with coordination, confidence, and responsiveness under a capable rider. Introductory covers an individual suitable schooling fence; Intermediate adds a short simple course and recovery between efforts. No height quota or advanced specialist fence requirement was added.

**Owner-confirmed placement:** **Mounted → Terrain & Obstacles → Jumping**. The family descriptions now explicitly include jumping. The breadth of a sport or discipline alone does not justify another family; revisit family structure only if separately assessable capabilities emerge that no longer fit the functional boundary. Existing terrain records and all their standards remain intact. Fence types and course formats are examples/applications rather than automatic new skills.

## 5. Vehicle driving: a real gap with an architectural decision

`rider.in_hand.ground_driving` in [Rider In-Hand](../curriculum/v2/skills_rider_in_hand.json) defines “Directing a horse from on foot … using two long lines.” Its Advanced standard remains ground driving at walk/trot. `horse.in_hand.ground_driving` in [Horse In-Hand](../curriculum/v2/skills_horse_in_hand.json) assesses comfortable long-line equipment, movement, and steering. Full learning guides remain on foot; they prepare for driving rather than assess working with an attached vehicle.

`rider.theory.tack_fit_function` already includes harness fit, so basic harness explanation is not a missing theory capability. However, harnessing/vehicle preparation, coordinated hitching/unhitching, and controlling a horse-drawn vehicle are not established practical assessments in the current records.

**Proposed scope:** prepare a separate driving curriculum brief, beginning with meaningful human equipment/safety competence and the distinct driver/horse movement outcomes, rather than publishing a single omnibus skill. Retain existing Ground Driving IDs and meaning. No vehicle exercise or hitching procedure is prescribed by this review.

**Original scope question (historical):** the category model currently allows Horse only `In_Hand` and `Mounted` ([validator](../functions/curriculum_validator.js)); vehicle work is not accurately described as either. Decide how driving belongs in navigation/schema before authoring practical records. Do not put it in Horse `Other`, label it Mounted merely to pass validation, or hide it inside Advanced Ground Driving. This is a separately scoped architecture/curriculum task with specialist safety review.

**Current owner decision and release:** Driving is its own Category under both
Subjects and is reported published/deployed by Antigravity as revision 16 from
`15e4295`. Existing Ground Driving stays In-Hand. Batch 08 is still local and its
full import must preserve Driving; the filtered revision-15 review must not be
published over revision 16. Hosted fallback has four unpublished Introductory levels (134/277 versus
active 134/273); the discrepancy is outstanding.

## Resolved historical findings excluded from the backlog

Current files already provide Introductory Rider Leading at walk, Introductory Rider Longeing with no compulsory canter, Introductory Turn on the Haunches in-hand, Introductory Rider Transitions, and Introductory Rein Back for both subjects. Those are verified in `rider.in_hand.leading`, `rider.in_hand.longeing`, `rider.in_hand.yield_forequarters`, `rider.mounted.transitions`, `rider.mounted.rein_back`, and `horse.mounted.rein_back`. They must not be proposed again from historical Section 9 findings.

Likewise, basic seat/balance, emergency recovery, hoof handling, cooperative care, body language, fear/confidence, pain recognition, conditioning, session planning, and humane learning theory already have substantial current coverage. Pole bending, barrel layouts, ground poles, tarps, and object variations remain applications of existing capabilities. Their presence does not justify duplicate skills.

## Next decision and implementation boundary

The **Contact/Connection, disease-prevention, Ambling Gaits, and Jumping updates** and earlier batches are published. Batch 06 is published as `rev_000014` at 118 skills/238 standards with Dictionary 214/version 11, deployed as Hosting `0575c693e9d77bce` from `cda198e`, and verified by SDK, build/public artifacts, and live browser review. Batch 07 is published, deployed, and verified at revision 15/118 skills/242 standards and Dictionary 235/version 12, with all 214 earlier complete Dictionary documents preserved, Hosting `8f1d53009473a949`, and all public/live checks passing. Driving is now reported published/deployed by Antigravity at revision 16/39 families/134 skills/273 standards, with Dictionary 235/version 12 unchanged. Batch 08 remains local at 39/137/282/84 and must include active Driving; the hosted fallback discrepancy (134/277 versus active 134/273) is outstanding. Haunches-Out classification and the distinct Rollback boundary remain deferred; no Half-Pass merger is authorized. Horse browsing from a Rider profile is allowed without a recording target, with a **Browsing Horse Skills** notice; record Horse progress only from an explicit authorized Horse profile. Keep future UI work focused on a clear primary action and brief, understandable wording. Explain technical terms with plain-language help and published Dictionary meanings rather than changing published meaning or weakening assessment standards.

Before any approved curriculum change: preserve identities and previous titles; assess material standards/version impact; validate local files; export a reviewable bundle; compare with the then-current live revision; and use versioned publication only within explicit release authorization. This report is not such approval.

Batch 06 is the verified current release described above. Its five added levels
extend existing skills, with prior standards preserved and the rollback baseline
retained. Future work should continue through the same classification and
publication safeguards.
