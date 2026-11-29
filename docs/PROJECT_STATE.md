# Project State

Last verified: 2026-11-29. This is a continuity record, not a production release report.

## Authority and settled decisions

- The owner's latest explicit decisions govern conflicting older examples. Read
  [AGENTS.md](../AGENTS.md) and the
  [Skill Tree Curriculum Guide](SKILL_TREE_CURRICULUM_GUIDE.md) before curriculum work.
- Preserve Subject → Category → Skill Family → Skill → Difficulty Level.
  `realm` remains an internal schema term. Rider and Horse are independent learners;
  difficulty, self-assessment, and instructor verification remain separate.
- Use one canonical title for equivalent capabilities across existing subjects and
  categories. Use **Turn on the Forehand**, **Turn on the Haunches**, **Travers**,
  **Half-Halt**, and other approved core titles without context parentheticals.
  Retain complete previous titles and valid alternative terminology in `aliases[]`.
- Equal names never imply equal identities. Preserve IDs, categories, standards,
  legacy mappings, Resource links, progress, and verifications. Naming-only edits
  do not increment `standardVersion`. Do not invent missing counterparts.
- Apply Alias → Educational component → Variation/application → Difficulty level
  → New skill → Skill family before expanding curriculum. No compulsory paths,
  completion percentages, discipline assumptions, or single training doctrine.
- Dictionary `synonyms[]` and Skill Tree `aliases[]` serve separate systems. Preserve
  Dictionary meaning IDs/slugs, private submissions/drafts/history, and consent for
  public recognition. See the [Dictionary principles](EQUESTRIAN_DICTIONARY_GUIDING_PRINCIPLES.md).
- Naming consistency is the current priority. The owner accepts reduced web
  background blur for now; older double-gradient notes are not an active assignment.

## Verified repository state

- Checkout: `/home/matteo/Pictures/Projects/Horse-and-Rider-s-Companion`, branch `main`.
- Inspected implementation baseline: `7cc9f695fc375b1e23b3b212f329c4abb2f629c8`
  (`docs(curriculum): define canonical skill naming convention`). This commit changes
  `AGENTS.md` and the curriculum guide, not curriculum data or application code.
- Initial uncommitted work: `.firebase/hosting.YnVpbGQvd2Vi.cache` only; left untouched.
- Another local worktree exists on `codex/personal-first-rebuild` at `efebfa1`.
  Its current owner/activity was not verified; no work there was changed.
- Local `curriculum/v2/`: **33 families, 84 skills, 187 difficulty-level standards,
  84/84 legacy IDs mapped**. These counts are not a live Firestore inventory.
- Flutter bundles these same JSON files directly through `pubspec.yaml`; there is
  no separate copied curriculum asset set to edit.
- Canonical renaming is not complete in this baseline: 27 skill titles contain
  parentheses, including Horse Mounted titles, In-Hand pivots, Travers, and Half-Halt.
- `AppTokens`, `AppGlassSurface`, and `AppGlassDialog` live in
  `lib/Theme/app_design_system.dart`; there is no `lib/Theme/app_tokens.dart`.
  `showAppGlassDialog` lives in `lib/Animations/app_dialog.dart`.
- Quick Share and Edit Resource share `ResourceSkillSelector`,
  `ResourceThumbnailCandidateStrip`, and `ResourceLivePreviewCard` under
  `lib/MainPages/Resources/Widgets/`. Preserve `SmartImage`'s external publisher
  HTML-image rendering and the web glass compatibility treatment.
- The local production Functions environment config enables Iframely with a
  100-request monthly application budget. Runtime configuration and usage were not queried.

## Active work and ownership

**Antigravity — canonical naming and governing-document consistency.** Assigned by
the owner before this handoff. The policy commit is present. Live session status,
uncommitted work outside this checkout, and any later publication authorization
remain unconfirmed. No direct Antigravity communication tool is available in this
session. Codex has not taken over or duplicated its implementation.

**Codex lead — orientation, read-only integration review, and this continuity record.**
Two Codex subagents reviewed naming integration and Dictionary/design boundaries
read-only; neither changed application files.

Relay brief for Antigravity when its session is available:

1. Complete the approved canonical titles, preserve every complete previous title
   as an alias, and keep all IDs and assessment definitions/versions unchanged.
2. Keep Subject and Category distinguishable outside the title. Current Resource
   Selected/Recommended chips add only Subject; Browse chips show only the name
   (`resource_skill_selector.dart`). Review associated-skill and Dictionary links too.
3. Protect Resource identity during renaming: `effectiveResourceLookupIds` in
   `lib/MainPages/SkillTreeV2/skill_tree_v2_helpers.dart` restricts name/alias fallback
   by Subject but not Category. Renaming Rider In-Hand to **Turn on the Forehand**
   would also match the Mounted legacy title and include its Resource IDs. This is
   a renaming risk, not observed contamination in the current local snapshot.
   Constrain fallback by Category while retaining explicit ID/legacy-ID mappings;
   cover equal names across categories and valid same-category legacy fallback.
4. Reconcile the guide's older examples (including Sections 5.1, 5.3, and 9) with
   its canonical naming rule. Clearly label historical inventories and resolved
   recommendations. Do not reopen standards changes from historical audit tables.
5. Return the focused diff, alias/identity evidence, relevant tests, analysis,
   mobile/desktop visual evidence for changed labels, and prepared publication diff.
   Production curriculum publication remains subject to owner approval.

## Verification and release boundary

Verified locally in this orientation:

- `node tool/validate_curriculum_v2.js`: 0 errors; counts and legacy coverage above.
- `node tool/export_curriculum_v2.js --bundle`: local-only dry run passed; no files
  written. Payload checksum:
  `c5cbc979a56e4835e08a249911b6b35e06a0ed2c16760228df081443f03ca2b9`.
- `flutter test --no-pub --reporter expanded test/domain/curriculum_v2_validation_test.dart`:
  all 9 tests passed. These tests do not establish canonical naming compliance.
- `flutter analyze --no-pub`: no issues found.
- No UI changes were made or visually verified, and no production reads/writes,
  push, deployment, or curriculum publication were performed.

`.firebaserc` selects `horse-and-riders-compani-d2bd4`. The owner identifies
`https://horseandriderscompanion.com` as the production application; repository
instructions also retain the Firebase default domain. Hosting version
`2cf8b53600518bb4`, deployment of `6fd16a6`, and 49 passing Resource tests are
**previous reports**, not independently verified release facts in this session.

Use the guide's Section 8.7 workflow: local validation → canonical bundle
(`node tool/export_curriculum_v2.js --bundle --write`) → Admin Draft import →
Save/Preview → approved versioned publication and revision history. Hosting does
not publish curriculum. `tool/publish_curriculum_v2.js` is a direct collection
upsert tool, not the current versioned revision workflow. Consult
[administration architecture Sections 13–14](ADMINISTRATION_ARCHITECTURE_PROPOSAL.md)
and the [release runbook](RELEASE_AND_ROLLBACK_RUNBOOK.md) as relevant to an approved release.

## Deferred questions

- Evaluate Contact/Connection later through the classification rules; no new skill
  or Rider/Horse pair has been authorized by this handoff.
- Historical architecture/audit counts and the AGENTS Theory-expansion production
  baseline do not establish current live counts. The local Dictionary seed contains
  84 published meanings; its implementation document's initial 11 is historical.
- Dictionary principles promise guest suggestions, while current UI/server require
  signed-in, verified-email contributors. Recover the prior decision before changing
  policy or behavior; this does not block naming work.
- Instagram reliability and Iframely retention clarification remain reported
  follow-ups, not authorization to restart Resource preview work.
