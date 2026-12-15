# Horse & Rider’s Companion UI guiding principles

Start each screen review with two questions. What did the person come here to
do? Can they see how to do it? Compare the same task and content on a phone
and a wide screen before moving on to the next screen.

## Eight shared principles

1. **Uncluttered content and clear actions.** Put useful content and the next
   action within easy reach. Show the brand once. Remove repeated headings,
   duplicate controls, and decoration that competes with the content.
2. **Direct, predictable navigation.** Let people switch areas in one step.
   Keep their place, search, selection, and focus when the layout changes.
   Protect unsaved work and make Back lead somewhere predictable.
3. **Purposeful groups and progressive disclosure.** Keep frequent actions
   visible. Group occasional actions by task in one menu for the page or item.
   Use segmented controls to switch between related views. Keep destructive
   actions separate and explain what will be lost before confirming.
4. **Clear context and honest state.** Show whose progress is being recorded,
   the subject, and the difficulty where they matter. Browsing Horse skills
   from a Rider profile must never select a horse for recording. Respect
   permissions. Distinguish a local draft from a confirmed cloud save and
   give a useful next step when something fails.
5. **Plain teaching and meaningful progress.** Use [plain barn language](APP_VOICE_AND_PLAIN_LANGUAGE.md)
   and explain unfamiliar terms in context. Keep safety guidance visible.
   Separate self-assessment from instructor verification. Encourage progress
   at a pace that respects the horse’s welfare.
6. **Every equestrian belongs.** Choose examples, images, and defaults that
   include riders, handlers, drivers, owners, and instructors across disciplines.
   A person working from the ground or riding for pleasure should feel as
   welcome as someone preparing for competition.
7. **Accessible reading and interaction.** Test light, dark, and seasonal
   themes with enlarged text. Keep touch targets comfortable, keyboard focus
   visible, and screen reader labels meaningful. Distinguish hover, focus,
   press, and selection. Pair color with a cue such as an underline or check.
   Return focus to the initiating control when a temporary surface closes.
8. **Consistent patterns, adapted layouts.** Reuse HRC gradients, coral
   accents, custom icons, and glass dialogs. Let branding, controls, and
   content adapt to available space. Limit line lengths and align related
   surfaces. Use extra width for a useful second view when it fits. Leave
   breathing room when it doesn’t.

## Phase 1 navigation

Keep the four destinations in order across window sizes — **Profile** (or
**Horse** in horse mode), **Skill Tree**, **Resources**, and **Dictionary**.
Measure usable width in logical pixels after safe insets. Keep bottom
navigation if the wide controls cannot fit.

| Usable width | Navigation |
| --- | --- |
| Below 900 | Keep the phone bottom bar and the page’s app bar. |
| 900–1179 | Use one full-width gradient header with two rows. |
| 1180 and wider | Inset and center the same header, up to 1,600 pixels wide. |

On wide screens, put Back or the drawer on the left when needed. Center the
horse shield and wordmark, scaling them together within the available space.
Keep page tools such as Search and overflow on the right. Place the four
destinations directly below, with an underline on the active destination.
Navigation labels scale up to 120% and reading text up to 150%.

Switching destinations restores each area’s history. Back from a nested
view follows its history, including steps within Skill Tree. Back from a
main destination returns directly to the active Rider or Horse home.
The Article Editor opens full screen and protects unsaved changes.

Phase 1 covers the shared navigation. The magazine layout for Resources
and its optional Details pane are separate design work for a later pass.
