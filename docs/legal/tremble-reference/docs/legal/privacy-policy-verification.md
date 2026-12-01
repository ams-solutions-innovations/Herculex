# Privacy Policy — claim-by-claim verification

Audit of the 12 May 2026 policy text against `main` on 2026-08-04.
Every claim below was checked against source, not against documentation.

## Corrections applied

> **#0 is the material one.** It was raised by the founder, not found by this audit,
> and it was false in the *published* policy as well as in the first draft of this one.
> Any published text asserting "we never store your location" is a misstatement and
> must be corrected before the next release of the website.

| # | Old claim | Reality | Evidence | Direction |
|---|---|---|---|---|
| **0** | "Your exact GPS coordinates are never stored on our servers" — stated as an absolute in §1, §3 and the retention table | **False during Precision Finding.** Raw `lat`/`lng` are written to `matches/{matchId}/finder/{uid}`. Mitigations are strong and now disclosed: opt-in only, `FINDER_TTL_MS` = **120 s** hard expiry, deleted on opt-out, refused above 30 m accuracy, and `allow read, write: if false` so **no client can ever read it** — only the Cloud Function. | `functions/src/modules/matches/finder.functions.ts:200-206, 215-221`; constants at `:11-13`; `firestore.rules:184-186` | **Materially overstated privacy** |
| 1 | Geohash cell "approximately 75 metres in diameter" | ~~Precision 7 ≈ **150 m × 75 m**~~ — **SUPERSEDED 2026-08-17 (S127).** This row's own replacement figure was also wrong: 75 m matches no geohash precision. Precision 7 = **~153 m N-S × ~106 m E-W at 46°N**. Authoritative source is `data-truth-table.md` row L1; do not quote this row. The original finding stands: a geohash cell is a rectangle, not a circle. | `lib/src/core/geo_service.dart:105-107`, `functions/src/modules/proximity/proximity.functions.ts:68` | **Overstated privacy** |
| 2 | "RSSI values are temporarily written to our database with a 10-minute automatic deletion policy" | RSSI is **never sent to the server**. No server-side write exists; the only field the client writes to the proximity doc is `geohash`. | `grep -rin rssi functions/src/` returns comments only; `lib/src/core/geo_service.dart:377-378` | **Understated privacy** |
| 3 | Sensitive attributes "processed only to enable compatibility filtering" | Religion and ethnicity mismatches **`return false`** — a hard exclusion, not a score. This is automated decision-making under Art. 22. | `functions/src/modules/compatibility/compatibility_calculator.ts:100-106` | **Understated legal exposure** |
| 4 | Sensitive attributes include "political affiliation" | **Not collected.** No such field exists in the onboarding schema. | `functions/src/modules/auth/auth.schema.ts` | **Over-disclosure** |
| 5 | Sub-processor list omits Sentry | Sentry is used on **both** client and server. | `pubspec.yaml:12` (`sentry_flutter`), `functions/package.json:26` (`@sentry/node`) | **Missing disclosure** |

## Additions

| Added | Why |
|---|---|
| §2.3 Automated Matching and Filtering | Art. 22 requires disclosure of automated decisions with significant effect. The religion/ethnicity filter decides whether two people can ever see each other. |
| §2.8 Weekend Getaway Pass | The feature ships and writes `weekendPassActivatesAt` / `weekendPassExpiresAt` to the user record. It was entirely absent from the policy. |
| §2.9 Crash and Error Reporting | New section for Sentry + Crashlytics, with a legitimate-interests basis and a right to object. |
| Granular consent table (§2.3) | ADR-012 reclassified gender/matching preference under Art. 6(1)(b); only `religionConsent` / `ethnicityConsent` remain optional Art. 9 consents. |
| Right to withdraw consent (§7) | Art. 7(3). Previously absent. |
| Pulse Intercept retention detail (§2.4, §4) | The R2 object is deleted on read; the delivery record expires at 600 s; orphans are swept daily. |
| Profile fields: hair colour, occupation, school, job status, prompts, introversion scale | Present in the onboarding schema, absent from the policy. |

## Claims verified as correct — no change

- GPS coordinates never persisted; converted in server memory and discarded.
- Pulse Intercept photo deleted on open (`intercept.functions.ts:272`).
- Pulse Intercept TTL of 10 minutes (`INTERCEPT_TTL_SECS = 600`).
- Anonymity Mode SHA-256 on device; feature is implemented, not aspirational
  (`lib/src/core/contact_service.dart`, `functions/src/modules/safety/safety.functions.ts`).
- Firebase region `europe-west1`.
- 18+ enforcement at registration.

## Still unverified — needs a decision or a check

1. **Bluetooth advertising ID** was listed as a stored device identifier. The BLE
   service advertises a rotating payload rather than persisting an ID server-side; the
   claim was dropped from §2.2. If an identifier *is* persisted anywhere, restore it.
2. **Run Club encounter data 10-minute retention** — asserted in the old policy and
   carried forward. The TTL was not independently located during this audit. Confirm
   before publication.
3. **Bug report 90-day retention** — carried forward unverified.
4. Counsel has not reviewed §2.3 (Art. 22) or §2.2 (Art. 9). Both are the paragraphs
   most likely to need rewording. See BLOCKER-LEGAL-001.
