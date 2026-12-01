# Tremble — Data Truth Table

> **This file is the single source of truth for every privacy-facing claim Tremble makes.**
>
> The privacy policy, the Terms of Service, the DPIA, the App Store / Play Data Safety
> labels and every line of website marketing copy **derive from this table**. They do not
> derive from each other. Where any of them disagrees with this file, that document is
> wrong and gets corrected — not this file.
>
> Every row was verified against application source or a live API response, never against
> another document. A row without a `Verified at` reference is not publishable.
>
> **Last verified:** 2026-09-01 (S177) · against `main`.
> **This pass did not walk the document — it walked the CODE.** Every Firestore collection,
> Redis key family, R2 prefix, on-device store and outbound host in the repository was
> enumerated first, and each was then looked up in this table. Eight had no row. That is a
> class of error no previous pass could have found, because every previous pass started from
> a paragraph and asked whether it was true (Rule #166).
>
> Rows added or corrected 2026-09-01: **L5**, **P7**, **E12**, **E13**, **E14**, **E15**,
> **E2b** (was wrong), **E4b** (reasoning was wrong), **S3** (list was incomplete), and
> **Google Places** in the sub-processor table.

---

## How to use this file

1. **Before publishing any privacy claim anywhere**, find its row here.
2. **If the claim is not in this table, it is not verified.** Add the row (with a code
   reference) or do not publish the claim.
3. **When code changes retention, storage location, or readability**, update this file in
   the same PR. The claim and the code move together or they drift apart again.
4. `test/legal/privacy_copy_claims_test.dart` enforces the subset of this table that
   appears in in-app copy. Extend it when you add a row that the app asserts.

**Rule #166** — an audit that walks a document can only find wrong claims. It can never
find a *missing* one. Start from the feature, not from the paragraph.

---

## 1. Location data — the part that matters

| ID | What | Stored where | Precision | Retention (**verified**) | Who can read it | Basis |
|---|---|---|---|---|---|---|
| **L1** | Coarse discovery position | `proximity/{uid}.geohash` | Geohash precision 7 = **~153 m N-S × ~106 m E-W at 46°N** (~153 m square at the equator). **Corrected 2026-08-17 (S127) — the long-standing "150 m × 75 m" was wrong; 75 m matches no geohash precision. Derived from 35 bits split 18 lon / 17 lat = 0.001373° per axis.** | **24 h TTL — ACTIVE in prod since 2026-08-04** | **Nobody via client.** `allow read: if false`. Server only. | Art. 6(1)(b) |
| **L2** | Precision Finding position | `matches/{matchId}/finder/{uid}` | **Raw `lat` / `lng` / `accuracy`** | **120 s TTL — ACTIVE prod + dev.** Deleted immediately on opt-out. | **Nobody via client.** `allow read, write: if false`. Not even the match. | Art. 6(1)(a) per-session consent |
| **L3** | **Bluetooth signal strength (RSSI) — it IS transmitted, and stored for 10 minutes.** ⚠️ **Row corrected 2026-09-26** (plan `20260925-radar-close-range`, Task 6). It said *"Never transmitted. On-device only… No server-side write exists"*, which the code contradicts. It was true by accident, not by design: until PR #226 (2026-08-22) the write was preceded by a read that Firestore always denied, so no row ever landed. | Firestore **`proximity_events/{autoId}.rssi`** (an integer, dBm), written by the **client**: `ble_service.dart:312-315` (`_onDeviceDetected`, `'rssi': result.rssi`) and `ble_restore_service.dart:101-104` (iOS state restoration). **One row per detected Tremble device per scan cycle** (a 15 s scan every 5 min; every 15 min on low battery), and only for readings at or above **−75 dBm** (`ble_service.dart:98,280`). Beside it: `fromUid` (the writer's own uid), the writer's **own** coarse geohash (L1), `timestamp`, `expiresAt`. **No identifier of the detected device or person is written.** `firestore.rules:332-341` REQUIRES the field. | One integer dBm reading. The client drops anything weaker than −75 dBm before writing. | **10 min** `expiresAt`, the same TTL as E1 (**ACTIVE in prod**). | **Nobody via client** (`allow read: if false`). **Server only:** `scanGymPresence` (`gym_presence.ts:374-383`) and `scanEventCrosses` (`event_crosses.ts:145-154`) read `rssi >= -75` from the last 2 minutes. **It does change what the user sees:** two people who both have a recent reading are shown under *near miss* rather than *also there* in the Gym and Event recaps (`data['nearMiss']`, `gym_recap_screen.dart:122`, `event_recap_screen.dart:250`). `scanProximityPairs` (matching and the proximity push) does **not** read it: that decision is geohash distance alone. | ⚠️ **Not assigned.** A basis for storing this was never decided, because this row said it was not stored. Founder / counsel. **Not verified against prod data:** no `proximity_events` document was read. The claim rests on the client write, the rule that requires it and the two server readers. |
| **L4** | Safe Zone locations | **Never transmitted.** SharedPreferences (`local_safe_zones`), exact `lat`/`lng`/`radius` and a zone `number` (1–3; no typed name since 2026-10-15). The centre is the phone's own position **or**, since 2026-10-15, a place the user picked in a Google Places search — that search is L5's flow, sent with **no position**; only the returned point is kept. | Exact, on-device | n/a — never stored server-side | Nobody. No server-side write exists. | n/a |
| **L5** | **Gym search location bias — the flow that leaves the phone for a third party.** Added 2026-09-01 (S177). **Since 2026-10-15 also the Safe Zone place search** (`PlacesService.placeAutocomplete`, called from `add_safe_zone_dialog.dart`): the typed text, the app language and a session token; then, when a suggestion is picked, **that place's ID** (`PlacesService.getPlaceDetails`, same session token), so Google learns which result was chosen; **no device position in either request** — the bias is the fixed centre of Slovenia (pinned by `test/features/safety/safe_zone_screen_source_test.dart` and `test/core/places_service_place_autocomplete_test.dart`). The chosen place's name and address come back, are shown, and are not stored. | **Google (Places API)**, `places.googleapis.com`. Sent **client → Google directly**; it does not pass through our server and we never store it. | `latitude` / `longitude` from `Geolocator.getLastKnownPosition()`, **rounded to 2 decimal places (~1.1 km N-S, ~0.77 km E-W at 46°N) before the request is built** — `PlacesService.coarsenCoordinate`, changed 2026-09-05 (S179). Below Apple's three-decimal *Precise Location* threshold **by definition**, so this is a coarse-location transfer. Plus the text the user typed and a session token. **Google also receives the request's source IP; that is not something rounding bounds.** | **We retain nothing.** Retention is Google's, under the Places API terms — not ours to state. | Google. Not us — no Tremble system ever receives it. | Art. 6(1)(f) (search the user asked for) **— ⚖️ FOUNDER DECISION [ADR-017](../../tasks/decisions/ADR-017-gym-search-location-precision.md), taken 2026-09-02 and REVISED 2026-09-05: coordinates are ROUNDED TO 2 DECIMALS, not left exact.** The first decision kept full precision on the stated ground that *"the gps needs precision for the gym detection"* — **that premise was false.** Gym detection runs server-side off the coarse geohash (`gym_presence.ts:151-162`, `:223`) and never contacts Google; the exact value only ranked autocomplete suggestions inside a **50 km** bias radius, where 2 decimals shift the centre by <3%. Precision is pinned by `test/legal/places_bias_precision_test.dart`. |
| **L6** | **Map tile requests — every pan of the Map tab reaches a Tremble-controlled host, and the tiles you looked at stay on the device.** Added 2026-09-09 (S183). | `https://maps.trembledating.com/planet.pmtiles` (`map_provider.dart:14`), fetched by HTTP **range request**. **Self-hosted — no third-party tile vendor is contacted.** The style JSON's only other origin, `protomaps.github.io`, is a schema reference and is not fetched at runtime. Verified 2026-09-09: the host answers `server: cloudflare`, `cf-ray: …-VIE`, so **Cloudflare fronts it and sees the requests**. `tasks/system_map.md:77-80` names the mechanism — a **Cloudflare Worker** serving vector tiles out of the **Cloudflare R2 `tremble-maps` bucket** — which the response headers independently corroborate. **Note where that leaves the axes:** the system map has described this host since it was built; this table never had a row for it. A document being right is not the same as the *right* document being right. On-device the decoded tiles are cached at `getApplicationDocumentsDirectory()/map_cache_v2` (`map_provider.dart:25-28`). | The host receives the **byte ranges requested** — which resolve to specific map tiles — and the request's source IP. At the Map tab's zoom levels a tile bounds the viewer to a neighbourhood. **No account identifier is attached:** `PmTilesVectorTileProvider.fromSource` is called with a URL and no headers, so the request carries no Firebase ID token and no uid. | **Server side: not established.** Whatever Cloudflare logs for this host has never been checked, and this row deliberately does not state a figure it has not verified. **On-device: the cache is versioned, not time-limited.** It survives app updates until `_mapCacheVersion` is bumped (1 → 2 already, to clear poisoned tiles) and **is not erased by account deletion** — `deleteUserAccount` is a server function and cannot reach the handset. | Cloudflare, as the host's edge. **Not other users, and not us in any identified form.** | Art. 6(1)(b) — drawing the map the user opened. |

> ### L5 — this section said there were four location flows, and there are five
>
> Added 2026-09-01 (S177). Section 1 is titled *"the part that matters"* and enumerated
> L1–L4: coarse geohash to our server, raw coordinates to the finder, RSSI never
> transmitted, Safe Zones never transmitted. Read as a set, it says the **only** exact
> coordinates that ever leave the device go to `matches/{id}/finder` under per-session
> consent.
>
> That is not true. When a user searches for a gym, `gym_search_widget.dart:177-189` reads
> `Geolocator.getLastKnownPosition()` and hands the raw `latitude`/`longitude` to
> `PlacesService.gymAutocomplete`, which POSTs them to `places.googleapis.com` as
> `locationBias.circle.center` together with the search text
> (`places_service.dart:200-228`). **It is the most precise location data the app handles,
> it goes to a third party, and it bypasses our backend entirely.**
>
> **It fires during registration.** `GymSearchWidget` is mounted by the onboarding gym step
> (`gym_step.dart:344`) as well as by My Gyms, so this can happen before a person has
> finished creating an account. `PLACES_KEY_PROD` is present in `.env.prod.json`, so it is
> live in production builds, not a dev-only path.
>
> **Why the table missed it for so long:** every row in this section describes a place data
> **rests**. L5 describes data in **transit to someone else**, which nothing in the schema
> prompted anyone to look for — the same shape as [[truth-table-silence-becomes-invention]]
> (Rule #254) and E5d before it. When Google Places was absent from the sub-processor list
> too, a document-vs-document review had nothing to catch it with.
>
> **A fallback exists and is not a mitigation.** With no permission or no last-known fix,
> the bias falls back to a fixed national centroid (46.1512, 14.9955 — central Slovenia).
> That is what happens when there is *nothing to send*; it does not reduce what is sent when
> there is.

> ### L4 — Safe Zones, and what used to leak — added 2026-08-26 (S152)
>
> A Safe Zone is a place the user has marked as one where they cannot match, cannot
> be detected, and the radar cannot be on. The zone is compared against the device's
> **exact** position **on the device** (`SafeZoneRepository.zoneContaining`). Inside one,
> `GeoService` writes `isActive: false` and publishes no geohash, `BleService` stops
> advertising **and** stops scanning, and both `proximity_events` writers refuse because
> the published-cell cache is null. The server sees a user who went inactive — which is
> **indistinguishable from switching the radar off**. It is never told a zone exists,
> where it is, or that the user entered one.
>
> **This row said something different until 2026-08-26.** It said nothing at all — the
> table had no L4, and the omission mattered, because `SafeZoneRepository` did write
> `users/{uid}.blockedGeohashes`: nine geohash-6 cells per active zone (centre plus all
> eight neighbours, ~611 m N-S × ~850 m E-W each at 46°N), **permanently, with no TTL**,
> read server-side by `getProximityMatchCandidates`. It powered an undocumented second
> behaviour — hiding *other people* standing in those cells from *your* results — the
> opposite direction from what the feature promises, and the only reason Safe Zone data
> ever left the phone.
>
> Removed on the client 2026-08-26. **The server-side read was removed 2026-08-27
> (S154)** — `getProximityMatchCandidates` no longer reads or filters on
> `blockedGeohashes`; deployed as part of a full production redeploy the same
> session. The App Review freeze this row cited was never founder policy
> (corrected S153).
>
> **Still outstanding: the field itself sits on existing user documents.** Nobody
> reads it anymore, so it grants no capability and leaks nothing further — but it
> is still nine geohash-6 cells of what a user marked most sensitive, retained
> with no TTL, on `users/{uid}`. The strip pass is a production data write and
> needs a row count in front of the founder and an explicit yes before it runs,
> same as any other. Tracked as the remainder of D-98.
>
> This is Rule #254's mechanism caught by reading the write path: the table's silence is
> what let the on-screen copy claim *"No logs. No history."* while the cells sat on the
> user document. That copy was removed from all eight locales in the same session (D-92).

**Evidence.** L4: [safe_zone_repository.dart](../../lib/src/features/map/domain/safe_zone_repository.dart)
(no Firestore import remains), [geo_service.dart:508-530](../../lib/src/core/geo_service.dart#L508-L530),
[ble_service.dart](../../lib/src/core/ble_service.dart) (`skipped_safe_zone`, `went_dark`).
L1: [geo_service.dart:355-385](../../lib/src/core/geo_service.dart#L355-L385),
[firestore.rules:220-239](../../firestore.rules#L220-L239), TTL confirmed live via Firestore
Admin REST `filter=ttlConfig:*`. L2: [finder.functions.ts:11](../../functions/src/modules/matches/finder.functions.ts#L11)
(`FINDER_TTL_MS = 120_000`), `:215-221` (the write), `:151` (delete on opt-out), `:13,185`
(fixes worse than 30 m are refused), [firestore.rules:184-186](../../firestore.rules#L184-L186).
L3 (corrected 2026-09-26): the client writes `rssi` to `proximity_events` (`ble_service.dart:312-315`, `ble_restore_service.dart:101-104`); `firestore.rules:332-341` requires it; the server reads it at `gym_presence.ts:374-383` and `event_crosses.ts:145-154`. The earlier line — "no `rssi` write anywhere in `functions/src`; the client writes only `geohash`" — tested the server and a different collection (`proximity/{uid}`, `geo_service.dart:377-378`), not the client's `proximity_events` write.

> ### Where the geohash is computed — added 2026-08-24 (S144)
>
> **The encode happens on the device, not on a server.**
> [geo_service.dart:533](../../lib/src/core/geo_service.dart#L533) calls
> `GeoHasher().encode(...)` client-side, and the write at `:553` carries the comment
> *"Write ONLY the minimized geohash — no lat, no lng"*. The document written to
> `proximity/{uid}` contains `geohash`, `radiusTier`, `radarActive`, `isActive`,
> `isLowPowerMode`, `updatedAt`, `geoHashExpiresAt` — **no coordinate field exists**.
> `encodeGeohash` in `proximity.functions.ts:73` computes *query ranges*, not ingest;
> no callable accepts a raw position for ordinary discovery.
>
> **Why this row exists.** This table records *what is stored where*. It had no column
> for **how the data got there**, so the privacy policy filled the gap with invented
> prose — "your device sends GPS coordinates to our servers … discarded in server
> memory" — which survived several document reviews because every review compared the
> policy to *this table* and this table was silent on the point. Corrected in
> `privacy-policy.md` §2.1, §3 and the §4 retention row on 2026-08-24.
>
> Ordinary use transmits **no precise location at all**. Precise location leaves the
> device only under L2 (Precision Finding). Rule #173: **a source of truth is also
> responsible for the questions it does not answer** — silence gets filled by whoever
> writes the next document.

> ### The only correct public framing
>
> *"Ordinary use never stores your precise location — only a coarse area, which expires
> after 24 hours and is deleted automatically thereafter. One opt-in feature, Precision
> Finding, stores exact coordinates for 120 seconds before they expire and are deleted
> automatically thereafter, and nobody can read them: not us in the app, not even your
> match."*
>
> **Never publish an absolute.** "We never store your location" was false for the whole of
> ADR-010's life and sat on the location-permission gate, i.e. at the exact moment consent
> was captured. That is the single worst place in the product for a false assurance.
> See Rule #165.
>
> **Never collapse "expires" and "is deleted" into one instant either.** Firestore TTL
> deletion is a best-effort background sweep (Google: "typically within 24 hours after its
> expiration date"), so "deleted after 24 hours" understates the true worst case by up to
> another 24 hours, and "stores exact coordinates for 120 seconds" reads as a hard ceiling
> when the record can physically persist well past it. See Rule #171 — this framing block
> is the template the website work will copy from, so it has to carry the hedge, not just
> the one-off passages that got fixed by hand.

---

## 2. Profile and matching data

| ID | What | Stored where | Retention | Basis | Notes |
|---|---|---|---|---|---|
| **P1** | Identity + profile: name, birth date, gender, bio, photos | `users/{uid}`, photos in R2 | Life of account | Art. 6(1)(b) | Photos served via R2; deleted on account deletion |
| **P2** | **Religion**, **ethnicity** | `users/{uid}` | Life of account | **Art. 9(2)(a) explicit consent, per field** | **Hard exclusion filter** — a mismatch removes the profile from results entirely. Art. 22 automated decision-making. Not a "soft score". |
| **P3** | `lookingFor` (relationship intent) | `users/{uid}` | Life of account | Art. 6(1)(b) | Stored and compared as a **key**, never a display label — see Rule on `lookingFor` label-vs-key |
| **P4** | Lifestyle: introversion, nicotine, drinking, exercise, sleep | `users/{uid}` | Life of account | Art. 6(1)(f) | Feeds `affinityMean` observability. **No threshold gate** — do not reintroduce one. |
| **P5** | Hobbies / interests | `users/{uid}` | Life of account | Art. 6(1)(b) | **Display only.** Not a filter. |
| **P6** | Political affiliation | **NOT COLLECTED** | n/a | n/a | No such field exists in `auth.schema.ts`. Remove from every document that lists it. |
| **P7** | **Registration draft — a second, complete copy of the profile.** Added 2026-09-01 (S177). | `drafts/{uid}` | **Life of account — and longer, until 2026-09-01.** No TTL. | Art. 6(1)(b); **Art. 9(2)(a) for the religion and ethnicity it carries** | The registration flow checkpoints the **whole** payload on every step, `religion` and `ethnicity` included. Rules: `allow read, write: if isSelf(userId)` (`firestore.rules:189`) — owner only, never another user. |
| **P8** | **Website waitlist — name and email of people who are NOT users.** Added 2026-09-02 (S178); this store was missed by the S177 sweep and by every review before it. **RETIRED 2026-11-16: the website waitlist is gone, and `firestore.rules` in this repository now denies every client read and write to `waitlist` (PR C, plan `20261116-blocker-cleanup`). The change is in the repo only until the founder deploys the rules to prod; prod still carries the old open `create` rule until then.** | Firestore `waitlist/{autoId}` — `email`, `firstName`, `source`, `subscribedAt`, `unsubscribeToken` | **Indefinite. No TTL, no erasure path, no deletion mechanism of any kind.** The oldest live record is **2026-04-02**, i.e. five months old at the time of writing. | Art. 6(1)(a) consent (marketing) — **but no consent record is stored**, only an `unsubscribeToken`. (For the three current rows this is moot — they are the founder's wife, Martin and friends, kept by decision 2026-09-06. It stops being moot the moment a stranger signs up.) | Written by the **website**, not by this repository — there is no `waitlist` writer in `functions/src` or `lib`, which is exactly why a code sweep of the app missed it. Until 2026-11-16 `firestore.rules` allowed **`create` with no authentication at all**, and validated four field types without constraining the key set, so any additional field could be written by any caller; read/update/delete were denied to everyone. **The repo rule is now `allow read, write: if false;` (no client can touch the collection; the Admin SDK ignores rules, so the documents can still be read and removed by hand).** **Prod is NOT yet on that rule: the deploy needs the founder's go (`DEPLOY_RULES_PROD`), so prod still accepts an unauthenticated `create` until it is deployed.** **3 documents live in prod, 0 in dev** (counted 2026-09-02 via the Firestore REST API; not re-counted on 2026-11-16: the read was refused by the tooling, so the number is unconfirmed). Decision 2026-09-06: the three existing documents are kept; deleting them needs the founder's explicit word. |
| **P9** | **Identity data received from Google and Apple at sign-in.** Added 2026-09-09 (S183). Three sign-in methods ship — email/password, Google, Apple — and only the first was described anywhere. | Google: `GoogleSignIn(scopes: ['email', 'profile'])` (`auth_repository.dart:967-968`) returns the account **email**, display name and photo URL, exchanged for a Firebase credential at `:1022`. Apple: `SignInWithApple.getAppleIDCredential` requests `AppleIDAuthorizationScopes.email` and `.fullName` (`:1035-1038`), exchanged at `:1057`. What persists is the **Firebase Auth record** — the same store as an email/password account. | Life of the account. Deleted by `deleteUserAccount` along with the Firebase Auth record. | Art. 6(1)(b). | **Apple's Hide My Email is a supported path, not an edge case** — the erasure page already tells people to give their `@privaterelay.appleid.com` address, which means the address we hold for those users is a relay, not their real mailbox. **Direction of travel matters here:** this is data flowing *in* from Google/Apple, so neither is our sub-processor for it and neither belongs in the §4 table on this basis. The disclosure owed is *what we receive and keep*, which no document stated before this row. |
| **P10** | **Art. 9 consent-withdrawal timestamps — the attribute is deleted, the fact that you once gave it is not.** Added 2026-09-09 (S183). | `users/{uid}.religionConsentAt` / `.ethnicityConsentAt`, written as `FieldValue.serverTimestamp()` by `withdrawArt9Consent` in the **same update** that does `religion: FieldValue.delete()` / `ethnicity: FieldValue.delete()` (`users.functions.ts:253-265`). | Life of the account. Erased with the user document. | Art. 9(2)(a) consent, and Art. 7(1) — being able to *demonstrate* that consent was given and withdrawn is why the timestamp is kept. | **The withdrawal works — the special-category value is genuinely gone.** What survives is a timestamp, and a timestamp on a field named `religionConsentAt` still says *this person once supplied a religion*. That is a weaker fact than the religion itself and defensible under Art. 7(1), **but no published document mentions it**, and the privacy policy's withdrawal wording reads as if nothing at all remains. Flagged for the website brief rather than silently corrected. |
| **P11** | **Announcement read-state — the record that you opened the app and dismissed a notice.** Added 2026-09-12 (S194), ADR-022. | `users/{uid}.announcementState` — `seenIds` (capped at 50), `lastSeenId`, `lastSeenAt`. **Server-owned**: written only by the `acknowledgeAnnouncement` callable, never by the client, so it needs no entry in `clientWritableUserKeys()`. | Life of the account. Erased with the user document by the existing Art. 17 path — **no new erasure code**, which is why the field was put on the user doc rather than in a subcollection. | Art. 6(1)(f) — not showing someone the same notice twice. | The **`announcements/{id}` collection itself holds no personal data**: operator-authored content, byte-identical for every reader, `allow read: if signedIn()` and no client write (`firestore.rules`). What is personal is only this per-user read-state. ⚠️ **The `expiresAt` TTL policy on `announcements` is NOT yet set** — the deploy window is shut. It is Art. 5(1)(e) housekeeping over non-personal data, so nothing is retained about anybody in the meantime. |
| **P12** | **Promo-code gift — which code an account redeemed, and when.** Added 2026-10-21, ADR-026; server side deployed 2026-10-22. Android only. | `users/{uid}.promoGift` — `code`, `campaign` (the founder's label for where the code was handed out, e.g. a salon), `months`, `status` (`pending`/`granted`), `reservedAt`, `grantedAt`, `premiumUntil`. **Server-owned**: written only by `redeemPromoCode`, so it needs no entry in `clientWritableUserKeys()`. RevenueCat holds the matching promotional grant under the same uid. | Life of the account. Erased with the user document by the existing Art. 17 path and returned by `exportUserData` with it — **no new erasure code**. | Art. 6(1)(b) — giving the free Premium the user asked for; the record is also what enforces one gift per account. | `promoCodes/{CODE}` holds **no personal data**: the founder's label and counts only (`used`/`maxUses`), never who used it; every client read and write is denied (`firestore.rules`). The code and `campaign` do say which flyer or post the person came from. An **iPhone** redemption is an Apple offer code: Apple processes it and we see only the resulting subscription through RevenueCat, like any purchase. ⚠️ `deleteUserAccount` does not delete the RevenueCat customer — true of paid subscriptions too, unchanged here. |
| **P13** | **Which build of the app an account last ran — TestFlight, App Store or Android.** Added 2026-11-09, plan `20261109-test-premium-testflight-only`. | `users/{uid}.appChannel` (`testflight` / `appstore` / `android`) and `appChannelAt` (when it last changed). **Server-owned**: written only by `reportAppChannel`, which the app calls once per launch after sign-in; the app sends one of three words, nothing about the device. Not on the `firestore.rules` allow-list, so a client cannot write it. | Life of the account. Erased with the user document by the existing Art. 17 path and returned by `exportUserData` with it — **no new erasure code**. | Art. 6(1)(b) — it decides whether a free test purchase made by a TestFlight tester counts as Premium (it does only on TestFlight), so a test purchase does not become real Premium in the store app. | No new third party. A user whose app never reported (an older build) has no `appChannel` and is treated as the App Store app. The value is the last build that reported, so it follows the build the person ran most recently; a store build without this code never reports. The app says it is TestFlight on its own word: that only matters for purchases RevenueCat itself marks as free test purchases, so it is a product rule and not a security boundary. |
| **P14** | **Resend contact list "General" — email addresses of people who are NOT users.** Added 2026-11-16, plan `20261116-blocker-cleanup` (BLOCKER-RESEND-AUDIENCE-UNDOCUMENTED); this store was found 2026-09-14 and missed by every earlier sweep because this repository does not write it. | **Resend** (a processor), the contact list formerly called the audience "General" (id `f9130d5b-7ec6-4ab1-8f3d-afeea04ed6b1`; Resend renamed audiences to segments in November 2025). Fields: `email`, `first_name`, `last_name`, `unsubscribed`, `created_at`. **20 contacts** when last counted (2026-09-14); the oldest 8 were bulk-imported on 2026-08-05, the rest one at a time through 2026-09-09. Nothing in `functions/src` or `lib` writes it. | **2 years from the day each contact was added, then deleted** (founder decision 2026-11-16). The deletion mechanism is `scripts/ops/resend_audience_prune.mjs`, **run by hand**: it dry-runs by default and deletes only with `--apply`. Nothing runs it on a schedule, so the first contacts are due on **2028-08-05** and stay until someone runs it (`OWED-RESEND-PRUNE-2028`). | Art. 6(1)(a) consent (marketing) — **but this repository stores no consent record for these people.** None of them are users. | **Erasure on request is done by hand in the Resend dashboard** (delete the contact); there is no in-product path, because these people have no account. Resend appends its own unsubscribe link to every broadcast, so each contact has a working opt-out. The script prints a masked email (first letter and domain) and never the API key. |

> ### P7 — the profile exists twice, and erasure only knew about one copy
>
> Added 2026-09-01 (S177). `registration_flow.dart:425-464` builds a full `AuthUser` on every
> onboarding step and writes it to `drafts/{uid}` via
> `auth_repository.updateRegistrationDraft` (`:985-994`). Everything P1–P5 covers is in it —
> including **religion** and **ethnicity** at `:455-456`, the two Art. 9 special-category
> fields.
>
> The draft collection exists for a good reason: writing partial profiles to `users/{uid}`
> fails the strict typed schema and the protected-keys allow-list, and Firestore's optimistic
> rollback then bounces the user out of onboarding. The defect was never the collection — it
> was that **no part of the GDPR module had ever heard of it**:
>
> | | Before 2026-09-01 | Now |
> |---|---|---|
> | Erasure (Art. 17) | ❌ never deleted | ✅ deleted in step 1 |
> | Export (Art. 15/20) | ❌ never returned | ✅ returned as `registrationDraft` |
> | TTL | ❌ none | ❌ still none — erasure covers it, expiry does not |
> | This table | ❌ no row | ✅ P7 |
>
> **The worst case was an abandoned signup.** Someone who reached the religion step and
> quit never got a `users/{uid}` document, so there was nothing for account deletion to act
> on even if they asked — and their special-category answers stayed in Firestore
> indefinitely.
>
> #### The draft is not a copy of the profile — it is a *less lawful* copy
>
> Found on the close-out re-verification pass, 2026-09-01. The two write paths in
> `registration_flow.dart` treat Art. 9 differently, and the draft is the weaker of the two:
>
> | | Draft (`:455-456`) | Final profile (`:1881-1884`) |
> |---|---|---|
> | `religion` / `ethnicity` | raw selected value | `prefer_not_to_say` → **`null`** |
> | `religionConsent` / `ethnicityConsent` | ❌ **not written at all** | ✅ written |
>
> The consent flags are collected at `:1133-1134` and only ever reach the **final**
> `AuthUser`. The draft's `AuthUser` (`:425`) does not carry them. So `drafts/{uid}` held
> religion and ethnicity **with no recorded Art. 9(2)(a) consent alongside it**, while the
> profile built from the same answers did.
>
> This does not change the fix — erasure and export now cover the draft either way — but it
> is the reason P7's basis column names Art. 9(2)(a) as *the basis the data requires*, not
> as a basis the draft records. **If the draft is ever made durable (a TTL instead of
> deletion, or a resume-registration feature), the consent flags must be written with it.**
>
> ✅ **DEPLOYED 2026-09-09 (S182).** The erasure and export halves are running in prod.
> `deleteUserAccount` `updateTime` = `2026-09-09T09:17:38Z`, read back from the Cloud
> Functions v2 API, not from the CLI's success line ([[cli-success-is-not-service-state]]).
> This row may now be described as fixed in published documents.

> ### P8 — the store that no sweep of this repository could ever have found
>
> Added 2026-09-02 (S178). Session 177 enumerated every `.collection(` in `functions/src`
> and `lib`, every Redis key literal, every R2 prefix and every outbound host, then looked
> each one up here. It found eight gaps. **It still missed this one, and the reason is
> structural: `waitlist` has no writer in this repository.** It is written by the marketing
> website, a separate codebase. The only trace it leaves here is a `match` block in
> `firestore.rules` — and a rules file is a list of *permissions*, which is not the same
> question as *what exists*.
>
> **The correction to the method, then:** enumerating the code's writes finds the stores
> this code fills. It does not find the stores this project's *rules* permit someone else to
> fill. Both lists have to be walked. Rule #324.
>
> #### What is actually in production
>
> Counted 2026-09-02 over the Firestore REST API against `am---dating-app`: **3 documents.**
> Not a hypothetical. Three real people gave a first name and an email address to
> trembledating.com — the oldest on **2026-04-02**, five months ago — and:
>
> - **No document in this repository mentions them.** `waitlist` appears zero times in
>   `docs/legal/`, zero times in `tasks/dpia.md`, and zero times in this table before today.
> - **Nothing can delete them.** `deleteUserAccount` sweeps by `uid`; these records have no
>   uid, because these people never created accounts. There is no other deletion path, no
>   TTL policy, and the rules deny `delete` to every caller including the subject.
> - **An Art. 15 or Art. 17 request from one of them cannot currently be served** by any
>   mechanism the product has. The `unsubscribeToken` addresses marketing opt-out, which is
>   a different right.
>
> #### The rule is wider than the schema
>
> `firestore.rules:194-203` grants `create` **unauthenticated**. It type-checks `email`,
> `source`, `unsubscribeToken` and `subscribedAt`, but there is no `hasOnly()` on the key
> set — so the stored shape is not the validated shape. The live documents prove it: all
> three carry a **`firstName`** field the rule never mentions. Whatever the website writes
> today, the rule permits an arbitrary caller to write more.
>
> #### ⚖️ Who the three are — founder answer, 2026-09-06
>
> **His wife, Martin, and friends.** They signed up to support the launch and expect to be
> contacted. **Decision: keep them; do not purge, and do not send a re-consent email** — it
> would be theatre for people the founder can ask in person.
>
> This changes the urgency and nothing else. The obligations are identical, and the
> machinery still does not exist: if one of them asked to be removed tomorrow, the row would
> have to be deleted by hand in the Firebase console. What it changes is *when* — this is a
> **launch-scale** problem now. The day the site goes properly public that box collects
> strangers, and the same setup is underneath it.
>
> ⚠️ **NO CODE CHANGE HAS BEEN MADE. This row describes the live system as it stands on
> 2026-09-06.** Remediation — a retention period (24 months recommended), an erasure path, a
> `hasOnly()` on the key set, and the disclosure copy — needs a deploy, and the deploy window
> is shut. Tracked as `BLOCKER-WAITLIST-UNGOVERNED` (P2).

**Evidence.** P2: [compatibility_calculator.ts:100-106](../../functions/src/modules/compatibility/compatibility_calculator.ts#L100-L106).
P6: no field in `functions/src/modules/auth/auth.schema.ts`.

---

## 3. Ephemeral / session data

| ID | What | Store | Retention (**verified**) | Verified at |
|---|---|---|---|---|
| **E1** | Proximity events. **The rows the client writes also carry the raw Bluetooth `rssi` — see L3.** | Firestore `proximity_events` | **10 min**, `expiresAt` **TTL ACTIVE in prod** | `proximity.functions.ts:696` *(re-verified 2026-08-17 S128; the table said `:644`, which had drifted ~50 lines)* |
| **E2** | Run Mode crossings | Firestore **`active_run_crosses`** | **Expires after 30 min**, `expiresAt` **TTL ACTIVE in prod and dev** (enabled 2026-08-05); deletion is Firestore's asynchronous sweep, so removal follows expiry rather than coinciding with it. **Erased on account deletion.** | `proximity.functions.ts:683-688` *(re-verified 2026-08-17 S128; the table said `:631-636`)*; `gdpr.functions.ts` step 5c |
| **E2b** | `run_encounters` — **no writer, but not absent.** ⚠️ **Row corrected 2026-09-01 (S177); the previous wording was wrong.** | Firestore `run_encounters/{uid}/encounters` | **Nothing is written, so nothing is retained.** Its vestigial prod TTL policy — which enforced nothing — was removed 2026-08-05. | No writer in `functions/src`. **But:** a deployed no-op trigger listens on it (`proximity.functions.ts:974-979`), and the client actively streams it (`run_club_repository.dart:106-119`). No `run_encounters` rule exists in `firestore.rules`, so DEFAULT DENY blocks that read. **⚖️ FOUNDER DECISION 2026-09-02 (S178), [ADR-018](../../tasks/decisions/ADR-018-run-history-build-the-writer.md): BUILD the writer — Run History is a wanted feature, not dead code. NOT STARTED. This row stays true until it ships; on the first write it becomes false in every column and needs a retention figure, a TTL, a rules match and an erasure step (S3) in the same change.** |

> ### E2b — "the collection does not exist" was three claims, and only one held
>
> Corrected 2026-09-01 (S177). The row said: *"Collection does not exist. No writer anywhere
> in `functions/src`."* Checked as separate propositions, the way Rule #134 requires:
>
> 1. **"No writer"** — ✅ true. Nothing in `functions/src` writes it.
> 2. **"Does not exist"** — ❌ the codebase refers to it in two live places. `onRunEncounter`
>    is a **deployed** `onDocumentCreated` trigger on `run_encounters/{eventId}` that
>    returns immediately, and `runHistoryProvider` **streams**
>    `run_encounters/{uid}/encounters` for the Run History screen.
> 3. **The client's own comment is also wrong** — it describes these records as *"logged by
>    Cloud Functions"* and *"permanent… do not expire."* Nothing logs them, so nothing
>    expires.
>
> **Privacy impact: none.** No writer means no data, and default-deny means the read fails
> even if data appeared. **Product impact: Run History is a dead screen** — it can only ever
> render empty. That is a real finding, but it is a product decision (delete the screen or
> build the writer), not a disclosure one.
>
> **Why this matters for a table like this:** a row that says a collection is absent tells
> the next reader there is nothing to check. There was something to check.
| **E3** | Wave reciprocity window | Firestore / Redis | **30 min** | `matches.functions.ts:64` |
| **E4** | Wave delivery bookkeeping | Redis | **24 h** | `matches.functions.ts:65` |
| **E4b** | **Near Miss monthly tally.** An integer per month counting how many mutually-compatible people came into proximity. The stored value **carries no identity of the other person, no timestamp, no place** — it is a count about the user, not a record of who they met. ⚠️ **The justification attached to this row was corrected 2026-09-01 (S177) — see below. The counter that PRODUCES the integer does name both people (E12).** **Added 2026-11-23 (plan `20261123-missed-chances-by-mode`): the same kind of integer is also kept split by mode** — one count per month for each of Run, Gym and Event. Still **no identity of the other person, no timestamp, no place, no gym or event id**: a count about the user. It is **not** a breakdown of the total above — the total counts a person once per 90 days, the per-mode count once per pair per mode per month, so a mode can be larger than the total and no text may say they add up. It is shown to the user as a count on the "Missed chances" pill on Your Matches (the first two days of the user's own month) and on their Run, Gym and Event summaries; the monthly push carries no numbers. **Updated 2026-11-23 (v2): each person's per-mode count is filed under THEIR OWN month** (`users/{uid}.timezone`, Ljubljana only when it is missing or invalid); the total keeps the Ljubljana month (`D-MISSED-CHANCES-TZ-1`). The marker that makes it "once per pair per mode per month" is **E4c**. | Firestore `users/{uid}.nearMissMonthly` — a map of `{"2026-08": 23}`; and `users/{uid}.nearMissByMode` — `{"2026-11": {"run": 2, "gym": 4, "event": 1}}`, server-written only (not in the client's `validUpdateKeys`) | **Rolling 2 months** for both, pruned by `monthlyNearMissRecap`, which since v2 visits every user who has either tally once a month, on their own 1st, and keeps the month just ended and the one running; a user who stops being counted is visited once more and pruned (one small integer map). Both erased on account deletion with the user document. **Both are in the data export**: `exportUserData` returns the whole user document (`user: userDoc.data()`), so neither needed a separate export line. | `near_miss.ts:NEAR_MISS_FIELD`, incremented at `proximity.functions.ts:723`; `near_miss.ts:NEAR_MISS_BY_MODE_FIELD`, `recordModeNearMiss`, called from `scanProximityPairs` after `evaluatePair`; nudge and prune `near_miss_recap.ts` |
| **E4c** | **Per-mode count marker — the writer of E4b's per-mode field.** `nm_mode:{mode}:{YYYY-MM}:{ownerUid}_{otherUid}`, value `1`, set with `SET NX` so a person counts a pair **once per mode per month, in their own month**. **It names both accounts** (the owner first, then the other person), the mode and the month. **Since v2 (2026-11-23) there is one marker for each person of the pair, so two keys per pair**, because two people in different timezones do not share a month: a record that two specific people were in the same mode context, for up to 35 days. Same family as `encounter_count` (E12), shorter. It is NOT the anonymous integer E4b describes; it is what produces it. | **Upstash Redis** | **35 days** (`NEAR_MISS_MODE_DEDUPE_SECS`), then it expires on its own. Erased for either person on account deletion: `deleteRedisUserKeys` finds it with `SCAN *{uid}*` (both uids are literal substrings). Released at once if the count write fails. Not in the data export (nothing in the export reads Redis; same as `encounter_count`). | `near_miss.ts:nearMissModeKey`, `recordModeNearMiss`; `redis_erasure.ts` (header table); `near_miss_mode_erasure.test.ts` |
| **E4d** | **Missed-chances nudge schedule — added 2026-11-23 (plan `20261123-missed-chances-by-mode`, v2; NOT DEPLOYED).** Two server-written fields on the user document: when the user's next monthly "missed chances" push is due (09:00 on their own 1st, on their own clock) and which month it is about. A timestamp and a month name: **no identity of anyone else, no place, no count**. Written by the same update that counts (`recordModeNearMiss`, `recordNearMissPair`), moved on to the next month by each hourly visit (`monthlyNearMissRecap`), and cleared when a visited month has nothing in it. | Firestore `users/{uid}.missedChancesPushAt` (timestamp) and `users/{uid}.missedChancesPushMonth` (`"YYYY-MM"`), server-written only (not in the client's `validUpdateKeys`) | Present only while the user has a count in the last two months; cleared by the first visit to an empty month. Erased on account deletion with the user document. In the data export (the whole user document). | `near_miss.ts:nudgeScheduleFields`; `near_miss_recap.ts:processMissedChancesVisits` |
| **E5** | Pulse Intercept — **photo** | **Cloudflare R2**, `intercepts/` prefix | Redis pointer **600 s**, and it is `del`d **before** the object is fetched — that ordering is guaranteed and is what makes double delivery impossible. The object delete that follows is **best-effort**: `intercept_media.ts:84-91` swallows a failure with `console.warn`, leaving an orphan for the **1 day** R2 lifecycle rule. Copy must not state the object deletion as an absolute. | `intercept.functions.ts:21`, `:274-275`; `intercept_media.ts:53-95` |
| **E5d** | **Pulse Intercept photo — moderation, and WHO ENFORCES IT.** The row this table was missing, and its absence is why two legal documents were wrong about this channel at once (app-audit **E9**). Every other E5 row says where the bytes REST; none said what CHECKS them, so a claim-by-claim review of the policy had nothing to check the screening sentence against ([[truth-table-silence-becomes-invention]], Rule #254). | Image bytes → **Google Cloud Vision SafeSearch**; one `moderation_events` record per object (**S6**) | Verdict record **90 days** (S6). The image itself is not retained by us for screening — it is the same R2 object as **E5**, on E5's lifecycle. | ✅ **SERVER-ENFORCED AND FAIL-CLOSED — DEPLOYED 2026-08-31 (S170).** `moderation.intercept.ts` (`screenInterceptPhoto`) runs inside `requestPulseIntercept` before the delivery pointer is written; no verdict means no delivery, and the R2 object is destroyed on refusal. Verified from the Cloud Functions v2 API, not the CLI: `requestPulseIntercept` `updateTime` **2026-08-31T07:49:20Z** in `am---dating-app`, **07:53:14Z** in `tremble-dev`, both `state=ACTIVE`, `TREMBLE_ENV` re-read as `prod`/`dev`. **Historical, and the reason the wording was staged:** before this deploy the only screening was `upload_service.dart:48,167` calling `screenUploadedPhoto` — real, but client-invoked (a modified client omits it) and fail-OPEN (`_screenUpload` returns silently on a transient failure). The privacy policy §2.5 gate was executed in the same session, after the deploy. |
| **E5b** | Pulse Intercept — **phone number** | **Upstash Redis** (the payload itself, not a pointer) | **600 s TTL.** The phone read is **non-destructive**, so it survives being read and expires only on TTL. | `intercept.functions.ts:123-153`, `:239-247` |
| **E5c** | Pulse Intercept photo — **report evidence** | **Cloudflare R2**, `reports/{reporterUid}/` prefix, plus `reports/{id}.evidenceKey` | Written **only when a recipient reports the photo**. A photo nobody reports is never copied to us at all: the bytes are held in the recipient's device memory for **10 min** (the intercept TTL) and uploaded solely on report. Retained **30 days** (`REPORT_EVIDENCE_RETENTION_DAYS`), then the object is deleted and `evidenceKey` nulled by `purgeExpiredReportEvidence`; the report document itself survives without the image. Erased for the reporter by `deleteUserAccount` (the `reports/{uid}/` R2 prefix and reports filed by them). **Never screened by Cloud Vision** — screening deletes what it rejects, which would destroy the evidence in proportion to how bad the image is. | `photo_report.functions.ts:65` (retention constant), `:114` (expiry set), `:120` (report write), `:177` (purge); `intercept_receive_controller.dart:238-270` (device-side retention); `gdpr.functions.ts:62` (R2 erasure prefixes) |
| **E6** | Push notification payload. ⚠️ **Row expanded 2026-09-06 (S179) — the retention was right, the CONTENT was never written down.** The payload is not opaque: the notification **title carries the other user's display name** — `"${senderName} ti je pomahal-a nazaj!"` (`matches.functions.ts:768, 801`). So the name of the person you matched with transits Apple's and Google's push infrastructure and renders on a **lock screen**. Same shape as E4b: every fact in the row was true and the description omitted the part that matters. **Added 2026-09-26: `FINDER_INVITE` is another push of the same shape.** When one matched person starts Precision Finding and the other has not, the other receives *"{name} is using Precision Finding"* — the title carries the **starter's first name** (the `name` field, never `displayName`), the body says it is optional, and the data payload carries only its type, the match id and a route hint (`/radar`). No photo, no coordinates, no distance. **One is sent per starter per window** (Redis `NX` claim keyed on the match, the window and the starter, see **E12**), so a match that restarts gets its own. It is not sent to someone who blocked the starter or was blocked by them, to a suspended account, or to someone with no push token, and the recipient comes only from the match document, never from the request. It is sent whatever mode the recipient is in: a Gym or Event match exists only when both people are in that mode, so a mode rule would silence exactly those. The tap opens the radar and never starts anything: each person still opts in themselves ([ADR-010](../../tasks/decisions/ADR-010-precise-window-location.md) amendment 2026-09-26). ⚠️ **Code on branch `feature/radar-close-range`; not merged and not deployed until the founder deploys `updateFinderLocation`.** | FCM / APNs | **300 s** TTL on our side, and that includes `FINDER_INVITE` (same `apnsExpirationHeaders()` and `NOTIFICATION_TTL_MILLIS`, pinned per platform in `finder_invite.test.ts`). Lock-screen display and OS notification history are the device's, not ours. | `core/notification_expiry.ts:21`; content at `matches.functions.ts:767-769, 800-802`; `intercept.functions.ts:193-195` (that one is deliberately name-free — *"Pulse Intercept!"*); `FINDER_INVITE` copy and payload in `matches/finder_invite.ts` (`FINDER_INVITE_STRINGS`, `sendFinderInvite`), sent from `matches/finder.functions.ts` (`inviteThePartner`) |
| **E7** | Rate-limit counters | Firestore `rateLimits` | `ttl` **TTL ACTIVE in prod** | `middleware/rateLimit.ts:54` |
| **E8** | **Event Pulse — the venue head count.** ⚠️ **Row rewritten 2026-09-11 (S186): the DISCLOSURE FLOOR IT DESCRIBED IS GONE.** Until this change `PULSE_FLOOR = 5` made the server send `count: null` below five people, and the client printed a band word instead — so a **premium** viewer at a three-person venue read *"Warming"*, not *"3"*. That contradicted the founder's tier matrix, which says *"Event pin — people count: Premium ✓"* and *"Heatmap circle — people count: Premium ✓"*. Removed in code and in both client rows (`BLOCKER-PREMIUM-COUNT-IS-A-BAND`, [ADR-007 §9.4](../../tasks/decisions/ADR-007-tier-matrix.md)). ✅ **DEPLOYED TO PRODUCTION 2026-09-10 (S186)** — prod `am---dating-app`, `getEventPulse` updateTime **20:43:07.323Z**, `scanEventPresence` **20:43:04.961Z** (created), `expireEventModes` **20:43:24.437Z**, `deleteUserAccount` **20:43:35.731Z**, `scanProximityPairs` **20:44:27.322Z**; rules released the same run. 53 functions succeeded, 0 errors. Read back from the service, not from the CLI's exit code ([[cli-success-is-not-service-state]]). **The SERVER half is live now.** The client half was not live in build 59, which still read *"Heatmap · Hot"* from `_HeatmapRow`. **That row no longer exists: the event sheet's heatmap row was deleted in PR #294 (2026-09-26, plan `20260925-map-event-ux`, commit `ccdeb308`), so no build cut after it can show the band word.** The head-count row renders from a nullable count and shows the real number as soon as it is known. | **Nothing stored, and nothing new collected — that is unchanged.** The number is a Firestore `count()` aggregation over `users.activeEventId`, computed per request and never written. `activeEventId` is itself only set after `onEventModeActivate` verifies server-side that the user is inside the event radius. **What changed is disclosure, not collection:** an entitled caller now receives the exact integer at every venue size, including **1**. ⚖️ **FOUNDER DECISION 2026-09-10/11, recorded because it is a deliberate disclosure and not an oversight:** at a small venue *"1 person here"* names a specific individual to anyone standing in the room. This is the **same** disclosure already accepted for the compatible count (**E8b**) — *"if 1 person out of 300 is compatible then so be it — exact number at all times, that's why people pay premium"* — and the founder's rule against band-word substitutes was restated for every count in this feature: *"we can't do workarounds or 'something similar' … that defeats the whole purpose and premium functionality of the idea."* The disclosure stays **bounded to a count** — no uid, no name, no attribute of any attendee crosses the wire, at any venue size. | n/a — computed per request, never written. | `events.functions.ts` `getEventPulse`; banding in `events/event_pulse.ts` (`bandFor` survives — it paints the pin colour and the map circle; it is no longer permitted to stand in for the number). **Entitlement is still decided BEFORE the count:** a caller who is neither premium nor inside the venue gets `{locked: true}` and issues **zero** aggregation queries — asserted in `event_pulse.test.ts` and unaffected by this change. **The free tier is affected too, and it is named here rather than left as a side effect.** The Taste-of-Premium branch unlocks the head count for a free user *standing inside the venue*, so at a three-person venue that user now reads **"3"** where they previously read *"Warming"*. That follows from §9's own rule — *"inside the venue you get the data, outside you get nothing"* — and **who is entitled did not change**: it is still the server-verified geofence that grants it, it grants nothing outside the radius, and it still does not open the compatible count (**E8b**). Both halves are pinned by a test pair added with the change. |
| **E8b** | **Event compatibility count — a number DERIVED about people the viewer cannot see.** Added 2026-09-10 (S185), in the same change as the code, because a new derived number about other people is a disclosure question and not only a feature. ✅ **DEPLOYED TO PRODUCTION 2026-09-10 (S186)** — prod `am---dating-app`, `getEventPulse` updateTime **20:43:07.323Z**, `scanEventPresence` **20:43:04.961Z** (created), `expireEventModes` **20:43:24.437Z**, `deleteUserAccount` **20:43:35.731Z**, `scanProximityPairs` **20:44:27.322Z**; rules released the same run. 53 functions succeeded, 0 errors. Read back from the service, not from the CLI's exit code ([[cli-success-is-not-service-state]]). **The SERVER half is live now; the client half is NOT.** `scanProximityPairs`/`getEventPulse` return the compatible count in production, but the commit that renders it (`33ff5c92`) is **not in build 59** — verified with `git merge-base --is-ancestor 33ff5c92 907bae5e`, which fails. **No user can see this number until a new app build ships.** Unlike **E8**, none of this row is user-visible yet. | **Nothing stored, and nothing new collected.** For a **premium** caller, `getEventPulse` reads up to **500** `users/{uid}` documents of people whose `activeEventId` is that event, scores each pair **in server memory** with `isMutuallyCompatible` — the same predicate `scanProximityPairs` uses — and returns **one integer**. No uid, no name and no attribute of any attendee crosses the wire. The inputs are fields those users already supplied for matching (**P** rows); reading them here creates no new category. | n/a — the number is computed per request and never written. | `events.functions.ts` `getEventPulse` (`MAX_COMPAT_SCAN = 500`); gate at `compatibility/pair_gate.ts`. **Two properties that are decisions, not accidents:** (1) **premium only** — the Taste-of-Premium geofence branch unlocks the head count and deliberately not this, so `isPremium` and not `unlocked` is the condition; (2) **no k-anonymity floor** — an exact `1` is disclosed. ⚠️ **Corrected 2026-09-11 (S186): this row used to say the head count kept a floor of five and that "the two floors no longer agree". Both halves of that are now false.** `PULSE_FLOOR` was removed from the head count (**E8**) for contradicting the same founder decision this row records, so the two numbers now behave identically: exact, at every venue size. ⚖️ **FOUNDER DECISION 2026-09-10 (S185), [ADR-007 §9](../../tasks/decisions/ADR-007-tier-matrix.md):** *"if 1 person out of 300 is compatible then so be it — exact compatible number at all times, that's why people pay premium."* The consequence, recorded so it is not rediscovered as a surprise: at a venue with very few people, both numbers name how many are present, and at a count of one that is a specific individual to anyone standing there. The disclosure is bounded — **a count, never an identity** — and it is the decided behaviour for both numbers as of 2026-09-11. |
| **E8c** | **Map heat circles — what a Premium viewer's "show how many match you" filter may say.** Added 2026-10-15, in the same change as the code. ✅ **DEPLOYED 2026-10-19** — PR #324 (`0c15f8af`); `getHeatCircles` in prod (`am---dating-app`) read back at source generation 2026-10-19T20:13:11Z. The app side ships with the next build. The circles themselves are unchanged: a bucket centre and a headcount of at least 5, from `proximity` documents active in the last 2 minutes. **What is new:** with the filter on, each circle carries either the NUMBER of its people who are mutually compatible with the viewer — only when that number is at least 5 — **"0"** when nobody is, or the label **"<5"** for 1 to 4. ⚖️ **FOUNDER DECISION 2026-10-15** (replacing plan decision D9 of 2026-10-14; the zero case was settled by a follow-up message the same day: *"if there aren't any compatible people in that circle, the number writes zero"*): *"This way we deliver on the promise to show the compatibility of people on the map, but also keep the privacy and the circles and the area zoom in proper."* **Why E8b's "exact, even 1" was NOT carried over:** the event pin counts people the server verified are inside one venue during one event; this covers everyone with the radar on, anywhere, all day, and `ageRange`, `heightRange` and `interestedIn` are client-writable — a viewer narrows their OWN preferences to one known person and reads where that person is (~1.2 × 0.6 km). An exact count there is a location. [Rule #471](../../tasks/lessons.md). | **Nothing stored, and nothing new collected.** `getHeatCircles` reads the `users/{uid}` document of each person in the crowd (one batch, up to **500**; above that the filter is **refused**, never a sample), scores each pair in server memory with `isMutuallyCompatible`, and sends only the per-circle label. **No uid, no name, no attribute crosses the wire, and the compatible tally below 5 never leaves the server** — not as a number, not as a colour (`level` is fixed at 1), and not as a difference between 1, 2, 3 and 4. The filtered map shows the SAME circles as the plain one: the filter moves no pin. Premium only, decided server-side on `users.isPremium`; a free caller who asks gets the ordinary map and is told the filter did not apply. | n/a — computed per request, never written. | `proximity.functions.ts` `getHeatCircles` (`MAX_HEAT_COMPAT_SCAN = 500`, own limit 12 a minute); the rule is `heatmap.ts` `compatibleCircleDisplay`; asserted in `get_heat_circles_compatible.test.ts` (10 mutants, all killed). ⚠️ **RESIDUAL 1 — PRESENCE, from writing zero as "0" (founder decision 2026-10-15, taken after the reason was put in front of him in the same session, and confirmed with the product reason: the map exists to help people decide where to go, so a circle with nobody compatible must say "0" — *"if you see that zero people are compatible with you why would you go there"*):** because "0" and "<5" read differently, a viewer who narrows their OWN age / height / interested-in to one known person can see whether anyone matching that exactly is in a circle. That is the isolate-one-person loop of Rule #471 at **one bit per circle** (a place of at least 5 people, ~1.2 × 0.6 km at the tightest band) instead of the exact count of the first draft. It needs the target's exact attributes, a circle that clears the 5-person floor, and a viewer who is Premium and inside 12 filtered calls a minute. It is a presence signal about "someone with those attributes", not an identity. To close it later, answer "<5" for 0 as well (one line in `compatibleCircleDisplay`; the 1–4 case already behaves that way). ⚠️ **RESIDUAL 2 — DIFFERENCING, ACCEPTED by the founder 2026-10-15** (*"I am aware of their risk, but as this is so subjective that we can't gate it as much as we would like to defend the user's safety"*; people must stay free to change their own preferences, and no limit on that is planned): the label does not stop a *differencing* attack. A viewer who finds a circle with at least 5 compatible people, then changes one of their own preferences to exclude exactly one attribute of a known person, sees the number fall by one (or turn to "<5"). It needs a crowd of 5+ compatible people that already contains the target, is rate-limited, and reveals "someone with that attribute is in this ~1 km cell", not who. Rounding the shown number (5+, 10+, 25+) would close it and costs the exact number the founder asked for; **not done, by decision.** |
| **E9** | Anonymity Mode contact hashes | **Never stored.** Compared in server memory against hashes derived from Auth records. | n/a — only the resulting mutual **block** is persisted to `users/{uid}.blockedUserIds` | `safety.functions.ts:207-250` |
| **E10** | Gym Mode presence | Firestore `gym_presence/{uid}` | `gymId`, `since`, `lastSeenAt`, `expiresAt` = **6 h** (`GYM_PRESENCE_TTL_HOURS`). ✅ **Erased on account deletion** (step 5d) — corrected 2026-08-29 (S161); this row still carried the pre-fix warning. | `gym_presence.ts:23`, write at `:200`; `gdpr.functions.ts:381-386` |
| **E10a** | Event Mode presence | Firestore `event_presence/{uid}` | `eventId`, `firstSeenAt`, `lastSeenAt`, `activated`, `dwellAsked`, `absenceAsked`, `optedOutEventId`, `expiresAt` = **6 h** (`EVENT_PRESENCE_TTL_HOURS`). The Event twin of E10, same shape and same deny-all rule. `optedOutEventId` — the event the user tapped Leave on, kept until the doc's own `expiresAt` (6 h, subject to the TTL caveat below) so the dwell scan does not ask or start that event again while they are still there; written by Leave **only for a user who has `eventNotificationsEnabled` on**, so this store still holds nobody the scan does not watch; cleared when they tap an ask; erased with the doc on account deletion. Added 2026-09-20 (ADR-024 D4). ✅ **Erased on account deletion** (step 5d). **Written only for users who set `eventNotificationsEnabled`** — absent or false and the scan never compares their cell against any venue. ⚠️ **TTL policy NOT YET ENABLED in either project** — the collection is new; the policy must be set through the Firestore Admin API (`scripts/ops/firestore_ttl.mjs`) and read back as `state=ACTIVE`, never trusted from a CLI success line. Until then `expiresAt` is a field nothing enforces. | `event_presence.ts` `EVENT_PRESENCE_TTL_HOURS`, write in `scanEventDwell`; `firestore.rules` `match /event_presence/{uid}`; `gdpr.functions.ts` step 5d |
| **E10b** | **Recap windows — the 10 minutes after a mode session ends.** Added 2026-10-03 (S228, founder: "once leaving event or gym/run mode, start 10min timer"). ✅ **DEPLOYED 2026-10-19 (S238)** — `main@0c15f8af`, read back from the service (source generation 2026-10-19T20:3x Z, `TREMBLE_ENV=prod`). | Firestore `users/{uid}`, fields `recapWindows.event`, `recapWindows.gym`, `recapWindows.run` and `recapWindowsExpireAt` | Each window holds `endedAt`, `closesAt` (= `endedAt` + **10 min**, `RECAP_WINDOW_MS`), `contextId` (the event id or gym id; null for Run) and `name` (the event's name; null otherwise). Written by the SAME update that ends the session — all eight session-ending writers (Leave, expiry sweep, absence close; Event, Gym, Run). Deleted by `expireRecapWindows` (every 10 minutes) once `recapWindowsExpireAt` has passed, so a window outlives its session by **at most ~20 minutes**. Nothing new is collected: `activeEventId` / `activeGymId` already held the same id for the whole session; this keeps it ≤ 20 min longer so the recap can be reopened. Read only by its owner (`users` rule); never client-writable (not in `validUpdateKeys()`). ✅ **Erased on account deletion** with the user document. | `functions/src/modules/recap/recap_window.ts` (`RECAP_WINDOW_MS`, `recapWindowFields`); sweep `recap/recap_window.functions.ts`; writers `events.functions.ts`, `event_presence.ts`, `gym.functions.ts`, `gym_presence.ts`; guard `__tests__/recap_window_writers.test.ts`; app reader `lib/src/features/recap/data/recap_window.dart` |
| **E10c** | **"I'm going" — a person's own tap that they mean to be at a named event, and a public count.** Added 2026-11-03 (P10, ADR-028), in the same change as the code. ✅ **DEPLOYED 2026-11-04** — rules, `setEventGoing`, `deleteUserAccount` and `exportUserData` are live in `am---dating-app` and were read back from the service (`OWED-EVENT-GOING-DEPLOY`). ✅ The TTL policy was applied the same day and read `state=ACTIVE` on 2026-11-07 (`node scripts/ops/firestore_ttl.mjs am---dating-app`). Free for every tier; a number only, never who. ⚖️ **FOR THE FOUNDER — this can reveal something sensitive.** Saying you are going to an event can reveal a special category of data (a Pride night, a support group, a religious service). **Basis: the user's own explicit tap** — their choice, undone by tapping again, nothing recorded until they press it. **Privacy policy §2.15 written 2026-11-07** (repo `privacy-policy.md` + `PUBLISH-privacy-policy.md`, retention row in §4, erasure in §5); **not yet on the website and not read by counsel** (`OWED-EVENT-GOING-PRIVACY-COPY`). It names Art. 9(2)(a) explicit consent, given by the tap and withdrawn by tapping again, for events that reveal a special category. | Firestore `event_going/{eventId}_{uid}` (the person's own record) and `events/{eventId}.goingCount` (the public number) | `event_going`: `eventId`, `uid`, `createdAt`, `expiresAt` = the event's `endsAt` + **24 h** (`EVENT_GOING_RETENTION_HOURS`), or its `startsAt` + **7 days** when the event has no end. The record is also **deleted at once** when the person taps again to undo. `goingCount`: one integer, no uid, no list; floored at 0. Written **only** by the `setEventGoing` callable, in one transaction with the record, so a double tap cannot count a person twice. **Readable only by the person it describes** (`firestore.rules`: `resource.data.uid == request.auth.uid`, a list must filter on it, every client write denied); every signed-in user can read the count, as part of the event they already read. ✅ **Erased on account deletion** (step 5d, `eraseEventGoing`): each record is deleted and its event's count lowered by one in one transaction, so the number never keeps counting someone who is gone. ✅ **TTL policy: applied in `am---dating-app` on 2026-11-04, `state=ACTIVE` read back 2026-11-07; not yet set in `tremble-dev`** — set through the Firestore Admin API (`node scripts/ops/firestore_ttl.mjs <project> --apply`, `event_going` is a target) and re-read until `state=ACTIVE`, never trusted from a CLI success line. A TTL is storage limitation (Art. 5(1)(e)), never erasure (Art. 17): the explicit step above is the erasure. ✅ **In the data export (Art. 15/20), in code since P10b (2026-11-07):** `exportUserData` returns the person's `event_going` records as `eventGoing`, together with the six other live-mode stores that erasure deletes (`eventPresence`, `eventSessionCrosses`, `modeCrosses`, `gymPresence`, `gymSessionCrosses`, `runCrosses`); rule: what erasure deletes, the export returns, and one failed read fails the whole export. **The two live crosses (`modeCrosses`, `runCrosses`) are returned with the OTHER participant's `signals` entry and `dismissedBy` entry left out:** the app never tells a person that the other one waved or passed (found in review of PR #369), so the export must not either (Art. 15(4)); the person keeps their own wave and pass, the other person's uid in `userIds`, `status` and the times. ⚠️ **Prod serves the old export until the founder's deploy (`OWED-EVENT-GOING-FOLLOWUPS-DEPLOY`); until then the export still omits all seven.** **Display (build 79):** the phone shows the public number from the first person (`kGoingCountFloor` = 1, `event_source.dart`) and hides it only at zero. It is people anonymously saying they might go, which is intent and not detection, so the heat circles' floor of 5 does not apply (founder, 2026-11-08; build 78 hid the number below 5 and build 77 showed it from 1). ⚠️ **Display only, and no floor in the data either:** `events/{id}.goingCount` is the real number and any signed-in client that reads the event document can read it. **The one trade-off:** a visible 0 → 1 → 2 lets someone who watches an event see that a tap happened; the number carries no name or account ID. The privacy-policy sentence "When only a few people are going, the number is small, so someone who already knows you plan to attend could guess that one of them is you." is therefore true again; it is restored in the repo copies and the website never changed (ADR-028, amendment of 2026-11-08). | `functions/src/modules/events/event_going.ts` (`setEventGoing`, `EVENT_GOING_RETENTION_HOURS`, `goingExpiry`); `firestore.rules` `match /event_going/{docId}`; `gdpr.functions.ts` `eraseEventGoing` (step 5d); app reader `lib/src/features/map/data/event_going_repository.dart`; export reads in `exportUserData` (`gdpr.functions.ts`); floor `goingCountIsShown` in `lib/src/features/map/domain/event_source.dart`; tests `__tests__/event_going.test.ts`, `gdpr.test.ts` Case 2i and Case 4d, `firestore.rules.test.ts`, `test/features/map/event_going_{data,card,button}_test.dart` |
| **E11** | Gym Mode crossings | Firestore `gym_session_crosses/{id}` | **Both `userIds`**, `gymId`, `nearMiss`, `firstSeenTogether`, `lastSeenTogether`, `expiresAt` = **24 h** (`GYM_CROSS_TTL_HOURS`). ✅ **Erased on account deletion** (step 5d, whole document by `userIds array-contains uid`) — corrected 2026-08-29 (S161). | `gym_presence.ts:20`, write at `upsertGymCross` `:372-388`; `gdpr.functions.ts:365-379` |
| **E11b** | **Event Mode crossings — a NEW co-presence store, added 2026-09-10 (S185).** ✅ **DEPLOYED 2026-09-10 (S186)** (was: CODE MERGED, NOT DEPLOYED) — this row now describes the RUNNING system. Deployed 2026-09-10 (S186): `scanEventPresence` created (updateTime **20:43:04.961Z**), `deleteUserAccount` updated (**20:43:35.731Z**) with the erasure step, rules released the same run. **Its TTL policy was applied separately, as a second step**, because no `firebase deploy` creates one — `node scripts/ops/firestore_ttl.mjs am---dating-app --apply`, 2026-09-10 20:45Z. ⏳ **The policy reads `state=CREATING`, not yet `ACTIVE`** — Firestore takes up to ~24 h to activate and begin sweeping, so the 24 h figure on this row is not yet enforced. Re-read it with the same script without `--apply` and confirm `ACTIVE` before treating the retention as real. There were **0 rows** in the collection at apply time, so enabling it deleted nothing** (`node scripts/ops/firestore_ttl.mjs <project> --apply`), because a TTL is an Admin API resource that no deploy creates. Until that runs, these documents accumulate and this row's retention figure is aspirational. | Firestore `event_session_crosses/{id}` | **Both `userIds`**, `eventId`, `nearMiss`, `firstSeenTogether`, `lastSeenTogether`, `expiresAt` = **24 h** (`EVENT_CROSS_TTL_HOURS`) — the same shape and the same figure as its Gym twin **E11**, deliberately, so one erasure query and one rule cover both. ✅ **Erased on account deletion** in the same step as the gym records, added in the SAME commit as the collection — a co-presence store shipping without its erasure step is how `drafts`, `viewedRecaps` and Redis all became S177 findings. | `events/event_crosses.ts` (`EVENT_CROSS_TTL_HOURS`, write at `upsertEventCross`); rule at `firestore.rules` `match /event_session_crosses/{docId}`; erasure at `gdpr.functions.ts` step 5d. **Nothing new is collected:** attendance is `users.activeEventId`, which `onEventModeActivate` only writes after verifying server-side that the caller is inside the event radius, and the `nearMiss` flag re-reads the existing `proximity_events` RSSI records (**E1**). No new location is read and nothing new is asked of the user — what changes is that a pairing is now *retained for 24 h* where previously it was computed nowhere. |
| **E11c** | **Live Event/Gym crosses — a NEW co-presence store, added 2026-09-19 (S211).** ✅ **DEPLOYED 2026-09-19 (S211)** — this row describes the RUNNING system, with one exception stated at the end. Merged as `2737c60c` (PR #285); the collection, its rule, its erasure step, its entry in the `gdpr.test.ts` completeness set, its TTL target and this row all landed in the SAME commit — shipping four of five is how `drafts`, `viewedRecaps` and Redis each became S177 findings. Deployed the same session and verified against the LIVE service, not the CLI's word for it: `sendModeCrossSignal`, `dismissModeCross` and `onModeCrossUpdated` **created** at source generation 2026-09-19 19:51–19:52Z, alongside 7 updated exports including `deleteUserAccount` (the erasure step) — every one newer than the 19:50:21Z merge, against a control of 19:07:13Z on the newest function outside the deploy set. Rules released 19:54:01Z, ruleset `e0aa6e31-d2eb-4fb9-8d94-98a9f58b4ac5`, confirmed byte-identical to `firestore.rules`. ✅ **The TTL policy reads `state=ACTIVE`** — confirmed 2026-09-20 06:29:56Z by re-reading the live service (`node scripts/ops/firestore_ttl.mjs am---dating-app`, no `--apply`). `firebase deploy` never creates a TTL policy; this one took a separate Admin API call (`… --apply`, 2026-09-19 19:56Z, **0 rows in the collection at apply time, so enabling it deleted nothing**), and it read `CREATING` for the first ~10 h. The `expiresAt` TTL policy (set when the figure was 30 minutes; the field is unchanged) is therefore **enforced and sweeping** — this row describes the running system with no exception outstanding. | Firestore `active_mode_crosses/{crossId}` — id is `{uidA}_{uidB}_{mode}_{contextId}`, uids sorted | **Both `userIds`**, `mode` (`event`\|`gym`), `contextId` (the event or gym id), `signals` (who has waved), `dismissedBy`, `status`, `lastSeenAt`, `timestamp`, `expiresAt` = **5 minutes** (`MODE_CROSS_TTL_MS`; shortened from 30 minutes on 2026-09-20, ADR-024 D7) — a maximum: at most 5 minutes after the pair was last together, renewed **every scan tick** while they are (`proximity/mode_cross_slide.ts`, ahead of the 30-minute pair cooldown) and deleted by the TTL policy on `expiresAt`. **The 5 minutes runs from when they were last seen together, not from when the record was created**, so two people who stay in the same room all evening keep one record alive all evening — and that is true even after one of them DISMISSES the other, because the refresh does not consult `dismissedBy`. A dismissed pairing is therefore retained while co-presence continues, and is swept 5 minutes after they separate. Its twins **E11**/**E11b** do not refresh at all; this one does because it is live state that must not vanish out from under an open list. Shorter than its recap-oriented twins **E11**/**E11b** (24 h) because this store is LIVE state — it answers "who is compatible and here right now", not "who did I cross". ✅ **Erased on account deletion**, added in the SAME commit as the collection: whole document, not this uid removed from `userIds`, because the record's entire subject matter is the pairing and a one-element remainder still describes an encounter. | `proximity/mode_cross_shared.ts` (`MODE_CROSS_TTL_MS`, `resolveModeContext`); write in `proximity.functions.ts` `scanProximityPairs`, after the compatibility verdict; per-tick renewal via a Redis marker (see E12) in `proximity/mode_cross_slide.ts`; callables `proximity/mode_cross.functions.ts`; trigger `proximity/mode_cross_trigger.ts`; rule at `firestore.rules` `match /active_mode_crosses/{docId}`; erasure at `gdpr.functions.ts` step 5e; TTL target in `scripts/ops/firestore_ttl.mjs`. **Nothing new is collected:** attendance is the existing `users.activeEventId` / `users.activeGymId`, and the pairing is computed by the same scanner that already pairs people for proximity. No new location is read and nothing new is asked of the user — what changes is that a compatible pairing is now *retained for 5 minutes* so the Matches page can list it, where previously it was pushed once as a notification and kept nowhere. |
| **E12** | **Redis pair keys — the encounter records this table never listed.** Added 2026-09-01 (S177). | **Upstash Redis.** `encounter_count:{uidA}_{uidB}` · `prox_cooldown:{uidA}_{uidB}` · `wave_dedup:{fromUid}_{toUid}` · `global_throttle:{uid}` · `mode_cross_live:{uidA}_{uidB}` (pair → live Event/Gym cross id) · `intercept:{targetUid}:{senderUid}[:{type}]` · `wave-delivery:{waveId}:recipient:{uid}:{suffix}` · `finder_invite:{matchId}:{windowId}:{starterUid}` (`matchId` is both uids; added 2026-09-26, see **E6**) · `nm_mode:{mode}:{YYYY-MM}:{ownerUid}_{otherUid}` (added 2026-11-23, one per person of the pair, see **E4c**) | **`encounter_count` = 90 days** (`redis.expire(key, 7776000)`). `wave-delivery` 24 h · `prox_cooldown` 30 min · `global_throttle` 10 min · `wave_dedup` 5 min · `intercept` 10 min · `mode_cross_live` 5 min (renewed each tick while the pair stay together) · `finder_invite` 30 min (`FINDER_INVITE_TTL_SECS`) · `nm_mode` **35 days** (`NEAR_MISS_MODE_DEDUPE_SECS`). | `proximity.functions.ts:717-720`; `core/redis.ts:50,75`; `matches.functions.ts:65,75`; `intercept.functions.ts:75,80` |
| **E13** | **Closed-recap log.** Which recaps a user dismissed, and when. Added 2026-09-01 (S177). | Firestore `users/{uid}/viewedRecaps/{recapId}` — `{closedAt, type}` | **No TTL — life of account.** The **document ID is the payload**: a recapId is a match id, event id, gym id, or **another user's uid** (`shouldHideViewedMatchRecap` passes `profile.id`), so a row links two people and a time. | `viewed_recaps_repository.dart:33-43`; erasure `gdpr.functions.ts` step 1b |
| **E14** | Idempotency keys | Firestore `idempotencyKeys/{uid}:{requestId}` | **No TTL policy.** Removed only by account deletion (step 6). Deduplication bookkeeping; carries the uid in the document ID. | `gdpr.functions.ts:439` |
| **E14b** | ~~`proximity_notifications`~~ | Firestore | **Vestigial — no writer anywhere in `functions/src`.** The erasure sweep deletes from it (step 5), so the S3 list names a collection nothing fills. Same shape as E2b: harmless, but it should not read as a live store. | (no writer; delete at `gdpr.functions.ts:351`) |
| **E15** | **Match and wave documents — the retention nobody had written down.** Added 2026-09-01 (S177). | Firestore `matches/{matchId}`, `waves/{waveId}` | **Life of account. Neither has a TTL policy** — there are nine TTL policies per project and neither collection is among them. Removed only by account deletion (`matches` steps 8, `waves` steps 2–3). *(E3/E4 describe the 30-min reciprocity WINDOW and the 24-h delivery bookkeeping — those are timers on behaviour, not the retention of the documents.)* **`modes` (added 2026-10-06, S229, plan `20261003-recap-window-and-event-fixes` Task 10):** the match document also carries `modes`, the kinds of encounter the pair has matched in — only the names `event`, `gym`, `run_club`, each at most once, added with `arrayUnion` every time the pair matches again in that mode, so the Matches tabs can show a pair under every mode they were found in (a pair has one match document forever; `matchType` is only the first). **Mode names only: no event id, no gym id, no time.** Nothing new is collected — `matchType` and `matchContext` already recorded the first mode and its context for the same life. Same retention, same erasure (`matches` step 8) as the rest of the document. ✅ **DEPLOYED 2026-10-19 (S238)** — `main@0c15f8af`, read back from the service (source generation 2026-10-19T20:3x Z, `TREMBLE_ENV=prod`). | `firestore.indexes.json` (no TTL field override); `gdpr.functions.ts` steps 2, 3, 8 |
| **E17** | ~~Match notification email~~ — **REMOVED 2026-09-06.** [ADR-019](../../tasks/decisions/ADR-019-match-notification-email-removed.md): the founder chose option (c) — delete the send entirely — not option (b) (drop the name, keep the email). Added as a live-system row 2026-09-06 (S179); removed in the same-day follow-up commit once the decision was implemented. | **Nothing.** No sender exists to send it anywhere. | n/a — nothing is sent, so nothing is retained by us or by Resend or by the recipient's mail provider. | `sendMatchNotificationEmail` deleted from `email.functions.ts`; both call sites and the now-unused `senderEmail`/`receiverEmail` reads deleted from `matches.functions.ts`. A mutual wave now produces **only** the push notification (**E6**), which the user opted into. Absence pinned by `functions/src/__tests__/match_email_absence.test.ts` — a re-added sender fails that suite by design. |
| **E18** | **Admin safety alerts — report contents leave the controlled system for an ordinary mailbox.** Added 2026-09-06 (S179). | **Resend** → `info@trembledating.com` → **Cloudflare Email Routing** → the AMS company mailbox on **Google Workspace** (founder answers 2026-09-06, in two parts: the routing hop first, the destination host second). So the chain has **three** hops and all three are now named. | Ours: none. Google Workspace's: whatever the mailbox owner leaves in the inbox — unbounded, and **not reached by erasure**, since `deleteUserAccount` has no power over a mailbox. | `safety.functions.ts:342` (`onReportCreated`) sends **`reporterId`, `reportedId`, `reasons`, `reportId` and the reporter's free-text `explanation`**. `safety.functions.ts:94` (`blockUser`) sends **who blocked whom**. `email.functions.ts:135-215`. The explanation is user-authored free text and can contain anything the reporter chose to type. |
| **E19** | Welcome email · ~~deletion confirmation~~ | **Resend** → the user | Ours: none. | `sendWelcomeEmail(email, name)` at `auth.functions.ts:205` — **LIVE**, on onboarding completion. `sendDeletionConfirmationEmail` (`email.functions.ts:103`) is **defined and called by nothing** — a third vestigial path, same shape as E2b and E14b. Listed so nobody states that account deletion is confirmed by email: **it is not.** |
| **E20** | **Firebase Auth transactional emails — a THIRD email sender, alongside Resend and Cloudflare Email Routing.** Added 2026-09-09 (S183). | **Google (Firebase Authentication)** → the user. Two live flows: `sendEmailVerification()` at `auth_repository.dart:1133` and `registration_flow.dart:1224`, and `sendPasswordResetEmail()` at `auth_repository.dart:1269`, re-exposed through `resendVerificationEmail`. | Ours: **none** — we never see the message. Google's sending logs are Google's, under the Firebase terms. | **S179 enumerated exported Cloud Functions and caught every Resend flow (E17–E19); these two are sent by the Firebase SDK from the CLIENT and by Firebase Auth's own service, so they are invisible to a functions sweep and to a store sweep alike.** Unlike E17 they name nobody but the recipient and are strictly requested by the user, so the disclosure owed is small — but §2.13 currently reads as a complete list of when Tremble emails you, and it is not one. |
| **E16** | ~~`sessions`~~ · ~~`gyms`~~ — **two more collections that grant access to nothing.** Added 2026-09-02 (S178). | Firestore `sessions/{sessionId}`, `gyms/{gymId}` | **Empty in both projects — 0 documents in prod and 0 in dev** (counted 2026-09-02, Firestore REST API). No retention question arises because no data exists. | `sessions` has a read rule (`firestore.rules:228-231`, `isSessionParticipant`) and **no writer anywhere** — same vestigial shape as E14b. `gyms` has **no rule at all** (default deny) but is still read server-side at `gym.functions.ts:96` to validate a labelled gym activation — against an empty collection, so that branch **always throws `not-found`**. It is unreachable in practice: manual activation returns earlier via `MANUAL_GYM_MARKER`. Neither is a disclosure problem; both are listed so a future reader does not mistake a rule for a store. |

> ### E17 — the product promises not to keep a history of who you met, and then emails you one
>
> Added 2026-09-06 (S179). This is the sharpest row in the table and it went unnoticed
> through **three** separate audits, because each enumerated a different axis and none of
> them enumerated *this* one:
>
> | Session | What it enumerated | What it therefore could not find |
> |---|---|---|
> | S177 | every **store** the code writes | a flow that writes to no store |
> | S178 | every **`match /` path** the rules permit | the same |
> | S179 | every **exported function** and where its data goes | — this is how it was found |
> | S183 | every **user-facing feature** — 20 routes, 4 tabs, 24 screens, 21 services | a store, path or function that no feature reaches (none found) — **but it found five flows the other three axes could not see: L6, P9, P10, E20, S7** |
>
> **What happens.** `matches.functions.ts:862-863`, on a mutual wave, sends **both** people
> an email naming the other:
>
> ```
> subject: 💌 Match z {matchName}!
> body:    Ti in {matchName} sta si vzajemno poslala pozdrav.
> ```
>
> **The name is in the subject line.** That means it is legible in an inbox list, in a
> notification preview, and on a lock screen, without the message being opened.
>
> #### Why this is different from every other row here
>
> Everything else in this document describes data in a system we control, on a retention
> clock we set, reachable by `deleteUserAccount`. This is none of those things:
>
> - **It is permanent by default.** Nobody deletes old email. A record that two named people
>   matched will sit in a Gmail account for years.
> - **Erasure cannot reach it.** Art. 17 gives us no power over a third party's mailbox. If
>   a user deletes their account, the email naming them remains in the other person's inbox.
> - **It contradicts the product's central privacy claim.** The Near Miss tally was
>   deliberately designed to carry no identity (E4b), the proximity records expire in
>   minutes, and `run_encounters` was left unwritten. Then this emails a durable,
>   third-party-hosted record of exactly the fact the architecture avoids storing.
> - **There is no opt-out.** No preference is checked, no unsubscribe link is included, and
>   the send is fire-and-forget with `.catch(() => null)` — so a failure is invisible too.
>
> #### ⚖️ This needs a founder decision — the behaviour, not just the disclosure
>
> Same shape as **L5**: a deliberate product feature with a missing disclosure. Unlike L5,
> the cheap fix costs almost nothing in product value, because the email's job is *"open the
> app"* and the name is not what makes someone open it:
>
> | | Option | What the inbox keeps forever |
> |---|---|---|
> | (a) | Leave as is | *"Match z Ana!"* — a named person |
> | (b) | **Drop the name; keep the email.** *"Imaš nov match! Odpri Tremble."* | that you use a dating app |
> | (c) | Drop the email entirely; push already covers it (E6) | nothing |
>
> **(b) is the recommendation.** It keeps the re-engagement value and removes the durable
> third-party record of *who*. Note E6: the push notification carries the name too, but push
> is transient and device-local — an email is neither.
>
> #### ⚖️ ANSWERED 2026-09-06 — option (c). The email goes.
>
> The founder chose to **remove the match notification email entirely**, not merely to strip
> the name from it. Push already notifies (**E6**), and push is transient, device-local and
> the notification the user actually opted into — so option (c) loses no user-facing signal
> and removes the durable third-party record completely rather than reducing it.
>
> ✅ **IMPLEMENTED 2026-09-06, same-day follow-up commit.** `sendMatchNotificationEmail` is
> deleted from `email.functions.ts`; the two call sites and the import are deleted from
> `matches.functions.ts`. The row and the code changed together on purpose — a decision that
> does not reach the row it governs gets re-litigated, and a row that runs ahead of the code
> is worse than one that lags it. `functions/src/__tests__/match_email_absence.test.ts` pins
> the absence so this cannot quietly return as a "nice re-engagement email."
>
> Tracked as `FINDING-MATCH-EMAIL-NAMES-THE-MATCH` and [ADR-019](../../tasks/decisions/ADR-019-match-notification-email-removed.md).

> ### E12 — the Near Miss integer is anonymous; the counter behind it is not
>
> Added 2026-09-01 (S177), and it is the reason **E4b's justification had to be rewritten**.
>
> E4b said the tally *"carries no identity of the other person… there is no encounter history
> in an integer,"* and concluded that **this is why it needs no new disclosure**. The first
> half is true of the Firestore value. The conclusion does not follow, because the integer is
> not where the counting happens:
>
> ```
> encounter_count:{uidA}_{uidB}   →   INCR   →   if === 1, recordNearMissPair()
>        ▲                                              │
>   names BOTH people                          writes the anonymous integer
>   TTL 7,776,000s = 90 DAYS
> ```
>
> `proximity.functions.ts:717-720`. The key **is** the record: its name asserts that two
> specific accounts were in proximity, and it sits in Upstash Redis for **ninety days** —
> about 13,000× longer than the 10 minutes E1 advertises for `proximity_events`, the store
> our copy points at when describing how briefly we keep encounters.
>
> **What is and is not true, stated separately:**
>
> - ✅ We do not keep a *browsable* encounter history. Nothing reads these keys back as a
>   list; `encounter_count` is read only as "is this the first time", and `prox_cooldown`
>   only as "have we already notified this pair".
> - ❌ It is **not** true that no record of who-met-whom exists. One does, for 90 days.
> - ❌ It was **not** true that this needed no disclosure. It needed a row, which is what
>   this is.
>
> **Third-party location:** these keys live with **Upstash**, already listed as a
> sub-processor but described only as *"ephemeral counters, delivery state"*. Ninety days is
> not ephemeral.
>
> ✅ **Erasure — DEPLOYED 2026-09-09 (S182).** Until 2026-09-01 `deleteUserAccount`
> contained **no Redis call at all** (`grep -rn redis functions/src/modules/gdpr/` returned
> nothing), so every key above outlived the account it named, the `encounter_count` pair by
> up to 90 days. `redis_erasure.ts` SCANs `*{uid}*` and deletes the matches, and is now
> running in prod — `deleteUserAccount` `updateTime` = `2026-09-09T09:17:38Z`. See S3.

> ### E13 — `{closedAt, type}` looks harmless; the document ID is the data
>
> Added 2026-09-01 (S177). The fields carry almost nothing. The **identifier** carries the
> link: `recapIds` is built from `profile.id`, the match id, the event id and the gym id, so
> a document under `users/A/viewedRecaps/` named after user **B** records that A saw a recap
> involving B, and `closedAt` records when.
>
> It survived erasure for a structural reason worth remembering: **Firestore does not cascade
> subcollection deletes.** Step 1 deleted `users/{uid}`, which does not touch anything
> beneath it. This is the identical trap AUDIT-002 found under `matches/{id}/finder` — the
> same mistake, one level higher, found four months later.
>
> ✅ **DEPLOYED 2026-09-09 (S182)** — erasure step 1b and export parity (`viewedRecaps`)
> are running in prod. `deleteUserAccount` `updateTime` = `2026-09-09T09:17:38Z`.

> ### ✅ E10 / E11 — the E2 defect repeated in Gym Mode, and now closed on both halves
>
> `gym_session_crosses` is `active_run_crosses` in a different feature: a record that two
> **identified** users were co-located, at a **named place**, with first/last-seen
> timestamps. E2's callout above records why that shape needed *both* a TTL and an
> erasure path — a best-effort sweep satisfies Art. 5(1)(e) but never Art. 17.
>
> For months the gym pair had the TTL half and **not** the erasure half, and neither
> collection was disclosed in the privacy policy before 2026-08-25.
>
> **Both halves are now closed.** Disclosure was corrected 2026-08-25 (S145). The erasure
> gap — `D-145-1` — shipped and was **deployed to prod 2026-08-27** (`deleteUserAccount`
> revision `-00021-til` → `-00022-vaq`, verified via the service API rather than the CLI
> exit code). Step **5d** now deletes `gym_session_crosses` by
> `userIds array-contains uid` and `gym_presence/{uid}` explicitly
> (`gdpr.functions.ts:365-386`).
>
> **This callout and both rows above were stale until 2026-08-29 (S161)** — they carried
> the pre-fix warning, and an explicit instruction *"do not add either collection to §5's
> deletion list until that ships"*, for two days after it shipped. The privacy policy
> obeyed that instruction, so §5 was **understating our erasure coverage** exactly the way
> **S3** did before 2026-08-05. A source of truth decays fastest at the rows that were
> right when written; a fix that closes a defect must also retire the warning about it.

> ### 📍 Gym detection never receives coordinates
>
> `scanGymPresence` reads `proximity/{uid}.geohash` — the same L1 cell the client already
> writes for the radar — and resolves the gym with `matchGymForGeohash`, widening each gym
> radius by `GEOHASH_CELL_ERROR_M` (93 m) to absorb the cell error. **No GPS coordinate is
> transmitted for Gym Mode**, and the function introduces no client-side collection of its
> own (`gym_presence.ts:150-153`).
>
> The policy said the opposite until 2026-08-25 — "GPS coordinates used to verify gym
> proximity are processed in server memory only" — describing a transfer that does not
> happen. **This is the §2.1 defect of S144 verbatim**, in a section nobody re-read after
> fixing §2.1, and it is the second instance of Rule #254: the table was silent on *how
> gym data arrives*, so the prose invented an arrival.

> ### ✅ E2 — the retention defect is closed (was the same class as the one Session 95 fixed)
>
> `active_run_crosses/{crossId}` records that two **identified** users were physically
> co-located, with `userIds`, `status` and `timestamp`. The writer sets
> `expiresAt = now + 30 min`, but that field was only read as a **logic gate**
> (`run_cross.functions.ts:44` refuses an expired cross) — it never deleted the document.
> With no TTL policy, no scheduled purge and no coverage in `gdpr.functions.ts`, the record
> was retained **forever and survived account deletion** — Art. 5(1)(e) *and* Art. 17,
> where the proximity defect was Art. 5(1)(e) alone.
>
> **Both halves shipped 2026-08-05.** The TTL policy on `expiresAt` is ACTIVE in prod and
> dev, and `deleteUserAccount` now purges the collection by
> `userIds array-contains uid` (step 5c). A TTL alone would not have satisfied Art. 17:
> a best-effort sweep is not a mechanism for an erasure request — the same reasoning
> already applied to the finder subcollection in AUDIT-002.
>
> Live TTL policies on `am---dating-app`, verified 2026-08-05 **after** the change:
> `active_run_crosses.expiresAt` · `finder.expireAt` · `gdprRequests.ttl` ·
> `proximity.geoHashExpiresAt` · `proximity_events.expiresAt` · `rateLimits.ttl`.
> The vestigial `run_encounters.expiresAt` policy was removed in the same pass.

> ### ⏱️ How to word every TTL claim in this table
>
> Firestore TTL is **best-effort**: Google documents deletion as *typically within 24 hours*
> of the expiry timestamp, not at it. So a TTL-backed row means "the record **expires** after
> N and is deleted automatically thereafter" — never "the record **is deleted** after N".
> Derived documents must not tighten this into a promise the service does not make.
> The one exception is erasure: `deleteUserAccount` deletes synchronously, so an Art. 17
> request removes the data immediately rather than on the sweep.

---

## 4. Safety, legal and sub-processors

| ID | What | Retention | Notes |
|---|---|---|---|
| **S1** | Reports and blocks | **Life of account. No TTL policy exists.** On erasure: reports *filed by* the user are hard-deleted; reports *about* the user are **anonymised**, not deleted (Art. 17(3)(e)). | ⚠️ **The DPIA currently claims a "2-year TTL". That is false** — there is no `reports` TTL policy in either project. Fix the DPIA, or add the policy and then make the claim. |
| **S2** | GDPR request records | **2 years**, `gdprRequests/ttl` TTL **ACTIVE in prod** (verified 2026-08-05; read back again 2026-11-16 with `scripts/ops/firestore_ttl.mjs am---dating-app`: `state=ACTIVE`, 34 records, all 34 carry `ttl`, none past it yet) | `gdpr.functions.ts:337,527` (`twoYearsFromNow()`) |
| **S3** | Account deletion | Purges `users` **+ its `viewedRecaps` subcollection**, `drafts`, `proximity`, waves, proximity events + notifications, `active_run_crosses`, gym records, `moderation_events`, idempotency keys, matches **and their `finder` subcollections**, rate limits, reports-filed-by, R2 media (`users/`, `intercepts/`, `reports/`), **every Redis key naming the uid**, Auth record; anonymises reports-about | ⚠️ **Row corrected 2026-09-01 (S177) — the previous list was incomplete in three places, and the omissions were the finding.** See below. *(Earlier correction 2026-08-05: the row had warned `matches/{id}/finder` was unpurged, which AUDIT-002 closed on 2026-08-01 — it had outlived its own fix.)* |

> ### S3 — an erasure list that reads as complete is a claim, and it was wrong three times
>
> Corrected 2026-09-01 (S177). The old row listed Firestore collections plus "R2 media, Auth
> record" and stopped. Read as a set — which is how anyone writing a privacy page reads it —
> it says *this is everything we delete.* Three things were missing:
>
> | Missed | Why it was missed | Longest survival |
> |---|---|---|
> | `drafts/{uid}` (**P7**) | The collection had never passed through the GDPR module at all | forever (no TTL) |
> | `users/{uid}/viewedRecaps` (**E13**) | Firestore does not cascade subcollection deletes | forever (no TTL) |
> | **All of Redis** (**E12**) | The module never imported the client | 90 days |
>
> The Redis one is the largest. `deleteUserAccount` swept Firestore, R2 and Auth and simply
> **stopped** — there was no Redis call anywhere in `functions/src/modules/gdpr/`. A deleted
> account left `encounter_count:{uidA}_{uidB}` behind for up to ninety days, which is a
> record naming a person who has exercised their right to erasure.
>
> **Method note, because it is the transferable part:** none of these three could have been
> found by reviewing this document, or the privacy policy, or the DPIA. They were found by
> listing every store the code writes and asking which had no row — Rule #166 run as a
> procedure rather than quoted as a principle.
>
> ✅ **DEPLOYED 2026-09-09 (S182).** All three fixes are running in prod, with unit tests
> (`gdpr.test.ts` cases 2f, 2g, 2h, 4c — 22/22 green). `deleteUserAccount` `updateTime` =
> `2026-09-09T09:17:38Z`, read back from the Cloud Functions v2 API. This row may now be
> described as fixed in published documents.

**Sub-processors — all of these must be listed in the privacy policy:**

| Processor | Purpose | Region | Verified at |
|---|---|---|---|
| Google (Firebase: Auth, Firestore, Functions, FCM, Crashlytics) | Core platform | **europe-west1** | project config |
| **Google (Cloud Vision — SafeSearch)** | **Automated screening of every profile photo and every view-once intercept photo.** Receives the image bytes. See **S6**. | ✅ **EU (`eu-vision.googleapis.com`) — DEPLOYED 2026-08-30 (S169) AND PROVEN IN PRODUCTION.** Pinned in code 2026-08-29 (S163), deployed 2026-08-30, then verified on a fresh upload rather than on the deploy alone: `moderation_events/8e57cf08` carries `hadVerdict: true` **and a varied per-image verdict** (`spoof: UNLIKELY` against `VERY_UNLIKELY` for the other four). The variation is the evidence — fail-open writes `verdict: null` and a canned fallback would be uniform, so a wrong host would have looked identical to a healthy one. **This row is now publishable as "EU"**; the privacy-policy §2.12 gate was executed 2026-08-31 (S170). | `moderation.media.ts` (`VISION_API_ENDPOINT`, passed as `apiEndpoint`); `vision_eu_endpoint.test.ts`; `functions/package.json:26` |
| **Sentry** (Functional Software, Inc.) | Error monitoring, **client *and* server**. Retention **30 days** — see S4. | **EU** (`de.sentry.io`), org `aleksandar-bojic` | `pubspec.yaml:12`, `functions/package.json:26`; org region read via the Sentry API 2026-08-05 |
| **Google (Places API)** | **Gym search.** Receives an **approximate position — rounded to 2 decimal places (~1 km) since 2026-09-05** — and the text they typed, **directly from the device** — see **L5**. Added 2026-09-01 (S177); it was missing from this list, which is half of why L5 went unnoticed. | Google endpoint, not region-pinned by us | `lib/src/core/places_service.dart` (`coarsenCoordinate`); key `PLACES_KEY_PROD` in `.env.prod.json` |
| Cloudflare R2 | Photo + intercept media storage | — | `uploads` module |
| Upstash Redis | Counters, cooldowns, delivery state — **and `encounter_count` pair keys for 90 days**. ⚠️ The description here said *"ephemeral"* until 2026-09-01; ninety days is not ephemeral. See **E12**. | — | `core/redis.ts` |
| Resend | **Transactional email — five flows defined, two live** as of 2026-09-06 (down from three; the match-notification send was removed, **E17**). Receives: the user's **email address and display name** (welcome, E19; the send is claimed once per user in `users/{uid}.welcomeEmailQueuedAt`, a server-written timestamp on the user's own document, so it goes with the account); and every report's **`reporterId`, `reportedId`, reasons and free-text explanation** (E18). See **E17–E19**. | — | project config; `modules/email/email.functions.ts` |
| **Cloudflare (Email Routing)** | **`info@trembledating.com` is a routing address, not a mailbox** — founder answer 2026-09-06. Cloudflare receives every safety-report alert (E18) in transit and forwards it to the AMS company mailbox. Already a processor for R2; this is a second, separate service from the same vendor and it handles a different category of data. | — | founder statement, 2026-09-06 |
| **Google (Google Workspace)** | ✅ **ANSWERED 2026-09-06 (S180): the AMS company mailbox is Google Workspace.** Cloudflare Email Routing forwards; it does not store. Google Workspace is where report contents — including the reporter's free-text explanation — come to rest, so it is the Art. 28 processor at the end of the E18 chain. **This is a fourth Google service, not a fourth vendor** (Firebase, Cloud Vision, Places are the others) — but note it sits under the **Google Workspace DPA, a different instrument from the Google Cloud DPA** that covers Firebase and Vision, so "we already have a Google DPA" does not settle it. ⚠️ **The data-region setting on that Workspace account is NOT verified** — same posture as the unverified R2 and Places "EU" claims (§6 item 6, `D-145-2`). Do not publish a region for it. | Not verified | founder answer, 2026-09-06 |
| RevenueCat | Subscription entitlements | — | paywall |
| Apple / Google | Push delivery, IAP | — | platform |

> Sentry was **entirely absent** from the published policy. An undisclosed sub-processor
> that receives crash payloads from both client and server is a straightforward Art. 13/14
> gap.

| ID | What | Retention (**verified**) | Verified at |
|---|---|---|---|
| **S4** | Sentry crash and error reports | **30 days.** The org is on Sentry's **Developer (Free)** plan, whose published Data-retention row is a *30-day lookback*. | Founder read the org settings + `sentry.io/pricing` on 2026-08-05; plan confirmed by the "must be on a paid plan to invite additional members" banner on `aleksandar-bojic.sentry.io/settings/organization/` |
| **S5** | Firebase Crashlytics crash reports | ❓ **Still unverified.** Google's setting, not ours; read it off the Firebase console before publishing a figure. | — |
| **S6** | **Cloud Vision photo screening records** — one Firestore document per screened upload, holding `uid`, the R2 `objectKey`, the approve/reject decision, its `reason` and `likelihood`, **Google's full SafeSearch verdict** (`adult`, `racy`, `violence`, `medical`, `spoof`), `hadVerdict`, `createdAt`, `expiresAt`, and — for records the intercept channel touches — `purpose` (`"intercept"`), `screenSource` (`"server_vision"` or `"reused_client_verdict"`) and `serverScreenedAt`. **This enumeration is what `exportUserData` returns, because `photoScreening` spreads the whole document** (`gdpr.functions.ts:254`) — so adding a field to the write adds it to every user's data export, and this row is the only place that fact is recorded. Firestore `moderation_events`. | **90 days** from `createdAt`, written as `expiresAt` (`MODERATION_EVENT_RETENTION_DAYS`). ✅ Erased by `deleteUserAccount` step **5e**, and included in `exportUserData` as `photoScreening`. ✅ **BOTH CONDITIONS MET — updated 2026-08-31 (S171).** The Firestore TTL policy on `moderation_events.expiresAt` reads **ACTIVE** in prod and dev (enabled 2026-08-30, S169, `FirestoreAdmin.UpdateField` in the audit log), and the functions are **deployed**. The pre-change records were backfilled the same night — **10 updates**, so no record is invisible to the sweep. The 90-day figure is now true of every record. *(A TTL is expiry, never Art. 17 erasure — Rule #171; step 5e is the erasure half.)* | `moderation.helpers.ts` (`MODERATION_EVENT_RETENTION_DAYS`, `moderationEventId`); `moderation.functions.ts` (the write, now `.doc(sha256(objectKey)).set()` — addressable, no auto-ID); `gdpr.functions.ts` step 5e (erasure) and `exportUserData` (`photoScreening`); `moderation.media.ts:83-102` (`runSafeSearch`). Landed 2026-08-29 S162; **DEPLOYED 2026-08-30 (S169)**. `screenSource` / `serverScreenedAt` added 2026-08-31 (S171) — see Rule #308. |
| **S7** | **The ban verdict written onto the banned user's own document.** Added 2026-09-09 (S183). `moderateReport` sets `isBanned: true`, `bannedUntil` (null = permanent), `bannedAt`, and **`bannedReason`, which is the reported reasons joined into a string** — i.e. what other people accused this user of, stored on the user's own record (`moderation.functions.ts:197-208`). | Life of the account. **Erased by `deleteUserAccount`** — step 1 deletes `users/{uid}` (`gdpr.functions.ts:386`) and there is **no `assertNotBanned` guard on `deleteUserAccount`**, verified 2026-09-09, so a banned user can still exercise Art. 17. That is the correct GDPR outcome and it is worth stating plainly, because the moderation consequence is real: **deleting and re-registering sheds the ban.** The anonymised report survives under Art. 17(3)(e) (S1); the verdict does not. | Distinct from S1. S1 is the *report* others filed; this is the *decision* we took, and it is the only place `bannedReason` exists. Neither the privacy policy nor the ToS mentions that a moderation verdict and its reasons are stored against the account, though ToS §12 describes the ban itself. Not currently in `exportUserData`, which is an Art. 15 gap: it is personal data about the user and they are entitled to a copy. |

> ### ⚠️ S4 is plan-coupled — the number changes if you change plan
>
> Sentry retention is not a setting we configure; it is a property of the billing plan.
> Developer (Free) is **30 days**; Team and Business are *up to 90 days*. So upgrading the
> Sentry plan silently makes the published privacy policy wrong, and nothing in the repo
> or CI would catch it.
>
> **Any change to the Sentry plan must change this row and the privacy policy in the same
> breath** — the same coupling as TOS-LEGAL-004. Tracked as **SENTRY-PLAN-COUPLING** in
> `todo.md`.
>
> Do not average the two processors into one figure. Sentry is 30 days and verified;
> Crashlytics (S5) is unknown. Until S5 is read, the policy states 30 days for Sentry by
> name and criteria for Crashlytics — Art. 13(2)(a) permits the latter.

> ### 🔍 S6 — every photo you upload is sent to Google Cloud Vision
>
> This is the disclosure half of app-audit **N6**, and it was absent from all four legal
> documents until 2026-08-29 (S161). The processing itself is not new and is not a defect —
> Guideline 1.2 requires automated filtering and `screenUploadedPhoto` is how we do it.
> **Never disclosing it was the defect.**
>
> **Which uploads are screened.** `_presignAndPut` screens by default, so **profile photos**
> and **view-once Pulse Intercept photos** both go to Vision
> (`upload_service.dart:102-170`). **Report evidence is the one exception** — it is uploaded
> with `screen: false` because screening *deletes* what it rejects, which would destroy
> evidence in proportion to how bad the image is. See **E5c**.
>
> **⚠️ "Screened" here describes a CLIENT call, and that distinction was missing until
> 2026-08-31.** Everything in the paragraph above is invoked from the app. A modified client
> can decline to make the call, and `_screenUpload` swallows transient failures, so screening
> was real but not *enforced*. On **profile** photos the server-side gate (`assertPhotosScreened`,
> backlog B2) closes that — deployed, though still in SHADOW MODE. On the **intercept** channel
> nothing closed it until **E8** (`screenInterceptPhoto`), which is committed and **not yet
> deployed**. See **E5d** for the enforcement state, and do not let derived copy promise more
> than the deployed half delivers.
>
> **What leaves our infrastructure.** The image bytes themselves, not a hash or a
> thumbnail: `runSafeSearch` posts `image: { content: bytes }`
> (`moderation.media.ts:90-93`).
>
> **Where it is processed — EU-pinned in code, NOT YET IN PRODUCTION.** Corrected
> 2026-08-29 (S163), the second half of **C1**. `runSafeSearch` now constructs
> `new vision.ImageAnnotatorClient({ apiEndpoint: VISION_API_ENDPOINT })` with
> `VISION_API_ENDPOINT = "eu-vision.googleapis.com"`, so Google stores and processes the
> request in the European Union only. The region is stated **once**, via the host: the
> alternative — a `parent` of `projects/{p}/locations/eu` against the global endpoint — is
> the deprecated form and is asserted absent (`vision_eu_endpoint.test.ts`).
>
> **✅ This transfer claim IS now true of the live service — deployed 2026-08-30 (S169),
> proven 2026-08-30, gate executed 2026-08-31 (S170).** It was merged-and-undeployed for one
> session, during which the honest published wording was the previous one, which named Cloud
> Vision as a processor without claiming an EU location.
>
> **What made it publishable was not the deploy.** A wrong or unreachable host fails open —
> every call throws, `runSafeSearch` returns null, and screening silently stops — which is
> indistinguishable from a healthy endpoint approving everything. The proof is
> `moderation_events/8e57cf08`: `hadVerdict: true` **and** a varied per-image verdict
> (`spoof: UNLIKELY` against `VERY_UNLIKELY` for the other four). Fail-open writes
> `verdict: null`; a canned fallback would be uniform across all five. Rule #171's general
> form held throughout: publish what the system enforces, not what the repo intends.
>
> **How un-pinning would hide.** Removing the argument produces no error, no changed
> behaviour and no log line — which is why the constant and the constructor argument are
> asserted separately, a constant nothing passes being decoration. Mis-pinning it hides the
> other way: every call throws, `runSafeSearch` returns null, `decidePhotoModeration`
> approves, and screening silently stops. Both directions are locked down in
> `vision_eu_endpoint.test.ts`, and the failure log now names the host and the words
> `fail-open`.
>
> **The screening fails open, on purpose.** A Vision outage returns a `null` verdict and
> `decidePhotoModeration` approves it (`moderation.helpers.ts:86`), so a Vision outage
> cannot lock every user out of registration. `hadVerdict: false` on the event is what
> tells the two cases apart. **Copy must therefore not say every photo is *checked*** — say
> photos are *screened automatically*, which is what actually happens.
>
> **Art. 22(3) reaches this, and §7 used to point only at §2.4.** A rejected photo is an
> automated decision that affects the user, so the policy's Art. 22(3) paragraph now names
> §2.12 alongside the matching filters and gives a human-review address. The S157 audit had
> flagged exactly this — *"§7 asserts an Art. 22(3) right and points at §2.4, which never
> mentions the automated decision that rejects your photo"* — and it survived until S161.
>
> **The retention and erasure halves landed in code at S162 (backlog B3)** — a 90-day
> `expiresAt`, `deleteUserAccount` step 5e, and export parity. Two conditions gate the
> published figure, and BOTH must hold before the 90-day wording goes into the Google Doc
> or the website:
>
> 1. **The functions are deployed.** They were merged only; `main` carries several
>    undeployed changes behind the App Review freeze. A merged sweep erases nothing.
> 2. **The Firestore TTL policy on `moderation_events.expiresAt` reads ACTIVE** in
>    `am---dating-app`. A TTL policy is infrastructure, enabled per project — writing the
>    field does nothing on its own, and a revision ID is not proof (Rule #278). Read the
>    state back from the Admin API after the operation settles.
>
> Until both hold, the accurate published wording is still the old one — *no automatic
> expiry, not removed by account deletion*. The `PUBLISH-` files carry an HTML-comment
> publish gate at the exact paragraph for this reason (Rule #290: the instruction lives
> where the condition is, not in a handoff file).
>
> **A third item is not gated but is not optional either:** the records written before
> S162 have no `expiresAt` at all, and Firestore TTL only ever deletes documents that
> carry the field. Ten such records existed in prod on 2026-08-29. Without a one-off
> backfill they are retained indefinitely, and the 90-day sentence is false for them
> specifically.

---

## 5. Subscriptions

| ID | What | Behaviour | Status |
|---|---|---|---|
| **B1** | Weekend Getaway window | Friday 19:00 → Sunday 19:00, in the user's **current** local timezone — follows them if they travel, does not snapshot at purchase | ✅ **Shipped.** `users/{uid}.timezone` is written at registration and refreshed on every app resume that finds a real device-zone change (`DeviceTimezone` + `UserTimezoneResumeSync`). The server validates it resolves to a real IANA zone before use, falling back to `Europe/Ljubljana` on anything invalid, empty, or absent (`userTimezone()`). A resume-time zone change also calls `refreshWeekendPassWindow`, which asks RevenueCat and recomputes the pass for the new zone — a pass whose new zone is inside a live Fri–Sun span is active (Premium on until that span's Sunday 19:00); a pass whose new zone is outside one goes back to *pending* for that zone's next Fri–Sun span and Premium turns off at once. It never extends the weekend the user is in. **BLOCKER-LEGAL-004 closed.** Since P09 (2026-11) the window is enforced, not just recorded: a weekly subscriber has Premium only inside it (see B2). |
| **B2** | Weekend Pass write path | `isPremium`, `premiumUntil`, `weekendPassStatus`, `weekendPassActivatesAt` and `weekendPassExpiresAt` are written together, from RevenueCat's answer, by exactly six writers: the RevenueCat webhook, the daily `sweepExpiredPremium`, `redeemPromoCode`, the hourly `processWeekendPasses` job, `refreshWeekendPassWindow` (on a resume-time zone change) and `reportAppChannel` (when the app's build channel changes, P13). There is no callable that "activates" a pass: `activateWeekendPass` checked no payment, no app called it, and it was deleted. | All six call `computeAccessUpdate` (`weekend_access.ts`) and write `accessPatch(...)`, which uses `getNextWeekendWindow` — no writer hand-rolls a second window calculation, and no writer sets one of the five fields without the others. Any future IAP/RevenueCat writer must do the same, and must pass the account's stored channel (`allowsTestPurchases`, or `channelAllowsTestPurchases` for a channel not stored yet) so free test purchases count on TestFlight only (P13); the argument is required, so a writer that omits it does not compile. Clients cannot write any of them (`firestore.rules`, `clientWritableUserKeys`). |
| **B3** | Weekend Getaway **billing model** | **Auto-renewable weekly subscription.** It renews and re-charges every 7 days until the user cancels. The weekend *window* (B1) governs when premium features are active; it does **not** govern billing. Access ending on Sunday is not the subscription ending. | ✅ **Verified in App Store Connect 2026-08-11** — product `weekly`, subscription group "Weekend Getaway" (ID 22169793), duration 1 week, type auto-renewable. **The ToS previously said "No manual cancellation is required" — false, and corrected 2026-08-11.** Any copy describing this product must state that it auto-renews and must be cancelled manually. |
| **B4** | Product name — **two names, both user-facing** | Tier is **Tremble Premium**. **Signal Prime** is its brand/badge name. | ✅ **Corrected 2026-08-11 by founder.** Verified in source: `premium_screen.dart:296` + all 8 locales in `translations.dart` render **"Tremble Premium"**; `premium_screen.dart:110` carries `tag: 'SIGNAL PRIME'` — a badge, not the product name. **App Store Connect uses Signal Prime** for the subscription group and all three product reference names, so that is what a user sees in iOS subscription management. Copy must therefore not assume a single name: the app says Tremble Premium, the store says Signal Prime, and both are correct. **"Tremble Pro" was never a real product name** — it appears nowhere in `lib/`, and existed only in the ToS and one privacy-policy line until 2026-08-11. Do not reintroduce it. |
| **B5** | Prices — set per country by the store, not fixed by Tremble | Prices are set per country in App Store Connect and Play Console. The store shows the buyer the price, tax included, **before** purchase, and the app reads that price live (`resolvePlanPrice`, `premium_screen.dart`); the Buy buttons carry no amount. The euro amounts in the code are a **fallback** for when the store does not answer, so a card never renders empty. The Terms (§7) state no amount: they say the store shows the price. | The intended **Slovenian** prices are Signal Prime monthly **€7.99/mo** · annual **€59.99/yr** · Lifetime **€149.99 one-time** · Weekend Getaway **€2.99/week**. They are the intended prices for Slovenia and **not a promise anywhere else**: Google Play adds each country's VAT on top of the typed price, so other countries read differently. USD figures seen in a sandbox purchase sheet ($6.99 / $49.99 / $129.99 / $2.99) are the **same Apple price tiers on the US storefront**, not a discrepancy. Do not "correct" one currency to match the other. Plan `20261103-prices-from-the-store`. |

**Evidence.** `weekend_access.ts` (`userTimezone` IANA validation,
`computeAccessUpdate`, `accessPatch`), `subscriptions.functions.ts`
(`refreshWeekendPassWindow`, `processWeekendPasses`), `utils/weekend-window.ts`
(luxon, DST-safe, timezone-parametric), `lib/src/core/device_timezone.dart` +
`lib/src/core/user_timezone_sync.dart` (client capture/write/refresh),
`firestore.rules` (`timezone` client-writable, type + size guarded).

---

## 6. NOT VERIFIED — do not publish these

These claims exist in older drafts and were carried forward without confirmation. They are
**not** publishable until someone verifies them against source and moves them into a table
above with a reference.

1. ✅ **RESOLVED 2026-08-05, then ENFORCED the same day.** Run Club encounter retention —
   neither the old "10 min" nor this table's earlier "30 min in `run_encounters`" was true.
   The real collection is `active_run_crosses`, and its 30-minute field was unenforced. It
   is now backed by a live TTL policy and covered by erasure, so **30 minutes is publishable**
   — see **E2** for the wording, which must say *expires after* rather than *is deleted after*.
2. ✅ **RESOLVED 2026-08-05 — delete the claim.** "Bug report / IP / device metadata,
   90-day retention" describes a feature that **does not exist**. There is no bug-report or
   feedback path in `functions/src` or `lib/` — the only match repo-wide is a
   `bug_report_rounded` icon in `event_pin_sheet.dart:571`. Removed from the policy.
3. ✅ **Sentry RESOLVED 2026-08-05 — it is 30 days, and the old claim was wrong by 3×.**
   The published "90 days" was never true: the org is on the **Developer (Free)** plan,
   whose retention is a 30-day lookback. See **S4**, and note the plan coupling. Firebase
   Crashlytics (**S5**) is still unread. *(Original entry, kept for the record:)* The
   policy claimed "90 days" for
   Sentry and Crashlytics. That is a processor-side setting, not a repo fact, and the
   available Sentry token lacks `org:read` (`403` on `/api/0/organizations/`), so it could
   not be confirmed. **Publish no number** until it is read off the Sentry and Firebase
   consoles. Art. 13(2)(a) permits publishing the *criteria* instead of a figure, which is
   what the policy now does.
4. Any claim that a Bluetooth advertising identifier is persisted server-side. L3 says the
   opposite; if something does persist one, it is undocumented.
5. **Counsel has not reviewed** the exact-location, Art. 9 and Art. 22 paragraphs of the
   privacy policy (§2.2, §2.3, §2.4). **BLOCKER-LEGAL-001.**
6. 🟠 **§6 sub-processor LOCATIONS — two rows are unsupported by config (found S145).**
   These are transfer claims, so they drive the SCC/Art. 44 position and must not be
   guessed at. **Left as-is in the policy deliberately** — correcting them is a legal
   wording decision, not an engineering one. See `D-145-2`.
   - **Cloudflare R2 → "EU".** The endpoint is built as
     `https://{accountId}.r2.cloudflarestorage.com` (`functions/src/config/env.ts:114`).
     Cloudflare's EU-jurisdiction buckets use an `{accountId}.eu.r2.cloudflarestorage.com`
     endpoint. The absence of the `eu.` segment means the bucket is **default (automatic)
     jurisdiction, not EU-pinned**. It may sit in the EU; it is not guaranteed to.
   - **Google Places API → "EU".** The client calls the global
     `https://places.googleapis.com/v1/places` host (`lib/src/core/places_service.dart:86`,
     `:88`). Places is not a region-pinnable service the way `europe-west1` Firestore is,
     so "EU" is not supported by anything in the repo.
   - ✅ **Google Cloud Vision → FIXED IN CODE 2026-08-29 (S163), awaiting deploy.** Raised
     S161 as "not EU-pinned": `runSafeSearch` built `new vision.ImageAnnotatorClient()`
     with no `apiEndpoint`, so the SDK defaulted to the global `vision.googleapis.com`. It
     now passes `apiEndpoint: "eu-vision.googleapis.com"`. This is the one row in this item
     that had **a cheap engineering fix rather than a wording decision**, which is why it
     was closed by code while the two above are still with counsel. **It is not yet true of
     the live service** — merged, undeployed, App Review freeze — so the policy still must
     not publish "EU" for this row until the functions deploy. That publish is gated in
     `website-alignment-brief.md` §8.
   - Also unverified, same class, not investigated this pass: the **Google Play Store**
     row reads "EU" while Google LLC is a US entity.
   - ⚠️ **Not investigated, and it is the transfer question none of the rows above ask:**
     whether the Art. 44-49 transfer mechanism (SCCs / the Google Cloud DPA) is actually in
     place and countersigned for each of these. That is paperwork outside the repo, so
     nothing here can prove it — **Rule #256**. Founder/counsel item; see `D-145-2`.

---

## 7. Change log

| Date | Change |
|---|---|
| 2026-11-23 | **v2 of the missed-chances plan: the calendar is the user's own (plan `20261123-missed-chances-by-mode`; NOT DEPLOYED).** E4b: each person's per-mode count is filed under their own month (`users/{uid}.timezone`), not Ljubljana's; the monthly push no longer carries numbers; the monthly job now runs hourly and visits each user on their own 1st. E4c and E12: the Redis marker is now one per person of the pair, `nm_mode:{mode}:{YYYY-MM}:{ownerUid}_{otherUid}`, still 35 days, still erased by `SCAN *{uid}*` for either person (test). New row E4d: two server-written schedule fields on the user document. Privacy-text effect, reported not edited (the website is the founder's): two markers per pair instead of one; the explanation in the app says "You only see a number. Never who they were." and does NOT say that no list is kept, because the markers name two accounts for up to 35 days. |
| 2026-11-23 | **E4b extended and E4c added — per-mode missed-chance counts (plan `20261123-missed-chances-by-mode`, PR A; NOT DEPLOYED).** Written with the code. `users/{uid}.nearMissByMode` holds an integer per month per mode (Run, Gym, Event): no identity, no timestamp, no place, no venue or event id; two-month retention; in the export through the whole user document. The Redis marker that makes it once per pair per mode per month, `nm_mode:{mode}:{YYYY-MM}:{uidA}_{uidB}`, **names both accounts for up to 35 days** and is erased by the existing `SCAN *{uid}*` (E4c, E12). The count is taken in `scanProximityPairs` AFTER the preference check, not on the Gym and Event co-presence scans, which pair every person at the venue with no preference check. Privacy-text effect, reported not edited (the website is the founder's): the policy says no encounter history is kept; a 35-day pair marker is shorter than the 90-day `encounter_count` the policy review already weighs, but it is one more key of that kind. |
| 2026-11-17 | **Correction: the 2026-09-09 "no analytics SDK" negative was checked on `lib/` and `pubspec.yaml` only, never on Gradle, and was wrong for Android.** Every Android build up to the latest cut carried the native Firebase Analytics SDK (`com.google.firebase:firebase-analytics` in `android/app/build.gradle.kts`, there since the first commit): it auto-collected an app-instance ID and added the advertising-ID permissions Play flagged (`BLOCKER-ANDROID-FIREBASE-ANALYTICS-UNDISCLOSED`). Plan `20261117-blocker-cleanup-2` (PR C) removes the dependency; the merged manifests of that source (dev debug and prod release, regenerated) read 0 for `AD_ID`, `ACCESS_ADSERVICES` and `measurement`. **"No analytics SDK" is true only of an Android build cut AFTER that PR; none is cut yet.** iOS never had the SDK. To verify a negative about the app, read the merged manifest of the shipped bundle and the Gradle file, not only Dart source. Owed to the founder: the Play Data safety answer for Advertising ID. |
| 2026-11-16 | **Three rows, plan `20261116-blocker-cleanup` (PR C).** (1) **P8 — the website waitlist is retired**: `firestore.rules` now denies every client read and write to `waitlist`. In the repo only: prod keeps the old open `create` rule until the founder deploys the rules, and the prod document count was not re-read (last known 3). (2) **S2 — read back**: `gdprRequests.ttl` is `state=ACTIVE` in prod, 34 records, all carry `ttl`, none past it. D-143-3's premise (no policy) was already stale; `gdprRequests` is now in the `firestore_ttl.mjs` target table. (3) **Added P14 — the Resend contact list "General"**: kept 2 years from when each contact was added, then deleted by `scripts/ops/resend_audience_prune.mjs`, run by hand (first due 2028-08-05); erasure on request is by hand in the Resend dashboard. |
| 2026-11-09 | **Added P13 — `users/{uid}.appChannel`.** Written with the code. The app tells the server whether it is the TestFlight build, the App Store build or the Android build; only a TestFlight account has free test purchases counted as Premium. One more server-owned field on the user document, so it is erased and exported with it. Not deployed until the plan's deploy step runs. |
| 2026-11-08 | **E10c — the going count shows from the first person again (build 79).** Reverses item (3) of the 2026-11-07 row below: `kGoingCountFloor` is 1, not 5, so the phone shows the number from the first person and hides it only at zero. The founder's reason: a going count is people anonymously saying they might go (intent), not people detected near a place (the heat circles, floor 5). Display only, as before: the stored `goingCount` is the real number and any signed-in client can read it. Policy §2.15 "Who sees it" goes back to the sentence "When only a few people are going, the number is small, so someone who already knows you plan to attend could guess that one of them is you." in `privacy-policy.md` and `PUBLISH-privacy-policy.md`; the website never changed, so it is true again. `OWED-EVENT-GOING-PRIVACY-FLOOR-PUBLISH` is dropped. The 2026-11-07 row is left as written (the changelog is append-only). Nothing is collected or stored differently. |
| 2026-11-07 | **E10c — P10b: export parity, ended-event message, display floor, wording.** (1) `exportUserData` now returns the seven live-mode stores that `deleteUserAccount` erases (`eventGoing`, `eventPresence`, `eventSessionCrosses`, `modeCrosses`, `gymPresence`, `gymSessionCrosses`, `runCrosses`), **except** that the live crosses leave out the other participant's wave and pass (review of PR #369: the app hides those from the person, so the export must too); in code only until the founder's deploy (`OWED-EVENT-GOING-FOLLOWUPS-DEPLOY`). (2) `setEventGoing` answers a yes on a gone, switched-off or finished event with `failed-precondition` + `reason: event_unavailable`; no data change. (3) The phone shows the going number only from 5 (`kGoingCountFloor`), **display only** — the stored `goingCount` is still the real number and any signed-in client can read it. (4) Policy §2.15 "Who sees it": the sentence "When only a few people are going … could guess that one of them is you" is replaced in the repo copies (`privacy-policy.md` + `PUBLISH-privacy-policy.md`, still identical) by "The number is shown only once at least 5 people are going." **The repo is the record; the website must not carry the new sentence until a build with the floor (78 or later) is live in both stores (Rule #347), and "Last updated" is set on the website on that day, not now** (`OWED-EVENT-GOING-PRIVACY-FLOOR-PUBLISH`). The repo copies' own "Last updated" line is deliberately unchanged for the same reason. |
| 2026-11-07 | **E10c — privacy copy.** Privacy policy §2.15 "I'm going" on Events added, with a §4 retention row and the §5 erasure line; Last updated 7 November 2026. The `event_going` TTL read `state=ACTIVE` in prod the same day. Not on the website yet, not read by counsel. |
| 2026-11-03 | **E10c — "I'm going" (ADR-028).** A new store, `event_going/{eventId}_{uid}`, and a public counter, `events/{eventId}.goingCount`, written only by `setEventGoing`. Readable only by the person it describes; erased on account deletion with the event's count lowered in the same transaction; expires 24 h after the event ends through a TTL policy (applied in prod 2026-11-04, `CREATING` at first read-back). Deployed to prod 2026-11-04. Flagged for the founder: it can reveal a special category, the basis is the user's explicit tap, and the privacy policy needs a matching sentence (drafted in the PR, not published). Plan `20261101-event-going`. |
| 2026-10-26 | **Missed Chances (ADR-027) removed.** Founder decision. It was never deployed to prod and never in an app build, so it collected no data from any real user; its rows are gone from this table and every row it amended reads as it did before. |
| 2026-10-22 | **P12 deployed.** `redeemPromoCode`, `sweepExpiredPremium` (new) and `revenueCatWebhook` (helpers moved, behaviour unchanged) deployed to `am---dating-app` from `main@6bd2c886`, plus `firestore.rules` with the explicit `promoCodes` deny. Read back from the service: 66 live, all ACTIVE, all `TREMBLE_ENV=prod`, the three newer than the merge; the live ruleset equals the repo file and holds the `promoCodes` block. No app build carries the redeem screens yet, so no code can be redeemed by the public until the next release. |
| 2026-10-21 | **Added P12 — the promo-code gift (ADR-026).** Written with the code. Android codes live in `promoCodes/{CODE}` (no personal data) and the redemption on `users/{uid}.promoGift`; iPhone uses Apple offer codes. Not deployed until the plan's deploy task runs. |
| 2026-10-19 | **E10b and E15 deployed; prod now equals `main`.** 30 functions deployed from `main@0c15f8af` (29 updated, `expireRecapWindows` created). Besides the S229 recap/mode work this also brought `deleteUserAccount` / `exportUserData` up to the finder-invite Redis key erasure of 2026-09-26 (E12), which an earlier partial deploy had left behind. Read back: 64 live = 64 exported, none behind its source. |
| 2026-10-19 | **E8c deployed.** PR #324 merged (`0c15f8af`) and `getHeatCircles` alone deployed to prod; the row's status changed from NOT DEPLOYED. No change to what is computed or disclosed. |
| 2026-10-15 | **Added E8c — the Premium map filter's circle label.** Written with the code, not after it. The first design (plan decision D9) sent the compatible number unfloored, "the same as the event pin"; review showed that is not the same disclosure (who is covered, and a viewer-controlled input that can isolate one person), and the founder replaced it: the number from 5 compatible up, **"<5"** below it, zero included. A new derived number about other people gets a row (E8b precedent). The differencing residual is stated in the row and is an open founder decision. Rule #471. |
| 2026-10-06 | **E15 — `matches/{id}.modes`.** A pair that matches again in Event, Gym or Run (by wave, from a live list, or in Run) now records the mode name on its one match document, so the Matches tabs show it under that mode. Names only (`event`, `gym`, `run_club`), no ids, no times; same life and erasure as the document. Plan `20261003-recap-window-and-event-fixes`, Task 10. |
| 2026-10-03 | **E10b — recap windows.** `users/{uid}.recapWindows.<mode>` and `recapWindowsExpireAt` are written by the same update that ends an Event, Gym or Run session, hold the mode's context id and the event's name for 10 minutes after the end, are deleted by `expireRecapWindows` within ~20 minutes, and are erased with the account. Plan `20261003-recap-window-and-event-fixes`, Task 1. |
| 2026-09-26 | **L3 was wrong, and is corrected: the client DOES upload Bluetooth signal strength.** Plan `20260925-radar-close-range`, Task 6, found while checking what the policy says about Bluetooth after the radar stopped using signal strength. `ble_service.dart` writes `rssi` into `proximity_events` (10 min TTL) and `firestore.rules:332-341` requires it; `scanGymPresence` and `scanEventCrosses` read it to split *near miss* from *also there* in the Gym and Event recaps. L3 said the opposite. The 2026-08-04 audit (`privacy-policy-verification.md` row 2) grepped `functions/src` and `geo_service.dart`, which is why it missed it: the write is in a different collection, written by a different file. It was true then only because the write never landed (a denied read ahead of it, fixed in #226 on 2026-08-22); since then it has been false in every build that carries #226. **Not yet corrected, and not edited by this change:** the privacy policy §2.1 (*"never transmitted to or stored on our servers"*, *"Only the outcome of that on-device check influences what the app shows you"*), its "Bluetooth never leaves your phone" callout, the retention-table row *"Bluetooth signal strength (RSSI) — Never transmitted"*, the closing summary line, `PUBLISH-privacy-policy.md`, `website-alignment-brief.md` row 2, `privacy-policy-verification.md` row 2, and the Data Safety / App Privacy labels if they say the same. Founder decision. Separately, the same change removed the radar's own use of signal strength (its Bluetooth path never matched a partner; ADR-011 amendment). What is left of Bluetooth in the product is the presence rows described in L3. |
| 2026-09-26 | **A new push, `FINDER_INVITE`, recorded in E6 — and the Redis key that dedupes it in E12 — in the same change as the code.** Plan `20260925-radar-close-range`, Task 4. When one matched person starts Precision Finding and the other has not, `updateFinderLocation` now sends the other a push titled *"{name} is using Precision Finding"*. The name is the starter's `name` field through `notificationIdentity()`, never `displayName`; the payload holds only its type, the match id and a route hint, nothing else about anyone. It expires after 300 s on both platforms, goes once per starter per window, and respects the recipient guard `onWaveCreated` applies to every wave push (a push token) plus the block, hidden-match and suspension checks that `sendWave` applies upstream and the finder callable lacked. It deliberately has NO Run/Gym/Event Mode check: that rule belongs to INCOMING_WAVE, a stranger's wave, and a Gym or Event match only exists when both people are in that mode. **Consent is unchanged** — see the ADR-010 amendment of the same date: the invitation is not consent, the tap only opens the radar, and ignoring it costs nothing and tells the other person nothing. The `finder_invite:{matchId}:{windowId}:{starterUid}` key names both people and lives 30 minutes; the `*{uid}*` scan in `redis_erasure.ts` finds it for either person, and `finder_invite.test.ts` runs the real `deleteRedisUserKeys` against it (against a keyspace with Redis glob semantics, not a live Redis). A transient send failure gives the claim back so the next poll retries; a permanent one (dead token) keeps it. **Status: code only.** Not merged, not deployed; `updateFinderLocation` is the one function to deploy and that is the founder's switch. Until then this row describes a branch, not the running system. |
| 2026-09-11 | **A new STORE — `event_presence` (E10a) — and the consent anchor it needed.** ADR-007 §9 item 3's Event third. Gym's dwell scan is anchored **twice**: `gymNotificationsEnabled` AND the user's own `selectedGyms`. Events have **neither** — there is no saved-events list — so scanning them the way Gym is scanned would have begun inferring event attendance for every radar-active user, including people who have never opened the Events surface, and would have contradicted `event_crosses.ts`'s own header (*"it collects nothing new … no new location is read and no new field is asked of the user"*). **Founder decision 2026-09-11: an opt-in.** `eventNotificationsEnabled` defaults to OFF and the scan requires `=== true`, so absence means the user is never evaluated. Added to the zod schema **and** to `clientWritableUserKeys()` in `firestore.rules` — without the second the settings toggle would have been PERMISSION_DENIED and the opt-in could never have been given; the existing rules guard at `rules.test.cjs:502` is what makes that a red test rather than a field report. E10a carries the **one thing still missing: its TTL policy is not enabled in either project**, because the collection is new. `expiresAt` is a field nothing enforces until `scripts/ops/firestore_ttl.mjs` sets it and it reads back `state=ACTIVE`. The privacy-policy paragraph sits behind a PUBLISH GATE naming that as one of its three conditions. |
| 2026-09-11 | **A fifth axis: HOW a mode starts, not just what it stores.** ADR-007 §9 item 3 gives every mode an ask -> act pair (Run 5 -> 10; Gym and Event 10 -> 15), which means presence can begin **without a tap**. No row in this table had ever recorded an activation *trigger* — every E-row answers "what is stored and for how long" — so the privacy policy's §2.6 description of those triggers was derived from nothing and had drifted in both directions: it said Run Club *"activates when your device detects another Tremble user running nearby"* (it is **on-device motion classification**, no GPS, nothing sent to us to make the judgement, and **no other user involved**), and that Gym Mode activates at **10** minutes (`GYM_DWELL_ACTIVATE_MIN` is **15**; 10 is when the *notification asks*). Both corrected in the body; the auto-activation wording sits behind a PUBLISH GATE until the Functions deploy lands AND a binary carrying the Run cadence is live. **Triggers, per the code:** Gym — server matches your coarse cell against your saved gyms, asks at 10 (`GymGeofenceManager.swift:125`, 600 s), activates at 15 (`gym_presence.ts` `GYM_DWELL_ACTIVATE_MIN`); absence asks at 10 (`GYM_ABSENCE_ASK_MIN`, new) and ends at 15 (`GYM_ABSENCE_DEACTIVATE_MIN`, was 10). Run — `background_service.dart` motion listener, asks at 5, activates at 10 (**new — it previously never auto-activated at all**), stops asking at 5 stationary and ends at 10. Event — **no trigger exists in either direction**; activation is a tap and stays one. Third instance of [[truth-table-silence-becomes-invention]] / Rule #254: the table's silence about a *mechanism* let a derived document invent one. |
| 2026-09-11 | **A privacy control was removed because it was never a privacy decision — it was withholding a premium user's own entitlement.** **E8**: `PULSE_FLOOR = 5` made `getEventPulse` send `count: null` below five people, and both client rows printed a band word in its place, so a **premium** viewer at a three-person venue read *"Warming"* where the founder's tier matrix promises a number. The founder found this themselves, by auditing the eleven matrix rows against the line that enforces each one — nine were honoured, two were not, and both of the two were this same substitution. Removed in the server (`event_pulse.ts`), in `_PeopleCountRow` and in `_HeatmapRow` (which had **no count field at all**), with the server tests **inverted** rather than deleted: they used to pin the floor and now pin its absence. **Recorded here rather than only in the ADR because it is a real disclosure change:** at a count of one the number names a specific individual to anyone in the room. That is the identical tradeoff the founder accepted for the compatible count one day earlier (**E8b**), it is bounded to a count and never an identity, and **no published document asserted the floor** — grepped across `docs/legal/` before the change, so this is a code + table change and not a legal-copy one. Entitlement is untouched: a caller who is neither premium nor inside the venue still gets `{locked: true}` and issues zero queries. `BLOCKER-PREMIUM-COUNT-IS-A-BAND` / [ADR-007 §9.4](../../tasks/decisions/ADR-007-tier-matrix.md), Rule #340. |
| 2026-09-10 | **A new STORE — `event_session_crosses` (E11b) — and its rule, its erasure step, its TTL target and its row all landed in the same commit as the collection.** Event Recap had shipped as a dead screen: `event_recap_screen.dart` rendered an unconditional empty state, and no event co-presence collection existed anywhere in `functions/` or `lib/` — Run had `active_run_crosses`, Gym had `gym_session_crosses`, Event had nothing, so the recap could only ever render empty for both tiers while the paywall sold recaps. Founder decision 2026-09-10 (ADR-007 §9.2): all three modes get a real recap. The store is a deliberate copy of its Gym twin so that ONE erasure query, ONE Firestore rule and ONE retention figure cover both. **What this row exists to prevent:** S177 found `drafts`, `viewedRecaps` and all of Redis unerased, each because the store shipped first and the erasure step was meant to follow. Here the GDPR completeness guard in `gdpr.test.ts` failed on the first full run — before the code was committed — which is exactly what pinning the complete collection set is for. **Deploy state is in the row, dated:** merged, NOT deployed, and the TTL policy is a separate Admin API call that no `firebase deploy` performs. |
| 2026-09-10 | **A new derived number about other people — added as a row in the same commit as the code that computes it.** **E8b**: `getEventPulse` now returns, to premium callers only, how many people at an event are compatible with them. Nothing is stored and nothing new is collected — the inputs are matching fields those users already supplied — but the number is *derived about a roster the viewer is not allowed to see*, which is a disclosure question even when the answer is "an integer". Two properties are founder decisions rather than implementation details and are recorded on the row: it is **premium only** (the Taste-of-Premium geofence branch unlocks the head count and not this), and it carries **no k-anonymity floor**, unlike the head count's `PULSE_FLOOR = 5` — an exact `1` is shown, by explicit decision ([ADR-007 §9](../../tasks/decisions/ADR-007-tier-matrix.md)). The row states the consequence the founder accepted: at a venue below the head-count floor, a non-null compatible count reveals that *someone* is present where **E8** withheld the number. **Deploy state is in the row, dated** — the code is merged and NOT deployed, and the row says so, per the 2026-09-09 lesson that a row describing code is not a row describing the running system. |
| 2026-09-09 | **Fourth audit, fourth enumeration axis — FEATURES — and it found five flows the store, rules and function axes had all missed.** The founder asked directly whether every feature in the app is written in this table and then on the website. The inventory was built from code — 20 `GoRoute` entries, the 4 `HomeScreen` tabs, 24 `*_screen.dart` files, 21 `*_service.dart` classes — and each entry looked up here; **17 features had zero mentions in this file**, of which five carried real data flows. Added **L6** (map tiles: every pan is an anonymous range request to `maps.trembledating.com`, Cloudflare-fronted, and the viewed tiles persist on-device in `map_cache_v2`, which account deletion cannot reach), **P9** (identity data received from Google and Apple at sign-in — two of the three shipped sign-in methods were described nowhere), **P10** (Art. 9 consent-withdrawal timestamps outlive the attribute they governed), **E20** (Firebase Auth verification and password-reset emails — a **third** email sender, invisible to S179's function sweep because the client SDK sends them), and **S7** (the ban verdict and its `bannedReason` stored on the banned user's own document, absent from `exportUserData`). **Verified negatives worth as much as the findings:** there is **no analytics SDK** in the app at all (`firebase_analytics` appears nowhere in `lib/` or `pubspec.yaml`), and the map uses **no third-party tile vendor**. **Rule #334:** enumerate what the user can DO, not what the code stores — a feature can have a documented store, a documented rule and a documented function and still move data that none of those three axes describes. |
| 2026-09-06 | **The E18 chain is fully named: the destination is Google Workspace.** Founder answer, closing the question S179 left open with *"one more question closes it."* The safety-alert chain reads `onReportCreated → Resend → Cloudflare Email Routing → Google Workspace` end to end, so every hop is now a named Art. 28 processor. Two things the answer does **not** settle, recorded rather than assumed: it sits under the **Google Workspace DPA, a different instrument from the Google Cloud DPA** covering Firebase and Vision — an existing Google relationship is not the same signature — and the **Workspace data-region setting is unverified**, so no document may publish a region for it (same posture as the unverified R2 and Places "EU" claims, §6 item 6 / `D-145-2`). Propagated to the privacy policy §6, the DPIA (P13 + §6 item 3), the Play Console sheet and the website brief in the same commit. |
| 2026-09-09 | **The merged fixes reached production — E17 became true in the running system three days after it became true in this table.** `firebase deploy --only functions,firestore:rules,firestore:indexes --project prod`: 54 update operations, rules released, indexes deployed. **`onWaveCreated` `updateTime` = `2026-09-09T09:17:22Z`** and `sendMatchNotificationEmail` has **0 hits** in both deployed compiled modules (`lib/modules/email/email.functions.js`, `lib/modules/matches/matches.functions.js`); its only remaining occurrence is the absence-guard test, unreachable from `main: lib/index.js`. **`deleteUserAccount` `updateTime` = `2026-09-09T09:17:38Z`**, carrying the `drafts`, `viewedRecaps` and Redis erasure fixes — the four *CODE MERGED, NOT DEPLOYED* warnings on **P7**, **E12**, **E13** and **S3** were replaced with the deployed fact in this same change. The nine TTL field overrides survived (no `--force`), all `ACTIVE`. **The gap this row exists to record:** between 2026-09-06 and today, E17 read as settled fact and `trembledating.com/privacy` §2.13 asserted it publicly, while production went on sending the email. A row describing code is not a row describing the running system — deploy state belongs in the row, dated. |
| 2026-09-06 | **E17 implemented: the match notification email is gone, not reworded.** Same-day follow-up to the discovery below and to [ADR-019](../../tasks/decisions/ADR-019-match-notification-email-removed.md) — the founder chose option (c) over the recommended (b). `sendMatchNotificationEmail` deleted from `email.functions.ts`; both call sites, the import, and the now-dead `senderEmail`/`receiverEmail` reads deleted from `matches.functions.ts`. A mutual wave now produces only the push notification (**E6**), which the user opted into. Absence pinned by `functions/src/__tests__/match_email_absence.test.ts`, verified to fail before being trusted. Row **E17** and the sub-processor table's Resend row rewritten in the same commit as the code — the decision and the row that governs it do not travel separately. `tsc`/`eslint` clean, **46 suites / 666 passing** (up from 45/662 — the one new suite is the absence guard). |
| 2026-09-06 | **Third audit, third enumeration axis, and the biggest disclosure gap yet — the email flows.** The founder said the table still did not feel right before deriving website copy from it. Correct. S177 enumerated **stores**, S178 enumerated **rules paths**; neither could see a flow that writes to no store and has no rule. This pass enumerated all **56 exported Cloud Functions** and traced where each sends data. **44 of 56 were named nowhere in the table.** Most were fine — the table is organised by store — but the outbound axis was not: **Resend had a single four-word row** covering three live flows. Added **E17** (match notification email — sent to BOTH parties, **naming the other person in the SUBJECT LINE**, no opt-out, unreachable by erasure, permanent in a third party's mailbox), **E18** (admin safety alerts carrying `reporterId`, `reportedId`, reasons and the reporter's **free-text explanation** to `info@trembledating.com`), **E19** (welcome email live; `sendDeletionConfirmationEmail` defined and **called by nothing** — a third vestigial path after E2b and E14b). Corrected **E6**: the push payload row's retention was right and its content was never recorded — the notification **title carries the other user's name** and renders on a lock screen. Added the **`info@trembledating.com` mailbox host as an UNKNOWN sub-processor** — whoever hosts it processes every report's contents. **Rule #326:** enumerate the FUNCTIONS and where each sends data; a store-axis and a rules-axis sweep are both blind to egress. E17 needs a founder decision on behaviour, not just disclosure — `FINDING-MATCH-EMAIL-NAMES-THE-MATCH`. |
| 2026-09-05 | **A founder decision was reversed because its premise turned out to be false, and the row it governs changed with it.** **L5** now records that gym-search coordinates are **rounded to 2 decimal places** before leaving the device (`PlacesService.coarsenCoordinate`, `biasDecimalPlaces = 2`), not sent exact. ADR-017 originally kept full precision on the stated ground that *"the gps needs precision for the gym detection"*; checking the mechanism showed detection never reads that value — it runs server-side off the coarse geohash (`gym_presence.ts:151-162`, `:223`) and never contacts Google. The exact coordinate only centred a **50 km** Places bias circle, where two decimals move the centre by <3%. Two decimals also sits below Apple's **"three or more decimal places"** *Precise Location* definition, which resolved two open store declarations from judgement calls into facts. **Rule #325:** an ADR must verify the founder's stated *mechanism*, not just record the decision — the decision is theirs, the premise is ours to check. Propagated to the privacy policy, both ToS languages, the DPIA (P9) and both store sheets. Precision pinned by `test/legal/places_bias_precision_test.dart`. |
| 2026-09-02 | **The S177 sweep had a blind spot, and it was a store holding three real people's names and emails.** S178 re-ran the enumeration independently and added **P8** — `waitlist/{autoId}`, written by the **marketing website** rather than by this repository, holding `email` + `firstName` with **no TTL, no erasure path and no mention in any legal document**; **3 live documents in prod, oldest 2026-04-02**. It could not be found by grepping this repo's writes, because this repo does not write it — only `firestore.rules:194-203` (unauthenticated `create`, no `hasOnly()` on the key set) shows it exists. **Rule #324:** enumerate what the rules PERMIT, not only what the code WRITES. Also added **E16** (`sessions`, `gyms` — both empty in both projects, listed so a rule is not mistaken for a store). Recorded two founder decisions on the rows they govern: **L5** keeps exact GPS to Google Places ([ADR-017](../../tasks/decisions/ADR-017-gym-search-location-precision.md)) and **E2b** will get a real writer ([ADR-018](../../tasks/decisions/ADR-018-run-history-build-the-writer.md), not started). Verification of S177 re-run from source: commit ancestry, all three erasure fixes, `tsc`/`eslint` clean, **45 suites / 662 passing**, `flutter test test/legal/` **45 passing**, and a NEGATIVE deploy check — prod `deleteUserAccount` updateTime **2026-08-31T07:49:19Z**, ~37 h older than the fix commit, so nothing shipped. |
| 2026-09-01 | **First pass that started from the CODE instead of this document — eight stores had no row.** Every Firestore collection, Redis key family, R2 prefix, on-device store and outbound host in the repository was enumerated, then looked up here. Added **L5** (exact GPS → Google Places, client-side, during registration), **P7** (`drafts/{uid}` — a second copy of the profile incl. Art. 9 religion + ethnicity, never erased or exported), **E12** (Redis pair keys, `encounter_count` at **90 days**), **E13** (`viewedRecaps` subcollection, never erased), **E14/E14b** (idempotency keys; `proximity_notifications` is vestigial), **E15** (match + wave documents have no TTL — life of account), and **Google Places** to the sub-processor table. Corrected **E2b** (the collection is not absent — a deployed trigger and a live client read exist; Run History is a dead screen), **E4b** (its stated justification was wrong — the integer is anonymous, the counter that writes it names both people for 90 days), and **S3** (the erasure list read as complete and missed `drafts`, the `viewedRecaps` subcollection, and **all of Redis**). **Why none of this was findable before:** every prior pass walked a paragraph and asked whether it was true. A missing row has no paragraph — Rule #166 applied as a procedure. Erasure fixes for `drafts`, `viewedRecaps` and Redis are **merged with tests, NOT DEPLOYED** — the window is shut while build 59 is in App Review. |
| 2026-08-31 | **Added E5d, and it is the row whose absence caused app-audit E9.** Every other E5 row records where intercept data RESTS; none recorded what CHECKS it. A claim-by-claim review of the privacy policy therefore had nothing to test *"View-once photos are screened automatically before delivery"* against, and it passed — while the enforcement it described did not exist. This is [[truth-table-silence-becomes-invention]] / Rule #254 in a second, independent instance: the table's silence about a *mechanism* let a derived document invent one. **Also corrected a claim of this table's own:** §5's "which uploads are screened" paragraph named `_presignAndPut` and stopped there, which reads as though screening is enforced. It is a CLIENT call — skippable by a modified client, and fail-open on a transient failure. E8 (`screenInterceptPhoto`) makes the intercept half server-side and fail-closed, and it was **DEPLOYED 2026-08-31 (S170)** — prod `updateTime` 07:49:20Z, dev 07:53:14Z. |
| 2026-08-31 | **Cloud Vision is now "EU" everywhere — the C1 publish gate was EXECUTED, not merely unblocked.** Deployed 2026-08-30 (S169); proven the same night by a fresh upload carrying `hadVerdict: true` **and a varied per-image verdict**, which is the only evidence that separates a working endpoint from a fail-open one. The §2.12 gate comment in both privacy-policy files was removed and its held paragraph moved into the body; the sub-processor row, §5's transfer note, and `website-alignment-brief.md`'s "do not write EU" instruction were all flipped in the same commit. **Three documents had been carrying a stale instruction for one session** — the deploy landed on 08-30 and none of them moved. |
| 2026-08-31 | **Terms of Service §3 corrected — it was LIVE and false.** It said the Application *"does not include text, image, or video chat between users"*. The Pulse Intercept view-once photo channel shipped 2026-07-26 and contradicts it. Rewritten to deny a *messaging system* (accurate) and then state the one exception explicitly: a phone number or a single view-once photo, between mutual matches only. **This is the defect class [[audit-write-paths-not-document-claims]] names** — no document-vs-document review finds it, because the sentence is internally consistent and simply describes a product that no longer exists. |
| 2026-08-31 | **The §3 correction above had landed in ENGLISH ONLY — and Slovenian is the language that governs.** The row above was written the moment the English §3 was rewritten and describes the fix as done. The Slovenian §3 still read *"Aplikacija namenoma ne vključuje besedilnega, slikovnega ali video klepeta med uporabniki"* — the same false sentence, untouched, in the text **§16 says prevails in any discrepancy**. So the correction existed in the non-governing language and the falsehood survived in the governing one, and the changelog said it was fixed. Slovenian §3 now mirrors the English, using this document's own term *Vzajemni pozdrav*. **Rule #172 in its sharpest instance yet** ([[wording-fix-must-reach-the-template]]): a bilingual document has two instances of every claim, and a `grep` for the English one reports the document clean. Grep BOTH languages. **Also bumped:** all three publishable documents were materially changed on 2026-08-31 and all three still carried "Last updated" dates of 19 or 26 August — a changed term under an unchanged date is what the date exists to prevent. |
| 2026-08-04 | File created. Prod TTL on `proximity/geoHashExpiresAt` **enabled** — L1 retention is now 24 h in production, matching what the client has always written and what dev already enforced. Before this, prod retained coarse location **indefinitely**. |
| 2026-08-04 | Recorded that the DPIA's `reports` "2-year TTL" (S1) and its "TTL ACTIVE both projects" claim for L1 were both false. |
| 2026-08-05 | **Sentry retention verified: 30 days, not 90.** The org is on the Developer (Free) plan (**S4**) — the published "90 days" was wrong by 3x and had never been checked. Crashlytics (**S5**) is still unread. Recorded the **plan coupling**: Sentry retention is a property of the billing plan, so an upgrade to Team silently invalidates the policy. Also corrected **S3**, which still warned that the `matches/{id}/finder` subcollection is not purged on erasure — AUDIT-002 closed that on 2026-08-01, so the row had outlived its own fix and was understating our erasure coverage. |
| 2026-08-05 | **BLOCKER-RUNCROSS-RETENTION closed — both halves.** TTL policy on `active_run_crosses.expiresAt` enabled in **prod and dev** (verified `ACTIVE` via the Firestore Admin API after the operation settled, not from the accepted `PATCH`), and `deleteUserAccount` now purges the collection by `userIds array-contains uid`. The vestigial `run_encounters.expiresAt` prod policy was removed. Both collections held **0 documents** at the time of the change, so the sweep destroyed nothing — but 0 rows is evidence Run Mode has never produced a crossing, **not** evidence it works. Every TTL row in this table now uses *expires after N and is deleted automatically thereafter*, because Firestore TTL is best-effort. |
| 2026-08-29 | **S6 gained a retention period and an erasure path — backlog B3, the gap the previous row published.** `moderation_events` now carries a 90-day `expiresAt`, is swept by `deleteUserAccount` step **5e**, and appears in `exportUserData` as `photoScreening`. The write also moved off `.add()` to a **deterministic document ID**, `sha256(objectKey)`, so a screening record is addressable by a single `get()` with no index — which is what the server-side upload gate (B2) needs and what an auto-ID made impossible. **Two conditions gate the published 90-day figure and neither is code:** the functions must be deployed, and the Firestore TTL policy on `moderation_events.expiresAt` must read **ACTIVE** from the Admin API. Both were outstanding at close. **And a third thing that is not gated:** the 10 records already in prod carry no `expiresAt`, and Firestore TTL only deletes documents that have the field — without a one-off backfill they are kept indefinitely, which makes the 90-day sentence false for exactly the records that predate it. |
| 2026-08-29 | **Cloud Vision pinned to the EU endpoint (S163) — the code half of C1, and the third of the three facts S161 wrote down.** `runSafeSearch` now passes `apiEndpoint: "eu-vision.googleapis.com"`; four tests assert the constant, the constructor argument, that the region is stated once (no deprecated `parent`), and that fail-open survives. **The published claim did NOT move with the code:** the change is merged and undeployed under an App Review freeze, so the sub-processor row is 🟡 and §6 item 6 keeps the publish gated until the deploy. Publishing "EU" today would describe an intention, which is the Rule #171 defect in its general form. Also corrected the S161 wording that called the fix "not done as part of the disclosure pass" — it is done, it is just not live. |
| 2026-08-29 | **Added S6 — `moderation_events`, and with it the Cloud Vision disclosure that was missing from all four legal documents.** App-audit **N6**. Every profile photo and every view-once intercept photo is sent to Google Cloud Vision SafeSearch; a per-user record of the upload **plus Google's full nudity/violence scoring** is written to Firestore and kept. **Nothing disclosed this.** Three separate facts came out of writing the row: (1) the store has **no TTL and no `expiresAt` field**, so retention is indefinite — the policy now says so plainly rather than quoting a period nothing enforces; (2) it is **not reached by `deleteUserAccount`** (`grep` over `functions/src/modules/gdpr/` → 0); (3) the Vision client is built with **no `apiEndpoint`**, so it uses the global `vision.googleapis.com`, **not** `eu-vision.googleapis.com` — a transfer claim, filed with the other two in §6 item 6. (1) and (2) are code defects tracked as backlog **B3**; (3) as **C1**. The disclosure ships ahead of all three, because a documented gap is honest and an undocumented one is not. |
| 2026-08-29 | **Corrected E10 / E11 — the rows had outlived their own fix by two days.** Both still read *"⚠️ NOT reached by `deleteUserAccount`"* and their callout still instructed *"do not add either collection to §5's deletion list until that ships"*, when `D-145-1` shipped **and deployed to prod on 2026-08-27** (step 5d, `gdpr.functions.ts:365-386`). The privacy policy had faithfully obeyed the stale instruction, so §5 was understating our erasure coverage — **the exact failure S3 had on 2026-08-05, in a different row.** The lesson is not "re-audit on a schedule": it is that **closing a defect is not finished until the warning about it is retired**, because every derived document is downstream of the warning, not of the code. |
| 2026-08-28 | **Added E5c — report evidence for view-once intercept photos.** Written as part of the feature rather than discovered afterwards, because `moderation_events` shipped with no TTL, no erasure path and no row here, and stayed that way until an audit found it. E5c carries all three from its first commit. Note the standing rule: the 30-day TTL satisfies Art. 5(1)(e) storage limitation; the `deleteUserAccount` sweep is what satisfies Art. 17, and neither substitutes for the other. **Consequence for copy:** "destroyed after viewing" is no longer complete on its own — the honest sentence is *destroyed after viewing, unless you report it*. That wording must reach the privacy policy, the Google Doc, the website and the App Store description before this ships. |
| 2026-08-05 | **This table's own §3 was wrong in three places.** Rows were written from the previous documents rather than re-read from source. E1 is **10 min** at `:644`, not 30 min at `:636` — `:636` is a different collection. **E2 `run_encounters` has no writer at all**; the real Run Mode store is `active_run_crosses`, whose 30-minute expiry **nothing enforces** (no TTL policy, no purge, not erased on account deletion) — a live defect of the same class as the proximity one, now logged as **BLOCKER-RUNCROSS-RETENTION**. E5 split: the intercept **phone number itself** sits in Redis for 600 s and its read is non-destructive. Added **E9** (contact hashes). S2 given its verified 2-year figure. Rule #168 applied to this file: a source that derives from documents is just another document. |
