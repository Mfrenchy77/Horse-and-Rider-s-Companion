# Antigravity review and release for the Skill Tree scope follow-up

Review the prepared curriculum and app changes for Horse and Rider's Companion.
Fix findings within this scope, then publish the reviewed curriculum and deploy
the matching app to Firebase under the owner's workflow in `AGENTS.md`.

Use the commit containing this prompt on `codex/skill-tree-scope-followup`
in `/tmp/hrc-scope-followup.G7OdJ5`. The delta starts at `9ac2f92`, which
includes Antigravity's published Dictionary wording release. If additional
changes have landed, reconcile the delta in a clean worktree before building.

## Review the prepared changes

| Existing skill | Subject and category | Revised standard |
| --- | --- | --- |
| Trailer Loading | Rider In-Hand | Intermediate v2 → v3 |
| Trailer Loading | Horse In-Hand | Intermediate v2 → v3 |
| Trot | Rider Mounted | Intermediate v3 → v4, Advanced v2 → v3 |
| Canter | Horse Mounted | Intermediate v2 → v3 |
| Shoulder-In | Horse Mounted | Advanced v2 → v3 |

- Trailer Loading now follows the actual trailer and restraint system. Check
  that the Rider criteria place equipment checks and safe sequencing with the
  handler, and Horse criteria assess calm entry, waiting, and exit. Check the
  safety language against the relevant equipment. [BHS loading and unloading](https://www.bhs.org.uk/go-riding-and-learn/riding-out-hacking/transporting-your-horse/loading-and-unloading/),
  [Ifor Williams HB Range](https://www.iwt.co.uk/products/horsebox/hb-range/),
  [Sundowner Super Sport](https://www.sundownertrailer.com/tlr-SuperSportBP.html).
- Review Trot's balanced position for the task and riding style, retained
  posting diagonals where riders post, and distinct Advanced criteria. Check
  Canter on suitable curves and Shoulder-In over a suitable distance for clear
  evidence of balance, rhythm, and movement quality.
- Rider and Horse Longeing each gain one Advanced example. The Horse Behavior &
  Welfare family description names senses and rest. These changes leave the
  associated assessment standards at their existing versions.
- Search with no matches offers **Suggest a name or example**. Check desktop
  and mobile, a matching search, Rider and Horse context, and guest sign-in.
  Verify that general suggestions require a type and skill-level suggestions
  still open with the existing example type. Verify a submission in a local
  test or emulator.

Review evidence is in `build/curriculum/scope_followup_verification.json`.
The prepared curriculum has 39 families, 137 skills, 286 standards, and 84
legacy mappings. Seven skill records change, with six version increments and
280 identical standards. Retain all existing IDs, difficulty levels, progress,
and instructor verifications. Verify the existing “Verified under Standard”
indicator with an earlier-version fixture. Use the existing review flow for
community submissions.

## Publish and verify

Refresh the production baseline on Firebase project
`horse-and-riders-compani-d2bd4`. The release records show active
`rev_000018`, checksum
`8fa9f5cff6df6abfa57d2beb9c42652b8122220a39962981ec93b9b257c73276`, and
Hosting `1ad199b9995aeae3`. The local base reproduces that curriculum checksum.
Confirm the active revision, export it for rollback, and verify a Hosting
rollback channel. Preserve any existing draft work. The Dictionary wording
release is already recorded at 283 meanings, catalogue version 39. This
handoff covers curriculum publication and Hosting deployment, with no
Dictionary publication, Functions or rules deployment, or custom-claim changes.

Regenerate the reviewed bundle with
`node tool/export_curriculum_v2.js --bundle --write --out-file build/curriculum/scope_followup_import.json`.
The prepared checksum is
`dd2979cb6f8e553b5d4d66072a828bc597ff0bd4b0da8a80be6531abc99ad48a`.
The validator reports an approximately 800 KiB draft. Confirm the final payload
passes the existing size checks. The legacy-ID validator uses the local
`migrate_working_dir/skills_snapshot.json`. Run the checks listed in the review
evidence, then build with
`flutter build web --release --wasm --no-pub --dart-define-from-file=web_build_config.json`.

Use the versioned Admin draft and revision workflow to publish the full
reviewed curriculum. Deploy the matching app to Firebase Hosting. Compare the
fresh published revision with the reviewed source and confirm publication is
idle and the draft is cleared. Verify both live domains and their ten curriculum
assets, public Dictionary seed, and approved Driving icons against the build.
Open both subjects' revised Trailer Loading, representative Mounted levels,
the Advanced Longeing examples, and the empty-search and guest paths. Use
read-only production checks for progress and verification.

Report the reviewed commit, any corrections, checks, active revision and
checksum, Hosting version, and rollback references. Update `docs/PROJECT_STATE.md`
from verified results. GitHub pushes require separate owner authorization.
