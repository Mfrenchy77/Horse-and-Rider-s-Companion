# Canonical Naming Publication Review

Published 2026-11-29 after explicit owner authorization. **Curriculum revision `rev_000006`** is completed and immutable; **Hosting version `648c9883a6337856`** serves client commit `d610f48`.

- Target: `horse-and-riders-compani-d2bd4`.
- Published baseline read-only export: **rev_000005**, 33 families / 84 skills / 187 standards.
- Published checksum: `c5cbc979a56e4835e08a249911b6b35e06a0ed2c16760228df081443f03ca2b9`.
- Prepared bundle checksum: `e14916dc16064359eb3ab9e3453c93a5b8493d5e6302d3a62ea5eba058ee4d34`.
- Bundle: `build/curriculum/skill_tree_v2_import.json` (generated locally, not committed).
- Diff against the published revision: **29 existing skills renamed; only name and aliases differ**.
- Every complete previous title is retained as an alias; no existing aliases removed.
- Skill IDs, Subject, Category, families, relationships, legacy mappings, learning guides, difficulty levels, assessments and standard versions are unchanged.
- Flutter bundles the same curriculum files. The application label and Resource matching fixes require a client release separately from curriculum publication.

| Stable skill ID | Published title | Prepared canonical title |
|---|---|---|
| `horse.in_hand.catching_turnout` | Catching, Haltering & Turnout (Horse) | **Catching, Haltering & Turnout** |
| `horse.in_hand.leading` | Leading & Halter Response | **Leading** |
| `horse.in_hand.longeing` | Longeing (In-Hand) | **Longeing** |
| `horse.in_hand.obstacles_outings` | In-Hand Obstacles & Outings (Horse) | **Obstacles & Outings** |
| `horse.in_hand.sidepass_in_hand` | Lateral Yielding / Sidepass (In-Hand) | **Sidepass** |
| `horse.in_hand.yield_forequarters` | Yielding the Forequarters (In-Hand) | **Turn on the Haunches** |
| `horse.in_hand.yield_hindquarters` | Yielding the Hindquarters (In-Hand) | **Turn on the Forehand** |
| `horse.mounted.canter` | Canter (Under Saddle) | **Canter** |
| `horse.mounted.counter_canter` | Counter-Canter (Under Saddle) | **Counter-Canter** |
| `horse.mounted.flying_lead_changes` | Flying Lead Changes (Under Saddle) | **Flying Lead Changes** |
| `horse.mounted.leg_yield` | Leg Yield (Under Saddle) | **Leg Yield** |
| `horse.mounted.object_handling` | Object Handling (Under Saddle) | **Object Handling** |
| `horse.mounted.rein_back` | Rein Back (Under Saddle) | **Rein Back** |
| `horse.mounted.shoulder_in` | Shoulder-In (Under Saddle) | **Shoulder-In** |
| `horse.mounted.sidepass` | Sidepass (Under Saddle) | **Sidepass** |
| `horse.mounted.steering_navigation` | Steering & Navigation (Under Saddle) | **Steering & Navigation** |
| `horse.mounted.terrain_obstacles` | Terrain & Obstacle Negotiation (Under Saddle) | **Terrain & Obstacle Negotiation** |
| `horse.mounted.transitions` | Transitions (Under Saddle) | **Transitions** |
| `horse.mounted.travers` | Travers (Haunches-In, Under Saddle) | **Travers** |
| `horse.mounted.trot` | Trot (Under Saddle) | **Trot** |
| `horse.mounted.turn_on_forehand` | Turn on the Forehand (Under Saddle) | **Turn on the Forehand** |
| `horse.mounted.turn_on_haunches` | Turn on the Haunches (Under Saddle) | **Turn on the Haunches** |
| `horse.mounted.walk` | Walk (Under Saddle) | **Walk** |
| `rider.in_hand.obstacles_outings` | In-Hand Obstacles & Outings | **Obstacles & Outings** |
| `rider.in_hand.sidepass_in_hand` | Sidepass (In-Hand) | **Sidepass** |
| `rider.in_hand.turn_on_forehand` | Turn on the Forehand (In-Hand) | **Turn on the Forehand** |
| `rider.in_hand.yield_forequarters` | Turn on the Haunches (In-Hand) | **Turn on the Haunches** |
| `rider.mounted.half_halt` | Half-Halt (Rebalancing) | **Half-Halt** |
| `rider.mounted.travers` | Travers (Haunches-In) | **Travers** |

## Release Evidence and Rollback

The authenticated administrator imported the bundle through the application, reviewed 29 name/alias-only modifications (zero additions, retirements, removals, or family changes), saved the draft, and published through the versioned workflow. A read-only export verified the new revision checksum; the compatibility collections have that same checksum, publication state is idle, and the draft is cleared. The direct-upsert publisher was not used.

Publication notes: "Standardize 29 canonical skill titles across existing Rider/Horse and Mounted/In-Hand records. Preserve complete previous titles as searchable aliases. No changes to IDs, families, difficulty levels, assessments, standard versions, progress, or instructor verifications. Client commit d610f48."

The release web build passed before deployment. Six HTTP artifact checks verified exact deployed bootstrap, JavaScript, and Horse In-Hand curriculum bytes against the build on both production domains. Live UI search verified an old name returns its canonical title and separate context.

Rollback: restore curriculum `rev_000005` through Revision History; previous Hosting version `2cf8b53600518bb4` is preserved in channel `pre-canonical-naming-20261129`. No Functions, security rules, custom claims, profiles, progress, or verifications were changed by this release. Nothing was pushed to GitHub.

Raw export `--check` reports JSON ordering differences in the source files; normalized content checksums and per-ID field comparison match. This is formatting, not an outstanding curriculum content difference.
