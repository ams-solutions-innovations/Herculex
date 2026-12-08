# Sleep Intelligence — Design Spec

Date: 2026-12-08 · Plan: [2026-12-08-sleep-intelligence.md](../plans/2026-12-08-sleep-intelligence.md)

Evidence base (copied verbatim, read only if a decision below needs its source):
- [ChatGPT deep research](../../research/sleep-intelligence/chatgpt-deep-research.md), plus its "can I hand this to Claude" answer at the end.
- [Gemini deep research](../../research/sleep-intelligence/gemini-deep-research.md), plus its answer at the end (the middle of that file is the model's leaked reasoning: ignore it).

## 0. Founder direction (2026-12-08)

> "First, we need to create something that me and Martin can use, even if it never goes live … the best agent and coach … only then will we polish it and possibly nerf it for the public. Until then, even if it's not privacy policy or terms of service compliant, I don't care."
>
> "Hey, try not to do this before bed because you did this compound exercise and you ate this food, and based on your pattern of doing the same thing, this is what the end result might look like, so try to switch it up with XYZ."

So this build is **personal-first**:
- Depth over caution: the app may talk about illness as one possible contributor, send aggregated health facts to Herculex AI, and send an evening notification with health content.
- **It still never makes things up.** Compliance is a public-release concern; being right is a product concern. A wrong "because" gives bad advice. Every number comes from the engine, every pattern shows how many nights back it, and every constant is a labelled heuristic in one file.
- Everything that must change before a public release is listed in §6, not built as switches now.

## 1. What the sleep page becomes

| Today | After |
|---|---|
| One 0–100 score on population constants (8 h goal, deep 15–25 %, REM 20–25 %) | Personal score: your need, your usual awake time, your usual bedtime, your own vitals. Shows what moved it. |
| Sleep, stages, resting HR (daily average) | Plus sleeping HR, lowest HR, HRV, breathing rate, blood oxygen, wrist temperature, each against **your** normal range per device |
| Weekday wake pattern, 30-day trend, sleep vs RPE scatter | Plus regularity (SRI), bedtime spread, weekend shift, decaying sleep debt, 7-night HRV trend |
| No link between nights and the day before | Personal patterns: training (late, hard, heavy lower-body compounds, high volume, rest days), food (alcohol, late caffeine, heavy/high-carb/high-fat dinner, sodium, low-calorie days, overnight fasts), steps, cycle phase, evening tags |
| Nothing before bed | **Tonight's outlook** from 15:00: "Today you did X and ate Y. On your N nights like this, Z. Try A tonight, B next time. Aim for bed by HH:MM." Optional evening notification. |
| — | Strain read-out when several overnight systems move together, with yesterday's possible contributors |
| — | Optional Herculex AI coach that phrases the engine's facts as coaching (cannot change them) |
| — | "Try it for 10 nights": a personal trial that shows whether a suggestion actually helped you |
| Food has a day and a slot, weigh-ins a day | Optional eating time per food entry, weigh-in time, optional scale and body photo, 12 h / 24 h setting; fasts, meals and weigh-ins read as one timeline (§8) |

## 2. Evidence → decisions

| Finding (source) | Decision |
|---|---|
| Wrist devices: >90 % sleep sensitivity, 29–52 % wake specificity, stage κ 0.21–0.53; no device consistently best (both) | Stages are **estimates**: labelled, ≤10 score points, never used for strain. Duration and timing carry the weight. |
| Device and firmware biases; wearables differ in how they compute HRV (both) | Vitals baselines are **per source**. A new device starts a fresh baseline ("learning your new device"). |
| Apple writes SDNN, Health Connect RMSSD; PPG-HRV ≠ ECG-HRV (both) | Two HRV methods, never pooled; trend on ln(HRV). |
| Within-person robust baselines beat population cut-offs (ChatGPT); 7-day rolling LnRMSSD + CV vs a personal band (Gemini, Plews) | Last night: robust z vs 28-night median/MAD. Trend: 7-night rolling ln-HRV vs a 60-night band. |
| Cold start 2 weeks–1 month; 5–7 nights for stable weekly stats (Gemini) | 14 nights before judging a metric; 5 nights for any weekly number. |
| SRI predicts mortality independently of duration; SRI packages disagree on missing data (both) | SRI with the exact rule in §4. |
| Social jetlag links to adiposity / metabolic risk, high heterogeneity (ChatGPT) | Reported as weekend shift, a habit to work on, not a risk number. |
| Sleep need 7.3–9.3 h per person; recovery from restriction takes several nights; one long night does not repay a week (both) | User-set goal (no fixed 8 h), free-day average shown as a hint, debt that decays (§4). |
| High HR + low HRV + higher breathing rate/temperature = non-specific strain: training, alcohol, stress, late meals, illness (both) | Strain needs ≥2 body systems; persistence over nights; yesterday's context listed as possible contributors. |
| Prospective infection alerting: ~2 % daily false positives yet PPV 4–10 % (ChatGPT) | Never "you are getting sick". Persistent strain with no logged contributor may mention a cold as one possibility. |
| Caffeine: −45 min sleep; ~8.8 h needed for 107 mg, ~13.2 h for 217 mg (Gardiner 2023) | Late caffeine = caffeine eaten after bedtime − 9 h when the eating time is known, else caffeine in the dinner/snack slots; suggested cut-off = usual bedtime − 9 h. |
| Alcohol: REM ↓ from low doses; +1 drink ≈ +2.4–2.8 bpm sleeping HR, −3.3–3.8 ms HRV (both) | Alcohol exposure + research note. |
| Meal ≤3 h before bed: more awakenings (OR 1.61); evidence weak (both) | Late meal = a meal with an eating time (§8) within 3 h of bedtime, or the tag; the note says the evidence is weak. Untimed food never counts. |
| Hard sessions ending <4 h before sleep: later onset, higher HR, lower HRV; ≥4 h: no link; morning vs evening not generally different (both) | "Late session" = ended <4 h before bedtime; "hard" = session RPE ≥8 or ≥6 hard sets. |
| Cycle phase shifts temperature, HR, HRV, breathing rate (Gemini) | Luteal phase is context that explains deviations. |
| Night/day HR non-dipping (>0.90) predicts CVD in cohorts (Gemini) | Deferred: daytime HR is confounded by activity. |
| OSA screening needs validated SpO₂ + respiratory features (both) | Show SpO₂ average, minimum and readings <90 % only. No apnea score. |
| Keep calculations deterministic; AI only explains (ChatGPT) | AI coach receives the facts, may not change or add numbers (guard checks). |
| Don't present invented weights/thresholds as science (both) | All constants in `SleepIntelligenceParams`, each marked heuristic with its rationale. |
| Gemini: "iOS 27 exposes RMSSD" | **Not usable**: `health` 13.3.1 has no iOS RMSSD type. Revisit when the plugin adds it. |

## 3. Data available (health 13.3.1, verified in the plugin source)

| Signal | iOS | Android | Notes |
|---|---|---|---|
| Heart rate during sleep | `HEART_RATE` | `HEART_RATE` | Already requested |
| HRV | `HEART_RATE_VARIABILITY_SDNN` | `HEART_RATE_VARIABILITY_RMSSD` | Manifest already declares HRV read |
| Breathing rate | `RESPIRATORY_RATE` | `RESPIRATORY_RATE` | Manifest needs `READ_RESPIRATORY_RATE` |
| Blood oxygen | `BLOOD_OXYGEN` (0–1 fraction) | `BLOOD_OXYGEN` (0–100) | Normalise to %. Manifest already declares it |
| Temperature | `SLEEP_WRIST_TEMPERATURE` (°C, Watch S8+) | `SKIN_TEMPERATURE` (baseline+delta, or delta only) | <25 °C = delta. Manifest needs `READ_SKIN_TEMPERATURE` |
| Caffeine | food log micronutrient `caffeine` (mg) | same | Eating time when given (§8), else meal slot |
| Alcohol | `_estimateEntryAlcoholGrams` (hercul_providers.dart) | same | Moves to nutrition/domain |
| Meal timing | optional `eaten_at` (§8); slot (breakfast/lunch/dinner/snack); `loggedAt` is when it was logged | same | Rows without `eaten_at` fall back to slot + tag; `loggedAt` is never read as eating time |
| Training | `WorkoutSessions` start/end/`sessionRpe`; sets with `rpeX10`; exercise `movementPattern` (squat/hinge/lunge…) | same | |
| Fasting, steps, cycle phase | existing tables/repos | same | |
| Raw PPG, inter-beat intervals, accelerometer | not available | not available | No custom staging |

Health samples stay device-only (`health_samples`, `sleep_segments`, new `nightly_biometrics`; none synced). Sleep tags live in SharedPreferences under a key that `SyncedPreferenceKeys` does not sync.

## 4. Exact definitions (all heuristics unless a source is named)

**Robust z.** `z = 0.6745 · (x − median) / max(MAD, floor)` over the 28 most recent earlier nights that have the metric (same source for vitals). Needs 14. MAD floors: sleep 15 min, awake 5 min, HR 1.0 bpm, ln-HRV 0.04, breathing 0.3 /min, SpO₂ 0.5 %, temperature 0.1 °C. "High"/"low" at |z| ≥ 1.5. Usual range shown = `median ± 1.5 · max(MAD, floor) / 0.6745`.

**Circular time.** Clock times are minutes on a 1440-minute circle: mean via atan2 of summed sin/cos; SD = `sqrt(−2 ln R) · 1440 / 2π`; difference wraps to [−720, 720).

**SRI** (Phillips 2017, our missing-data rule). Window: the 14 calendar days ending the night being viewed. Day D is *observed* when the nights with `dateIso` D and D+1 both exist (night D+1 covers D's evening). For every pair of consecutive observed days (D, D+1) compare each wall-clock minute 0–1439: asleep when inside any main-sleep interval `[bedtime, wakeTime)`. `SRI = 100 · (2 · agreeing / compared − 1)`. Needs ≥5 pairs. Main sleep only: short awakenings and naps are ignored (said in the UI).

**Weekend shift (social jetlag).** Last 28 nights. Free nights: `dateIso` on Saturday or Sunday. `|circularDiff(mean midpoint free, mean midpoint other)|`. Needs ≥2 free and ≥3 other nights.

**Sleep debt.** Last 14 calendar nights, starting from 0: night present → `D = max(0, 0.85·D + need − slept)`; night missing → `D = 0.85·D`. 0.85 ≈ a 4.3-night half-life, chosen so a week's deficit takes several good nights to clear (Kitamura 2016, Van Dongen 2003); the exact value is ours.

**HRV trend** (after Plews et al.). Nights with HRV from the newest night's source and method. Rolling = mean ln-HRV of the last 7 calendar nights (≥5 present). Band = mean ± 0.5·SD of ln-HRV over the 60 nights before those 7 (≥21 present). CV7 = SD/mean of the 7 ln values; baseline CV = median of the sliding 7-night CVs inside the band window. Below band and CV7 < 0.75·baseline CV → "below, unusually steady"; > 1.5·baseline CV → "below, swinging".

**Strain.** Systems: cardiac (sleeping HR high or HRV low), respiratory (breathing high or SpO₂ low), thermal (temperature high). Calibrating metrics never count. One metric off → *single*; ≥2 systems → *strain*; strain on ≥2 of the last 3 nights → *persistent*.

**Personal patterns.** Last 120 nights. Exposures come from the day before the night (§1). For each exposure × outcome (total sleep, awake time, deep*, REM*, sleeping HR, HRV, bedtime offset from usual; *estimates): needs ≥4 nights with and ≥8 without. Effect = median(with) − median(without), in MADs of all nights. Tested only if |effect| ≥ 0.5 MAD; two-sided permutation test on the difference of medians (999 permutations, fixed seed); Benjamini–Hochberg at q = 0.10 across everything tested; then ≥60 % of exposed nights on the effect's side of the unexposed median. *Consistent* at ≥8 exposed nights and ≥70 %; otherwise *emerging*.

**Tonight's outlook.** Today's exposures so far × the user's worse-direction patterns (top 3), research notes for exposures with no personal pattern yet, and `suggested bedtime = usual wake for tomorrow's weekday − need − min(debt, 1 h) − 15 min`, rounded to 5 minutes.

## 5. How it talks

Three certainty levels, always visible:
- **Measured**: "Sleeping heart rate 58 bpm; your usual is 50–54."
- **Your pattern**: "On your 9 nights after late hard sessions, deep sleep was 24 min shorter (7 of 9 nights)." Correlation wording; pattern sentences pass the weekly report's `CausalLanguageGuard`.
- **Possibility / research**: "This often shows up with heavy training, alcohol, stress, or the start of a cold." Research notes may use causal language because they report trials ("In studies, alcohol before bed reduced REM sleep").

Suggestions are direct ("Finish heavy leg sessions at least 4 hours before bed"). The personal-pattern line beside them carries the evidence, so no "because" is needed. To get from correlation to "this works for me", the user runs a 10-night trial.

`SleepClaimGuard` blocks overclaiming in every sleep string: certainty about a condition ("you have", "you are sick"), "diagnos*", "detected", "proves", "guarantee", disease names the data cannot support (apnea, COVID, infection, disorder, disease, overtraining syndrome, burnout) and percentage chances. Illness may appear only as one possibility among several.

## 6. Before any public release (not built now)

1. Privacy policy + GDPR memo: night vitals, sleep tags, AI coach payload, evening notification content (`docs/PRIVACY_POLICY.md` ships in the app; `test/features/legal` checks its heading).
2. Separate explicit consent for sending sleep facts to Herculex AI (Labs and weekly report pattern).
3. Strain wording: drop the "start of a cold" possibility for EU MDR Rule 11 / FDA general-wellness safety; review every template against the MDR wellness line.
4. Lock-screen notification text without health details.
5. Play Console Health Connect declaration for breathing rate, skin temperature, HRV, SpO₂; App Store review text for the iOS purpose string.
6. Prospective check of alert volume per user-month on real telemetry before any push alerts about strain.
7. Privacy policy: eating times and weigh-in times (synced), weigh-in scale and body photos (device only, never sent to AI).

## 7. Deferred (with reason)

- Multivariate Mahalanobis anomaly score: the per-system count is explainable and enough for two users; revisit with more data.
- Night/day HR dipping: daytime HR is confounded by activity.
- Custom sleep staging: no raw signals.
- Weekly-report sleep section and Hercul coaching signals: after the engine settles.

## 8. Timeline: meal times, weigh-ins, photos (founder, 2026-12-08)

> "Add the option when inputting food to give the approximate hour the meal was eaten (12 h and 24 h formats in settings to choose from). When logging weight, add hour and minutes … so when someone fasts from 7 pm till next day 3 pm, the first meal was at 6 pm next day and weight was logged at 2 pm, it would all make sense. Also add an option to add 2 pictures: one of the scale and one of the body."

**Clock format.** Settings → Preferences → Time format: System (default), 12-hour, 24-hour. It syncs between devices and applies app-wide through `MediaQuery.alwaysUse24HourFormat`, so every time label and time picker follows it. Hard-coded `HH:mm` patterns are swept.

**Eating time** (`food_entries.eaten_at`, nullable, synced).
- The food sheet always shows "Eaten at", set to "Not set" until chosen. For today it offers quick choices (Just now, 30 min, 1 h, 2 h, 3 h ago); every date offers a time picker. "Approximately" is enough: the engine works in hours.
- A time from 00:00 to 03:59 picked on a diary day is stored on the next calendar day (a snack after midnight, logged on the evening's diary).
- `loggedAt` again means only "when it was logged". The old optional time row overwrote it, so rows from before this change stay untimed: a guess would turn a whole day of food logged at 23:00 into "late meals".
- The diary orders by eating time when set.

**Weigh-in time** (`body_measurements.measured_at`, nullable, synced).
- The weight sheet shows "Weighed at", defaulting to now. A time later than now means yesterday.
- Still one weigh-in per day: re-logging replaces value and time.
- Health imports keep the sample's time; the mirror to Health is written at the weigh-in time.
- Weights saved without a time (profile edits) store null.

**Weigh-in photos.** Two optional slots on the weight sheet: Scale, and Body (Front/Side/Back, default Front).
- Saved through `LocalPhotoStore` (metadata stripped, device only) as progress photos: pose `scale`, or the chosen body pose.
- Body photos join the existing progress gallery. The scale photo shows only beside its weigh-in and never reaches AI (body-fat estimate, dream physique).
- One scale photo per day. Deleting a weigh-in deletes its scale photo and keeps the body photo.

**Weigh-in context** (checked in order):
1. Inside a logged fast → *fasted*, with hours into the fast.
2. A timed meal < 8 h before → *fed*.
3. A timed meal ≥ 8 h before, with no untimed food that day or the day before → *fasted*.
4. Otherwise *unknown*: only the time is shown.

8 h is a heuristic for an overnight fast.

**Food-free window of a fast.** The last timed meal in the 24 h before the fast started, and the first timed meal after it (within 72 h).
- "Without food" = the gap between them. Without a known last meal, it is a lower bound measured from the fast start ("at least").
- Meals eaten inside the logged fast are counted and shown.
- Untimed food never counts, and the screen says so.

**The founder's example.** Fast 7 Dec 19:00 → 8 Dec 15:00 (logged 20 h), last meal 7 Dec 18:45, weigh-in 8 Dec 14:00, first meal 8 Dec 18:00.
- Weigh-in: "14:00 · Fasted · 19 h into your fast".
- Fast detail: "Without food 23 h 15 min".
- Sleep, night of 7 Dec: last meal 4 h 45 min before a 23:30 bedtime, so not a late meal.

**Sleep engine use.** Late meal and late caffeine use eating times when they exist and fall back to slots and tags. Meals are matched to a night by time, not by diary date.

