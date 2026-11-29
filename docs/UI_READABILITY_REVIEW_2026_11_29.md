# UI Readability Review — 2026-11-29

**Status: deployed with explicit owner authorization as Hosting version `54ecb304e4beadd8`, from commit `eac5fb8`.**
The naming release (`d610f48`, curriculum `rev_000006`, Hosting
`648c9883a6337856`) is already live. This document covers the later request for
clear focus and relatively simple vocabulary suitable for younger users without
weakening equestrian meaning.

## What changed

| Surface | Issue found | Improvement |
|---|---|---|
| Dictionary browse | Contribution buttons, all categories, and the alphabet competed with looking up a word. | Search comes first; category/alphabet browsing opens on request. Active filters and Clear filters stay available when browsing controls are closed. Contribution actions remain available below search. |
| Resource forms | URL, metadata, and thumbnail describe software details rather than the user's task. | Web link, Refresh link details, Preview image, and Website or publisher explain the visible action. Suggested skills replaces algorithm-focused recommendation wording. |
| Skill detail | Several interface headings use formal assessment vocabulary even before the learner reads the standard. | While learning, What Proficient looks like, Progress for this level, and What this level includes. Learning/Proficient, difficulty, and instructor verification retain their established meanings. |
| Skill aliases | Long near-duplicate alias lists competed with the canonical title, safety guidance, and level standard. | Groups larger than three names open through Other names (N); short lists stay visible. Every name remains searchable, and expanding reveals complete previous titles. Expansion resets when selecting another skill. |
| Skill search | Aliases and components are internal editorial terms. | Search skills or other names; underlying search coverage is unchanged. |

All changes reuse existing design tokens, controls, responsive layouts, and glass
surfaces. Resource selection remains keyed by skill ID. No assessment descriptions,
canonical names, difficulty standards, user progress, contributor permissions,
consent behavior, or curriculum records were changed in this UI pass.

## Plain-language approach for future curriculum editing

Keep useful terms such as forehand, hindquarters, diagonal, contact, Proficient,
and Introductory. Explain them through clear sentences, examples, and Dictionary
links rather than replacing them with vague or childish language. Prefer one
observable idea per sentence and a clear verb over a stack of abstract nouns.

These are **editorial examples for owner review**, not changes made to curriculum:

| Existing skill | Current summary wording | Possible plain-language direction |
|---|---|---|
| Horse In-Hand Turn on the Forehand (`horse.in_hand.yield_hindquarters`) | “The horse's calm comprehension, emotional composure, and coordinated hindquarter crossing…” | “The horse calmly steps its hindquarters sideways around a mostly steady forehand when asked from the ground.” Keep calmness and crossing-step details in the appropriate level explanation. |
| Horse Mounted Trot (`horse.mounted.trot`) | “a symmetrical two-beat diagonal trot or jog…adjustable self-carriage” | “The horse carries a rider in a steady two-beat trot or jog, with diagonally opposite legs moving together.” Explain balance and self-carriage as the levels develop. |
| Progressive Training & Conditioning (`rider.theory.progressive_conditioning`) | “respecting tissue adaptation timelines” | “Building strength, stamina, coordination, and confidence gradually, with enough time for the horse's body to adapt and recover.” |

Do not apply a bulk simplification to standards. Any edit that changes what
Proficient requires needs trainer review and the existing versioning process.
A child's reading level must not be confused with the safety judgment, physical
ability, or supervision needed to practice a skill.

## Verification and previews

Focused tests cover Dictionary search, hidden/expanded filters, active-filter
clearing, synonyms, existing contributor flows; Resource editing/sharing and skill
selection; and alias reveal/reset, level guidance, and V2 navigation. Mobile and
desktop previews in light/dark themes were inspected where applicable.

Preview artifacts are under `/tmp/hrc-ui-readability/` and `/tmp/hrc-ui-wording/`.
They are local review files, not version-controlled assets or production screenshots.
Whole-project Flutter analysis and the final local WebAssembly/JavaScript release
build passed. The UI release was deployed and verified on both production domains. Rollback channel `pre-ui-readability-20261129` preserves previous Hosting version `648c9883a6337856`. Curriculum remains `rev_000006`.

## Recommended next decision

Review the separate [skill coverage findings](SKILL_COVERAGE_REVIEW_2026_11_29.md).
Start with the Contact/Connection teaching route, then choose one genuinely new
practical capability area if expansion is wanted. The owner approved this UI release and then authorized Contact/Connection clarity
within existing skills. That curriculum work is tracked separately in
[the Contact/Connection update](CONTACT_CONNECTION_UPDATE.md); other proposed
capability expansions remain unapproved.
