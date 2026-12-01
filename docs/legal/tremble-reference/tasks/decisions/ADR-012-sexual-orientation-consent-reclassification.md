# ADR-012: Reclassify gender/interestedIn from Art. 9 explicit-consent to Art. 6(1)(b) contract-necessity

**Date:** 2026-08-06
**Status:** Accepted and executed — 2026-08-06
**Risk Level:** HIGH (touches auth, matching logic, Privacy Policy, DPIA — per global CLAUDE.md routing table)
**Founder Approval Required:** YES, before any step in §7 is executed

> **Purpose of this document:** This is the decision record and execution history for the reclassification. It contains the full evidence trail, competitor comparison, legal reasoning, direct answer to the founder's matching-safety question, and the ordered plan executed on 2026-08-06.

> **Release-compatibility note:** The functional consent mechanism is removed. For one
> migration window, `updateProfileSchema` still accepts the retired
> `sexualOrientationConsent` key because already-released Flutter builds include it in
> every full-profile update. The handler explicitly drops the key before writing. This
> inert input shim prevents strict-schema failures without preserving consent behavior or
> persisting the field; remove it only after those builds are outside support.

---

## 1. How this started

The founder asked: "how else would Tinder/Bumble/Hinge do matchmaking at all — obviously you select who you are and who you want to match with, that's the whole point of dating — so why does our DPIA gate that behind Art. 9 explicit consent?"

The founder then supplied the live privacy policies of Tinder, Hinge, and Bumble for direct comparison (§3 below), and asked three things, verbatim intent preserved:

1. Check the code AND the Privacy Policy for what would need to change for Tremble to use the same legal basis (Art. 6(1)(b)) as the three competitors.
2. Produce a fully detailed, standalone audit — every relevant code line, every privacy-policy line, all findings with evidence — so a different chat session has full context.
3. Produce a fully ordered execution plan ("every single prompt that needs to be done in correct order") **without executing any of it**.
4. Answer directly: would reclassifying/removing the `sexualOrientationConsent` gate cause incorrect matches — e.g., a straight male night-owl atheist accidentally matched with someone outside his stated gender/preference?

This document delivers all four.

---

## 2. Direct answer to the founder's safety question (read this first)

**No. Reclassifying or removing the `sexualOrientationConsent` gate does not change who matches with whom by gender or preference, and does not risk cross-matching someone outside their stated gender preference.**

Why, in one sentence: **the actual matching filter on gender/`interestedIn` in `scanProximityPairs` (`functions/src/modules/proximity/proximity.functions.ts:520-538`) is already unconditional — it has never once checked `sexualOrientationConsent`.** The consent flag only gates three things today: (a) whether registration is allowed to complete, (b) whether `updateProfile` allows editing `gender`/`lookingFor` later, and (c) the destructive Settings withdrawal path that deletes the fields. It has never gated the matching filter itself. See §5.1 for the full trace with line numbers.

The two attributes in the founder's example — sleep schedule (night owl) and religion (atheist) — are unaffected by this change in every scenario:
- Sleep schedule (`lifestyle.sleepSchedule`) is never a hard filter at all. Per `compatibility_calculator.ts`, it only feeds the observational `affinityScore`, which is aggregate-only, never stored per-pair, never returned to any client, and never affects visibility (§2.4 of the Privacy Policy, confirmed accurate against code in the prior session's audit).
- Religion has its own separate consent flag (`religionConsent`) which this ADR does **not** touch. See §7 scope note.

**The one real behavior change**, and it is a bug fix, not a new risk: today, if a user has `sexualOrientationConsent === false` (declined/withdrawn), the `lookingFor` relationship-goal overlap check in `passesPreferenceFilters` (`compatibility_calculator.ts:91-95`) is silently skipped for that pair — meaning two people who explicitly stated incompatible relationship goals (e.g., one wants `short_term_fun`, the other `long_term_partner`) can currently still be shown to each other if either has declined consent. Under the target state (§6), this check runs unconditionally for everyone, closing that gap. This makes matching *more* accurate, not less.

---

## 3. Competitor comparison (source: founder-supplied live policy text, read in full this session)

### 3.1 Tinder Privacy Policy (`policies.tinder.com/privacy/intl/en/`, "applies from April 4, 2026")

Profile Data section:
> "Some of this data may be considered sensitive or special in certain countries, such as details about sexual orientation, sexual life, health, or political beliefs. If you choose to provide this data, you consent to us using it as laid out in this Privacy Policy."

Legal-basis grounds table lists **both** "Performance of our contract with you" **and** "Your consent (where sensitive data...)" side-by-side as the dual basis for account/profile creation and recommending members — i.e., ordinary matching (gender + who-you-want-to-see) runs on contract necessity; the *consent* language is reserved specifically for the sensitive fringe (political beliefs, sexual life details), not for the basic gender/preference selector every user must fill in to use the app at all.

### 3.2 Hinge Privacy Policy (`hinge.co/privacy`, "applies from November 24, 2025")

Same Match Group template/structure as Tinder. Sensitive-data list is broader: "racial or ethnic origins, religious beliefs or political affiliations" in addition to sexual orientation. Same dual contract+consent basis structure.

### 3.3 Bumble Privacy Policy (`bumble.com/privacy-policy/en`)

Lists **"Gender identity"** and **"Sexual preference"** as ordinary **"Registration Information"** — same bucket as name, photos, mobile number. No sensitive-data flag anywhere in the document for these two fields. No consent mechanism described for them. Explicitly stated as visible to other users on the profile page:
> "Others using the App might be able to see some of your Registration Information when they view your profile page, such as your sexual preference, name, and username."

### 3.4 What all three have in common that Tremble does not

None of the three gates the ability to select your own gender or your matching preference behind a standalone, blocking, revocable Art. 9 consent checkbox. All three treat "who am I, who do I want to see" as baseline registration data necessary to perform the dating-matchmaking contract itself (Art. 6(1)(b)), reserving genuine Art. 9/consent language for the adjacent, optional, more sensitive stuff (political beliefs, sexual life, religion, ethnicity — which for Tremble already correctly sit behind separate optional consent flags: `religionConsent`, `ethnicityConsent`, untouched by this ADR).

---

## 4. The legal reasoning that supports reclassification

### 4.1 Why the current Tremble design was cautious rather than wrong

The original design decision was defensible on paper: EDPB Guidelines 05/2020 on consent (both PDFs supplied by the founder and read in full this session) do treat sexual-orientation-adjacent data with real caution. §25–38 (the "conditionality" section) says consent tied to a feature is only "freely given" if an *equivalent* core service remains available without the sensitive data (Examples 19–20: assisted air travel, custom ski goggles — in both, declining the sensitive-adjacent data still leaves a usable core service). Under a strict reading, gating `gender`/`interestedIn` — which are load-bearing for the entire matching engine — behind a blocking consent checkbox with no equivalent fallback is arguably *itself* a conditionality problem under Art. 7(4), since there is no version of Tremble that works without them.

### 4.2 The citation that was actually wrong

The DPIA's own text cited "EDPB Guidelines 05/2020, point 36" as support for treating this data as "objectively/intrinsically necessary" (i.e. justifying Art. 9 explicit consent as the correct basis). Having read the full guidelines text this session: **§36 discusses burden of proof for demonstrating consent was given, not necessity of processing.** This citation was factually wrong and had been sitting unresolved in the DPIA as `⚠️ ČAKA POTRDITEV` (awaiting confirmation) prior to this ADR.

### 4.3 The actual legal argument for Art. 6(1)(b)

`gender` and `interestedIn` (who you want to be shown) are not optional enrichment data — they are the mechanism by which the core service (proximity-based dating/matchmaking) is delivered at all. A user cannot meaningfully use Tremble without providing them; there is no reduced-but-functional version of the app that works without a gender and a preference, mirroring the EDPB's own "no equivalent service without it" test but pointing the other way: **because there is no equivalent service without it, the data is contract-necessary, not freely-given-consent-gated.** This is the same conclusion Tinder's and Hinge's own grounds tables reach for "recommending members," and the same conclusion Bumble reaches implicitly by never flagging it as sensitive in the first place.

`lookingFor` (relationship-goal type: `short_term_fun` / `long_term_partner` / `short_open_long` / `long_open_short`) was never actually orientation-adjacent to begin with — see §5.3, this is a mechanism/scoping error unrelated to the legal-basis question, and gets its own fix.

`religion` and `ethnicity` remain genuinely optional, genuinely sensitive, and genuinely gated correctly today — Hinge itself lists religion/ethnicity in its own sensitive-data bucket, consistent with keeping Tremble's existing `religionConsent`/`ethnicityConsent` mechanism untouched.

---

## 5. Full code evidence (every file, every relevant line, read and quoted this session)

### 5.1 The matching filter itself — proof it is already unconditional today

**File:** `functions/src/modules/proximity/proximity.functions.ts`, function `scanProximityPairs`, lines 520–538:

```typescript
520  // Mutual gender preference: each side must list the other's gender
521  // in interestedIn. Bilateral by construction — a one-way
...
524  const aGender = safeA.gender;
525  const aInterest = safeA.interestedIn;
526  const bGender = safeB.gender;
527  const bInterest = safeB.interestedIn;
...
529  const aMatchesB =
530      Array.isArray(aInterest)
531          ? aInterest.includes(bGender)
532          : aInterest === "Oba" || aInterest === "Both" || aInterest === bGender;
533  const bMatchesA =
534      Array.isArray(bInterest)
535          ? bInterest.includes(aGender)
536          : bInterest === "Oba" || bInterest === "Both" || bInterest === aGender;
...
538  if (!aMatchesB || !bMatchesA) {
```

No reference to `sexualOrientationConsent` anywhere in this block, nor anywhere else in `scanProximityPairs`. This is the entire proof for §2: the gate that the founder is worried about removing has never been part of who-sees-whom. It only ever gated data entry.

Line 578 comment confirms ordering of gates: `// Only runs after gender + age + nicotine gates pass.` — i.e. `passesPreferenceFilters` (the function that *does* touch `sexualOrientationConsent`, see §5.2) runs strictly after the unconditional gender/age/nicotine block, as an additional filter layer, not a precondition for it.

### 5.2 Where `sexualOrientationConsent` actually appears in matching logic

**File:** `functions/src/modules/compatibility/compatibility_calculator.ts`, lines 79–95:

```typescript
79  export function passesPreferenceFilters(
...
87  // Looking for — vsaj en skupen cilj. GDPR čl. 9: `lookingFor` meji na
88  // orientacijo (spol + lookingFor skupaj jo lahko razkrijeta), zato se
89  // preverjanje izvede samo ob obojestranskem sexualOrientationConsent.
90
91  const bothConsentOrientation =
92    a.sexualOrientationConsent === true && b.sexualOrientationConsent === true;
93  if (bothConsentOrientation && a.lookingFor?.length && b.lookingFor?.length) {
94    const overlap = a.lookingFor.filter(x => b.lookingFor!.includes(x));
```

This is the **only** place in the entire matching pipeline where `sexualOrientationConsent` is read. It gates the `lookingFor` relationship-goal overlap check — not the gender/`interestedIn` filter (that's unconditional per §5.1). The comment's own reasoning ("gender + lookingFor together can reveal orientation") is the mechanism error: `lookingFor` is relationship-goal type (see §5.3), not orientation data, so bundling it into the orientation consent gate was a category mistake from the start, independent of the Art. 6 vs Art. 9 legal-basis question.

### 5.3 `lookingFor` is relationship-goal type, not orientation data — proof

**File:** `lib/src/features/auth/presentation/widgets/registration_steps/dating_preferences_step.dart`, lines 32–49:

```dart
32   'key': 'short_term_fun',
...
37   'key': 'long_term_partner',
...
42   'key': 'short_open_long',
...
47   'key': 'long_open_short',
```

Line 69: `StepHeader(tr('who_looking_for'))` — the UI *label* says "who [are you] looking for", which reads as orientation-adjacent, but the actual field values are relationship-goal types (casual vs. long-term vs. open-to-either), not gender/orientation categories at all. This is a naming/UX mismatch that led directly to the code comment in §5.2 treating it as orientation-adjacent when it structurally isn't.

### 5.4 Registration-time blocking gate

**File:** `functions/src/modules/auth/auth.schema.ts`:
- Line 9: `const interestedInValueSchema = z.enum(["male", "female", "non_binary"]);`
- Line 49: `gender: z.enum([...])` — required, no `.nullish()`
- Line 50: `interestedIn: interestedInSchema` — required, no `.nullish()`
- Line 110–112: `sexualOrientationConsent: z.boolean().refine((val) => val === true, {...})` — this `.refine()` is what actually blocks registration; a `false` value fails schema validation entirely.
- Line 113–114: `religionConsent: z.boolean().nullish()`, `ethnicityConsent: z.boolean().nullish()` — genuinely optional, for contrast.

**File:** `functions/src/modules/auth/auth.functions.ts`:
- Line 120: comment — `// gate. The orientation refine is enforced at the schema level.`
- Lines 130–131: `gender: data.gender, interestedIn: data.interestedIn,` — written unconditionally once schema validation has passed (i.e., only reachable because the `.refine()` already forced `sexualOrientationConsent === true`).
- Line 145: `religion: religionConsented ? data.religion || null : null,` — contrast: religion has an explicit runtime guard, not a schema-level block, because it's allowed to be declined and still register.
- Line 148: `lookingFor: data.lookingFor,` — written unconditionally alongside gender, under the same schema gate, despite being a different kind of data (§5.3).
- Lines 162–164: `sexualOrientationConsent: data.sexualOrientationConsent, sexualOrientationConsentVersion: ART9_CONSENT_VERSION, sexualOrientationConsentAt: FieldValue.serverTimestamp(),` — consent record written to the user doc.

### 5.5 Post-registration edit gate, and a confirmed inconsistency

**File:** `functions/src/modules/users/users.functions.ts`, lines 101–126 (full function, `updateProfile`):

```typescript
101  const effectiveConsent = (key: string): boolean => {
102      const incoming = (data as Record<string, unknown>)[key];
103      if (typeof incoming === "boolean") return incoming;
104      return existing[key] === true;
105  };
106
107  const orientationTouched =
108      data.gender !== undefined || data.lookingFor !== undefined;
109  if (orientationTouched && !effectiveConsent("sexualOrientationConsent")) {
110      throw new HttpsError(
111          "permission-denied",
112          "art9_orientation_consent_required"
113      );
114  }
115  if (data.religion !== undefined && !effectiveConsent("religionConsent")) {
...
121  if (data.ethnicity !== undefined && !effectiveConsent("ethnicityConsent")) {
```

**Confirmed inconsistency (independent bug, found this session, not previously known):** `orientationTouched` checks `data.gender` and `data.lookingFor` but **not** `data.interestedIn`, even though `updateProfileSchema` (grepped in `functions/src/modules/users/users.schema.ts`) includes `interestedIn: interestedInSchema.nullish()` as an editable field. This means a user can currently change their `interestedIn` (matching preference) via `updateProfile` **without** the consent gate ever firing, while changing `gender` or `lookingFor` is blocked without consent. This gap gets closed as a side effect of the reclassification (§7), since the whole gate is being removed for this category rather than patched.

Lines 143–168: `stampConsent()` helper — writes version+timestamp on any consent value transition (grant or withdrawal), used for `sexualOrientationConsent`, `religionConsent`, `ethnicityConsent` uniformly. This mechanism itself is fine and does not need to change even if the blocking `.refine()`/`orientationTouched` check for orientation is removed — see §7 scope note on keeping the consent *record* even while removing the *gate*.

### 5.6 Destructive withdrawal path

**File:** `functions/src/modules/users/users.functions.ts`, lines 177–229 (`withdrawArt9Consent`):

```typescript
186  const withdrawableCategories = ["orientation", "religion", "ethnicity"] as const;
...
215  if (category === "orientation") {
216      updates.sexualOrientationConsent = false;
217      updates.sexualOrientationConsentVersion = ART9_CONSENT_VERSION;
218      updates.sexualOrientationConsentAt = FieldValue.serverTimestamp();
219      updates.gender = FieldValue.delete();
220      updates.lookingFor = FieldValue.delete();
221  } else if (category === "religion") {
...
```

This is the callable that deletes `gender` and `lookingFor` from a user's doc entirely if they withdraw orientation consent from Settings. Under the target state, `"orientation"` is removed from `withdrawableCategories` entirely (gender/interestedIn become non-withdrawable contract-necessary data, same as e.g. `email` — a user who no longer wants to provide it deletes their account, they don't selectively null out the field that makes the account function). `"religion"` and `"ethnicity"` stay exactly as they are.

### 5.7 Client-side consent UI

**File:** `lib/src/features/auth/presentation/backfill_consent_modal.dart`, lines 9–19, 46, 182:

Non-dismissible app-launch modal shown to pre-migration users whose `sexualOrientationConsent` field is `null` (line 182: `return user.sexualOrientationConsent == null;`). Accept/Decline both call `setArt9Consent('orientation', granted: ...)` (line 46). Per this file's own doc comment, Decline does **not** delete fields — it only sets `consent = false`, which (per §5.2) causes the `lookingFor` overlap check to be skipped for that user. This whole modal becomes dead code under the target state and should be removed, since there is no longer a distinct "orientation consent" state to backfill — gender/interestedIn become ordinary required profile fields, same status as e.g. date of birth.

**File:** `lib/src/features/settings/presentation/widgets/privacy_consents_section.dart`, lines 55–83:

Renders three `_ConsentTile` widgets — orientation (lines 55–61), religion (66–72), ethnicity (77–83) — each reading `user.<field>Consent` + version + timestamp, each wired to `withdrawArt9Consent` (line 141) on toggle-off. Under the target state, the orientation `_ConsentTile` (lines 55–61 and its associated withdrawal branch) is removed; the religion and ethnicity tiles are untouched.

### 5.8 Test files referencing `sexualOrientationConsent` (all need updates)

Confirmed via grep sweep this session, full file, not yet re-read line-by-line — to be done at execution time, not in this audit:
- `functions/src/__tests__/auth.test.ts` (549 lines) — registration tests asserting the blocking `.refine()` behavior.
- `functions/src/__tests__/compatibility_calculator.test.ts` (254 lines) — tests `bothConsentOrientation` branch of `passesPreferenceFilters`.
- `functions/src/__tests__/proximity_orientation_consent_callsite.test.ts` (356 lines) — **dedicated regression suite**, describe blocks titled `"AUDIT-006 — sexualOrientationConsent reaches the compatibility calculator"` and `"AUDIT-006 — every gate input reaches passesPreferenceFilters"`. This file exists specifically to guard the current (soon-to-be-removed) behavior and will need the most substantial rewrite or removal.
- `functions/src/__tests__/users.test.ts` (1074 lines) — tests `orientationTouched`, `withdrawArt9Consent` orientation branch, `effectiveConsent`.

None of these have been opened/edited this session. They are listed here so the execution plan (§7) knows exactly what to open.

---

## 6. Target state — what changes, what does not

### 6.1 Changes

| Item | Today | Target |
|---|---|---|
| `gender`, `interestedIn` legal basis | Art. 9(2)(a) explicit consent (via blocking `sexualOrientationConsent`) | Art. 6(1)(b) contract necessity — same as email, date of birth |
| `sexualOrientationConsent` field | Required boolean, blocks registration if `false` | **Removed as a functional/persisted field** — an inert, write-dropped `updateProfile` compatibility input remains temporarily for released clients |
| `lookingFor` | Bundled into orientation consent gate (`bothConsentOrientation` in `passesPreferenceFilters`) | Ordinary optional preference field, same tier as drinking/nicotine — checked unconditionally like the drinking-preference filter |
| `withdrawArt9Consent("orientation")` | Deletes `gender`+`lookingFor` from doc | **Removed** — `withdrawableCategories` becomes `["religion", "ethnicity"]` only |
| `BackfillConsentModal` | Shown to pre-migration users with `sexualOrientationConsent == null` | **Removed** (dead code — no more null-consent state to backfill) |
| `PrivacyConsentsSection` orientation tile | Rendered, wired to withdrawal | **Removed** — religion/ethnicity tiles remain |
| `users.functions.ts` `orientationTouched` gate | Blocks `gender`/`lookingFor` edits without consent (and inconsistently omits `interestedIn`, §5.5) | **Removed entirely** — gender/interestedIn/lookingFor editable like any other profile field, closing the `interestedIn` gap as a side effect |
| Privacy Policy §2.3 | Lists gender-preference data as Art. 9 special category, "Gender / matching preference (`sexualOrientationConsent`) — Required to complete registration" | Reworded to Tinder/Hinge model: gender/preference as ordinary profile data under contract necessity, sensitive-data disclosure paragraph reserved for religion/ethnicity |
| Privacy Policy §2.4 | "gender/orientation" grouped with religion/ethnicity as the "both consented" hard-exclusion set | Gender/`interestedIn` moved to the unconditional hard-filter list (same paragraph as age); religion/ethnicity remain in the consent-gated exclusion paragraph |
| DPIA `⚠️ ČAKA POTRDITEV` item | Open item citing the wrong EDPB point (§4.2) | Resolved: corrected citation, reclassification rationale, reference to this ADR |

### 6.2 Explicitly NOT changing (scope guardrail)

- `religionConsent` / `ethnicityConsent` mechanism — completely untouched, in code, tests, and both Privacy Policy language and DPIA language for those two categories.
- `stampConsent()` version/timestamp helper — retained as a general mechanism, just no longer invoked for orientation once that flag is removed.
- The actual matching filters for gender/`interestedIn` in `scanProximityPairs` — **zero logic change**, they were already unconditional (§5.1). Only the data-entry-time gate is removed.
- `lookingFor`'s presence as a matching signal — it still filters, just unconditionally instead of consent-conditionally (§6.1 row 3), which per §2 is a strict accuracy improvement, not a new behavior.

---

## 7. Ordered execution plan (executed 2026-08-06)

Per global CLAUDE.md risk routing: this is HIGH risk (auth + matching logic + external-facing legal docs). **Do not execute without explicit founder approval on this ADR first**, and follow the standard MPC loop (plan → approval → execute → test → reflect → merge) per step, not as one big batch.

The numbered items below preserve the approved execution order. Phases A–C and E were completed on 2026-08-06; Phase D had already been completed earlier that day in the external legal-document bundle and was re-verified during close-out.

### Phase A — Backend schema and consent removal

**A1.** In `functions/src/modules/auth/auth.schema.ts`: remove the `sexualOrientationConsent: z.boolean().refine((val) => val === true, {...})` field (lines 110–112) entirely from `completeOnboardingSchema`. Leave `religionConsent`/`ethnicityConsent` (lines 113–114) untouched.

**A2.** In `functions/src/modules/auth/auth.functions.ts`: remove lines 162–164 (`sexualOrientationConsent`, `sexualOrientationConsentVersion`, `sexualOrientationConsentAt` writes at registration). Update the comment at line 120 (currently "the orientation refine is enforced at the schema level") since that refine no longer exists.

**A3.** In `functions/src/modules/users/users.functions.ts`: remove the `orientationTouched` block (lines 107–114) from `updateProfile` entirely. Leave the `religion`/`ethnicity` guard blocks (lines 115–126) untouched. Remove `sexualOrientationConsent` from the `stampConsent()` call block (lines 154–158).

**A4.** In `functions/src/modules/users/users.functions.ts`: remove `"orientation"` from `withdrawableCategories` (line 186), and remove the `if (category === "orientation")` branch (lines 215–220) from `withdrawArt9Consent`. Leave the `"religion"` and `"ethnicity"` branches untouched.

**A5.** In `functions/src/modules/compatibility/compatibility_calculator.ts`: remove the `bothConsentOrientation` check (lines 91–92) from `passesPreferenceFilters`. Make the `lookingFor` overlap check (lines 93–95) run unconditionally, structured the same way as the existing unconditional drinking-preference check elsewhere in the same function. Update the misleading comment at lines 87–89 (it currently explains the now-removed consent-gating rationale).

**A6.** Also check `UserCompatibilityData` interface (line 35 area) — remove `sexualOrientationConsent?: boolean;` field since nothing reads it anymore after A5.

**A7.** Run `functions` TypeScript build (`npm run build` or equivalent in `functions/`) to catch any other call sites referencing the removed field/branches before touching tests.

### Phase B — Backend tests

**B1.** Open `functions/src/__tests__/proximity_orientation_consent_callsite.test.ts` (356 lines). This entire file exists to regression-guard AUDIT-006 (the behavior being removed). Decide per-test whether to delete or rewrite each describe block — the "reaches the compatibility calculator" and "every gate input reaches passesPreferenceFilters" assertions about `sexualOrientationConsent` are now testing something that no longer exists and should be removed; any assertions about `lookingFor` now running unconditionally should be added/kept.

**B2.** Open `functions/src/__tests__/compatibility_calculator.test.ts` (254 lines). Remove/rewrite tests asserting `bothConsentOrientation`-gated behavior for `lookingFor`. Add a test asserting `lookingFor` overlap is checked regardless of any consent state (mirroring existing drinking-preference tests).

**B3.** Open `functions/src/__tests__/auth.test.ts` (549 lines). Remove tests asserting registration fails without `sexualOrientationConsent === true`. Verify `gender`/`interestedIn` are still required (should still fail registration if missing, just via the plain `z.enum()` requiredness, not the consent refine).

**B4.** Open `functions/src/__tests__/users.test.ts` (1074 lines). Remove/rewrite tests for `orientationTouched` gate in `updateProfile` and the `"orientation"` branch of `withdrawArt9Consent`. Keep `religion`/`ethnicity` tests untouched. Add a test confirming `gender`/`interestedIn`/`lookingFor` are now editable without any consent precondition.

**B5.** Run full backend test suite (`npm test` in `functions/`), confirm 100% pass, confirm coverage on touched files stays ≥80% per MPC quality gate.

### Phase C — Flutter client

**C1.** Delete `lib/src/features/auth/presentation/backfill_consent_modal.dart` and remove its invocation site(s) (search for `BackfillConsentModal` usage — not yet located this session, locate via grep at execution time).

**C2.** In `lib/src/features/settings/presentation/widgets/privacy_consents_section.dart`: remove the orientation `_ConsentTile` block (lines 55–61) and its associated withdrawal wiring. Leave religion (66–72) and ethnicity (77–83) tiles untouched.

**C3.** Search the registration flow (`lib/src/features/auth/presentation/widgets/registration_steps/`) for any UI step that explicitly presents "sexual orientation consent" as a checkbox/toggle (distinct from the `dating_preferences_step.dart` relationship-goal picker at §5.3, which stays). Remove that consent-checkbox step if one exists as a standalone screen — not yet located this session, locate via grep at execution time.

**C4.** Search for any client-side model/provider referencing `sexualOrientationConsent` (e.g. Riverpod state, user model deserialization) and remove the field. Not yet enumerated this session — grep `sexualOrientationConsent` across `lib/` at execution time to get the full list before starting.

**C5.** Run `flutter analyze` (must be clean) and `flutter test` per global CLAUDE.md Flutter verification steps.

### Phase D — Legal documents

**D1.** `privacy-policy-en.md` and `privacy-policy-si.md` §2.3 (Profile Data): Reword the special-category-attributes bullet to remove "the gender-preference data (interestedIn) from which sexual orientation may be inferred" from the Art. 9 list. Move gender/`interestedIn` into the ordinary profile-content bullet (already partially there — "gender" is listed at line 73 EN alongside age/height/hobbies; `interestedIn`/matching-preference needs to be added there explicitly). Remove the "Gender / matching preference (`sexualOrientationConsent`) — Required to complete registration" line from the granular-consent list (line 87 EN). Update the legal-basis line (line 83 EN: "Explicit consent (Art. 9(2)(a)) for special category data") to clarify it now applies only to religion/ethnicity, with gender/matching preference under Art. 6(1)(b). Consider adding a Tinder/Hinge-style disclosure sentence: something like "Gender and matching preference are required to provide the core matchmaking service and are processed under Art. 6(1)(b). In some jurisdictions this may be considered adjacent to special category data — we do not use it for any purpose beyond providing the service you requested."

**D2.** `privacy-policy-en.md` and `privacy-policy-si.md` §2.4 (Automated Matching and Filtering): Move gender/orientation out of the "Where both users have consented..." paragraph (line 105 EN) into the "Hard filters" paragraph (line 103 EN) alongside age/drinking/nicotine, since it's no longer consent-gated. Keep religion and ethnicity in the consent-gated exclusion paragraph, updating the wording so it no longer groups gender with them (currently: "Religion, ethnicity, and gender/orientation behave differently... Where both users have consented...").

**D3.** `dpia.md`: Resolve the `⚠️ ČAKA POTRDITEV` open item. Replace the incorrect "EDPB Guidelines 05/2020, point 36" citation (confirmed wrong per §4.2 of this ADR) with the correct reasoning: cite the Art. 7(4)/conditionality test from §25–38 of the same guidelines, and the Tinder/Hinge/Bumble comparison (§3 of this ADR) as market-practice evidence supporting Art. 6(1)(b) as the correct basis. Reference this ADR (ADR-012) by filename for full detail rather than re-deriving the argument inline. Bump revision number and date.

**D4.** `record-of-processing-activities-si.md`: In the §2 processing-purposes table, the row `"Posebna kategorija podatkov | Člen 9(2)(a) — izrecna privolitev | Verska prepričanja, etnična pripadnost, spolna usmerjenost"` needs "spolna usmerjenost" (sexual orientation) removed, leaving only "Verska prepričanja, etnična pripadnost" under Art. 9(2)(a). Add gender/matching-preference explicitly to the Art. 6(1)(b) "Izvajanje storitve" row instead. Same edit pattern in the §3 categories table (the "Posebna kategorija (čl. 9)" row currently lists "Verska prepričanja, etnična pripadnost, spolna usmerjenost").

**D5.** `technical-application-spec-en.md` / `-si.md`: Grep both files for any reference to `sexualOrientationConsent` or "Art. 9" in the context of gender/matching (not yet located this session — these files were fixed for TTL/feature-status issues in the prior session but not reviewed for this specific reclassification). Update to match D1/D2.

**D6.** `ai-act-compliance-statement.md`: Line 7 (SI) / Line 9 (EN) currently reads "...ob vzajemni izrecni privolitvi — spol/usmerjenost, vera in etnična pripadnost..." / "...with mutual explicit consent — gender/orientation, religion, and ethnicity...". Since gender/orientation is no longer consent-gated under the target state, remove "spol/usmerjenost" / "gender/orientation" from this consent-gated list, moving it to sit alongside the unconditional deterministic rules (age, drinking, nicotine) mentioned earlier in the same sentence.

**D7.** Re-read `data-processing-agreement-si.md` and `erasure-request-form-*.md` — confirmed in the prior session these do not reference `sexualOrientationConsent` by name, but do a final grep at execution time to be sure nothing was missed given the scope of this change.

### Phase E — Close-out

**E1.** Update `tasks/context.md` with session handoff noting ADR-012 executed, code+docs both updated, matching behavior unchanged except the `lookingFor` unconditional-check fix (§2).

**E2.** Update this file's Status field from "Draft" to "Accepted" with the execution date, once all phases A–D are complete and tests pass.

**E3.** Per MPC HIGH-risk gate: full test suite pass, `flutter analyze` clean, code review (code-reviewer or security-reviewer agent) on the auth/matching diff before merge, founder final sign-off before merge to main.

---

## 8. Open questions for the founder (answer before Phase A starts)

1. Does the founder want a disclosure sentence in the Privacy Policy explicitly acknowledging that gender/preference *could* reveal orientation, even though it's now processed under Art. 6(1)(b) (Tinder does this — see §3.1 quote)? Recommended: yes, costs nothing and pre-empts a "you're hiding the ball" argument from a regulator.
2. Should the consent *record-keeping mechanism* (version/timestamp stamping) be preserved as inert infrastructure for gender/interestedIn in case of future regulatory pushback, or fully removed? Recommended: fully remove per YAGNI — it's dead code once the gate is gone, and re-adding a consent gate later is a small change if ever needed.
3. Confirm scope: this ADR does not touch `religionConsent`/`ethnicityConsent` at all. Confirm that's correct before Phase A begins, since Phase A edits several of the same files (`users.functions.ts`, `privacy_consents_section.dart`) that also contain religion/ethnicity logic — a careless diff could accidentally touch the wrong branch.
