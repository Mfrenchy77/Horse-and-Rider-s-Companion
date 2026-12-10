# Equestrian Dictionary guiding principles

## Mission

Make equestrian terminology understandable, accurate, and accessible to everyone. Knowledge should not require membership, prior riding experience, or familiarity with a particular discipline.

**Knowledge belongs to the community. Accuracy requires care. Education should welcome everyone.**

## Editorial practice

Follow [APP_VOICE_AND_PLAIN_LANGUAGE.md](APP_VOICE_AND_PLAIN_LANGUAGE.md) for tone, reading level, US English spelling, and natural example sentences.

Write a concise plain-language definition for each meaning, followed by optional explanation, useful examples, related terminology, and relevant regional or discipline-specific usage. Explain unavoidable jargon. Prefer observable descriptions over judgments about a horse or rider.

Represent English, Western, driving, ranch, therapeutic, recreational, and competitive communities. Explain legitimate differences between training philosophies and traditions. Distinguish a common convention from an evidence-supported claim. Do not imply every interpretation has equal evidential support.

A term may have several meanings. Give each meaning a stable ID and distinct slug, clarify its context, and connect related meanings. Alternate spellings and synonyms point to the canonical meaning. Never silently change the meaning behind a published URL.

### Multiple meanings under one heading

When a familiar word has several reviewed equestrian meanings, present one visible headword in search and A–Z browsing, with numbered meanings together on one card. Show each meaning’s context, concise definition, and example so readers can discover the distinction without already knowing it. An exact phrase may focus the relevant meaning while keeping the other published meanings available.

Keep a separate stable ID and slug for every meaning. Preserve meaning-specific links, media, attribution, revision history, and saved preferences. Group meanings through an explicit reviewed configuration, never by removing parentheses or merging similar names automatically. Only published meanings may appear; filters must not reveal drafts or silently discard the meaning opened by a direct link. Existing meaning URLs continue to open their historical meaning. Ambiguous bare words must not become automatic contextual links.

A word with several equestrian meanings should have one discoverable headword with clearly numbered meanings. Preserve each meaning's stable identity, associations, and published status. Activity filters select published meanings before grouping; shared spelling must not admit unrelated meanings into an activity's results. Other published senses may remain available on the word's card with their context clearly labeled.

### Context labels and parenthetical titles

Use the familiar term as the visible Dictionary headword and show a short context label when needed. Do not invent a longer phrase solely to avoid a parenthetical qualifier. Until the interface supports separate context labels, a concise parenthetical qualifier is acceptable for a standalone meaning. Preserve published IDs, slugs, and useful prior titles as search routes when display wording changes. A display change never combines distinct meanings.

### Skill associations

Link a meaning to a skill when someone can use that meaning to practice, explain, or make a decision within the skill’s actual scope. A shared discipline or competition label alone is not enough. A useful standalone term may have no skill links (`skillIds: []`) when the curriculum has no suitable practice target. Record the reason privately and reconsider the link when relevant skills are added. Do not create a skill solely to give a Dictionary meaning somewhere to link.

### Competition rules and field roles

Define the term in plain language and identify the discipline, event, or organization when that scope is essential to its meaning. Use the explanation for practical distinctions and relevant safety or welfare information. Put dated scoring formulas, rule numbers, class-specific exceptions, and regional variations in `usage`. Keep urgent welfare guidance visible near the definition. Never present one organization’s rules as universal. Record the source edition, effective date, exact section, URL, and next review date privately.

Treat subjective expressions such as “green” and “green broke” as descriptions needing context. Avoid presenting them as safety guarantees or standardized qualifications. Clinical, anatomical, and welfare claims require suitable editorial review.

## Community and privacy

Guests can browse, search, share, and suggest terms. Account creation is optional after a successful guest contribution. Registered contributors can suggest definitions, corrections, examples, synonyms, and regional usage.

Every submission enters a private review queue. Administrators retain final editorial control and publish reviewed wording through validated server operations. Submission text never becomes a public definition automatically.

Recognition is opt-in and unchecked by default. Publish only a separately supplied, approved public name when consent was given. Keep authentication IDs, email addresses, anti-abuse identifiers, review discussions, and private notes outside public documents. Withdrawing recognition requires an editorial revision and removal of the public name.

## Integrity and maintenance

Write definitions independently or record suitable licensing and permission. Resource text can identify candidate terms, but cannot be copied into definitions without rights. Starter content is editorial draft material requiring owner review before production release.

Review clarity, meaning, factual accuracy, safety, spelling, contextual ambiguity, relationships, attribution consent, and licensing before publication. Record revision number and publication time. Keep a private immutable revision snapshot for audit and recovery.

Use published definitions only for contextual matching. Prefer longer phrases, honor word boundaries, include approved synonyms, limit repetition, and disable automatic matching for ambiguous everyday words. Accessible popovers preserve the reading position and link to the full entry. Rendering definitions must work without AI requests.

## First implementation and release

The version-controlled starter collection is functions/dictionary_seed.json, also bundled by Flutter. Public entries, drafts, submissions, and editorial history have separate collections. See dictionary_implementation.md for the release checklist, anti-spam controls, and notification interfaces.

No production publication, hosting change, or function deployment is authorized by this document.
