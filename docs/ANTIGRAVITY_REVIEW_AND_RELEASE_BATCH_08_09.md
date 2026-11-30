# Antigravity — review, fix, and release Batch 08/09

You are taking over the prepared Horse and Rider's Companion work for independent
review and release. The owner has explicitly chosen this workflow: **Codex
prepares and tests locally; Antigravity assesses the work, fixes scoped findings,
then publishes the content and deploys the matching app to Firebase.** Complete
that workflow without another routine deployment-confirmation request. Report
verified results and any material issue you cannot resolve safely.

## Repository and release scope

- Repository: `/home/matteo/Pictures/Projects/Horse-and-Rider-s-Companion`.
- Read `AGENTS.md` and current `docs/PROJECT_STATE.md` first.
- Batch 08 content: local commit `6d94c32`.
- Batch 09 content: local commit `8dfc6e6`.
- Include the subsequent local audit-fix/handoff commit containing this file.
  Inspect `git log` and pin that commit plus your reviewed corrections as the
  release source. Preserve unrelated `.firebase/hosting.YnVpbGQvd2Vi.cache` and
  `output/` changes. Build from a clean checkout/worktree of the selected source,
  rather than from another agent's changing working tree or cached `build/web`.
- Production Firebase project: **`horse-and-riders-compani-d2bd4`**.
- Production domains: `https://horseandriderscompanion.com` and
  `https://horse-and-riders-compani-d2bd4.web.app`.
- This authorizes scoped Firebase publication/deployment. GitHub pushes still
  require separate, explicit owner authorization.

## What to assess and release

**Curriculum:** publish the complete combined source at **39 families, 137
skills, 283 level standards, and 84 legacy mappings**, preserving Driving.
Batch 08 adds Equine Senses & Perception, Equine Sleep & Rest, Disease Prevention
Planning, and four Introductory levels: Rider/Horse Mounted Sidepass, Rider
Half-Halt, and Rider Trailer Loading. Batch 09 adds Advanced to the existing
Rider Riding with Others skill for planning, briefing, and leading a small
prepared group in a familiar controlled setting. Check meaningful level
boundaries, humane/plain-language teaching, appropriate adult support, and
independent Rider/Horse assessment. All 273 standards from the Driving release
must remain intact; retain IDs, versions, legacy mappings, progress, and
verification. Sidepass, Leg Yield, and Half-Pass remain distinct skills; the
owner accepted the path/alignment rationale in Curriculum Guide Case Study C.

**Dictionary:** review the pending **34 meanings** in:

- `curriculum/dictionary/driving_drafts.json` — 9.
- `curriculum/dictionary/batch_08_drafts.json` — 15.
- `curriculum/dictionary/batch_09_drafts.json` — 10.

Assess meaning, sources, examples, alias ambiguity, and contextual flags. Correct
issues before publishing. A review-only candidate and summary are prepared at
`build/curriculum/dictionary_review_candidate_08_09.json` and the matching
`_summary.json`; regenerate from the archives if absent or after edits. Expected
public total is **269** if all 34 are approved, from the currently recorded 235.
The new projections must contain only approved public fields; keep editorial
notes, source research, review history, and private identities in the private
archives. Nineteen of the new meanings are manual-only. Preserve every existing
live Dictionary document, including timestamps, media, and attributions. The
235 earlier source objects retain historical starter metadata; do not rewrite
them or mistake that for permission to publish new private editorial fields.

**App audit fixes:** independently check the supplied audit findings and the
local corrections:

1. Desktop Explore → linked Horse skill → browser/system Back restores the
   Rider origin and selected difficulty. Repeated Back steps verification grid
   → My Skills → Explore before leaving the route.
2. Changing Category or entering a nonempty search clears stale My Skills return
   state. Related Skills remain within the viewed Subject; intentional Horse
   browsing from a Rider profile remains read-only.
3. Proficient profile chips, suggested skills, and progress rows show Category
   and difficulty separately from the canonical title, including accessible
   context. Same-name Mounted/Driving skills still navigate by their exact IDs.
4. Lower Related Skill chips show the destination Category on cross-Category
   links. Mobile and desktop navigation remain correct.
5. Resource recommendations recognize precise Driving phrases while retaining
   Ground Driving and on-foot harness preparation. Drawing a cart/vehicle/load
   is Driving even when the person is on foot. Ordinary “taking out,” “putting
   to,” or “driving” wording must not invent a vehicle match. Resource Category
   filters follow All, Husbandry, In-Hand, Mounted, Driving, Theory & Knowledge.

Keep the owner-approved Antigravity SVGs from `15e4295`. No new artwork is needed.
Future artwork requests go to Antigravity. Fix concrete issues within this scope;
avoid unrelated refactors or new curriculum categories.

## Verification and release

Codex evidence is under `build/curriculum/batch_08_*`, `batch_09_*`, and
`audit_*`. The prior supplied review is retained at
`build/review/antigravity_driving_audit_2026_11_29.txt`. These files are local
evidence, not proof of the then-current production state. Regenerate missing
artifacts and read the final checks in Project State. Run focused checks for
any corrections you make, plus relevant analysis and the release build.

Before production writes, confirm the exact Firebase target and read back the
current live revision, Dictionary catalogue, and Hosting version. Recorded
baseline is `rev_000016`, **39/134/273/84**, checksum
`9cdbcd5bc631fc073180a3cba6d8b60553b9759fe0bd1c89c27981f26ffeb78b`,
Dictionary **235/version 12**, and Hosting `8557b88809fb0b89`. If production has
moved, reconcile the new baseline without overwriting intervening work. Export
curriculum and complete Dictionary backups and save/verify a rollback Hosting
channel before the release.

There is a known live mismatch: Hosting fallback has **134 skills/277 standards**
because four Batch 08 levels entered three assets, while active revision 16 has
273 standards. Resolve this by publishing the intended complete curriculum and
deploying its matching assets. Verify all ten curriculum JSON assets against
the final active revision, not merely against a mutable working directory.

Use the existing **versioned curriculum draft/revision publication workflow**
and its preservation validation. Do not use raw compatibility-collection upserts
as a substitute for activating an immutable revision. The prepared full import
is `build/curriculum/batch_09_import.json`, checksum
`b9386b74448e29e4a3b7c18817c41f913f0cc2f6a3e00f938a6f895ab00a7562` before
your edits. Regenerate it after corrections. Never publish the obsolete
pre-Driving filtered review bundle over the active Driving curriculum.

After Dictionary review, prepare the sanitized published projections in
`functions/dictionary_seed.json`, update publication-aware tests, and commit the
reviewed release source locally. The existing Dictionary publisher reads that
fixed seed path; it has no alternate-seed argument. Use its separate backup
operation, then default additive publication without `--overwrite-existing` or
`--sync-editorial` for these additions. Expected result against the recorded
baseline is **34 created, 0 updated, 235 complete earlier documents preserved**.
Verify the catalogue and full read-back, stable URLs, flags, and links.

Build the final reviewed source after seed/curriculum changes:

```bash
flutter build web --release --wasm --no-pub --dart-define-from-file=web_build_config.json
```

The current Codex build intentionally still bundles the published 235-entry
Dictionary; rebuild after your reviewed publication projections. Validate JS,
WASM, MJS, bootstrap, all ten curriculum assets, the final public Dictionary
seed, and four approved Driving SVGs. Private archives/proposals must remain
excluded. No Functions/rules/custom-claims changes are prepared in this handoff;
deploy only components actually required by your reviewed changes. The older
all-components rollout runbook describes an earlier migration, not a requirement
to redeploy unchanged rules or Functions for this client/content release.

Deploy the matching Hosting bundle to the named project and verify public
byte/hash parity on both production domains. Review mobile and desktop live
behavior for Back, same-name profile/search/Related Skill context, Driving
recommendations, new levels, and Dictionary lookup. Do not create learner
progress or verification records just to test the release. Use emulators for
any backend/security test if your fixes require one.

Finish with a concise report: corrections made, source commit(s), focused test
results, active curriculum revision/counts/checksum, Dictionary result/catalogue
version, Hosting version/time, both live URLs, rollback references, remaining
limitations, and confirmation that the fallback discrepancy is resolved. Update
Project State with observed production facts and retain generated evidence
outside Git.
