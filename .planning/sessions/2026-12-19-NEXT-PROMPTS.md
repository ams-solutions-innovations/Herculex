# Next-session prompts: 2026-12-19

The sleep, insights and coach plan (`docs/sleep-insights-plan-2026-12-14.md`) is built through Phase 8 and merged (`d11b0d18`). What is left from it is small. One prompt per chat, in this order:

1. **A: "Apply" on Insights' Today's call** (and the stale "one set less" wording). Unblocked, MEDIUM.
2. **B: The calendar as the alarm's first fixed event.** Unblocked, but a consent screen on iPhone, so MEDIUM-HIGH. Do after A, it is independent.

**Founder-only, not prompts:**
- The Phase 8 device checks on the iPhone (Todoist `6jCcffV5xh7v92rP`). If Stop does not open the check-in, that becomes its own task: say what happened.
- **Phase 6 open question 4** (should AI rewrite the top coach item into the coach voice, or stay deterministic?) is still unanswered; Phase 6 step 7 waits for it.
- Android and iOS below 26 were never run for the alarm.

Neither prompt touches the drift schema.

---

## Prompt A: Apply on Insights' Today's call

```
Repo: /Volumes/PortableSSD/AMSSolutions/Herculex/Herculex (edit here)
iOS builds: ~/AMSSolutions/Herculex-ios (APFS clone; the exFAT SSD cannot build iOS)
Flutter: ~/flutter-3.44/bin/flutter (never ~/flutter, it is 3.41.4)
Branch: new, from master (d11b0d18 or later): feature/insights-apply-lighter
Phase/plan: none (leftover of docs/sleep-insights-plan-2026-12-14.md, Phase 7 "As built 2026-12-19", "Not built")

GOAL
When Insights' "Today's call" says to go easier on training, its button does what the Sleep page's Apply does (one confirm sheet with the real before/after sets, one undoable change to today's session only), and its text no longer promises "one set less per exercise".

EVIDENCE
- 2026-12-19: Sleep got "Apply to workout" (SleepApplyToWorkout, SleepApplySheet). The founder chose the existing recovery reducer: an accessory gets floor(sets x factor) (4 sets at 0.85 become 3), a compound lift is capped at 2 sets, anything else is unchanged. That is not "one set less per exercise".
- Insights still says "Do one set less per exercise" in two places (grep below). It also has no button for it: the only action on a training call is SwapToUpper.
- The plan's Phase 7 "Not built" line lists this: "Apply on Insights' Today's call and on the Home launcher card".

LOC (re-verify with grep -n before editing, lines drift)
- lib/features/analytics/domain/daily_brief/brief_calls.dart:200 and :206 — the two "one set less per exercise" texts, in the training call for low legs / low upper body.
- lib/features/analytics/domain/daily_brief/brief_models.dart:9 (sealed BriefAction) and :35 (SwapToUpper) — add a sibling action here.
- lib/features/analytics/presentation/widgets/brief_action_button.dart:13 — renders an action; the new one goes here.
- lib/features/analytics/presentation/widgets/brief_calls_card.dart — the card that shows the call.
- lib/features/sleep/presentation/widgets/sleep_apply_to_workout.dart:16 and lib/features/sleep/presentation/sheets/sleep_apply_sheet.dart:10 — the Sleep version to reuse, not copy.
- lib/features/sleep/application/sleep_apply_to_workout.dart:111 — sleepApplyControllerProvider.
- lib/features/programs/data/weekly_adaptation_repository.dart:90 (proposeForLowRecovery) and .../_recovery_adjustment.part.dart:9 and :77 (recoveryAdjustmentState, undoRecoveryAdjustment).

WHY
The Insights call and the Sleep card give two different promises for the same adjustment. Someone who reads "one set less" and then sees 4 sets become 3 on some lifts and 2 on a squat will not trust either screen.

HOW
- Reuse the Sleep controller and sheet. If they live under features/sleep, either move what is shared to a neutral place (features/programs or features/analytics, via git mv + one search-and-replace of package: imports) or call them from analytics. core/ and design_system/ must never import features/.
- Reword the two texts to what the reducer does, in the app's plain voice and under the wording guard tests (run them): no jargon, no claim of a measured effect. Offer the button only when the session is a planned program session that has not started (same rule as Sleep).
- Do NOT change the reducer, the schema or the Sleep page's behaviour.
- Do NOT build the Home launcher card version in this task; note it in the plan's "As built".
- Time through Clock; Reduce Motion respected; context.hx tokens, no colour literals; route paths as AppRoutes constants; files under 600 lines.

VERIFICATION
- cd to an internal clone, sync, then: ~/flutter-3.44/bin/flutter test test/features/analytics test/features/sleep test/features/programs (all pass).
- Whole suite once at the end: expect 5,840 passed + your new tests, 9 skipped. tr '\r' '\n' before grepping; git restore outputs/ afterwards.
- ~/flutter-3.44/bin/dart analyze lib test tool scripts docs prints "171 issues found." or fewer (baseline 171).
- dart run tool/check_structure.dart prints 62 violations (baseline) or fewer.
- grep -rn "one set less" lib test returns nothing.

RULES
- Do ONLY this task. Stop after it is merged to master, pushed, the branch deleted on both copies, and an "As built" paragraph added to the plan doc.
- Risk: MEDIUM. Founder approval: GIVEN 2026-12-19 for this plan's leftovers (same machinery as the already-approved Sleep Apply); ask before touching anything native or a table.
- Format only files you touched. Conventional commits, one atomic commit per step, trailer Co-Authored-By per the session's attribution reminder.
- On failure use superpowers:systematic-debugging; don't guess-and-patch.

Report at the end: files changed, verification output, commit SHA, deviations.
```

---

## Prompt B: The calendar as the alarm's first fixed event

```
Repo: /Volumes/PortableSSD/AMSSolutions/Herculex/Herculex (edit here)
iOS builds: ~/AMSSolutions/Herculex-ios (APFS clone; the exFAT SSD cannot build iOS)
Flutter: ~/flutter-3.44/bin/flutter (never ~/flutter, it is 3.41.4)
Branch: new, from master (d11b0d18 or later): feature/alarm-calendar-event
Phase/plan: none (leftover of docs/sleep-insights-plan-2026-12-14.md, Phase 8 step 1, "calendar input, optional")

GOAL
The wake-up recommendation also considers tomorrow's earliest timed event in the phone's calendar (a meeting, a flight), not only tomorrow's first planned workout, but only after the person has agreed to read their calendar, and it never reads when they have not.

EVIDENCE
- docs/sleep-insights-plan-2026-12-14.md Phase 8 step 1 lists the calendar as an optional input ("reading the calendar needs consent, so make it optional"). The 2026-12-19 build left it out (see "As built (2026-12-19)", "Not built / differs").
- Today the first fixed event is only the first planned session: wake_alarm_providers.dart:64 (firstSessionTomorrowProvider) and :86 (it is passed as firstEvent to recommendWake). chooseWakeBy in wake_time_recommender.dart already takes the earlier of (first event - 60 min) and the usual wake, so a second source needs no change to the recommender.
- The calendar plumbing exists and has its own consent: lib/features/workouts/domain/calendar_service.dart:85 hasPermissions() and :88 requestPermissions(); lib/features/workouts/data/device_calendar_backend.dart:32 (full-access or write-only grants); Info.plist already has NSCalendarsUsageDescription, NSCalendarsFullAccessUsageDescription and NSCalendarsWriteOnlyAccessUsageDescription. Reading events is private today (calendar_service.dart:147, _yearAround).

LOC (re-verify with grep -n before editing)
- lib/features/sleep/application/wake_alarm_providers.dart:56-90 — the providers to extend; keep firstSessionTomorrowProvider and add a calendar one, combining with the earlier of the two.
- lib/features/sleep/domain/wake_alarm.dart — firstSessionStart (pure); add the pure "earliest timed, non-all-day event of a day" next to it, with tests first.
- lib/features/workouts/domain/calendar_service.dart:147 and lib/features/workouts/data/device_calendar_backend.dart — the one read to expose (tomorrow's events only).
- lib/features/sleep/domain/wake_alarm_copy.dart — the why-line should name the source ("your 08:00 meeting" vs "tomorrow's session"), without ever showing an event title if that can be avoided.

WHY
A person with a 07:30 flight and no planned workout gets an alarm for their usual wake time. That is the case the plan's own example ("leg day 07:30 -> bed 23:05, alarm 06:30") was meant to cover for any fixed commitment.

HOW
- Deterministic first. Pure function: earliest event that starts at a time (not all-day, not declined, not cancelled) on tomorrow's calendar day; wall-clock fields for the day, real Durations for the 60-min lead.
- Read the calendar ONLY when hasPermissions() is already true. Do not prompt from the alarm card on your own. If you want an "also use my calendar" row, it must follow the CLAUDE.md rule for screens in front of a system prompt: one "Continue" button that always opens the prompt; no Allow / Grant / Not now / Skip; a refusal never blocks and never opens Settings; test/permission_wording_guard_test.dart must pass.
- Read-only. Nothing writes to the calendar from this path. Event titles are never stored or logged.
- All-day and multi-day events are ignored; a past event is ignored; Clock for "now" and "tomorrow".
- Known dead ends: do not add a native plugin (device_calendar ^4.3.1 is already a dependency); do not touch the drift schema.
- Info.plist already has the calendar keys. If a new key or any native file is needed, STOP and ask the founder first.

VERIFICATION
- Pure function table tests first (RED then GREEN): no events, only an all-day event, two events, an event before the first session, an event after it, event at 00:30 tomorrow, DST-change day.
- Widget/provider test: with consent false the calendar fake is never called.
- ~/flutter-3.44/bin/flutter test test/features/sleep test/features/workouts test/permission_wording_guard_test.dart all pass; whole suite once at the end (baseline 5,840 passed, 9 skipped); analyze 171 or fewer; check_structure 62 or fewer.
- On the phone (founder): with the calendar granted and an event at 08:00 tomorrow, Sleep's alarm card says the alarm fits that event.

RULES
- Do ONLY this task. Stop after it is merged to master, pushed, the branch deleted on both copies, and an "As built" paragraph added to the plan doc.
- Risk: MEDIUM-HIGH (calendar data is personal data; a consent screen is involved). Founder approval: REQUIRED before building any new screen that prompts for calendar access; reading when consent already exists is approved (2026-12-19, "optional" in the plan).
- Format only files you touched. Conventional commits, one atomic commit per step, trailer Co-Authored-By per the session's attribution reminder.
- On failure use superpowers:systematic-debugging; don't guess-and-patch.

Report at the end: files changed, verification output, commit SHA, deviations.
```
