# Antigravity review for chunked curriculum drafts

Review implementation commit `ab0f88a` on
`codex/chunked-curriculum-drafts` in `/tmp/hrc-chunked-drafts`, based on
`main` at `8f83230`. Fix findings within the draft-storage scope. The live
curriculum and Dictionary remain on hold.

## Review the storage and compatibility

The updated Flutter admin client opts into the chunked storage format. A
small manifest remains at `SkillTreeCurriculumDrafts/default`, with checksummed
parts in its private `Chunks` subcollection. Verify that ordinary clients
cannot read or write those parts and that the fetch callable requires a
verified administrator. The manifest and parts should be read as one
consistent snapshot and saved or removed atomically.

Verify loading an existing inline draft and converting it on the next save
from the updated client. Confirm that an old admin client cannot overwrite,
discard, or publish a chunked draft. Check import, save, preview, publish,
resume, discard, and rollback. Check that changes to the working draft are
blocked while publication is in progress or awaiting recovery. Confirm the
existing schema and identity checks still apply and that each saved skill
and standard retains its original identity.

The modern client and backend accept a validated payload up to 4 MiB. The
storage uses parts of at most 256 KiB and leaves room to replace the previous
parts in one Firestore transaction. Verify with the current 39-family,
137-skill curriculum and a larger valid test copy. Test Unicode text,
corrupt or missing parts, authorization, and preservation of Rider and
Horse progress and instructor verifications. [Firestore limits](https://firebase.google.com/docs/firestore/quotas)
and [Cloud Functions limits](https://firebase.google.com/docs/functions/quotas).

## Local verification

The local checks passed 30 Node tests and 36 Flutter tests. Functions lint,
Flutter analysis, and the JS/WASM release build passed. The emulator saved
and reloaded the current 819,542-byte draft in four parts and the larger
1,348,679-byte draft in seven parts. Rider and Horse progress and
instructor verifications were preserved. The ten curriculum assets,
public Dictionary seed, and four Driving SVGs match the base build inputs.

See `build/draft-size-review/verification.json` and `emulator.log` for details.
Run the focused Node and Flutter tests, Functions lint, Flutter analysis,
the local Firestore and Auth emulator workflow, and a clean matching web
build after review. The emulator script requires a `demo-` project and local
emulator hosts. Keep test curriculum, seeded users, and test progress there.

```bash
firebase emulators:exec --only firestore,auth --project demo-hrc-chunked-drafts \
  'node functions/test/curriculum_revisions_emulator.js'
```

## Release scope and rollback

The review and release scope is the draft-storage code and matching admin
client. Check the project `horse-and-riders-compani-d2bd4` and refresh the
read-only baselines for Hosting, active curriculum, and Dictionary. The
latest recorded baseline is Hosting `fdd2fb72bbfd9541`, active revision
`rev_000019` with 39 families, 137 skills, 286 standards, 84 legacy mappings,
and Dictionary catalogue version 39 with 283 meanings. Save a verified
Hosting rollback point and identify the previous Functions source.

If releasing under the existing owner-authorized workflow, deploy the scoped
Functions before the matching Hosting client. Include
`fetchSkillTreeCurriculumDraft`, `saveSkillTreeCurriculumDraft`,
`discardSkillTreeCurriculumDraft`, `publishSkillTreeCurriculumDraft`,
and `rollbackSkillTreeCurriculumRevision`. Have administrators refresh
the app before working on a chunked draft. Verify
the new fetch endpoint rejects unauthenticated requests and that the updated
client can still read any saved inline draft. Leave publishing flags, rules,
custom claims, active curriculum, and Dictionary unchanged. Verify the
active revision, Dictionary version, and hosted content assets again. Conduct
draft save, discard, publish, resume and rollback exercises in the emulator.

For rollback, check for an existing chunked draft before reverting any
draft Functions. Preserve an exact copy through the verified-admin fetch
endpoint and keep compatible Functions available until the draft has a
verified recovery path. Hosting can be rolled back independently while the
compatible Functions remain deployed. Do not replace a real draft for a
production smoke test.

Record the reviewed commit, fixes, local checks, and any separately verified
release evidence in `docs/PROJECT_STATE.md`. GitHub pushes require separate
authorization.
