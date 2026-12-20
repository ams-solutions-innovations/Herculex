# Next-session prompts: 2026-12-19

The sleep, insights and coach plan (`docs/sleep-insights-plan-2026-12-14.md`) is built through Phase 8, and the two same-day follow-ups are merged. One build prompt was left, and it is built on `feature/alarm-calendar-event` (2026-12-20, not merged yet):

1. **B: The calendar as the alarm's first fixed event.** Built and tested; the prompt below is kept for reference.

**Done:** Prompt A, Apply on Insights' "Today's call" (merged `4ab650ea`). Prompt C, Last night / Tonight on the Sleep page (merged `5f6cff91`; it switches to Tonight at 18:00, not by the SleepDay phase as the prompt proposed; see "As built (2026-12-19) - Last night and Tonight" in the plan).

**Founder-only, not prompts:**
- The Phase 8 device checks on the iPhone (Todoist `6jCcffV5xh7v92rP`). If Stop does not open the check-in, that becomes its own task: say what happened.
- Prompt B on the phone: with full calendar access granted and an event at 08:00 tomorrow, the alarm card says it is an hour before your first calendar event. With the calendar not granted, nothing changes.
- Check Sleep on the phone at about 08:00 and about 19:00: the header names the night, the two parts are clear (Prompt C's own phone check).
- **Phase 6 open question 4** (should AI rewrite the top coach item into the coach voice, or stay deterministic?) is still unanswered; Phase 6 step 7 waits for it.
- Android and iOS below 26 were never run for the alarm.
- Left unbuilt on purpose, each needs a decision first: Apply on the Home launcher card, and Apply on the built-up-load call ("Go lighter today", which has its own 0.5 factor).

Prompt B does not touch the drift schema.

---

## Prompt B: The calendar as the alarm's first fixed event

```
Repo: /Volumes/PortableSSD/AMSSolutions/Herculex/Herculex (edit here)
iOS builds: ~/AMSSolutions/Herculex-ios (APFS clone; the exFAT SSD cannot build iOS)
Flutter: ~/flutter-3.44/bin/flutter (never ~/flutter, it is 3.41.4)
Branch: new, from master (4ab650ea or later): feature/alarm-calendar-event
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
- ~/flutter-3.44/bin/flutter test test/features/sleep test/features/workouts test/permission_wording_guard_test.dart all pass; whole suite once at the end (baseline 5,856 passed, 9 skipped); analyze 171 or fewer; check_structure 62 or fewer.
- On the phone (founder): with the calendar granted and an event at 08:00 tomorrow, Sleep's alarm card says the alarm fits that event.

RULES
- Do ONLY this task. Stop after it is merged to master, pushed, the branch deleted on both copies, and an "As built" paragraph added to the plan doc.
- Risk: MEDIUM-HIGH (calendar data is personal data; a consent screen is involved). Founder approval: REQUIRED before building any new screen that prompts for calendar access; reading when consent already exists is approved (2026-12-19, "optional" in the plan).
- Format only files you touched. Conventional commits, one atomic commit per step, trailer Co-Authored-By per the session's attribution reminder.
- On failure use superpowers:systematic-debugging; don't guess-and-patch.

Report at the end: files changed, verification output, commit SHA, deviations.
```
