# Skill coverage review — 2026-11-29

**Review status:** Contact/Connection was published as `rev_000007` with matching app `d9fcfaf`; see [the release update](CONTACT_CONNECTION_UPDATE.md). The owner subsequently authorized disease-prevention teaching within Health Monitoring and Stable Care, followed by its production release. That update is now published as `rev_000008` with matching app `7ad5c3c`. See [Project State](PROJECT_STATE.md#disease-prevention-teaching-update) for its scope, sources, verification, and rollback record. Other curriculum expansions remain proposals, and Driving category placement awaits feedback from the owner's driving friends. This review itself changed no curriculum records or progress.

This review uses the version-controlled curriculum at `d610f48`: 33 families, 84 skills, 187 difficulty-level standards, and 84 legacy mappings. It enumerates all skill records and compares the candidates below with the full relevant standards, components, and `learningGuide` content. It does not establish production publication status or provide veterinary or specialist training protocols.

The governing order is [Curriculum Guide, Section 3](SKILL_TREE_CURRICULUM_GUIDE.md): **alias → educational component → variation/application → difficulty level → new skill → family**. Rider and Horse remain separate learners. No counterpart is added just to fill a gap in a table, and no discipline becomes compulsory.

## Recommended focus

The original first priority, **making Contact/Connection easier to find and learn**, is now published within existing skills. The next small teaching update, **preventing disease spread**, is also published within Health Monitoring and Stable Care. Neither needed a new skill or additional assessment requirements.

The other four candidates below are a short backlog, not a recommendation to implement five projects together. Preventing disease spread can first be strengthened inside existing content. Practical ambling gaits, jumping, and vehicle driving have more substantial assessment gaps and require the owner's curriculum decisions before authoring.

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

**Proposed scope:** consider a practical **Ambling Gaits** capability in the existing Rider/Horse `*.mounted.gaits_rhythm_transitions` families, with family descriptions adjusted only if approved. Human assessment would cover following and cueing the horse's appropriate gait without using the reins for balance. Equine assessment would cover comfortable, recognizable gait and calm responsiveness to appropriate transitions. These are distinct subject outcomes, so each proposed record must be justified independently. Preserve Walk, Trot, and Canter identities and standards.

**Owner decisions:** whether one well-bounded skill can assess the applicable natural gait on an individual horse, or whether particular gaits need separate standards/records; and which observable levels are genuinely meaningful. Do not require someone to demonstrate every breed's gait, call all gaited movement the same footfall pattern, or add three levels by default. Specialist input should precede final wording. This is optional capability tracking, not a universal progression requirement.

## 4. Jumping: beyond existing ground-pole applications

`rider.mounted.terrain_obstacles` and `horse.mounted.terrain_obstacles` explicitly describe ground poles, bridges, tarps, water, slopes, and varied terrain. Their full standards and guides cover walk crossings, trot ground-pole lines, and appropriate canter terrain work. `rider.mounted.seat_balance` teaches light/two-point seat. None explicitly assesses a prepared jumping approach, following flight, and balanced landing as a complete capability.

The [Curriculum Guide, Section 3.2](SKILL_TREE_CURRICULUM_GUIDE.md) already identifies “Jumping / Over Fences” as a possible genuinely distinct skill. This supports a proposal; it does not authorize publication.

**Proposed scope:** **Jumping**, with separate, justified Rider/Horse outcomes. Rider: maintain an appropriate approach, independent balance and following hands through a small suitable jump, then regain balanced direction afterward on a prepared horse. Horse: approach, leave the ground, clear a suitable simple obstacle, and land calmly in balance with a competent rider. Introductory scope could be a simple individual effort; further levels must add meaningful coordination or judgment rather than just greater height. Final standards require trainer review.

**Owner decisions:** whether this is a current foundational priority; where to draw the boundary from Terrain & Obstacles; and whether to expand that existing family's description or establish a distinct Jumping family if a coherent curriculum warrants it. Do not silently reinterpret existing terrain standards as jump proficiency or create a new skill for every fence type.

## 5. Vehicle driving: a real gap with an architectural decision

`rider.in_hand.ground_driving` in [Rider In-Hand](../curriculum/v2/skills_rider_in_hand.json) defines “Directing a horse from on foot … using two long lines.” Its Advanced standard remains ground driving at walk/trot. `horse.in_hand.ground_driving` in [Horse In-Hand](../curriculum/v2/skills_horse_in_hand.json) assesses comfortable long-line equipment, movement, and steering. Full learning guides remain on foot; they prepare for driving rather than assess working with an attached vehicle.

`rider.theory.tack_fit_function` already includes harness fit, so basic harness explanation is not a missing theory capability. However, harnessing/vehicle preparation, coordinated hitching/unhitching, and controlling a horse-drawn vehicle are not established practical assessments in the current records.

**Proposed scope:** prepare a separate driving curriculum brief, beginning with meaningful human equipment/safety competence and the distinct driver/horse movement outcomes, rather than publishing a single omnibus skill. Retain existing Ground Driving IDs and meaning. No vehicle exercise or hitching procedure is prescribed by this review.

**Owner decision:** the category model currently allows Horse only `In_Hand` and `Mounted` ([validator](../functions/curriculum_validator.js)); vehicle work is not accurately described as either. Decide how driving belongs in navigation/schema before authoring practical records. Do not put it in Horse `Other`, label it Mounted merely to pass validation, or hide it inside Advanced Ground Driving. This is a separately scoped architecture/curriculum task with specialist safety review.

## Resolved historical findings excluded from the backlog

Current files already provide Introductory Rider Leading at walk, Introductory Rider Longeing with no compulsory canter, Introductory Turn on the Haunches in-hand, Introductory Rider Transitions, and Introductory Rein Back for both subjects. Those are verified in `rider.in_hand.leading`, `rider.in_hand.longeing`, `rider.in_hand.yield_forequarters`, `rider.mounted.transitions`, `rider.mounted.rein_back`, and `horse.mounted.rein_back`. They must not be proposed again from historical Section 9 findings.

Likewise, basic seat/balance, emergency recovery, hoof handling, cooperative care, body language, fear/confidence, pain recognition, conditioning, session planning, and humane learning theory already have substantial current coverage. Pole bending, barrel layouts, ground poles, tarps, and object variations remain applications of existing capabilities. Their presence does not justify duplicate skills.

## Next decision and implementation boundary

The **Contact/Connection teaching route** is now published within existing skills. Choose a practical coverage priority from the remaining backlog if the owner wants curriculum expansion. Keep future UI work focused on a clear primary action and brief, understandable wording. Explain technical terms with plain-language help or Dictionary links rather than changing published meaning or weakening assessment standards.

Before any approved curriculum change: preserve identities and previous titles; assess material standards/version impact; validate local files; export a reviewable bundle; compare with the then-current live revision; and use versioned publication only within explicit release authorization. This report is not such approval.
