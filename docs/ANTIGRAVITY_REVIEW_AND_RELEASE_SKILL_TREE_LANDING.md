# Antigravity review and release for the Skill Tree landing

Review the Flutter changes at implementation commit **`737befc`**
on `codex/skill-tree-landing` in `/tmp/hrc-skill-tree-landing`, based on
`main` at `3b0dd5e`. Apply scoped fixes in a clean review worktree. The owner's
workflow in `AGENTS.md` authorizes review and release of this app change to
Firebase Hosting. Curriculum batches remain on hold.

## Review the experience

- Open plain `/SkillTree` in Rider and Horse profiles. Verify **Explore Skills**
  starts with unselected illustrated categories, search, and one card. Compare
  desktop (1280×800) and phone (390×844) in both themes. Open a category,
  confirm the featured banner and its families appear, then use **All categories**.
- With no progress, verify Rider Health Monitoring and Horse Standing Quietly
  open at Introductory. Try **Already experienced** and **Show another**, then
  open the exact displayed skill and level. Check the linked-resource cue from
  the existing catalogue or the selected skill's resource lookup. Guests can
  read details and open resources.
- With saved progress, confirm **Continue practicing** opens the most recent
  Learning level for the active profile. Verify **Try next** offers a suitable
  higher level or a related skill with a reason. Switch profiles and confirm
  the new card uses only the active profile's data. An instructor-verified
  level counts as completed for suggestions, as it does on the profile.
- Open a direct skill and level URL, then the bare route. Search across
  categories from the overview and from an active category. Clear search and
  confirm it restores its origin. Test **Suggest a name or example** on no
  results. If no category is selected, the form asks which category fits.
- Run the 11-step Skill Tree tutorial from the overview, test empty **My Skills**
  returning to the overview, and open Admin Edit Mode from the overview. A
  linked Horse skill from a Rider profile still shows the read-only notice and
  returns to its Rider origin.

Existing tests that exercise the category or detail layout now explicitly
select a category. The standalone Phase 2C offline-fallback test still expects
the historical 33-family/118-skill count on the base branch. The retained
bundled curriculum has 39 families and 137 skills. The other five Phase 2C
tests and all eight Admin draft tests passed.

## Verify and release

The preparation results are in `build/skill_tree_landing/` and the four local
light/dark captures are in `build/landing-screens/`. The attached task's
eight requested suites, the landing widget suite, the landing and
recommendation unit suites, the Driving support suite, and the draft suite
passed **117 checks**. Flutter analysis found no issues in the changed
Dart files. The JS/WASM release build passed. The ten curriculum JSON assets,
the Dictionary seed, and the four Driving SVGs match the base and local
build byte for byte.

Rerun the checks after any corrections.

```bash
flutter test --no-pub \
  test/widget/skill_tree_{v2_view,category_redesign,browse_return,and_resources_tours,ux_refinement,visual_redesign,v2_ui_improvements,suggestions,landing,curriculum_draft}_test.dart \
  test/domain/skill_tree_v2_{landing_state,recommendations}_test.dart \
  test/domain/driving_category_support_test.dart
```

Run Flutter analysis on the Dart files in the diff from `3b0dd5e`.
Build the reviewed source with
`flutter build web --release --wasm --no-pub --dart-define-from-file=web_build_config.json`.

Confirm Firebase project `horse-and-riders-compani-d2bd4` and save a verified
rollback path to the current Hosting version before release. The latest
recorded baseline is Hosting `9251ed98c152ad31`, active curriculum
`rev_000019` (39 families, 137 skills, 286 standards, 84 mappings), and
Dictionary catalogue version 39 with 283 meanings. Refresh the live baseline
in case a later release has landed.

Deploy the reviewed app to **Firebase Hosting only**. This scope covers no
curriculum publication, Dictionary writes, Functions or rules deployment,
custom claims, or production progress and verification writes. Verify both
live domains, the hosted asset hashes, the unchanged active content, and
the entry paths above using read-only production checks. Use local tests or
emulators for recording, submission, or draft mutations. Report the reviewed
commit, fixes, verification results, Hosting version, and rollback reference
in `docs/PROJECT_STATE.md`. GitHub pushes require separate owner authorization.
