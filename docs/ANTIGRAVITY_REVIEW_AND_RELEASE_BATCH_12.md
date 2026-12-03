# Antigravity review and release for Batch 12

Review and correct the eight everyday horse care Dictionary drafts for Horse
and Rider’s Companion. Publish approved meanings, then deploy the matching
public Dictionary asset to Firebase Hosting using the owner’s workflow in
`AGENTS.md`.

Start from local content commit `c872b2e` on `codex/batch-12` in
`/tmp/hrc-batch-12`, based on the verified Batch 11 release record `45edcbc`.
The existing Introductory skills cover daily care, safe handling, leading,
and driving preparation. This batch adds definitions for terminology already
used in those skills and in related practice.

| Draft | Existing skill examples | Proposed lookup |
| --- | --- | --- |
| Breakaway Link | Safe Handling & Restraint | Contextual |
| Manger | Feeding | Contextual |
| Waterer | Stable Care | Contextual |
| Horse Blanket | Blanketing | Contextual |
| Bit | Tack Use, Fit & Care and Longeing | Manual |
| Soundness (Horse) | Health Monitoring and Leading | Manual |
| Palpation | Veterinary & Medical Handling and Health Monitoring | Contextual |
| Pawing | Standing Quietly and Health Monitoring | Manual |

Review the definitions, examples, source links, searchable aliases, and usage
notes in `curriculum/dictionary/batch_12_drafts.json`. Check that the release
feature described in Breakaway Link is distinct from a hand-operated release
and from the release feature on a halter. Keep Bit, horse Soundness, and Pawing
available through Dictionary search. Their bare words also occur in ordinary
phrases or equipment descriptions. Palpation and Pawing describe observations
a reader may encounter in horse care.

## Verify and release

1. Confirm the Firebase project `horse-and-riders-compani-d2bd4`, current
   Dictionary catalogue, active curriculum, and Hosting version. The recorded
   baseline is **288 meanings / catalogue 40**, curriculum `rev_000020`
   (**39 families / 142 skills / 291 standards / 84 legacy mappings**, checksum
   `69231456c6326636ff3dc5163024412a28815633f3c2b6f6ac350339c4c72f26`),
   and Hosting `bdcc7d8f4f0214fc`. Reconcile any drift before publication and
   capture the Dictionary and Hosting rollback references.
2. Project only approved meanings into `functions/dictionary_seed.json` using
   the public field whitelist. Keep draft archives, editorial notes, and
   source references outside the public seed and Hosting bundle. Preserve all
   288 baseline meanings and their live metadata. Expect **296** published
   meanings if all eight are approved. Compare a live dry run in the
   Dictionary publisher’s additive mode before applying the release.
3. Rerun the server Dictionary suite, the focused Flutter Dictionary and
   curriculum tests, and analysis. Codex validated all eight drafts, their
   aliases, and 14 exact curriculum references. **13 Node and 48 Flutter
   tests** passed, including a local preview of lookup, contextual links, and
   privacy. See `build/curriculum/batch_12_verification.json`. Update the
   published-seed test expectations to match the approved meanings.
4. Build from reviewed source with
   `flutter build web --release --wasm --no-pub --dart-define-from-file=web_build_config.json`.
   The local build matches the 288-entry seed and all ten curriculum assets.
   Verify the approved seed in the bundle and match the curriculum assets to
   the existing active revision. Apply the additive Dictionary publication
   and deploy Hosting. Limit the release to the approved Dictionary meanings
   and matching Hosting bundle. GitHub pushes require separate authorization.
5. Verify the live catalogue, Hosting assets, and representative entry and
   skill pages on both domains. Check Manger where the skill says
   “buckets/mangers”, Horse Blanket in Blanketing, and Palpation in Veterinary
   & Medical Handling. Confirm a search for Bit opens its own entry and that
   “vehicle soundness” stays free of the horse Soundness link. Report the
   approved terms, catalogue count and version, Hosting version, source
   commit, and rollback references. Record the verified results in
   `docs/PROJECT_STATE.md`.
