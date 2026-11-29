# Skill coverage review — 2026-11-29

**Earlier review outcomes:** Contact/Connection was published as `rev_000007` and disease-prevention teaching as `rev_000008`. Ambling Gaits and Jumping were published as `rev_000009`, with curriculum `b2d7b70` and matching app/navigation fix `de8bf7d`. Jumping belongs in the existing Terrain & Obstacles family. See [Project State](PROJECT_STATE.md#mounted-expansion-release) for the verified release and rollback record. Driving category placement awaits feedback from the owner's driving friends. This review itself changed no curriculum records or progress.

**Current production release:** The larger batch is published as `rev_000010` at **33 families, 96 skills, 205 standards, and 84 legacy mappings**. Prior `rev_000009` had **33 families, 88 skills, 195 standards, and 84 legacy mappings**. The approved Dictionary publication added 27 meanings, updated none, and preserved the earlier 84; the seed contains 111 meanings. The 27 new public projections omit local editorial source/private fields; the original 84 seed objects retain their unchanged generic starter metadata. The 27-entry editorial archive stays draft/private. The matching app is deployed as Hosting `d636297fdb34a803`; SDK checks confirm 111 published meanings and catalogue version 6, and live browser review verified canonical search, published definition popovers, and read-only Horse browsing with difficulty retained. See [the batch release record](PROJECT_STATE.md#larger-curriculum-and-dictionary-batch-release) for scope, sources, checksum, verification, and rollback references.

## Local Batch 03 review snapshot

**Verified locally and ready for review, not published or deployed:** **33 families / 104 skills /
215 standards / 84 legacy mappings**, adding eight records and ten version-1
standards to the 96-record production baseline. Six existing family descriptions
are clarified without new families, categories, IDs for existing records, or
Driving scope. The automated comparison against `7193572` confirms all 96 earlier
records are identical, and the legacy mapping file and published Dictionary seed
are byte-identical.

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

[Dictionary Batch 03](../curriculum/dictionary/batch_03_drafts.json) contains
**25 private drafts**, 13 with automatic contextual matching disabled. Published
meanings remain **111**. New skill footers use existing published slugs only.
Validator checks, 26 focused tests, analysis, the preservation comparison, and the
local WebAssembly/JavaScript build pass. All eight bundled curriculum files match
source; the 111-meaning public Dictionary asset is unchanged and private drafts
are excluded. The canonical import bundle is exported. See
[Project State](PROJECT_STATE.md#local-batch-03--release-preparation) for source
references and the review snapshot; this local integration is not a production
release or permission to publish the private Dictionary archive.

The original review below used the version-controlled curriculum at `d610f48`: 33 families, 84 skills, 187 difficulty-level standards, and 84 legacy mappings. It enumerated all skill records and compared the candidates with the full relevant standards, components, and `learningGuide` content. That historical review does not establish production publication status or provide veterinary or specialist training protocols; the later release and local Batch 03 checkpoints above are separate.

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

**Owner decision:** the category model currently allows Horse only `In_Hand` and `Mounted` ([validator](../functions/curriculum_validator.js)); vehicle work is not accurately described as either. Decide how driving belongs in navigation/schema before authoring practical records. Do not put it in Horse `Other`, label it Mounted merely to pass validation, or hide it inside Advanced Ground Driving. This is a separately scoped architecture/curriculum task with specialist safety review.

## Resolved historical findings excluded from the backlog

Current files already provide Introductory Rider Leading at walk, Introductory Rider Longeing with no compulsory canter, Introductory Turn on the Haunches in-hand, Introductory Rider Transitions, and Introductory Rein Back for both subjects. Those are verified in `rider.in_hand.leading`, `rider.in_hand.longeing`, `rider.in_hand.yield_forequarters`, `rider.mounted.transitions`, `rider.mounted.rein_back`, and `horse.mounted.rein_back`. They must not be proposed again from historical Section 9 findings.

Likewise, basic seat/balance, emergency recovery, hoof handling, cooperative care, body language, fear/confidence, pain recognition, conditioning, session planning, and humane learning theory already have substantial current coverage. Pole bending, barrel layouts, ground poles, tarps, and object variations remain applications of existing capabilities. Their presence does not justify duplicate skills.

## Next decision and implementation boundary

The **Contact/Connection, disease-prevention, Ambling Gaits, and Jumping updates** are published. The prior larger curriculum batch above is published as `rev_000010`, and its approved Dictionary meanings were published additively; the matching app is deployed and SDK, asset, and live browser checks pass. Local Batch 03 is verified and ready for review, with no publication or deployment. Driving remains open for community feedback; Renvers needs a precise capability boundary. Horse browsing from a Rider profile is allowed without a recording target, with a **Browsing Horse Skills** notice; record Horse progress only from an explicit authorized Horse profile. Keep future UI work focused on a clear primary action and brief, understandable wording. Explain technical terms with plain-language help and published Dictionary meanings rather than changing published meaning or weakening assessment standards.

Before any approved curriculum change: preserve identities and previous titles; assess material standards/version impact; validate local files; export a reviewable bundle; compare with the then-current live revision; and use versioned publication only within explicit release authorization. This report is not such approval.
