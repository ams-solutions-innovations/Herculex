# Account gate and data choice (items A, B, C): design

Date: 2026-12-12 · Branch: `fix/account-gate-labs-health` · Status: **waiting for approval**
Plan: `docs/superpowers/plans/2026-12-12-account-gate-labs-health-fixes.md`
Line refs re-checked: the only commit since `c00face4` is the plan itself.

## Three decisions for you

### 1. "Move" has to give every row a new id (the plan's version would be rejected)

Every synced table has `id uuid primary key` across all users, and row-level
security lets only the owner update a row. The plan keeps the old `sync_uuid`
and re-enqueues. The new account would then upsert ids that the old account
already holds in the cloud, and Postgres refuses that. `_classify` does not
know the error, so each row is retried 8 times and quarantined. The new
account's cloud would get almost nothing. (Read from the schema and the client
code, not run against your project.)

| Option | Cost |
|---|---|
| **New ids on the phone during the move (recommended)** | Client only. Must also rewrite ids stored as text (below). |
| Cloud key becomes `(user_id, id)` | Migrates ~60 tables, their foreign keys and tombstones on production. |
| Server function that reassigns the old rows | Needs proof of the old account after it signed out, and breaks "its cloud copy stays". |

### 2. "Keep them separate" deletes things that are in no cloud

Gone for good: progress, workout and physique photo files; Labs entries; health
and sleep samples and night vitals; workout reports; achievements; XP and
layout settings; anything still waiting to upload. The plan's copy ("your
previous data stays in your other account") is only true for synced data.

**Recommended:** say so on the screen and confirm before deleting. Keeping a
separate database per account on the phone would avoid the loss, but it is a
much larger change and not part of this design.

### 3. Data that never belonged to any account: ask (your call, 2026-12-12)

Someone who used the app without an account and now makes one can **move** the
data into it, or **delete** it and start fresh. Deleting here removes the only
copy, so the screen says so and confirms once more.

---

## Intent

One account's data must never be lost or shown to nobody's knowledge because
someone signed in. Signed out means no app. A new account is always onboarded.

## A. Signed out means no access

- `phoneGateRedirect` gets `requiresSignIn` (true when a backend is
  configured). Signed out: `onboarding`, `accountSignIn`, `signIn` and
  `resetPassword` stay. Anything else goes to `onboarding` when there is no
  profile (the welcome page, as on first run today), otherwise to
  `accountSignIn(signedOut: true)`.
- "Continue without an account" is hidden when a backend is configured.
  Backend-less builds keep it, or they could not pass the welcome page.
- **Not in the plan:** widget buttons and notification taps skip the router.
  `app.dart` opens sheets and writes rows directly from them. They will check
  one `appUnlockedProvider` (wait out `claiming`, then act only when ready or
  backend-less). Queued notification actions stay queued.
- Home-screen widgets are cleared on sign-out, so they stop showing the data.
- Sign-out dialog: "You'll need to sign in again to see your data. If a
  different account signs in on this phone, you'll be asked what to do with it."
- `RELEASE.md` note on App Store 5.1.1(v).
- Offline is safe: the auth client keeps the session on network errors and
  drops it only when the server rejects the refresh token.

## B. Signing in on a phone that holds data

### Who owns the phone

`inspectLocalOwnership(uid, hasProfile)` reads only:

| Owner on the phone | Phone has data | Result |
|---|---|---|
| this account | any | continue |
| none | no | claim it |
| none | yes | `choosingData`: Move or Delete |
| another account | no | wipe leftovers and restart, as today |
| another account | yes | `choosingData`: Move or Keep separate |

"Has data" = a profile, or any row in a synced table (only custom rows in the
catalogues), or any row in a phone-only table. A test pins that a freshly
created database counts as empty, and another that a fresh install booted to
the welcome page does. The one row the app makes on its own, an Archive
template folder with nothing in it, does not count and is not moved.

`SyncService.start()` stops claiming for someone else: if another account owns
the phone it logs and does not start. No path can wipe without the choice.

The web keeps today's behaviour (adopt unowned data, switch without asking).
Its database is a copy of the cloud, and sign-out there already warns and clears
it.

### Phase and screen

`AccountPhase.choosingData` is emitted by `_bringUp`; neither sync nor the
preferences bridge is started. New route `AppRoutes.accountDataChoice`; in this
phase every other location redirects there (reset-password excepted).

```
This phone already has data
Aleksandar · 42 workouts · 310 meals · 18 weigh-ins

[ Move my data to this account ]
  It becomes part of this account. The other account keeps
  what it already has in the cloud.

[ Keep them separate ]
  This phone is cleared and loads this account. Sign in with the
  other account to get its synced data back. Photos, Labs entries
  and anything not uploaded yet are deleted for good.

  Cancel and sign out
```

For data that never had an account, the screen shows the same counts with:

```
[ Move it to this account ]

[ Delete it and start fresh ]
  It is not in any account. This cannot be undone.

  Cancel and sign out
```

Both delete buttons ask once more, and state the number of changes that never
uploaded when there are any. Cancel signs out and writes nothing.

### Move: `adoptFor(uid)`

1. New id for every row: `v5("herculex:moved:<uid>:<oldId>")`; preference rows
   get the bridge's per-account id. Derived ids mean that moving the same data
   to the same account again updates rows instead of duplicating them.
2. Rewrite old ids wherever they are stored as text: coaching and behaviour
   JSON, photo paths, preference values, and the physique photo folders named
   after a goal id. Files and preferences first (safe to repeat), then:
3. In one database transaction: set the new ids and `synced_at = NULL`, rewrite
   text columns, clear `pending_sync_ops`, enqueue everything, clear
   `sync_cursors`, write the new owner. A crash leaves the old owner, so the
   person is simply asked again.
4. Sync starts and pushes before it pulls, so the phone's profile and settings
   win over the new account's cloud.
5. Where the cloud allows one record per day or week (daily summaries, carb
   cycle plans, nutrition targets) and the new account already has one, the
   account's record wins: the pull replaces the phone's row, as nutrition
   targets already did.

Health grants and night vitals are untouched.

### Keep separate or Delete: `switchTo(uid)`

Today's wipe, owner write and scope restart. If Health was connected, set a
`health_reconnect_prompt` flag after the wipe; Sleep and Health show a
"Reconnect Apple Health" card (Health Connect on Android) until connected or
dismissed.

## C. A new account always gets onboarding

- When the phone would wait (no profile, no first pull), ask the server one
  question: does this account have a profile row in `user_preferences`?
  No: `ready` at once, so the router opens onboarding. Yes: keep waiting.
  Error or 5 s timeout: keep waiting.
- Comparing `createdAt` was rejected: it does not say whether onboarding was
  ever finished.
- Ghost with no profile goes to `/restoring`, never `/app`. After the 8 s ghost
  timer that page offers **Retry**, **Set up as new** and **Sign out**.
- "Set up as new" is safe: edits are not mirrored before the first pull, so a
  cloud profile that arrives later wins and the router leaves onboarding.
- Every phase change is written with `developer.log`, without the account id.
- The web never ends its wait early: its database only fills from the pull.
- Ghost no longer opens the app, so it leaves home-screen widgets as they were.

## Tests

The plan's tests, plus: moved rows have new ids with parent links intact; text
references are rewritten; a second move gives the same ids; a fresh database is
empty; unowned data asks, and Delete removes it; `start()` never wipes; widget commands do nothing while signed out; the
server probe's yes, no and error paths.

Device test for B also checks in Supabase that the new account has the rows and
the old account's rows are unchanged.

## Known limits

- Whoever signs in on the unlocked phone can move the data into their account.
  That follows from offering "Move".
- Moving X → Y and later Move back to X duplicates X's records. "Keep separate"
  is the right choice on the way back.
- One-per-day records that exist in both accounts follow the existing sync
  rules. I have not verified which side wins; a test will pin it.
- The watch is blanked and what it sends is refused while the phone is signed
  out or undecided. It keeps those entries and sends them again, so something
  logged on a locked watch lands in whichever account is signed in next.
- Scheduled reminders (supplement names among them) stay scheduled after
  sign-out.
- The ghost-mode screens become mostly unused. They stay.

## Commits

One each for A, B, C, in that order.
