# Antigravity review and release for Batch 11

Review and correct Batch 11 for Horse and Rider’s Companion. Publish the
reviewed curriculum and approved Dictionary meanings, then deploy the matching
app to Firebase Hosting under the owner’s workflow in `AGENTS.md`.

Start with local content commit `ff4189e` on `codex/batch-11` in
`/tmp/hrc-batch-11`, based on verified `main` at `d98f216`. Build the reviewed
source in a clean worktree. Keep the Batch 11 branch local and limit the
Firebase release to content publication and Hosting.

## Review the five new standards

| Skill | Subject and level | Existing family |
| --- | --- | --- |
| Haunches-Out | Rider and Horse, Advanced | Mounted · Lateral Movements |
| Rollback | Rider and Horse, Advanced | Mounted · Pivots & Body Control |
| Driving with Others | Rider, Intermediate | Driving · Control & Coordination |

- **Haunches-Out** uses `Renvers` as a searchable alias. Check that inward
  points toward the arena interior or circle centre, outward points away,
  and the inside of the horse’s bend is described separately. Review the
  hindquarters on the outer line and shoulders farther inward. Walk work
  prepares for short stretches of balanced trot in each direction. The batch
  scopes this movement to Mounted because the proposed evidence uses rider
  aids and the horse’s response under saddle. [British Dressage](https://www.britishdressage.co.uk/get-involved/what-is-dressage/paces-and-movements/shoulder-in-renvers-and-travers/)
- **Rollback** connects a balanced stop, a half turn around the hindquarters,
  and a controlled canter or lope away in the opposite direction. Check the
  ranch and reining aliases, separate Rider and Horse criteria, and the
  practice scope for a prepared pair. Progress depends on balance and clear
  timing. [NRHA Judges’ Guide](https://nrha.com/wp-content/uploads/2026/02/2026-NRHA-Handbook.pdf#page=148) · [American Ranch Horse Association rule book](https://americanranchhorse.net/uploads/forms/ARHA%20Rule%20Book%2026-27_WEB_v4.pdf#page=144)
- **Driving with Others** assesses driver-to-driver communication and the
  decision to wait or take an agreed wider route. Check space for each horse
  or team and its vehicle at walk in a supervised enclosed area. Existing Horse
  skills cover the horse’s responses to steering and transitions. [US Equestrian carriage driving rules](https://www.usef.org/forms-pubs/tmtv8Lxq308/cp-carriage-pleasure-driving-division)

The prepared source preserves all 39 family records, 137 prior skill records,
286 prior standards and versions, and 84 legacy mappings. Review each new
version-1 standard and practice guide. Keep Rider and Horse records and
progress independent.

Review the five private meanings in
`curriculum/dictionary/batch_11_drafts.json`: Rollback, Turnout (Driving),
Footing, Reins, and Stride. Each has source and curriculum usage notes. Reins
is the sole contextual-link candidate. Review its matching in prose and retain
manual lookup for the other four unless the editorial evidence supports a
change. Project approved meanings into `functions/dictionary_seed.json`
through the public field whitelist. Preserve existing live meanings and their
metadata. Keep the archive and its editorial notes private. The current seed
has 283 meanings, with 288 expected if all five pass review. Align tests that
cover pending and published definitions with the reviewed outcome.

## Verify and release

1. Confirm the active revision, Dictionary catalogue, publication and draft
   state, and Hosting version on `horse-and-riders-compani-d2bd4`. The
   recorded baseline is `rev_000019` at **39 families / 137 skills / 286
   standards / 84 legacy mappings**, checksum
   `dd2979cb6f8e553b5d4d66072a828bc597ff0bd4b0da8a80be6531abc99ad48a`,
   Dictionary **283 / catalogue 39**, and Hosting `0bc17ba20c7f90d9`. Reconcile
   any drift before writing and save curriculum, Dictionary, and Hosting
   rollback references. Preserve existing draft work, progress, and instructor
   verification.
2. Regenerate the import with
   `node tool/export_curriculum_v2.js --bundle --write --out-file build/curriculum/batch_11_import.json`.
   The prepared bundle has **39 / 142 / 291 / 84**, a **843,215-byte** validated
   payload against the **4 MiB** limit, and canonical checksum
   `69231456c6326636ff3dc5163024412a28815633f3c2b6f6ac350339c4c72f26`.
   Codex verified an exact save-format round trip through four private chunks
   of at most **256 KiB** using the server’s storage helpers.
3. Rerun `node tool/validate_curriculum_v2.js` with the legacy snapshot,
   the focused curriculum/export and Dictionary Node suites, and the Flutter
   curriculum, Driving, guide, and Dictionary tests. The local checks passed
   with **0 validator errors, 84/84 mappings, 43 Node tests, 70 Flutter tests**,
   clean analysis of four touched Dart files, and all five draft definitions
   and their links validated. The local bundle and evidence are in
   `build/curriculum/batch_11_import.json` and
   `build/curriculum/batch_11_verification.json`.
4. Build reviewed source with
   `flutter build web --release --wasm --no-pub --dart-define-from-file=web_build_config.json`.
   The local build contains all ten matching curriculum assets, the 283-entry
   seed, and four matching Driving SVGs. Check the equivalent assets against
   the final public seed and keep private drafts and review files out of
   Hosting. Publish through the versioned chunked curriculum draft workflow
   and the Dictionary publisher’s additive mode. Preview the Dictionary changes
   against the live catalogue before applying them, then deploy Hosting.
5. Verify the new active revision and approved Dictionary meanings against
   both live domains. Open the two Mounted movements in each subject,
   confirm search for Renvers and Ranch Rollback, visit the Rider Driving
   category for Driving with Others, and confirm Horse browsing from a Rider
   profile remains read-only. Report the reviewed commit, any corrections,
   active revision and checksum, Dictionary count and catalogue, Hosting
   version, and rollback references. Record verified release results in
   `docs/PROJECT_STATE.md`.
