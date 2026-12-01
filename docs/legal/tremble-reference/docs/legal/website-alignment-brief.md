# Website alignment brief — trembledating.com

**For:** the `Tremble/Website/Izvedba` project (Next.js).
**From:** the Tremble app repo, 2026-08-04.
**Why:** the live site makes privacy claims that the app's source code contradicts.

This brief is the **verified ground truth**. Every fact below was checked against
application source, not against documentation. Where the site disagrees with this file,
the site is wrong.

---

## §1 — The one that matters

> The site (and the current published privacy policy) states, as an absolute, that
> **Tremble never stores your location / never stores GPS coordinates.**
>
> **This is false**, and it is the kind of false that App Store review and a data
> protection authority both care about.

**What actually happens.** During **Precision Finding** — the opt-in mode that shows an
arrow and a live distance to your match — raw latitude and longitude *are* written to
Firestore.

Evidence, app repo:

```ts
// functions/src/modules/matches/finder.functions.ts:215-221
transaction.set(callerFinderRef, {
  lat: data.lat,
  lng: data.lng,
  accuracy: data.accuracy,
  updatedAt: FieldValue.serverTimestamp(),
  expireAt: Timestamp.fromMillis(now + FINDER_TTL_MS),  // FINDER_TTL_MS = 120_000
});
```

**The mitigations are genuinely strong, and the honest version is still a good story:**

| Control | Value | Evidence |
|---|---|---|
| Opt-in only | Written only when the user starts Precision Finding | `finder.functions.ts:103` |
| Lifetime | **120 seconds** hard expiry | `finder.functions.ts:11` |
| Stop = delete | Opting out deletes the record | `finder.functions.ts:151` |
| Client-readable? | **No. Never.** `allow read, write: if false` | `firestore.rules:184-186` |
| Match receives | Distance + bearing only, never coordinates | `finder.functions.ts` return shape |
| Quality gate | Fixes worse than 30 m refused | `finder.functions.ts:13,185` |

**Do not replace one absolute with another.** The correct framing is: *ordinary use
stores nothing precise; one opt-in feature stores it for two minutes and nobody can
read it.* Selling that honestly is stronger than an absolute that is not true.

---

## §2 — Other verified corrections

| # | If the site says… | Truth | Evidence |
|---|---|---|---|
| 1 | Geohash cell "~75 m" | ~~**150 m × 75 m**~~ — **SUPERSEDED 2026-08-17 (S127):** 75 m matches no geohash precision. Precision 7 = **~153 m N-S × ~106 m E-W at 46°N**. This file is dated 2026-08-04; `data-truth-table.md` row L1 is the authoritative source and outranks it. | `lib/src/core/geo_service.dart:105-107` |
| 2 | Bluetooth/RSSI is stored, uploaded, or deleted after 10 min | **RSSI never leaves the device.** No server-side write exists. | no `rssi` write in `functions/src/`; `geo_service.dart:377-378` writes only `geohash` |
| 3 | We collect political affiliation | **Not collected.** No such field. | `functions/src/modules/auth/auth.schema.ts` |
| 4 | Crash reporting is Firebase only | **Sentry is also a processor**, client *and* server. Must be listed. | `pubspec.yaml:12`, `functions/package.json:26` |
| 5 | Religion/ethnicity "help suggest better matches" | It is a **hard exclusion** — a mismatch removes the profile entirely. Art. 22 automated decision-making. | `functions/src/modules/compatibility/compatibility_calculator.ts:100-106` |
| 6 | Weekend Getaway timing | Fri 19:00 → Sun 19:00 **in the user's own current local timezone, following them if they travel.** No longer anchored to Europe/Ljubljana — shipped 2026-08-08. | `subscriptions.functions.ts` (`userTimezone`, `activateWeekendPass`, `refreshWeekendPassWindow`); `lib/src/core/device_timezone.dart` + `user_timezone_sync.dart` write/refresh `users/{uid}.timezone` |

---

## §3 — Tasks

Each task is independently shippable. Do them in order; task 1 is the only one that is
purely mechanical.

### Task 1 — Replace the `/privacy` page content
**Source:** `docs/legal/privacy-policy.md` in the app repo (this file's sibling).
**Action:** render that markdown as the privacy page. Structure, section numbering and
callout boxes are all intentional — preserve them.
**Done when:** `/privacy` matches the .md verbatim, and the "Last updated" date matches.

### Task 2 — Audit marketing copy for the same false claims
**Why separate from task 1:** fixing the legal page while the homepage still says "we
never store your location" leaves the contradiction in place, and a contradiction
between marketing copy and the privacy policy is worse than either alone.
**Scope:** every user-visible string. Based on the component list, start with
`CoreFeatures.tsx`, `ProximityMap.tsx`, `ProximityRing.tsx`, `HeroCardStack.tsx`,
`app/about/`, `app/business/`, and any i18n/copy files.
**Search for:** "never store", "no GPS", "not stored", "75 m", "75 metres", "RSSI",
"Bluetooth", "anonymous", "we don't track", "political", and any claim about location
retention.
**Done when:** every hit is either consistent with §1–§2 above, or rewritten.

### Task 3 — Add Precision Finding to the feature copy
The site currently has no honest description of the app's most impressive feature. §1
gives the framing. This is a marketing opportunity, not just a compliance fix — "we
store it for two minutes and even we can't read it" is a better claim than silence.

### Task 4 — Terms of Service: Weekend Getaway
**Unblocked — decision resolved in code, 2026-08-08.** See §4 below for the wording
this task now needs.

---

## §4 — Decision resolved: option (a) shipped

Founder decision 2026-08-04 (BLOCKER-LEGAL-004): the Weekend Getaway window is
evaluated in the user's **current** location, not where they were at purchase. Option
(a) — capture the device timezone and keep it fresh — is what shipped, not the CET-anchor
shortcut (b) this brief originally floated as the pre-launch default.

`users/{uid}.timezone` is written at registration and refreshed on every app resume
where the device zone actually changed. `getNextWeekendWindow(timezone)`
(`functions/src/utils/weekend-window.ts`, luxon, DST-safe) computes the window per user.
Flying mid-pass **follows the user**: flying east shortens the remaining pass in
absolute hours, flying west lengthens it — accepted and intentional, not a bug to word
around.

**Task 4 ToS wording needed:** replace any "Fri 19:00 – Sun 19:00 CET/CEST" framing with
language stating the window runs Friday 19:00 to Sunday 19:00 **in the user's own local
time**, and that travelling across timezones during an active pass can shorten or
lengthen it. Do not state a fixed CET/CEST anchor — that would now be false.

---

## §6 — 2026-08-11: ToS §7 rewritten. Sync required before App Store submission.

**Status of Task 4 above: the wording it asked for now exists.** It was specified
2026-08-08 and never applied anywhere — not to the repo markdown, not to the site. It has
now been written into `docs/legal/terms-of-service.md` §7 in **both** EN and SL. This
section is the diff the website and the Google Doc still need.

**Why this is submission-relevant, not just hygiene:** `trembledating.com/tos` is the
**Age Suitability URL** registered in App Store Connect. A reviewer can open it. Two of
the four items below are claims Apple checks under Guideline 3.1.2.

### The four changes

| # | Find on the site (EN + SL) | Replace with | Severity |
|---|---|---|---|
| 1 | "No manual cancellation is required" / "Ročnega preklica ni potrebno izvesti" (Weekend Getaway) | Weekend Getaway is an **auto-renewable weekly subscription** that renews until cancelled, and must be cancelled manually before the next renewal date | **Highest.** The old text tells an EU consumer they need not cancel a recurring charge. Wrong under 3.1.2 *and* consumer law. |
| 2 | "19:00 CET" / "19:00 po SEČ" | Friday 19:00 – Sunday 19:00 **in the user's device's current local time zone**; travelling across zones during an active pass can shorten or lengthen it | High — contradicts shipped LEGAL-004 behaviour (Truth Table B1) |
| 3 | "Tremble Pro" (every occurrence, both languages) | **Signal Prime** | Medium — the store, the app, and RevenueCat all say Signal Prime; the ToS was the only place still using the old name |
| 4 | "Lifetime access: €149.99 **(coming soon)**" / "149,99 € **(prihaja kmalu)**" | €149.99 one-time — it is shipping in this submission. Also add the previously-missing **Weekend Getaway: €2.99/week** line | Medium |

Prices themselves were **verified correct** and must not be changed: €7.99/mo, €59.99/yr,
€149.99 lifetime, €2.99/week. The USD figures visible in a sandbox purchase sheet
($6.99 / $49.99 / $129.99 / $2.99) are the same Apple price tiers on the US storefront —
not a discrepancy.

> **Superseded 2026-11-05 by plan `20261103-prices-from-the-store`.** The Terms §7 no longer
> state any amount: the store shows the price before purchase, tax included, and it differs
> by country. The website may show these euro amounts only as Slovenian prices, labelled as
> such. See Truth Table row B5.

### Where the text lives

Per the S99 founder decision, the sync chain is **manual and permanent**:

```
docs/legal/terms-of-service.md   ← done 2026-08-11
        ↓ hand-copy
Google Docs (legal copy source of record)
        ↓ hand-copy
website app/tos/page.tsx  (hardcoded EN + SL string literals, separate repo)
```

Copy §7 wholesale from the markdown rather than patching phrase-by-phrase — Rule #172:
a wording fix that lands in three of four places is still a wrong document.

---

## §7 — 2026-08-29 (S161): Cloud Vision disclosure. **New material, not a correction.**

**This is not a wording fix — it is processing we have never disclosed anywhere.** Every
photo a user uploads (profile photos **and** view-once Pulse Intercept photos) is sent to
**Google Cloud Vision SafeSearch**, and a per-user record of the upload plus Google's
nudity/violence scoring is kept in Firestore. None of the four legal documents mentioned
Cloud Vision until this session. That is an Art. 13/14 gap of the same class as the
missing Sentry row, and it is larger, because the data involved is photographs.

**Everything below is already written into the repo markdown.** The founder-side legs are
the Google Doc and the website; the sync chain from §6 is unchanged and still manual.

### What the site and the Google Doc need

| # | Where | What to add | Severity |
|---|---|---|---|
| 1 | `/privacy` — new section | **§2.12 Automated Photo Screening**, wholesale from `docs/legal/privacy-policy.md`. Copy the section, do not paraphrase it. | **Highest** — undisclosed processing of photographs |
| 2 | `/privacy` — §2.5 Pulse Intercept | The **report exception**: a view-once photo the recipient reports is copied to us and kept **30 days**. "Destroyed after viewing" is no longer the whole sentence. | High |
| 3 | `/privacy` — §6 sub-processors | New row: **Google LLC (Cloud Vision)** — automated photo screening, **global endpoint, not pinned to the EU**. Do not write "EU" in this row. | High |
| 4 | `/privacy` — §4 retention table | Two new rows: the 30-day reported-photo evidence copy, and photo screening records (**no automatic expiry**). | High |
| 5 | `/privacy` — §5 deletion | Gym Mode presence and crossing records are now deleted on erasure (shipped and deployed 2026-08-27); report evidence is too. And the honest exclusion: **screening records are not yet removed automatically.** | Medium |
| 6 | `/erasure` | The same two changes — gym records added to the deleted list, screening records named under "what is kept". Already written into `PUBLISH-data-erasure.md`. | Medium |

### Two things not to get wrong

**✅ "EU" for Cloud Vision is NOW CORRECT — this instruction has flipped, 2026-08-31 (S170).**
It said *do not write EU* through S161 (endpoint un-pinned) and S163–S169 (pinned but
undeployed). The functions deployed **2026-08-30 (S169)** and the endpoint was then proven
in production — `moderation_events/8e57cf08`, `hadVerdict: true` with a varied per-image
verdict, which is what rules out a fail-open host masquerading as a healthy one. **Apply §8
now:** the repo's privacy policy already carries the EU wording in its body, and the Google
Doc and website still need the same swap.

**Do not quote a retention period for screening records.** There is no TTL on
`moderation_events` and account deletion does not reach it. The published wording states
that plainly and offers manual deletion on request. Substituting a period we intend to
enforce for one we actually enforce is the exact defect Rule #171 exists to prevent —
and it would be worse here, because the honest version is what creates the pressure to
ship the fix (backlog **B3**).

### One claim to check *before* the next App Store submission

The App Store description currently reads: *"Every uploaded photo is screened before it
can appear on a profile."* Screening is real, but it is **invoked by the client**, and
nothing server-side yet requires it to have happened — the gate is backlog **B2 PR 2/4**.
The sentence is a promise about an enforcement that does not exist yet. It was **not**
changed this session: App Store Connect is read-only while 1.0 is in review, and the
right fix is to ship the gate rather than weaken the sentence.

---

## §8 — EXECUTED 2026-08-30. Cloud Vision IS EU. (Gate lifted; kept for the record.)

**This section's gate is OPEN — apply it.** It was written ahead of the deploy so it would
not be re-derived later, and its trigger has been met.

**Deployed 2026-08-30 (S169)**, proven the same night by a fresh upload carrying
`hadVerdict: true` **and a varied per-category verdict** — the only evidence that
distinguishes a working endpoint from a fail-open one. `runSafeSearch` builds the Vision
client as `new vision.ImageAnnotatorClient({ apiEndpoint: "eu-vision.googleapis.com" })`,
so Google stores and processes the image in the European Union only.

**The gate text below is left as written.** It says "do not apply yet" in a few places and
those clauses are spent. It is kept rather than deleted because the *check* it describes —
step 3, confirm `hadVerdict: true` before publishing an EU claim — is the reusable part,
and S170 found that a satisfied gate left shut goes on instructing its reader for a full
session after it should have opened (Rule #305).

### After the deploy, three edits

| # | Where | What to change |
|---|---|---|
| 1 | `/privacy` — §2.12, the "image itself is sent to Google" paragraph | Replace *"global service endpoint … not pinned to the European Union"* with the EU paragraph. It is already written, **inside** the `PUBLISH GATE` comment in `docs/legal/privacy-policy.md` §2.12, between the `----- replacement paragraph -----` markers. Copy it verbatim — and note it is deliberately held in the comment rather than in the body, so that the published file never carries an EU claim ahead of the deploy. |
| 2 | `/privacy` — §6 sub-processors, the Cloud Vision row | Location cell becomes **EU (`eu-vision.googleapis.com`)**. This is the only sub-processor row in the table whose "EU" is backed by a named host rather than an assumption — the R2 and Places rows are still unverified (Truth Table §6 item 6). |
| 3 | Truth Table + this brief | Flip the Cloud Vision sub-processor row from 🟡 to 🟢 and record the deploy revision, not the commit. A revision ID without its `updateTime` is not proof (Rule #278). |

### How to check it actually worked, before publishing anything

The failure mode here is silent in the worst direction. If the EU host is unreachable for
the project, every Vision call throws, `runSafeSearch` returns `null`, and
`decidePhotoModeration` **approves** — screening stops happening and no user, log line or
error surface says so. So:

1. After deploying, upload one photo on the demo account.
2. Read the `moderation_events` document for it and confirm **`hadVerdict: true`**.
   `false` means Google never answered, which is exactly what a wrong endpoint looks like.
3. Check Cloud Logging for `[MODERATION] SafeSearch failed against eu-vision.googleapis.com`.
   That line is the other half of the signal and it names the host on purpose.

Only after `hadVerdict: true` is observed should the EU wording be published. Publishing
it because a deploy reported success would repeat the mistake of trusting a CLI's exit
code over the service's own state.

---

## §9 — 2026-08-31 (S171): the live site is 20 days behind, not four swaps behind

**Measured, not assumed.** All three pages were fetched from `trembledating.com` and their
text extracted on 2026-08-31:

| Page | Live "Last updated" | Commits behind | HTTP |
|---|---|---|---|
| `/privacy` | **11 August 2026** | **12** | 200 |
| `/tos` | **11 August 2026** | 2 | 200 |
| `/erasure` | *(page carries no date)* | 4 | 200 |
| `/terms` | — | — | **404** — not a route; the ToS lives at `/tos` |

**Why this section exists.** The S171 handoff described this task as four swaps — the false
ToS sentence, the EU endpoint, the 90-day screening record, and server-side intercept
screening. Applying only those four would have left the live `/privacy` page still carrying
**every correction made between 11 and 29 August**, including three that are corrections of
*false* statements rather than additions:

- `7f39b45e` — the geohash cell size, a figure that ships in the policy and was wrong.
- `ec32f18c` — the gym section described a GPS-to-server transfer **that never happens**,
  and two gym collections were undisclosed ([[truth-table-silence-becomes-invention]]).
- `8de709ad` — Rule #171 wording: a TTL makes data *expire*, it never *deletes on request*.
  Three retention passages still say the wrong thing live.

Plus the additions: Cloud Vision screening disclosed (`0a59fb4d`), Art. 22(3) automated-
decision-making extended to name photo screening (`199e4d49`), `moderation_events` retention
and erasure (`08a24700`), the EU endpoint (`87983864`, `32c3a797`), and E8/E9 (`2e1fbfff`,
`41f8a2bd`).

**So the instruction is REPLACE WHOLESALE, not spot-swap.** Take the whole body of each
`PUBLISH-*.md` file and replace the corresponding page's text with it. A spot-swap list is
the wrong tool for a 20-day gap — it is how a page ends up internally inconsistent, half
current and half not, with no marker saying which half.

```
docs/legal/PUBLISH-privacy-policy.md      →  trembledating.com/privacy
docs/legal/PUBLISH-terms-of-service.md    →  trembledating.com/tos
docs/legal/PUBLISH-data-erasure.md        →  trembledating.com/erasure
```

The `PUBLISH-` files are safe to copy verbatim as of S170 — they carry no held gates and no
claim ahead of the running system. Verified: `diff PUBLISH-privacy-policy.md
privacy-policy.md` is **identical**, and the ToS pair differs only by the internal
derivation header, which is deliberately not published.

### Both languages. The English-only fix is the trap this task actually contains.

The ToS and privacy pages are bilingual and **§16 says the Slovenian prevails in any
discrepancy.** S170 rewrote the English ToS §3 and recorded the correction as done; the
Slovenian §3 still said *"Aplikacija namenoma ne vključuje besedilnega, slikovnega ali video
klepeta med uporabniki"* — the same false sentence, untouched, in the governing language.
Fixed in the repo on 2026-08-31 (S171). **When syncing the website, replace the Slovenian
half of each page too, and grep the result in both languages.**

### While the page is open: two anchors build 59 already links to

`consent_step.dart:186,197` deep-links the registration Art. 9 consent tiles to
`https://trembledating.com/privacy#art9-religion` and `#art9-ethnicity`. **Neither `id` exists on
the live page** (checked 2026-08-31 — zero occurrences in the served HTML). Nothing dangles: an
unknown fragment simply lands at the top of the policy, and the code comment at `:58` says that is
the intended fallback. But the link is in **build 59**, in the registration flow **an App Review
reviewer walks through**, and it currently goes to the wrong place.

The repo policy has the matching content but no anchors — the consent table is at
`PUBLISH-privacy-policy.md:150-151` and the substantive paragraph at `:172`. When rebuilding the
page, give those two sections `id="art9-religion"` and `id="art9-ethnicity"`. This is the cheapest
item on the list and it is the only one a reviewer can physically tap.

**The wider point, and the reason this task is not merely tidy-up:** the app does not bundle any
legal text — `login_screen.dart:667,672` and `premium_screen.dart:1018,1032` open
`trembledating.com/tos` and `/privacy` directly. **The false ToS sentence is therefore the terms a
user is asked to ACCEPT at registration in the shipped build**, not just marketing copy on a
website nobody reads.

### Verification, after the founder publishes

```bash
curl -s https://trembledating.com/tos     | grep -c "does not include text, image"          # must be 0
curl -s https://trembledating.com/tos     | grep -c "besedilnega, slikovnega ali video"     # must be 0
curl -s https://trembledating.com/tos     | grep -c "Pulse Intercept"                       # must be >0
curl -s https://trembledating.com/privacy | grep -c "eu-vision.googleapis.com"              # must be >0
curl -s https://trembledating.com/privacy | grep -c "global service endpoint"               # must be 0
curl -s https://trembledating.com/privacy | grep -c "31 August 2026"                        # must be >0
```

**The date is part of the sync, not decoration.** All three publishable documents were
materially changed on 2026-08-31 and all three still carried "Last updated" dates of 19 or
26 August until this session bumped them. A changed term under an unchanged date defeats the
only signal a user or a regulator has that the terms moved.

---

## §10 — 2026-09-02 (S178): a location transfer the site has never mentioned, and a store nobody disclosed

**Two new items, and one of them is not about the app at all — it is about this website.**

### 10.1 — The site says GPS never leaves the phone. That is no longer true.

The privacy policy's central privacy claim was that raw coordinates never leave the device
except during Precision Finding. Truth Table row **L5** established there is a second
exception: the **gym search box sends exact `latitude`/`longitude`, plus the typed text,
from the device straight to `places.googleapis.com`**. It bypasses our backend entirely, it
is live in production, and because the gym step sits inside onboarding it can fire **before
someone has an account**.

> **⚠️ UPDATED 2026-09-05 (S179) — the decision was reversed, and the copy below reflects
> the NEW behaviour.** `ADR-017` first kept the coordinate exact on the stated ground that
> gym detection needed the precision. That premise was false: detection runs server-side off
> the coarse geohash and never contacts Google, and the exact value only centred a **50 km**
> bias circle. **The app now rounds to 2 decimal places (~1 km) before sending.** So the site
> must say *approximate location*, never *exact coordinates* — publishing the S178 wording
> would now be wrong in the opposite direction.

**The flow is staying, at reduced precision.** The sentence it replaces is still the
highest-priority item on this page, because that sentence is not merely incomplete — it is
false as published.

| # | Page | What to change | Priority |
|---|---|---|---|
| 1 | `/privacy` — §1 Introduction | "There is exactly **one** exception" → **two**, listing Precision Finding and gym search. | **Critical** |
| 2 | `/privacy` — §2.1 | The callout headed *"No GPS leaves your phone in normal use"* is the false one. New heading: *"No GPS reaches our servers in normal use"*, with both exceptions named. | **Critical** |
| 3 | `/privacy` — §2.6 Gym Mode | New subsection: choosing a gym sends an **approximate** location (rounded to ~1 km) to Google; it does not go through our servers; it can happen before signup; the fallback with no location permission is a fixed national point. | **Critical** |
| 4 | `/privacy` — §4 retention table | Row "GPS coordinates (ordinary use)" changes *Never transmitted* → **Never sent to us**; add the Google row (**approximate location, rounded before sending**); add proximity pair counters (**90 days**), recap dismissal log, registration draft, deduplication keys, waitlist. | High |
| 5 | `/privacy` — §5 | New "What account deletion does not currently reach" block — see 10.3, it has a gate. | High |
| 6 | `/privacy` — §6 sub-processors | Places row must say it **receives an approximate location directly from the device**; Upstash row must carry the 90-day pair counters. | High |
| 7 | `/tos` — §8 **and** §8 SL | New paragraph on the Places transfer, **in both languages**. | High |
| 8 | `/tos` — §10 **and** §10 SL | Provider list gains **Google LLC (Places API)** and **Google LLC (Cloud Vision)**. Cloud Vision was missing from the ToS entirely — the privacy policy has carried it since S161. **Both languages.** | High |

**§16 governs: the Slovenian text prevails.** A fix that lands only in English leaves the
falsehood in the text that actually binds, and a grep for the English sentence then reports
the page clean — [[wording-fix-must-reach-the-template]]. Items 7 and 8 are each **two**
edits, not one.

### 10.2 — The website itself collects personal data that no document disclosed

Truth Table row **P8** / `BLOCKER-WAITLIST-UNGOVERNED`. **This one is the website's own
doing, not the app's.**

`waitlist/{autoId}` in the production Firestore project holds **`email` + `firstName`** for
people who signed up on trembledating.com and never created an account. **Three live
records, oldest 2026-04-02** — counted over the Firestore REST API on 2026-09-02, not
estimated.

- No repository document mentioned it before today — zero hits across `docs/legal/` and
  `tasks/dpia.md`.
- **No retention period, no expiry, no deletion path.** Account deletion sweeps by user ID
  and these people have none.
- `firestore.rules:194-203` allows **unauthenticated `create`** and has no `hasOnly()` on
  the key set, so the stored shape is already wider than the validated one — all three
  records carry a `firstName` the rule never mentions.

**⚖️ Founder decision 2026-09-06:** the three existing records are **his wife, Martin and
friends** — kept, not purged, and no re-consent email. That settles the rows. It does not
settle the box.

### ⛔ FOUNDER TODO — the sign-up box itself, on the website

**Owner: founder. Taken 2026-09-06 — lands with the missing site pages.**

Wherever that email field appears on trembledating.com, it needs **at the point of
collection** — not on a separate page reached later:

1. **One line saying what the data is for.** e.g. *"We'll email you once, when Tremble
   launches. Nothing else."* Say what you will actually do, not what sounds safest.
2. **A link to the privacy policy**, next to the field.
3. **What you keep and for how long** — the recommendation is *24 months*, matching the
   retention figure that goes into the sweep below.
4. **A way out** — the stored `unsubscribeToken` already exists and nothing uses it. Either
   wire an unsubscribe link to it or drop the field; a token that unsubscribes nobody is
   worse than no token, because it reads like a control that exists.

The legal reason: the disclosure has to happen **when the data is obtained**. A privacy
policy that covers it three clicks away does not satisfy that on its own.

### ⚠️ NOT a website task — do not wait for the site to fix these

The open-write problem is **not** fixable from trembledating.com, and it would be easy to
assume it is because the website is what writes the data:

| | Where it actually lives | Whose |
|---|---|---|
| The four items above | website repo | **founder** |
| `hasOnly()` so an arbitrary caller cannot write arbitrary fields | **`firestore.rules:194-203`, this repo** | ours |
| A retention sweep, and a deletion path that works for someone with no account | **`functions/`, this repo** | ours |

The bottom two rows need a **rules/Functions deploy**, which is why they sit behind
`BLOCKER-APPSTORE-RESUBMIT-1.0` and not behind the site work. Neither half unblocks the
other; they just both have to happen before launch.

### 10.3 — ✅ GATE SATISFIED 2026-09-09 (S182). The three erasure improvements are live.

`deleteUserAccount` was deployed to `am---dating-app` on **2026-09-09**, `updateTime`
**`2026-09-09T09:17:38Z`**, read back from the Cloud Functions v2 API rather than trusted
from the CLI's success line. It carries `f2276fcd` — registration draft, recap dismissal
log and Redis pair-counter erasure.

`docs/legal/PUBLISH-privacy-policy.md` §5 has been swapped to the post-deploy wording the
gate itself specified, the three records added to the §5 opening list, and the §4 rows for
*Recap dismissal log*, *Registration draft* and *Proximity pair counters* updated. The
matching *NOT DEPLOYED* warnings were stripped from Truth Table rows **P7**, **E12**, **E13**
and **S3**.

**⚠️ THIS IS NOW AN OWED REPUBLISH, and it runs the opposite way to the old gate.** The
live `/privacy` still carries the pre-deploy text, which tells users their registration
draft is **not** deleted and that they must email `privacy@trembledating.com` to have it
erased by hand. That is no longer true — it *is* deleted, synchronously. The published
policy now **understates** what the running system does and sends users through a manual
process that no longer exists. Less dangerous than overstating, still wrong, still ours.

Publish `PUBLISH-privacy-policy.md` wholesale (§10.4), never spot-swapped.

### 10.4 — How to sync, and how to check

The chain is still manual and still `Truth Table → repo .md → Google Docs → website JSX`
— [[legal-copy-source-is-google-docs]]. **Replace the page bodies wholesale** from
`PUBLISH-privacy-policy.md` and `PUBLISH-terms-of-service.md` rather than spot-swapping;
§9 explains why spot-swaps kept leaving the site behind.

Both files now carry **Last updated: 5 September 2026**. The date is part of the sync.

After publishing, these must all return non-zero:

```bash
curl -s https://trembledating.com/privacy | grep -c "directly to Google"
curl -s https://trembledating.com/privacy | grep -c "90 days"
curl -s https://trembledating.com/privacy | grep -c "5 September 2026"
curl -s https://trembledating.com/tos     | grep -c "Places API"      # expect >= 2 — EN and SL
curl -s https://trembledating.com/tos     | grep -c "Cloud Vision"    # expect >= 2 — EN and SL
```

And these must each return **zero**. The first is the sentence that was false as published;
the second and third are the S178 wording, now wrong in the other direction because the app
no longer sends an exact position:

```bash
curl -s https://trembledating.com/privacy | grep -c "No GPS leaves your phone"
curl -s https://trembledating.com/privacy | grep -ci "exact coordinates .*Google"
curl -s https://trembledating.com/tos     | grep -ci "natančne koordinate.*Places"
```

---

## §11 — EXECUTED 2026-09-06. Email disclosure published on website.

**Status:** Published wholesale on trembledating.com on 2026-09-06 (Session 180). Both
languages live on /tos, the full /privacy update live, /support live. Verified against the
live site on 2026-09-07 — grep results under "Verified live" below.

**Before this, no published document — not the privacy policy, not the ToS, not the site —
had ever said Tremble sends email at all.** The S179 function-axis sweep (Truth Table E17,
E18, E19) found three flows behind a single four-word Resend row. One of them (the
match-notification email, E17) has since been **removed from the running system
entirely** — [ADR-019](../../tasks/decisions/ADR-019-match-notification-email-removed.md).
The other two (welcome email, safety-alert email) are live and were never disclosed.

**The site needs additions, not corrections** — there is no false claim to retract here,
only silence to fill. That silence is now closed in the repo markdown; this section is
what still needs to reach the site and the Google Doc.

### What the site and the Google Doc need

| # | Where | What to add | Severity |
|---|---|---|---|
| 1 | `/privacy` — new section | **§2.13 Transactional Email**, wholesale from `docs/legal/PUBLISH-privacy-policy.md`. Copy the section, do not paraphrase it — see the paste-ready text below. | High — undisclosed processing |
| 2 | `/privacy` — §4 retention table | Two new rows: welcome email, safety-alert email. Both say "not stored by us after sending" — see the table below. | Medium |
| 3 | `/privacy` — §5 deletion | New sentence: a welcome or safety-alert email already sent is outside deletion's reach, same reasoning as RevenueCat/store records. | Medium |
| 4 | `/privacy` — §6 sub-processors | Resend row expanded to say WHAT it receives, not "transactional email". New row: **Cloudflare, Inc. (Email Routing)** — separate from the existing R2 row, same vendor, different data. New row: **Google LLC (Google Workspace)** — the AMS company mailbox where safety-alert email comes to rest (founder answer 2026-09-06). **Do not write a region for it** — the Workspace data-region setting is unverified, same posture as the R2 and Places rows. | High |
| 5 | `/tos` — §8 **and** §8 SL | New paragraph: what we email and when, and the explicit statement that no match email is sent. **Both languages.** | High |
| 6 | `/tos` — §10 **and** §10 SL | **No change needed** — Resend Inc. and Cloudflare Inc. are already named in both languages' provider lists. Checked, not assumed. | — |

**§16 governs: the Slovenian text prevails.** Item 5 is **two** edits, not one —
[[wording-fix-must-reach-the-template]].

### Paste-ready — `/privacy` §2.13 (new section)

Copy verbatim from `docs/legal/PUBLISH-privacy-policy.md` §2.13 "Transactional Email". It
states: two email purposes (welcome, safety-alert), both via Resend; **no email is sent on
a match** and why (a mutual wave is push-only — E6 — precisely because an email naming a
person is permanent and unreachable by erasure, the same reasoning ADR-019 records);
account deletion does not confirm by email; retention of a sent email belongs to the
recipient's provider, not to us.

### Paste-ready — `/tos` §8 addition (both languages)

**English**, appended after the gym-search paragraph:

> The Controller sends transactional email through Resend: a welcome email when you
> complete onboarding, and an internal safety-alert email when a report or block is filed.
> **No email is sent when you get a match** — a mutual wave is announced only by push
> notification, never by email. See §2.13 of the Privacy Policy.

**Slovenian**, appended after the matching gym-search paragraph:

> Upravljavec pošilja transakcijska e-poštna sporočila prek Resend: dobrodošlico ob
> zaključku registracije in interno varnostno obvestilo, ko je vložena prijava ali
> blokada. **Ob ujemanju (matchu) e-pošte ne pošiljamo** — o vzajemnem pozdravu vas
> obvestimo izključno prek potisnega obvestila, nikoli po e-pošti. Glejte točko 2.13
> Politike zasebnosti.

### Do NOT publish a match-email disclosure of any kind

The site has never mentioned a match-notification email, so there is nothing to retract
there — but a stray marketing draft or an old Google Doc revision could still contain
copy planned before ADR-019 landed. **Grep whatever source the site copy comes from for
"match" near "email" or "pošt" before publishing**, and if anything surfaces, it describes
a feature that does not ship — delete it rather than word it carefully.

### Verification, after the founder publishes

```bash
curl -s https://trembledating.com/privacy | grep -c "Transactional Email"      # must be >0
curl -s https://trembledating.com/privacy | grep -c "safety-alert"             # must be >0
curl -s https://trembledating.com/tos     | grep -ci "no email is sent when you get a match"   # must be >0 (EN)
curl -s https://trembledating.com/tos     | grep -c "Ob ujemanju"                              # must be >0 (SL)
curl -s https://trembledating.com/privacy | grep -c "6 September 2026"         # must be >0
```

And this must return **zero** — there is no match-email feature to describe as live:

```bash
curl -s https://trembledating.com/privacy | grep -ci "match.*email.*sent\|email.*sent.*match"
```

### Verified live — 2026-09-07 (S181)

Every §10 and §11 check above was run against the live site. All pass:

| Check | Page | Expected | Measured |
|---|---|---|---|
| `Transactional Email` | /privacy | > 0 | 1 |
| `safety-alert` | /privacy | > 0 | 5 |
| `Google Workspace` | /privacy | > 0 | 1 |
| `6 September 2026` | /privacy | > 0 | 1 |
| `11 August 2026` | /privacy | 0 | 0 |
| `id="art9-religion"` / `id="art9-ethnicity"` | /privacy | > 0 each | 1 / 1 |
| `No GPS leaves your phone` | /privacy | 0 | 0 |
| `exact coordinates .*Google` | /privacy | 0 | 0 |
| match-email described as live | /privacy | 0 | 0 |
| `no email is sent when you get a match` | /tos | > 0 (EN) | 1 |
| `Ob ujemanju` | /tos | > 0 (SL) | 1 |
| `Resend` | /tos | ≥ 2 | 4 — both languages |
| `natančne koordinate.*Places` | /tos | 0 | 0 |

/support is live, bilingual, and complete. The homepage waitlist box carries all four
disclosures.

**Do not grep the live pages for a bare email address.** Cloudflare rewrites every
`mailto` address in the served HTML as `[email protected]`, so
`grep -c "privacy@trembledating.com"` returns 0 on a page that displays the address
correctly. This produced a false "stale page" verdict against /erasure on 2026-09-07 —
see below. Grep for a distinctive *sentence* instead.

### /erasure — checked 2026-09-07, already current

/erasure was reported as the one page not replaced. It was not stale. Every substantive
claim in `PUBLISH-data-erasure.md` was already live, checked marker by marker: the deleted-
data list including Gym Mode presence and Near Miss counts, the Art. 17(3)(e) anonymisation
of reports about you, the 2-year request record, Sentry 30 days, Crashlytics, RevenueCat,
Cloud Vision 90 days, the Apple private-relay note, the subscription-cancellation warning,
the consent-withdrawal section and the ZVOP-2 rights paragraph. All present.

The two greps behind the "stale" verdict were both false negatives:

1. `privacy@` → 0 because of the Cloudflare rewrite described above. The address renders.
2. `Izbris` → 0 because **there is no Slovenian erasure text to publish.**
   `PUBLISH-data-erasure.md` is English-only, as is `PUBLISH-privacy-policy.md`. Only the
   ToS is bilingual, and deliberately so — §16 makes the Slovenian text govern the
   contract. Confirmed live: `/tos` carries Slovenian, `/privacy` and `/erasure` do not.
   /erasure matches /privacy. Whether the erasure page *should* be translated is an open
   question, but it is an authoring decision, not a publication gap.

**The real gap was in the repo, not on the site.** `PUBLISH-data-erasure.md` was last
touched 2026-08-31 and never received the S180 email disclosure. Its "What is kept, and for
how long" list is the same surface as privacy §5, and privacy §5 gained the sentence about
already-sent email while the erasure page did not — the same miss pattern as
[[wording-fix-must-reach-the-template]]. Fixed 2026-09-07: a bullet was added mirroring
privacy §5 and §2.13 (no copy kept after sending; retention belongs to the recipient's mail
provider; deletion cannot withdraw a delivered message; deletion sends no confirmation
email), and **Last updated** moved to 7 September 2026.

**This one page therefore does need republishing** — for the new bullet and the date, not
for anything that was previously wrong. Paste-ready, comment-stripped text:

```bash
cd docs/legal && sed '/<!--/,/-->/d' PUBLISH-data-erasure.md > /tmp/erasure.md
grep -c "<!--" /tmp/erasure.md    # must print 0
```

Verify after publishing — grep the sentence, not the address:

```bash
curl -s https://trembledating.com/erasure | grep -c "7 September 2026"                    # > 0
curl -s https://trembledating.com/erasure | grep -c "cannot withdraw a message"           # > 0
curl -s https://trembledating.com/erasure | grep -c "<!--"                                # 0
```

---

## §12 — 2026-09-09 (S183): the feature axis. Five flows no published document mentions.

**Status: NOT URGENT, NOT BLOCKING. Do not publish these while build 59 is in App Review**
unless counsel says otherwise — none of them is a false claim, they are **omissions**, and a
policy edit mid-review is a change to a document the reviewer may already have read.

This came from the fourth enumeration axis — every user-facing feature, looked up in the
Data Truth Table. Five data flows had no row anywhere and therefore appear in no derived
document. New Truth Table rows **L6, P9, P10, E20, S7** carry the full evidence.

Ranked by what a regulator or a user would care about, not by effort:

| # | What the site/policy does not say | New row | Why it matters |
|---|---|---|---|
| 1 | **Two of our three sign-in methods are undescribed.** Google Sign-In requests `email` + `profile`; Apple Sign-In requests email + full name. The policy describes account creation as though email/password were the only route. | **P9** | This is the *first* data we ever receive about a person, and it comes from a third party. Cheapest, highest-value fix on this list. |
| 2 | **Firebase Auth sends email too.** §2.13 was written in S180 to be the complete account of when Tremble emails you. It lists the Resend flows and misses verification and password-reset mail, which Firebase sends directly. | **E20** | §2.13 currently reads as exhaustive and is not. Two sentences fixes it. |
| 3 | **A ban stores the accusation against you.** `bannedReason` is the reported reasons joined into a string, written onto your own user document. ToS §12 describes bans; nothing describes the record. It is also **absent from `exportUserData`** — an Art. 15 gap, since it is personal data about the user. | **S7** | The export gap is a code fix, not copy. Raised here so the two are not separated. |
| 4 | **Withdrawing Art. 9 consent leaves a timestamp.** `religionConsentAt` survives the deletion of `religion`. It is defensible under Art. 7(1) — we must be able to demonstrate consent — but the policy's withdrawal wording reads as if nothing remains. | **P10** | Accuracy, not exposure. One clause. |
| 5 | **The map tab talks to a server, and the tiles stay on your phone.** Anonymous range requests to `maps.trembledating.com` (Cloudflare-fronted); the cache at `map_cache_v2` is not reachable by account deletion. | **L6** | Lowest sensitivity — no identifier is attached. Worth a line only because §5 lists what deletion does *not* reach. |

### Two verified negatives — publish these with confidence

Both were checked this session and both are genuine competitive advantages:

- **There is no analytics SDK in the app.** `firebase_analytics` appears nowhere in `lib/`
  or `pubspec.yaml`; no `logEvent` call exists. The site may say Tremble collects **no
  product analytics whatsoever** — that is a checked fact, not a marketing line.
  **CORRECTED 2026-11-17: this check missed the native Gradle dependency.** Android
  builds carried `firebase-analytics` until it was removed in plan
  `20261117-blocker-cleanup-2` (PR C). The sentence is true only of an Android build
  cut after that PR (none is cut yet); do not publish it before then.
- **The map uses no third-party tile vendor.** Tiles are self-hosted. No Mapbox, no Google
  Maps, no MapTiler receives your viewport. Most dating apps cannot say this.

### Suggested sequencing

Do **nothing** on this list until build 59 clears review. Then publish items 1 and 2
together as a single small §2.13 + §3 amendment, and take 3–5 to counsel with the next
batch. Item 3's export gap should become a code task regardless of the copy decision.

---

## §5 — Not yet verified — do not publish these as fact

Three claims were carried forward from the old policy without independent confirmation:

1. Run Club encounter data 10-minute retention.
2. Bug report / IP / device metadata 90-day retention.
3. Whether any Bluetooth advertising identifier is persisted server-side (the claim was
   dropped from the policy; restore it only if it is).

Counsel has also not reviewed §2.2, §2.3 or §2.4 of the privacy policy — the
exact-location, Art. 9 and Art. 22 paragraphs. BLOCKER-LEGAL-001.
