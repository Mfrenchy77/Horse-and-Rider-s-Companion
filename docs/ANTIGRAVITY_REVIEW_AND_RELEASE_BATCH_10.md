# Antigravity review and release for Batch 10

Review Batch 10 for Horse and Rider's Companion, correct findings within its
scope, and release the reviewed curriculum, Dictionary definitions, and matching
app. Follow the owner's workflow in `AGENTS.md`.

The prepared changes are on the local `codex/batch-10` branch in
`/tmp/hrc-batch-10.tgc2aV`, starting at `2d31a81`. Use the commit containing this
handoff to identify the Batch 10 delta. Batch 08/09 has its own release in
progress. Once that release is verified, apply the Batch 10 changes to its
reviewed source in a clean worktree. Preserve any corrections made during that
review and recalculate the expected counts and checksums from the reconciled
source. The local Batch 10 review import was built from `2d31a81` plus Batch 10.
Regenerate the publication bundle from the combined reviewed source.

During preparation, Antigravity's Batch 08/09 source commit `affeac5` added the
269-entry public seed and its test updates on `main`. Use the source from the
completed release and confirm the actual Firebase catalogue before publication.

## Review

Read the Batch 10 entry in `docs/PROJECT_STATE.md` for the scope, assessment
rationale, source references, and local verification. Check that each added
level or skill has an observable outcome and fits its existing family. Keep
Rider and Horse assessments independent. Confirm that prior IDs, family
assignments, standards and versions, and all 84 legacy mappings carry forward.

Review `curriculum/dictionary/batch_10_drafts.json` against the actual published
catalogue and the Batch 08/09 editorial decisions. Each draft has source and
curriculum usage notes for review. Check plain-language definitions, search
aliases, examples, manual lookup flags, and skill and term links. Project the
approved meanings into the fixed public seed path `functions/dictionary_seed.json`
using only public fields. Compare with the local review-only candidate at
`build/curriculum/batch_10_dictionary_review.json` and regenerate the projections
after editorial corrections. Preserve published meanings and their live metadata.
Keep source and editorial notes in the private archive. Update tests that
intentionally distinguish pending drafts from published meanings.

## Publish and verify

Confirm the current active curriculum revision, Dictionary catalogue, and Hosting
version on `horse-and-riders-compani-d2bd4`. Save curriculum and Dictionary
backups and verify a Hosting rollback channel. Use the versioned curriculum
draft and revision workflow to publish the full reviewed curriculum. Use the
Dictionary publisher's additive mode for approved new meanings, with a live
comparison to confirm the precise changes before applying them. Preserve learner
progress and instructor verification.

Rerun the focused curriculum, Dictionary, and learning-guide checks, as well as
analysis for any Dart changes. A fresh worktree needs the locked dependencies
and the project's ignored `migrate_working_dir/skills_snapshot.json` for the
validator's legacy-ID comparison. Build the final reviewed source with
`flutter build web --release --wasm --no-pub --dart-define-from-file=web_build_config.json`.
Validate that the release bundle includes matching curriculum assets, the final
public seed, and the approved artwork. Keep private archives and review artifacts
outside Hosting. Deploy the matching app to Firebase. Check live results on
both domains against the published revision and catalogue, including the ten
curriculum JSON assets, and open representative new levels and definitions.
GitHub pushes require separate owner authorization.

Report the reviewed source commit, changes made during review, test results,
published curriculum revision and counts, Dictionary counts and catalogue version,
Hosting version, and rollback references. Update Project State from verified
production results.
