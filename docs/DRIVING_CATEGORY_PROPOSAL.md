# Driving category map

## Decision and status

The owner confirmed on 2026-11-29, after feedback from driving friends, that
**Driving should be its own Category**. That placement is approved. The families,
candidate skills, and release sequence below are a proposal for review, not
published curriculum or implemented category support.

Driving would appear under both **Rider** and **Horse**. The Rider profile remains
the person's profile when they act as a driver or helper; a separate Driver
profile is unnecessary. Each subject retains independent family/skill IDs,
assessments, and instructor verification. Mounted proficiency is not a requirement
for Driving proficiency.

Proposed category description: **Preparing and working with a horse in harness
to draw a vehicle or other load, with clear communication, safe coordination, and
attention to the horse's comfort.** Recreational, pleasure, adapted, competitive, and practical
vehicle driving belong here. Specialist work with other drawn loads can be
reviewed within this functional boundary without assuming that carriage
experience establishes every working-horse capability.

## Proposed structure

The following structure applies separately to each subject:

```mermaid
flowchart TD
    S["Rider or Horse profile"] --> D["Driving"]
    D --> P["Harness & Vehicle Preparation"]
    D --> C["Driving Control & Coordination"]
    D --> O["Terrain & Outings"]
```

| Proposed family | Boundary | Rider candidate skills | Horse candidate skills |
|---|---|---|---|
| Harness & Vehicle Preparation | Readiness of the horse, harness, vehicle, and people for starting and finishing a drive. General daily care and specialist repairs remain outside this family. | **Harnessing & Hitching**, including suitability checks, harness/vehicle checks, appropriate crew roles, hitching and unhitching. | **Harness & Vehicle Confidence**, covering willing, responsive cooperation with the complete arrangement and preparation routines. This assesses the horse's behavior, not human equipment checks. |
| Driving Control & Coordination | Communication, paces, direction, stopping, and vehicle placement in suitably prepared settings. | **Driver Position & Rein Handling**; **Walk**; **Trot**; **Transitions**; **Steering & Navigation**; **Rein Back**. | **Walk**; **Trot**; **Transitions**; **Steering & Navigation**; **Rein Back**. |
| Terrain & Outings | Adapting to surfaces, gradients, obstacles, and outside conditions during a planned drive. | **Terrain & Obstacle Negotiation**. **Road Driving Judgment** is a further Rider-only candidate for route, traffic, communication, and local-requirement decisions. | **Terrain & Obstacle Negotiation**. Traffic and other distractions can be applications; do not create a Horse road-planning counterpart. |

This is **15 core candidate records**, with one further road-judgment candidate.
It is a reviewable starting set, not a quota. Matching family labels would mean
six new family records across the two subjects if all three are selected for
each. No IDs or difficulty-level standards are allocated by this proposal.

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
pair or team competence. The eventual assessment design must identify which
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

Collect terminology alongside the actual skill text. Likely candidates include
harness, traces, breeching, shafts, driving pole, putting-to, taking-out, and the
driving helper or groom. Verify actual use, meaning, regional aliases, and
ambiguity before authoring entries.

Review overlaps with existing meanings, especially riding breastplates versus
harness breastcollars and a trailer breeching bar versus harness breeching.
Do not silently repurpose an existing ID or let an unrelated meaning highlight
automatically. These are planning candidates, not additions to the Batch 07
archive, which is limited to terms used in its existing-family lessons.

## Implementation sequence and acceptance

1. Review this family/skill map with the owner and, where useful, the driving
   contributors. Write the first independent Rider/Horse standards and the
   matching Dictionary drafts as a coherent group.
2. Add Category support through Dart models, category navigation and filters,
   fallback loading, authoring/import UI, and both client/server validators.
   Current code permits only Husbandry, In-Hand, Mounted, and Theory categories;
   adding JSON alone is insufficient. Use a suitable existing horse/driving icon
   or a matching owner-created asset; do not use a paw icon.
3. Check older-client handling of a new Category before publication. Preserve
   stable IDs, mappings, saved drafts, assessments, and verifications. New Category
   support must not misclassify Driving records or cause an entire curriculum
   snapshot to fail on an older client.
4. Verify independent profile recording and read-only Horse browsing from Rider
   context, difficulty retention, canonical/alias search, Resource links,
   Dictionary matching, and responsive presentation. No progress writes during
   tests; use emulators for backend/security checks.
5. Prepare a reviewed import, matching fallback assets, rollback snapshots, and
   a compatible app release. Publish/deploy only within explicit owner release
   authorization. This proposal performs none of those production operations.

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
