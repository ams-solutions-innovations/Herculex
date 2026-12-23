# Simplified S5 (Insights) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** In Sage, Insights says what affects what and how sure it is: pattern cards, confidence labels, a "What does this mean?" sheet with the thinker drawing, and no claim on less than two weeks of data.

**Architecture:** A pure domain layer turns trends, sleep patterns and a new sleep-vs-lifting comparison into one `InsightNote` shape; one card and one sheet draw it. One confidence function (D7) serves every claim. Everything new is behind `HxLook.insightNotes`, so Standard is untouched.

**Tech Stack:** Flutter 3.44, Riverpod, go_router, drift (schema 58, unchanged). No new dependency, no native change.

**Spec:** `docs/simplified-sage-plan-2026-12-20.md` (S5 row, D1, D5–D8); canvas boards `SageGuide` and `SageMotion`; `docs/sleep-insights-plan-2026-12-14.md`. Executors read the spec.

**Depends on:** `2026-12-23-simplified-s4b-colour-blocks.md` built and seen on the phone by the founder. Do not start before that.

## What already exists (do not rebuild)

| Piece | Where |
|---|---|
| Insights page: hero, Today's call, outlook, wins, trend rows, "See the numbers" | `analytics/presentation/views/insights_view.dart` |
| Four-card Today's story | `views/insights_story_view.dart` |
| All charts, trend detail with forecast and "What this means" copy | `views/insights_trends_view.dart`, `widgets/trend_detail.dart`, `domain/daily_brief/brief_trend_text.dart` |
| Trend reading (needs 14 days; forecast needs 21) | `domain/daily_brief/brief_trends.dart` |
| Your own sleep patterns (≥4 nights with, ≥8 without) | `sleep/domain/intelligence/personal_patterns.dart`, `sleep_patterns_card.dart` |
| Thinker drawing | `HxDoodleId.whatDoesThisMean` (unused until now) |
| Bottom sheet shell | `design_system/components/hx_sheet.dart` |

Missing: a shared confidence level, the "What does this mean?" sheet, pattern cards on Insights, the sleep-vs-lifting comparison, and the D7 floor on older claims (sleep vs RPE, HR vs tonnage and the sleep/lifting chart speak from 3 sessions today).

## Founder decisions (2026-12-23)

1. Insights screens: **keep them, add to them.** Same order; trend rows become cards with a confidence label and "What does this mean?"; pattern cards go above them.
2. Cards: trends, sleep patterns **and sleep vs lifting**.
3. Older claims: **fix in Sage only.** Nothing under 2 weeks, "early pattern" from 2 to 6, plain after 6.
4. Today's story stays as it is. Story bubbles, the "What moved you" feed and a new full-screen daily story are not built.

## Engineering decisions made in this plan

- Confidence span = calendar days from the first to the last observation used. Under 14 hidden, 14–41 early, 42+ solid.
- A sleep pattern the engine marks `emerging` stays "early" however long it runs ("held up").
- A trend's confidence looks at the last 91 days of that measure, not the 4-week window it is drawn on, and needs entries in 4 different weeks to be solid.
- Sleep vs lifting uses the most trained lift's best estimated 1RM per day, with the lift's own straight-line progress taken out first, so getting stronger over the same weeks is not read as a sleep effect.
- Pattern cards are tinted by area; trend cards stay white, because their green and red words need a plain ground.

## Global Constraints

- "Standard design must look and behave as before."
- "No drift schema change, no new dependency and no native change without asking me."
- "Every number shown must come from real data. No estimate below the D7 threshold."
- "New screens use palette colours and join the literal-colour guard (`test/design_system/sage_literal_colours_test.dart`)."
- D6 copy: one sentence, one number, one action. A link is never written as a cause ("Deep sleep was 18 min shorter on drink nights", never "Alcohol ruins your sleep").
- D8: motion belongs to S6. Reduced motion → fades only.
- AI never writes the DB and writes none of these sentences; all copy is deterministic.
- Keep files under 600 lines. Tasks are test-first, one commit each.
- Work in `~/AMSSolutions/Herculex-ios` on `feature/simplified-s5`. Use `~/flutter-3.44/bin/flutter` and `~/flutter-3.44/bin/dart analyze <path>`. Format only touched files.
- **Never commit `outputs/`** (`git restore outputs/` after tests).

Paths below are under `lib/features/` unless they start with `lib/` or `test/`.

## Review Focus

- One old entry plus a burst of recent ones must not read as "solid".
- A lift that rose over the same weeks the sleep improved must give no sleep-vs-lifting card.
- With nothing to show there is no "Patterns" heading over an empty space.
- A user on pounds sees the lift difference in pounds.
- Text scale 2.0 on a 360 px phone: the cards and the sheet scroll, nothing overflows.

---

### Task 1: Confidence and the look flag

**Files:**
- Create: `lib/features/analytics/domain/insights/confidence.dart`
- Modify: `lib/design_system/tokens/hx_look.dart`
- Test: `test/features/analytics/insights/confidence_test.dart`, `test/design_system/hx_look_test.dart`

**Interfaces:**
- Produces:
  - `enum Confidence { hidden, early, solid }`
  - `const earlyPatternDays = 14; const solidPatternDays = 42;`
  - `Confidence confidenceForSpan(DateTime first, DateTime last)`
  - `HxLook.insightNotes` (bool; standard false, sage true)

- [ ] **Step 1: Failing tests:** 13 days → `hidden`; 14 → `early`; 41 → `early`; 42 → `solid`; a span across the October clock change counts calendar days (use `calendarDaysUntil`); `HxLook.standard.insightNotes` false, `sage` true.
- [ ] **Step 2-4:** FAIL, implement, PASS. **Step 5: Commit** `feat(insights): one confidence level for every claim`

### Task 2: Sleep patterns know how long they have run

**Files:**
- Modify: `sleep/domain/intelligence/personal_patterns.dart`, `sleep/application/sleep_intelligence_providers.dart`, `sleep/presentation/widgets/sleep_patterns_card.dart`, `analytics/domain/insights/confidence.dart`
- Test: `test/features/sleep/intelligence/personal_patterns_test.dart`, `test/features/sleep/sleep_sections_test.dart`, `test/features/sleep/sleep_pattern_confidence_test.dart`

**Interfaces:**
- Produces:
  - `PersonalPattern.firstNightIso`, `.lastNightIso` (`String?`, optional named parameters so existing fixtures still compile): first and last night of the observations compared for that outcome.
  - `Confidence patternConfidence(PersonalPattern p)`: null dates → `hidden`; else the span rule; `emerging` caps at `early`.
  - `personalPatternsProvider`: when `appDesignProvider.isSimplified`, drops `hidden` ones. Watch the design before the first `await`.

- [ ] **Step 1: Failing tests:** engine output carries the right first/last night; `'an emerging pattern stays early after ten weeks'`; provider keeps a 12-day pattern in Standard and drops it in Sage; card badge reads `Early pattern` / `Solid` in Sage and `Early sign` / `Clear pattern` in Standard.
- [ ] **Step 2-4:** FAIL, implement, PASS (give the Sage card fixtures dates).
- [ ] **Step 5: Commit** `feat(sleep): sage patterns follow the two-week floor`

### Task 3: The note shape, for trends and patterns

**Files:**
- Create: `lib/features/analytics/domain/insights/insight_note.dart`
- Test: `test/features/analytics/insights/insight_note_test.dart`

**Interfaces:**
- Consumes: `Confidence`, `patternConfidence`, `TrendRead`, `trendMeaning`, `PersonalPattern`.
- Produces:

```dart
enum InsightArea { sleep, training, food, body }
typedef InsightRow = ({String label, String value});
typedef InsightBar = ({String label, double value, String text});

class InsightNote {
  const InsightNote({required this.id, required this.area, required this.title,
    required this.sentence, required this.confidence, required this.evidence,
    required this.rows, this.bars = const [], this.trendKey});
  final String id, title, sentence, evidence;
  final InsightArea area;
  final Confidence confidence;
  final List<InsightRow> rows;
  final List<InsightBar> bars;
  final String? trendKey;
  String? get badge;   // 'Early pattern' when early, else null
  String get howSure;  // 'How sure: early pattern · $evidence' / 'How sure: solid · $evidence'
}

InsightNote? patternNote(PersonalPattern p);           // null when hidden
InsightNote trendNote(TrendRead read, DateTime now);
```

Exact copy for patterns: title `'${exposure.label} → ${outcome.label}'`; sentence `'Your {outcome.label} was {n} {unit} {word} on nights after {exposure.phrase}.'` where word is shorter/longer for totalSleep, deep and rem, longer/shorter for awake, later/earlier for bedtime, higher/lower for sleepingHr and hrv. Rows and bars: `After {phrase}` and `Other nights`. Evidence `'{W} weeks, {nWith} nights after {phrase}'` (`1 week` singular). Area: `sleep`.

Trend notes: title `source.label`; sentence `trendMeaning(read)`; rows `Now`, `Change over {range.label}`, `Per week` using the source's own formatters; evidence `'{W} weeks, {n} entries'` over the source's points in the last 91 days; `solid` only if those points also fall in at least 4 different 7-day buckets; `trendKey: source.key`; area weight/restingHr → body, lift → training, sleep → sleep, protein → food.

- [ ] **Step 1: Failing tests:**
  - deep sleep, alcohol, delta −18, 4 with, 21-day span → sentence `'Your deep sleep was 18 min shorter on nights after alcohol.'`, howSure `'How sure: early pattern · 3 weeks, 4 nights after alcohol'`, badge `'Early pattern'`
  - 12-day span → `patternNote` is null
  - `'one old weigh-in and a recent burst is not solid'` (points at 80 days ago and 14, 10, 6, 1 days ago) → `early`
  - eight weekly weigh-ins → `solid`, `badge` null
- [ ] **Step 2-4:** FAIL, implement, PASS. **Step 5: Commit** `feat(insights): notes for trends and sleep patterns`

### Task 4: Sleep vs lifting

**Files:**
- Create: `lib/features/analytics/domain/insights/sleep_lift_link.dart`
- Test: `test/features/analytics/insights/sleep_lift_link_test.dart`

**Interfaces:**
- Consumes: `BriefLift`, `DayValue`, `BriefWeightUnit`, `InsightNote`, `median` from `sleep/domain/intelligence/robust_stats.dart`.
- Produces:

```dart
class SleepLiftLink {
  final int exerciseId; final String lift;
  final double deltaKg, longKg, shortKg;   // medians of the detrended values
  final int nLong, nShort;
  final DateTime first, last;
}
SleepLiftLink? findSleepLiftLink({required List<BriefLift> lifts,
    required List<DayValue> nights, required DateTime now});
InsightNote liftNote(SleepLiftLink link, BriefWeightUnit unit);
```

The rule, which the signature does not determine:

1. Lift = `lifts.first` (most trained). No other lift is tried.
2. Days in the last 120 that have both a lift value and a night of the same date (the night that ended that morning).
3. Fit a least-squares line `value = a + b·day` over those days; keep the residuals.
4. Long night = `hours >= 7`. Need ≥4 long and ≥4 short, and first-to-last ≥14 days.
5. `deltaKg = median(long residuals) − median(short residuals)`; need `|deltaKg| >= 2.5`, and ≥60 % of long-night residuals on that side of the short median.
6. `solid` needs 42+ days and ≥6 of each; else `early`.

Note copy: title `'Sleep → {lift}'`; sentence `'After 7h or more of sleep, your {lift} estimated max was {x} {unit} {higher|lower} than after shorter nights.'` with `x` to one decimal in the user's unit; rows `After 7h or more` / `After less` as `'+2.5 kg vs your trend'`; evidence `'{W} weeks, {nLong} long and {nShort} short nights'`; area `training`; no bars.

- [ ] **Step 1: Failing tests:** 16 sessions 3 days apart, odd ones after 6 h at 100 kg, even ones after 8 h at 105 kg → delta `closeTo(5, 0.5)`, `solid`; `'progress alone is not a sleep link'` (value rises 1 kg a session, long nights all in the second half) → null; 3 short nights → null; 13-day span → null; pounds unit → sentence contains `lb`.
- [ ] **Step 2-4:** FAIL, implement, PASS. **Step 5: Commit** `feat(insights): compare lifting after long and short nights`

### Task 5: One provider for the page

**Files:**
- Create: `lib/features/analytics/application/insight_notes_providers.dart`
- Modify: `lib/features/analytics/domain/insights/insight_note.dart`
- Test: `test/features/analytics/insights/insight_notes_test.dart`

**Interfaces:**
- Produces:
  - `typedef InsightNotes = ({List<InsightNote> patterns, Map<String, InsightNote> trends});`
  - `InsightNotes composeInsightNotes({required DailyBriefInputs inputs, required List<TrendRead> trends, required List<PersonalPattern> patterns})`
  - `final insightNotesProvider = FutureProvider.autoDispose<InsightNotes>` over `dailyBriefInputsProvider`, `dailyBriefProvider`, `personalPatternsProvider`

`patterns`: the lift note first when there is one, then sleep notes with solid before early, then by `effectMads.abs()`; **at most 3**. `trends` is keyed by `trendKey`.

- [ ] **Step 1: Failing tests:** order and cap with 1 lift + 4 patterns; no data → both empty.
- [ ] **Step 2-4:** FAIL, implement, PASS. **Step 5: Commit** `feat(insights): compose the page's notes`

### Task 6: The card and the sheet

**Files:**
- Create: `lib/features/analytics/presentation/widgets/insight_note_card.dart`
- Create: `lib/features/analytics/presentation/widgets/insight_explain_sheet.dart`
- Test: `test/features/analytics/insight_widgets_test.dart`

**Interfaces:**
- Consumes: `InsightNote`, `context.hxBlock`, `HxSheet`, `HxDoodle`.
- Produces:
  - `InsightNoteCard({required InsightNote note})` — tinted by area (`sleep`, `training`, `food`, `body`), title, sentence, the two bars when present, badge when early, a `What does this mean?` text button.
  - `Future<void> showInsightExplain(BuildContext context, InsightNote note, {VoidCallback? onOpenChart})`

Sheet, top to bottom: title `What does this mean?`; `HxDoodle(HxDoodleId.whatDoesThisMean, size: 120)`; the sentence; the rows; `howSure` with a three-dot meter (early 2 filled, solid 3); `A link in your own data, not proof of cause.`; `Open chart` when `onOpenChart` is given. No animation beyond the sheet's own.

- [ ] **Step 1: Failing tests:** card shows badge only when early; tapping the button opens a sheet with the how-sure line, the drawing and the not-proof line; `Open chart` calls back; 360 px at text scale 2.0 → no exception for card and sheet.
- [ ] **Step 2-4:** FAIL, implement, PASS. **Step 5: Commit** `feat(insights): pattern card and the what-does-this-mean sheet`

### Task 7: The Insights page in Sage

**Files:**
- Create: `lib/features/analytics/presentation/widgets/insight_sections.dart`
- Modify: `lib/features/analytics/presentation/views/insights_view.dart`
- Test: `test/features/analytics/insights_view_test.dart`

**Interfaces:**
- Consumes: `insightNotesProvider`, `InsightNoteCard`, `showInsightExplain`, `HxLook.insightNotes`.
- Produces: `InsightPatternSection(patterns)`, `InsightTrendSection(trends, notes)`.

With `insightNotes`: date, hero, Today's call, outlook, wins, **Patterns** (heading + cards, absent when empty), **Trends** (one white card per trend: today's row contents, badge, `What does this mean?`; tapping the card still opens the chart), "See the numbers". Without it: the current code path, `BriefTrendRows` included. The page renders while `insightNotesProvider` is still loading; notes appear when ready.

- [ ] **Step 1: Failing tests** (extend `_pump` with a `theme` parameter; override `insightNotesProvider`): Sage order is wins → patterns → trends; no `Patterns` heading when empty; a trend card's button opens the sheet; loading notes still shows trends; Standard finds `BriefTrendRows` and no `InsightNoteCard`.
- [ ] **Step 2-4:** FAIL, implement, PASS. **Step 5: Commit** `feat(insights): sage insights with patterns and confidence`

### Task 8: Older claims and the trend detail

**Files:**
- Modify: `analytics/domain/biometric_correlations.dart`, `sleep/domain/sleep_lifting_correlation.dart`, `analytics/presentation/views/insights_trends_view/_correlation_cards.part.dart`, `sleep/presentation/widgets/sleep_lifting_correlation_chart.dart`, `analytics/presentation/widgets/trend_detail.dart`
- Test: `test/features/analytics/correlation_floor_test.dart`, `test/features/analytics/trend_detail_confidence_test.dart`

**Interfaces:**
- Produces: `BiometricCorrelationResult.first/last` and `SleepLiftingCorrelation.first/last` (`DateTime?`, the first and last session behind the points).

In Sage: span under 14 days → no R² and no interpretation; one line `Shown after 2 weeks of sessions with sleep.` (HR card: `…with resting heart rate.`). The dots stay, they are measurements. 14–41 → `Early pattern` above the existing text. 42+ → as today. Trend detail: `trendNote(read, now).howSure` under "What this means". Standard: unchanged.

- [ ] **Step 1: Failing tests:** three sessions in one week → Sage shows the waiting line and no `R²`; Standard shows `R²` as today; 6-week span → no badge.
- [ ] **Step 2-4:** FAIL, implement, PASS. **Step 5: Commit** `fix(insights): no sage claim on under two weeks of sessions`

### Task 9: Sage look under "See the numbers"

**Files:**
- Modify: `analytics/presentation/views/insights_trends_view/{_correlation_cards,_training_cards,_week_hero}.part.dart`, `analytics/presentation/widgets/cns_recovery_cards.dart`, `analytics/presentation/views/muscle_volume_detail_view.dart`
- Modify: `test/design_system/sage_literal_colours_test.dart`

- [ ] **Step 1:** Add to `swept`: the files above, `insights_view.dart`, `insights_trends_view.dart`, every `brief_*.dart` widget, `trend_detail.dart`, `trend_chart.dart`, `insight_note_card.dart`, `insight_explain_sheet.dart`, `insight_sections.dart`. Run it — FAIL lists the literals.
- [ ] **Step 2:** Route each through `hxSwap` / `hxInk` or mark it `// fixed-colour: <reason>`. The two raw correlation `Container`s take `hxLook.cardRadius` in Sage and keep 20 in Standard.
- [ ] **Step 3:** PASS, plus `test/features/analytics` PASS. **Step 4: Commit** `fix(design): insights charts in sage colours`

### Task 10: Verify and hand over

**Files:**
- Modify: `docs/simplified-sage-plan-2026-12-20.md`, `DEBT.md`

- [ ] **Step 1:** Full `~/flutter-3.44/bin/flutter test`; `dart analyze` per touched directory; `~/flutter-3.44/bin/dart run tool/check_structure.dart` (no new violations); `git restore outputs/`.
- [ ] **Step 2:** Render Insights and the sheet in Sage day and night with fixture data and look at them against `SageGuide`.
- [ ] **Step 3:** Fresh code review of the branch; fix Critical and Important findings.
- [ ] **Step 4:** Add "S5 as built" to the spec and leftovers to `DEBT.md`. **Commit** `docs: Simplified S5 as built`
- [ ] **Step 5: Stop. Do not send a build**, merge or push. Report, and give the founder the prompt for S6 (motion and night: container-transform open and fold, including the "What does this mean?" opening, scroll depth on Home, number roll, set tick, PR moment, breathing ring on Wind down, living figure, Auto day/night at sunset or wind-down, Calm motion switch).
