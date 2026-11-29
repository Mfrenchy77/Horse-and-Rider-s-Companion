# Contact / Connection — Existing-Skill Teaching Update

**Status: published and deployed on 2026-11-29 with explicit owner authorization.**
Contact/Connection is live as curriculum `rev_000007`, with matching app commit
`d9fcfaf` deployed as Hosting `5f8d82cc82dd49f1`. This includes the earlier UI
readability improvements from `eac5fb8`.

## What learners can find and learn

| Existing skill | Teaching/discovery change | Purpose |
|---|---|---|
| Independent Seat, Position & Balance (`rider.mounted.seat_balance`) | Following hands and soft rein feel component; revised introductory exercise; aliases including Rein contact, Elastic contact, Soft contact, and Following hands. | Give the practical hand-independence teaching a clear home without making a separate assessment. The previous component title remains searchable too. |
| Walk (`rider.mounted.walk`) | Taking and giving rein smoothly component at Intermediate; clearer free-walk/working-walk exercise; rein-contact search phrases and Rider Aids link. | Show how to give and gather rein during an existing task while maintaining personal balance and the four-beat walk. |
| Training Principles & the Training Pyramid (`rider.theory.training_pyramid`) | Contact and connection component; direct search aliases; existing Rein Contact Dictionary link and Rider Aids navigation. | Explain physical rein feel and broader whole-body coordination in a flexible framework. Keep trust and fixed head position separate from rein-contact quality. |
| Understanding Rider Aids (`rider.theory.understanding_rider_aids`) | Contact/loose-rein cues component; observation exercise comparing rein styles; search phrases and Walk link. | Explain clear cues, following movement, and release across contact and draped-rein styles. Theory learning remains possible through observation. |

The teaching accepts light contact and loose/draped reins. It does not require
continuous rein pressure, a particular bit/bridle, a fixed head position, or a
single discipline. It focuses on the rider's balance and communication; existing
Horse skills and their separate assessments are unchanged.

Search results retain canonical skill titles. A small secondary hint explains a
component or alias match when the title itself did not match, so searching for
Contact does not imply that the whole Seat/Balance skill was renamed Contact.
The hint does not change search filtering, ordering, selection, or progress.

## Protected fields and scope

The local curriculum contains **33 families, 84 skills, 187 standards, and 84/84
legacy mappings**. Comparison with both Git baseline `eac5fb8` and a fresh read-only
export of published `rev_000006` verifies:

- Exactly four existing Rider skill records changed, in two curriculum files.
- Changes are limited to aliases, educational components, learning guides, and
  three optional, non-locking related-skill links.
- All skill IDs, canonical names, subjects, categories, families, status, available
  difficulty levels, learning/proficient standards, standard versions, and legacy
  mappings are unchanged. Existing aliases and related-skill links were retained.
- No new skills, levels, families, prerequisites, or progress fields were added.
  Every Horse record remains unchanged.
- The existing Dictionary meaning `rein-contact`, its ID/slug, definition, public
  links, editorial workflow, and privacy rules were not edited.

## Verification and release

- CLI curriculum validation passed with no errors.
- All 46 focused tests passed across schema/canonical naming, query routing, learner identities,
  cross-discipline educational language, and Dictionary/skill links. V2 previews
  verify that search opens the existing skill and its teaching content.
- Whole-project Flutter analysis passed with no issues; the local release web
  build (WebAssembly plus JavaScript fallback) passed, and all eight bundled
  curriculum files match the source.
- Local review artifacts: `build/curriculum/contact_connection_review.json` and
  screenshots under `/tmp/hrc-contact-connection/`; generated artifacts are not committed.
- Import bundle: `build/curriculum/contact_connection_import.json`.
- Previous published revision `rev_000006` checksum:
  `e14916dc16064359eb3ab9e3453c93a5b8493d5e6302d3a62ea5eba058ee4d34`.
- Published revision `rev_000007` and matching bundle checksum:
  `09dbcd1dee7fd3ee830451ca00d2e1cb0e89195d12e72fc4f2f389777fb76d56`.

Regenerate the separate bundle with:

```sh
node tool/export_curriculum_v2.js --bundle --write --out-file build/curriculum/contact_connection_import.json
```

The owner explicitly authorized publishing this update and deploying the matching
app. The verified administrator session used Import → Save Draft → Publish through
the existing versioned workflow. The preview showed exactly four modified skills,
zero additions, retirements, removals, or family changes. Its “standard” labels
include the educational components stored inside level records; learning/proficient
requirements and standard versions remain unchanged.

Read-only production verification confirmed `rev_000007` is completed and immutable,
its active snapshot and compatibility collections match the reviewed checksum,
publication state is idle, and the saved draft is cleared. The inventory remains
**33 families, 84 skills, 187 standards, and 84 legacy mappings**.

Hosting `5f8d82cc82dd49f1` released at `2026-11-29T20:48:16.447Z` from the reviewed
build. Eight HTTP comparisons verified the bootstrap, JavaScript, and both changed
bundled curriculum files against local build bytes across
[the owner domain](https://horseandriderscompanion.com) and
[the Firebase domain](https://horse-and-riders-compani-d2bd4.web.app).
Live browser review verified “rein contact” returns the four existing canonical
skill titles with alias/component hints, and the Training Pyramid skill displays
the published Contact and connection explanation. No progress, verification,
Functions, rules, or custom-claim changes were part of the release.

Rollback references: curriculum `rev_000006`; previous Hosting `54ecb304e4beadd8`,
preserved in channel `pre-contact-connection-20261129`. Use the versioned curriculum
workflow and [release runbook](RELEASE_AND_ROLLBACK_RUNBOOK.md) for a rollback.
Future production changes still require owner authorization. Release evidence is
also saved locally in `build/release/contact_connection_release.json` (not committed).

## Editorial references

The [Curriculum Guide](SKILL_TREE_CURRICULUM_GUIDE.md),
[Develop This Skill guide](DEVELOP_THIS_SKILL_EDITORIAL_GUIDE.md), and existing
`rein-contact` Dictionary entry govern scope, inclusive language, and standards
preservation. The [British Horse Society's tack guidance](https://www.bhs.org.uk/go-riding-and-learn/stable-mates/tack-fit/)
also supports the welfare importance of soft, elastic rein contact. Its equipment
and discipline-specific material was not turned into universal assessment requirements.
