# Contact / Connection — Existing-Skill Teaching Update

**Status: implemented locally for review; not published.** The owner authorized
clarifying Contact/Connection within existing skills after deploying the reviewed
UI. The UI release is live as Hosting `54ecb304e4beadd8` from `eac5fb8`.
Production curriculum remains `rev_000006`.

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

## Verification and publication preparation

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
- Published baseline checksum:
  `e14916dc16064359eb3ab9e3453c93a5b8493d5e6302d3a62ea5eba058ee4d34`.
- Prepared curriculum checksum:
  `09dbcd1dee7fd3ee830451ca00d2e1cb0e89195d12e72fc4f2f389777fb76d56`.

Regenerate the separate bundle with:

```sh
node tool/export_curriculum_v2.js --bundle --write --out-file build/curriculum/contact_connection_import.json
```

No Contact/Connection production draft import, publication, or additional client
deployment was performed. For a future approved release, recheck the active
revision, review this teaching-only diff, then use the existing Admin Draft and
versioned publication workflow. Release the matching client if search-match hints
are to be included. The earlier UI deployment authorization is recorded separately
from this prepared curriculum update.

## Editorial references

The [Curriculum Guide](SKILL_TREE_CURRICULUM_GUIDE.md),
[Develop This Skill guide](DEVELOP_THIS_SKILL_EDITORIAL_GUIDE.md), and existing
`rein-contact` Dictionary entry govern scope, inclusive language, and standards
preservation. The [British Horse Society's tack guidance](https://www.bhs.org.uk/go-riding-and-learn/stable-mates/tack-fit/)
also supports the welfare importance of soft, elastic rein contact. Its equipment
and discipline-specific material was not turned into universal assessment requirements.
