# Driving category map

## Decision and status

The owner confirmed on 2026-11-29, after feedback from driving friends, that
**Driving should be its own Category**. That placement is approved. The first
mapped set and Category support are now implemented locally: **six families,
16 skills, and 31 version-1 standards**. Local totals are **39 families, 134 skills,
273 standards, and 84 legacy mappings**. Driving is **not published or deployed**;
production remains Batch 07 at **33/118/242/84** and **235 Dictionary meanings /
catalogue version 12**. Global validation, all-134/all-273 guide rendering,
all eight category-redesign tests, all nine guide tests, and all 27 V2 view tests
pass. Aggregate analysis of 37 task files is clean; the release JavaScript/WebAssembly build passes. All ten curriculum JSON assets and the unchanged public seed 235 byte-match source; runtime outputs are nonempty and private archives plus the Driving proposal are excluded. Driving is verified locally and ready, not published or deployed.

Local Category support places Driving under both **Rider** and **Horse**. The Rider profile remains
the person's profile when they act as a driver or helper; a separate Driver
profile is unnecessary. Each subject retains independent family/skill IDs,
assessments, and instructor verification. Mounted proficiency is not a requirement
for Driving proficiency.

Category boundary: **Preparing and working with a horse in harness
to draw a vehicle or other load, with clear communication, safe coordination, and
attention to the horse's comfort.** Recreational, pleasure, adapted, competitive, and practical
vehicle driving belong here. Specialist work with other drawn loads can be
reviewed within this functional boundary without assuming that carriage
experience establishes every working-horse capability.

## First implemented set — local only

The following structure applies separately to each subject:

```mermaid
flowchart TD
    S["Rider or Horse profile"] --> D["Driving"]
    D --> P["Harness & Vehicle Preparation"]
    D --> C["Driving Control & Coordination"]
    D --> O["Terrain & Outings"]
```

| Family | Boundary | Rider skills | Horse skills |
|---|---|---|---|
| Harness & Vehicle Preparation | Readiness of the horse, harness, vehicle, and people for starting and finishing a drive. General daily care and specialist repairs remain outside this family. | **Harnessing & Hitching**, including suitability checks, harness/vehicle checks, appropriate crew roles, hitching and unhitching. | **Harness & Vehicle Confidence**, covering willing, responsive cooperation with the complete arrangement and preparation routines. This assesses the horse's behavior, not human equipment checks. |
| Driving Control & Coordination | Communication, paces, direction, stopping, and vehicle placement in suitably prepared settings. | **Driver Position & Rein Handling**; **Walk**; **Trot**; **Transitions**; **Steering & Navigation**; **Rein Back**. | **Walk**; **Trot**; **Transitions**; **Steering & Navigation**; **Rein Back**. |
| Terrain & Outings | Adapting to surfaces, gradients, obstacles, and outside conditions during a planned drive. | **Terrain & Obstacle Negotiation**. **Road Driving Judgment** is Rider-only and covers route, traffic, communication, and local-requirement decisions as an optional context. | **Terrain & Obstacle Negotiation**. Traffic and other distractions can be applications; do not create a Horse road-planning counterpart. |

The first set contains **15 core records plus Rider-only Road Driving Judgment**:
nine Rider and seven Horse records. Each Subject has three independent family
records. The 15 core skills offer Introductory and Intermediate; Road Driving
Judgment offers Intermediate with a supervised simulated road layout permitted
as evidence. The resulting **31 standards are version 1**. Every level has a
practice exercise, with at most two exercises per guide. This is a bounded first
set, not a quota or a predefined queue of further batches.

Definitions are in [Rider Driving](../curriculum/v2/skills_rider_driving.json) and
[Horse Driving](../curriculum/v2/skills_horse_driving.json), with stable local IDs
under `rider.driving.*` and `horse.driving.*`. Family IDs use
`<subject>.driving.harness_vehicle_preparation`, `control_coordination`, and
`terrain_outings`. All previously published 33 families, 118 skills, 242 standards,
and legacy mappings remain unchanged. Practical standards use suitable vehicle
arrangements; proficiency does not automatically certify every specialist drawn
load or configuration within the broader Category boundary.

Use existing canonical movement names where the capability is equivalent.
Driving context belongs in the Category and independent record identity, not
suffixes such as `Walk (Driving)` or `Walk (Horse)`.

## Rider and Horse assessment boundaries

- Rider records assess the person's preparation, position, clear cues, vehicle
  placement, decisions, communication, and appropriate use of helpers on an
  experienced driving horse. Independent judgment does not mean working alone.
- Horse records assess comfortable movement, balance, responsiveness, and
  willing cooperation with capable people and suitable equipment. Do not grade
  the horse on route planning, harness inspection, or a driver's mistakes.
- Harness confidence must include observable willingness and responsiveness;
  immobility or shutdown alone is not evidence of comfort.
- Introductory, Intermediate, and Advanced must have distinct observable
  outcomes. Do not automatically give every record three levels or define levels
  by competition speed, breed, vehicle size, or number of horses.
- Foundation links suggest useful preparation and never lock access, transfer
  progress, or certify a different context automatically.

## Singles, pairs, teams, and disciplines

Treat singles, pairs, tandem arrangements, and teams as working configurations
and assessment context initially. A single-horse assessment does not establish
pair or team competence. The assessment evidence must identify which
configuration the evidence covers, for both the person and the individual horse.
Do not assign Introductory to singles, Intermediate to pairs, and Advanced to
teams merely by horse count.

Pleasure outings, cones courses, driven dressage, and marathon driving are
applications supported by relevant skills and Resources. A cones pattern can
exercise Steering & Navigation; a surface or gradient can exercise Terrain &
Obstacle Negotiation. A discipline's size does not create a separate family.
Review any genuinely distinct multi-horse or specialist working coordination
when its assessment boundary is established, rather than creating one record
for every arrangement or event format.

## What stays in its existing home

- **Ground Driving stays In-Hand.** Preserve `rider.in_hand.ground_driving` and
  `horse.in_hand.ground_driving`, their levels, aliases, and progress. Their
  existing scope is two-line work from on foot without an attached vehicle or
  drawn load. Link them as relevant foundations for vehicle work; do not move
  them or treat proficiency as proof of hitching or vehicle-driving competence.
  Drawing a vehicle or load belongs to Driving whether the person is seated in
  the vehicle or working on foot; the boundary is the work, not the person's
  position.
- **Husbandry** retains common care, health monitoring, and routine equipment
  care. Driving adds the complete working arrangement and its practical checks.
- **Theory & Knowledge** retains shared learning, behavior, welfare, anatomy,
  biomechanics, and conditioning. Link it to Driving without requiring ridden
  experience or duplicating general theory records.
- Existing Mounted/In-Hand skills and all published progress identities remain
  unchanged. Matching titles never merge records across Categories or subjects.

## Dictionary work for the Driving curriculum

Nine meanings are drafted privately in
[Driving drafts](../curriculum/dictionary/driving_drafts.json): driving harness,
traces, harness breeching, vehicle shafts, driving pole, hitching/putting-to,
unhitching/taking-out, driving groom/helper, and driving breastcollar. Six are
manual-only. Their usage evidence is tied to the new skill text. The public seed
remains **235**; no Driving Dictionary meanings are published by this local work.
Guide footers reference existing published meanings only.

Review overlaps with existing meanings, especially riding breastplates versus
harness breastcollars and a trailer breeching bar versus harness breeching.
Do not silently repurpose an existing ID or let an unrelated meaning highlight
automatically. These separate Driving drafts do not alter the Batch 07 archive.

## Implementation sequence and acceptance

1. **Local authoring complete:** six families, 16 independent Rider/Horse skills,
   31 standards, and nine private Dictionary drafts. Category/model, fallback,
   authoring, and validator support are locally added. Seven content tests,
   11 category/authoring tests, five Dictionary tests, four-file integrated Node
   checks, and eight Resource recommendation tests pass. Global curriculum
   validation, all-134/all-273 guide rendering, all eight category-redesign tests,
   all nine guide tests, and all 27 V2 view tests pass, including mobile 390/desktop 1200 same-name
   Driving/Mounted selection, direct read-only Horse Driving, and return to the
   actual Rider profile. Local navigation fix `e725301` adds 11 passing regression
   tests with clean analysis: both Related Skills areas remain within Subject,
   My Skills uses the actual profile, and app/system Back restores origin/level.
   No metadata or progress changes. Aggregate analysis of 37 task files is clean;
   the five Dictionary tests were rechecked after the private evidence update.
   Mobile/desktop captures were inspected, with desktop recaptured after the
   safety wording was shortened. The release JavaScript/WebAssembly build passes. All ten curriculum JSON assets and the unchanged public seed 235 byte-match source; JS/WASM/MJS/bootstrap outputs are nonempty and private archives plus the Driving proposal are excluded. Driving is verified locally and ready, not published or deployed. Evidence:
   `build/curriculum/driving_import.json` and `driving_verification.json`.
   Current checksum is
   `9cdbcd5bc631fc073180a3cba6d8b60553b9759fe0bd1c89c27981f26ffeb78b`;
   the 760.3 KB bundle is above the 700 KB warning and below the 900 KB maximum.
2. **Compatibility gate:** an older-client probe maps unknown `Driving` to
   `Other`. New source cannot retrofit an old installed binary, so do not claim
   those clients correctly support Driving. Deploy the compatible client and
   affected curriculum/suggestion Functions **before publishing Driving**.
   Refresh old web sessions and update installed clients to obtain support.
3. Local tests verify independent profile context, read-only Horse browsing,
   difficulty retention, same-name Category selection, and responsive views.
   Carry those checks through any later authorized live release review, including
   Resource links and Dictionary behavior. Do not write learner progress during
   verification; use emulators for backend/security checks.
4. The matching release build and local verification are complete. Preserve the
   reviewed import, validated guides, matching fallback assets, and rollback
   snapshots for any later authorized release. Verification is saved at
   `build/curriculum/driving_verification.json` with status
   `verified_locally_not_published_or_deployed`. Preserve all existing identities, assessments,
   verifications, and prior source objects. Public Dictionary projections require
   their own reviewed publication step; the nine source drafts stay private.
5. Publish/deploy only within explicit owner release authorization and the
   deployment order above. This local preparation performs no production writes,
   publication, deployment, or push. Production remains the verified Batch 07
   checkpoint until actual release evidence establishes a new one.

Current known implementation touchpoints include
`packages/database_repository/lib/src/models/skill.dart`,
`packages/database_repository/lib/src/curriculum_import_validator.dart`,
`functions/curriculum_validator.js`, and
`lib/MainPages/SkillTreeV2/skill_tree_v2_helpers.dart`. Inspect all parsing and
switch sites during implementation rather than treating this list as exhaustive.

## Source basis

The structure is an app design proposal informed by these primary sources; none
of the organizations is being represented as endorsing this curriculum:

- [British Driving Society Preliminary Assessment](https://3aab5095-63f2-438f-889a-840ee1758f2a.filesusr.com/ugd/08a453_7789e15cb2f0413f9208fe876169b0df.pdf)
  distinguishes preparation, practical driving, and shared equine care. Its
  particular styles, time limits, and qualification requirements are not copied
  into the app's proposed standards.
- [UK National Occupational Standard: driving single harness horses](https://files.ukstandards.org.uk/pdfs/LANEq347.pdf)
  covers practical checks, rein handling, movement control, different ground,
  communication with a helper, and welfare. Local legislation remains local.
- [American Driving Society recreational driving overview](https://www.americandrivingsociety.org/content.aspx?club_id=548049&module_id=402013&page_id=22)
  describes recreational contexts from enclosed areas to backroads and trails.
- [US Pony Club driving overview](https://www.ponyclub.org/learn/disciplines/driving)
  includes recreational participation alongside competitive formats.
- [FEI combined-driving overview](https://www.fei.org/stories/sport/driving/combined-driving-essential-guide)
  supplies competition examples without making competition the category's
  definition or proficiency requirement.
